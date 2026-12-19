class_name ResourceLedger
extends Node
## Single source of truth for the player's stored resources.
## Amounts only change through add() and try_spend(), which never let a
## value go negative. Storage capacity arrives in Milestone 2.

signal amount_changed(type: ResourceType.Type, amount: int)

var _amounts: Dictionary = {}


func _ready() -> void:
	for type: int in ResourceType.Type.values():
		_amounts[type] = 0


func get_amount(type: ResourceType.Type) -> int:
	return _amounts.get(type, 0)


func add(type: ResourceType.Type, amount: int) -> void:
	if amount <= 0:
		push_error("ResourceLedger.add: amount must be positive, got %d" % amount)
		return
	_amounts[type] = get_amount(type) + amount
	amount_changed.emit(type, _amounts[type])


func can_afford(costs: Dictionary) -> bool:
	for type: int in costs:
		if get_amount(type) < int(costs[type]):
			return false
	return true


## Atomically spends every cost in `costs` ({Type: amount}) or nothing.
func try_spend(costs: Dictionary) -> bool:
	if not can_afford(costs):
		return false
	for type: int in costs:
		var cost := int(costs[type])
		if cost <= 0:
			continue
		_amounts[type] = get_amount(type) - cost
		amount_changed.emit(type, _amounts[type])
	return true
