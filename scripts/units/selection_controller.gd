class_name SelectionController
extends Node2D
## Player input for units: LMB selects one unit, RMB issues an order
## (gather on a resource for workers, otherwise move), Esc clears.
## Box selection and control groups arrive in Milestone 4.
##
## Uses _unhandled_input so clicks on HUD panels never reach the world.

signal selection_changed(unit: Unit)

var _world: WorldMap
var _selected: Unit


func setup(world: WorldMap) -> void:
	_world = world


func get_selected() -> Unit:
	return _selected


func select(unit: Unit) -> void:
	if is_instance_valid(_selected):
		_selected.set_selected(false)
	_selected = unit
	if unit != null:
		unit.set_selected(true)
	selection_changed.emit(unit)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"selection_clear"):
		select(null)
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventMouseButton:
		return
	if event.is_action_pressed(&"select"):
		select(_world.pick_unit(_event_world_position(event)))
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"command"):
		if is_instance_valid(_selected):
			issue_order(_event_world_position(event))
		get_viewport().set_input_as_handled()


## Context order at `world_pos` for the selected unit.
func issue_order(world_pos: Vector2) -> void:
	var resource := _world.pick_resource(world_pos)
	if resource != null and not resource.is_depleted() and _selected is Worker:
		(_selected as Worker).command_gather(resource)
		_world.show_move_marker(resource.global_position)
	else:
		_selected.command_move(world_pos)
		_world.show_move_marker(_world.cell_to_world(_world.world_to_cell(world_pos)))


func _event_world_position(event: InputEventMouseButton) -> Vector2:
	# Canvas transform includes the camera; this also works for synthetic
	# events in tests, unlike get_global_mouse_position().
	return get_canvas_transform().affine_inverse() * event.position
