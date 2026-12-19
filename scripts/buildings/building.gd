class_name Building
extends Node2D
## A placed building occupying a footprint of cells. Milestone 1 uses it
## as a resource drop-off point; construction comes in Milestone 3.

@export var data: BuildingData

## Cell the building is centred on.
var center_cell: Vector2i
var _ledger: ResourceLedger

@onready var _sprite: Sprite2D = $Sprite


func setup(center: Vector2i, ledger: ResourceLedger) -> void:
	center_cell = center
	_ledger = ledger


func get_footprint_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var origin := center_cell - data.footprint / 2
	for y in data.footprint.y:
		for x in data.footprint.x:
			cells.append(origin + Vector2i(x, y))
	return cells


func accepts(type: ResourceType.Type) -> bool:
	return data.accepted_resources.has(type)


## Stores `amount` of `type`; returns the amount actually accepted.
func deposit(type: ResourceType.Type, amount: int) -> int:
	if amount <= 0 or not accepts(type) or _ledger == null:
		return 0
	_ledger.add(type, amount)
	return amount


func hit_test(world_pos: Vector2) -> bool:
	return _sprite.is_pixel_opaque(_sprite.to_local(world_pos))
