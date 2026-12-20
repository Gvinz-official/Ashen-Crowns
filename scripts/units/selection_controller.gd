class_name SelectionController
extends Node2D
## Player input for the world: LMB selects one unit or building, RMB gives
## the selected unit a context order, Esc clears the selection.
## Box selection and control groups arrive in Milestone 4.
##
## Context orders for a worker (RMB):
##   construction site -> build,
##   tree / rock -> gather,  farm -> work the field,
##   storage while carrying -> deliver,  anything else -> move.
##
## Uses _unhandled_input so clicks on HUD panels never reach the world.

## `selected` is a Unit, a Building or null.
signal selection_changed(selected: Node2D)

var _world: WorldMap
var _selected: Node2D


func setup(world: WorldMap) -> void:
	_world = world


func get_selected() -> Node2D:
	return _selected if is_instance_valid(_selected) else null


func select(target: Node2D) -> void:
	if is_instance_valid(_selected):
		_selected.set_selected(false)
	_selected = target
	if target != null:
		target.set_selected(true)
	selection_changed.emit(target)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"selection_clear"):
		select(null)
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventMouseButton:
		return
	if event.is_action_pressed(&"select"):
		var pos := _event_world_position(event)
		var target: Node2D = _world.pick_unit(pos)
		if target == null:
			target = _world.pick_building(pos)
		select(target)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"command"):
		if get_selected() is Unit:
			issue_order(_event_world_position(event))
		get_viewport().set_input_as_handled()


## Context order at `world_pos` for the selected unit.
func issue_order(world_pos: Vector2) -> void:
	var unit := _selected as Unit
	var worker := unit as Worker
	if worker:
		var resource := _world.pick_resource(world_pos)
		if resource != null and not resource.is_depleted():
			worker.command_gather(resource)
			_world.show_move_marker(resource.global_position)
			return
		var building := _world.pick_building(world_pos)
		if building != null and not building.is_constructed:
			worker.command_build(building)
			_world.show_move_marker(building.global_position)
			return
		if building is Farm:
			worker.command_gather(building)
			_world.show_move_marker(building.global_position)
			return
		if building != null and building.is_dropoff() and worker.carried_amount > 0:
			worker.command_deliver(building)
			_world.show_move_marker(building.global_position)
			return
	unit.command_move(world_pos)
	_world.show_move_marker(_world.cell_to_world(_world.world_to_cell(world_pos)))


func _event_world_position(event: InputEventMouseButton) -> Vector2:
	# Canvas transform includes the camera; this also works for synthetic
	# events in tests, unlike get_global_mouse_position().
	return get_canvas_transform().affine_inverse() * event.position
