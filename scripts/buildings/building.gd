class_name Building
extends Node2D
## A placed building occupying a footprint of cells: storage (drop-off),
## housing, or a base for producers (see Farm). Construction comes in
## Milestone 3; for now buildings are placed ready-made.

@export var data: BuildingData

## Cell the building is centred on.
var center_cell: Vector2i
var _ledger: ResourceLedger


func setup(center: Vector2i, ledger: ResourceLedger) -> void:
	center_cell = center
	_ledger = ledger


func get_display_name() -> String:
	return data.display_name


func get_footprint_origin() -> Vector2i:
	return center_cell - data.footprint / 2


func get_footprint_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var origin := get_footprint_origin()
	for y in data.footprint.y:
		for x in data.footprint.x:
			cells.append(origin + Vector2i(x, y))
	return cells


func is_cell_blocking(cell: Vector2i) -> bool:
	return data.blocks_movement or data.blocked_cells.has(cell - get_footprint_origin())


func is_dropoff() -> bool:
	return not data.accepted_resources.is_empty()


func accepts(type: ResourceType.Type) -> bool:
	return data.accepted_resources.has(type)


## Stores up to `amount` of `type`; returns the amount actually accepted
## (less than requested when storage is full).
func deposit(type: ResourceType.Type, amount: int) -> int:
	if amount <= 0 or not accepts(type) or _ledger == null:
		return 0
	return _ledger.add(type, amount)


func set_selected(selected: bool) -> void:
	modulate = Color(1.12, 1.12, 1.05) if selected else Color.WHITE


func get_status_text() -> String:
	var parts: PackedStringArray = []
	if data.storage_capacity > 0:
		parts.append("Хранилище: +%d каждого ресурса" % data.storage_capacity)
	if data.population_capacity > 0:
		parts.append("Жильё: +%d мест" % data.population_capacity)
	return " · ".join(parts)


## Pixel-accurate hit test over every sprite of the building.
func hit_test(world_pos: Vector2) -> bool:
	for child in get_children():
		var sprite := child as Sprite2D
		if sprite and sprite.is_pixel_opaque(sprite.to_local(world_pos)):
			return true
	return false
