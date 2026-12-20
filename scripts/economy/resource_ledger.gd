class_name ResourceLedger
extends Node
## Single source of truth for the player's stored resources.
## Amounts change only through add() and try_spend(): never negative and
## never above the storage capacity provided by buildings.

signal amount_changed(type: ResourceType.Type, amount: int)
signal capacity_changed(type: ResourceType.Type, capacity: int)

var _amounts: Dictionary = {}
var _capacity: Dictionary = {}


func _ready() -> void:
	for type: int in ResourceType.Type.values():
		_amounts[type] = 0
		_capacity[type] = 0


func get_amount(type: ResourceType.Type) -> int:
	return _amounts.get(type, 0)


func get_capacity(type: ResourceType.Type) -> int:
	return _capacity.get(type, 0)


func get_free_space(type: ResourceType.Type) -> int:
	return maxi(get_capacity(type) - get_amount(type), 0)


## Capacity changes never destroy stock: if it drops below the current
## amount, the surplus stays until it is spent.
func set_capacity(type: ResourceType.Type, capacity: int) -> void:
	_capacity[type] = maxi(capacity, 0)
	capacity_changed.emit(type, _capacity[type])


## Adds up to `amount`, limited by free storage. Returns the amount stored.
func add(type: ResourceType.Type, amount: int) -> int:
	if amount <= 0:
		push_error("ResourceLedger.add: amount must be positive, got %d" % amount)
		return 0
	var stored := mini(amount, get_free_space(type))
	if stored > 0:
		_amounts[type] = get_amount(type) + stored
		amount_changed.emit(type, _amounts[type])
	return stored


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
