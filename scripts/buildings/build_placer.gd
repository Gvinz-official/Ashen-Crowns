class_name BuildPlacer
extends Node2D
## Placement mode for new buildings: a translucent preview follows the
## cursor, snapped to the grid, with footprint cells tinted green (valid)
## or red (invalid). LMB places a construction site, RMB/Esc cancels.
##
## Sits after SelectionController in the tree so it receives input first
## and swallows clicks while active.

signal placement_started(index: int)
signal placement_ended
## A construction site was placed (resources already spent).
signal site_placed(site: Building)
signal notified(text: String)

const VALID_COLOR := Color(0.45, 0.9, 0.4, 0.35)
const INVALID_COLOR := Color(0.95, 0.3, 0.25, 0.4)

var catalog: BuildingCatalog
var _world: WorldMap
var _ledger: ResourceLedger
var _index: int = -1
var _preview: Node2D
var _center: Vector2i = Vector2i(-1, -1)
var _error: String = ""


func setup(world: WorldMap, ledger: ResourceLedger, building_catalog: BuildingCatalog) -> void:
	_world = world
	_ledger = ledger
	catalog = building_catalog


func is_active() -> bool:
	return _index >= 0


func get_hover_cell() -> Vector2i:
	return _center


func get_hover_error() -> String:
	return _error


## Enters placement mode for catalog entry `index`.
func begin(index: int) -> void:
	cancel()
	var data := catalog.get_data(index)
	var progression := _world.get_progression(Unit.PLAYER_TEAM) if _world else null
	if progression != null and data.required_era > progression.era:
		notified.emit("Нужна эпоха: %s" % Progression.era_name(data.required_era))
		return
	if not _ledger.can_afford(data.cost):
		notified.emit("Не хватает: %s" % _ledger.describe_shortfall(data.cost))
		return
	_index = index
	_preview = catalog.get_scene(index).instantiate() as Node2D
	_preview.set_script(null)   # visual only: no building logic
	_preview.modulate = Color(1, 1, 1, 0.6)
	add_child(_preview)
	placement_started.emit(index)
	update_hover(get_global_mouse_position())


func cancel() -> void:
	if not is_active():
		return
	_index = -1
	_center = Vector2i(-1, -1)
	if _preview:
		_preview.queue_free()
		_preview = null
	queue_redraw()
	placement_ended.emit()


## Moves the preview to the cell under `world_pos` and re-validates.
func update_hover(world_pos: Vector2) -> void:
	if not is_active():
		return
	var data := catalog.get_data(_index)
	var cell := _world.world_to_cell(world_pos)
	_center = cell
	_error = _world.get_placement_error(data, cell)
	if _error == "" and not _ledger.can_afford(data.cost):
		_error = "Не хватает: %s" % _ledger.describe_shortfall(data.cost)
	_preview.position = _world.footprint_center_world(data, cell)
	_preview.modulate = Color(1, 1, 1, 0.65) if _error == "" else Color(1, 0.55, 0.5, 0.55)
	queue_redraw()


## Tries to place a site at the current hover cell. Stays in placement mode
## when Shift is held (several buildings in a row).
func confirm(keep_placing: bool = false) -> Building:
	if not is_active():
		return null
	var index := _index
	var site := _world.start_construction(catalog.get_scene(index), catalog.get_data(index), _center, _ledger)
	if site == null:
		notified.emit(_world.last_error)
		return null
	site_placed.emit(site)
	if keep_placing and _ledger.can_afford(catalog.get_data(index).cost):
		update_hover(_world.cell_to_world(_center))
	else:
		cancel()
	return site


func _process(_delta: float) -> void:
	if is_active():
		var cell := _world.world_to_cell(get_global_mouse_position())
		if cell != _center:
			update_hover(get_global_mouse_position())


func _unhandled_input(event: InputEvent) -> void:
	if not is_active():
		return
	if event.is_action_pressed(&"selection_clear") or event.is_action_pressed(&"command"):
		cancel()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"select"):
		var mb := event as InputEventMouseButton
		update_hover(get_canvas_transform().affine_inverse() * mb.position)
		confirm(mb.shift_pressed)
		get_viewport().set_input_as_handled()


func _draw() -> void:
	if not is_active():
		return
	var data := catalog.get_data(_index)
	var color := VALID_COLOR if _error == "" else INVALID_COLOR
	for cell in WorldMap.footprint_cells(data, _center):
		var c := _world.cell_to_world(cell)
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(0, -16), c + Vector2(32, 0), c + Vector2(0, 16), c + Vector2(-32, 0)]), color)
