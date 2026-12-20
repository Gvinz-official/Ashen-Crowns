class_name SelectionController
extends Node2D
## Player selection and orders.
##
## Selection: click a unit, drag a box (LMB), Shift adds/removes, double
## click selects every unit of that type on screen, Esc clears. A building
## can be selected on its own to see its info.
##
## Two mouse schemes (ControlSettings.left_click_orders, F2 toggles):
##   LMB orders (C&C Generals): LMB on a unit selects; LMB elsewhere with
##     units selected gives a context order; RMB deselects.
##   RMB orders (Warcraft III): LMB selects, RMB gives a context order.
##
## Context orders for workers: construction site -> build, tree/rock ->
## gather, farm -> work the field, storage while carrying -> deliver,
## anything else -> move (units spread over neighbouring cells).
##
## Uses _unhandled_input so clicks on HUD panels never reach the world.

## `selection` holds the selected units, or one building, or nothing.
signal selection_changed(selection: Array[Node2D])
signal scheme_changed(left_click_orders: bool)
signal notified(text: String)

const SETTINGS := preload("res://data/settings/controls.tres")
const BOX_FILL := Color(0.9, 0.78, 0.45, 0.12)
const BOX_LINE := Color(0.95, 0.82, 0.45, 0.9)

var left_click_orders: bool = SETTINGS.left_click_orders

var _world: WorldMap
var _selection: Array[Node2D] = []
var _pressing: bool = false
var _dragging: bool = false
var _press_screen: Vector2
var _press_double: bool = false
var _drag_screen: Vector2


func setup(world: WorldMap) -> void:
	_world = world


## Primary selected object (first unit or the building), or null.
func get_selected() -> Node2D:
	_prune()
	return _selection[0] if not _selection.is_empty() else null


func get_selection() -> Array[Node2D]:
	_prune()
	return _selection


func get_selected_units() -> Array[Unit]:
	_prune()
	var units: Array[Unit] = []
	for n in _selection:
		if n is Unit:
			units.append(n)
	return units


## Selects exactly `target` (a unit or a building); null clears.
func select(target: Node2D) -> void:
	var list: Array[Node2D] = []
	if target != null:
		list.append(target)
	_set_selection(list)


func select_units(units: Array, additive: bool = false) -> void:
	var list: Array[Node2D] = []
	if additive:
		for n in get_selected_units():
			list.append(n)
	for u in units:
		if not list.has(u):
			list.append(u)
	_set_selection(list)


func toggle_scheme() -> void:
	left_click_orders = not left_click_orders
	scheme_changed.emit(left_click_orders)
	notified.emit("Мышь: %s" % describe_scheme())


func describe_scheme() -> String:
	return "приказы на ЛКМ, ПКМ — снять выбор (F2 — сменить)" if left_click_orders \
		else "приказы на ПКМ (F2 — сменить)"


func _set_selection(list: Array[Node2D]) -> void:
	for n in _selection:
		if is_instance_valid(n):
			n.set_selected(false)
	_selection = list
	for n in _selection:
		n.set_selected(true)
	selection_changed.emit(_selection)


func _prune() -> void:
	var alive: Array[Node2D] = []
	for n in _selection:
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			alive.append(n)
	if alive.size() != _selection.size():
		_selection = alive
		selection_changed.emit(_selection)


# --- Input -------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_mouse_scheme"):
		toggle_scheme()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"selection_clear"):
		select(null)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and _pressing:
		_drag_screen = event.position
		if not _dragging and _drag_screen.distance_to(_press_screen) > SETTINGS.box_drag_threshold:
			_dragging = true
		queue_redraw()
		return
	if not event is InputEventMouseButton:
		return
	var mb := event as InputEventMouseButton
	if event.is_action_pressed(&"select"):
		_pressing = true
		_dragging = false
		_press_screen = mb.position
		_drag_screen = mb.position
		_press_double = mb.double_click
		get_viewport().set_input_as_handled()
	elif event.is_action_released(&"select") and _pressing:
		_pressing = false
		if _dragging:
			_dragging = false
			queue_redraw()
			_box_select(_screen_to_world(_press_screen), _screen_to_world(mb.position), mb.shift_pressed)
		else:
			_left_click(_screen_to_world(mb.position), mb.shift_pressed, _press_double)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"command"):
		if left_click_orders:
			select(null)
		elif not get_selected_units().is_empty():
			issue_order(_screen_to_world(mb.position), false)
		get_viewport().set_input_as_handled()


func _left_click(world_pos: Vector2, shift: bool, double: bool) -> void:
	var unit := _world.pick_unit(world_pos)
	if unit != null:
		if double:
			select_units(_units_on_screen_like(unit), shift)
		elif shift:
			var units := get_selected_units()
			if units.has(unit):
				units.erase(unit)
				select_units(units)
			else:
				select_units([unit], true)
		else:
			select(unit)
		return
	if left_click_orders and not get_selected_units().is_empty():
		issue_order(world_pos, true)
		return
	select(_world.pick_building(world_pos))


func _box_select(a: Vector2, b: Vector2, additive: bool) -> void:
	var rect := Rect2(a, Vector2.ZERO).expand(b)
	var picked: Array = []
	for node in get_tree().get_nodes_in_group(&"units"):
		var unit := node as Unit
		# Feet or body inside the box.
		if rect.has_point(unit.global_position) or rect.has_point(unit.global_position + Vector2(0, -10)):
			picked.append(unit)
	if picked.is_empty() and not additive:
		select(null)
	else:
		select_units(picked, additive)


func _units_on_screen_like(unit: Unit) -> Array:
	var view := Rect2(_screen_to_world(Vector2.ZERO), Vector2.ZERO).expand(
		_screen_to_world(get_viewport().get_visible_rect().size))
	var result: Array = []
	for node in get_tree().get_nodes_in_group(&"units"):
		var other := node as Unit
		if other.data == unit.data and view.has_point(other.global_position):
			result.append(other)
	return result


# --- Orders ------------------------------------------------------------------

## Context order at `world_pos` for every selected unit. With
## `building_click_selects` (LMB scheme) a click on a building that gives no
## order selects that building instead. Returns true if an order was given.
func issue_order(world_pos: Vector2, building_click_selects: bool = false) -> bool:
	var units := get_selected_units()
	if units.is_empty():
		return false
	var workers: Array[Worker] = []
	for u in units:
		if u is Worker:
			workers.append(u)

	var resource := _world.pick_resource(world_pos)
	if resource != null and not resource.is_depleted() and not workers.is_empty():
		for w in workers:
			w.command_gather(resource)
		_move_others(units, workers, resource.global_position)
		_world.show_click_marker(world_pos, ClickIndicator.Kind.ACTION)
		_world.flash_target(resource)
		return true

	var building := _world.pick_building(world_pos)
	if building != null and not workers.is_empty():
		var ordered := false
		if not building.is_constructed:
			for w in workers:
				w.command_build(building)
			ordered = true
		elif building is Farm:
			for w in workers:
				w.command_gather(building)
			ordered = true
		elif building.is_dropoff():
			for w in workers:
				if w.carried_amount > 0:
					w.command_deliver(building)
					ordered = true
		if ordered:
			_world.show_click_marker(world_pos, ClickIndicator.Kind.ACTION)
			_world.flash_target(building)
			return true
	if building != null and building_click_selects:
		select(building)
		return false

	var reachable := _move_group(units, world_pos)
	_world.show_click_marker(world_pos,
		ClickIndicator.Kind.MOVE if reachable else ClickIndicator.Kind.INVALID)
	return true


func _move_others(units: Array[Unit], workers: Array[Worker], world_pos: Vector2) -> void:
	var others: Array[Unit] = []
	for u in units:
		if not workers.has(u):
			others.append(u)
	if not others.is_empty():
		_move_group(others, world_pos)


## Sends `units` to distinct walkable cells around `world_pos`, nearest
## units to the nearest cells, so a group does not stack on one cell.
## Returns false if no unit could start moving.
func _move_group(units: Array[Unit], world_pos: Vector2) -> bool:
	var target := _world.world_to_cell(world_pos)
	var cells := _world.nav.walkable_cells_around(target, units.size())
	if cells.is_empty():
		for u in units:
			u.command_move(world_pos)
		return units.any(func(u: Unit) -> bool: return u.is_moving())
	var sorted := units.duplicate()
	sorted.sort_custom(func(a: Unit, b: Unit) -> bool:
		return a.global_position.distance_squared_to(world_pos) < b.global_position.distance_squared_to(world_pos))
	for i in sorted.size():
		(sorted[i] as Unit).command_move(_world.cell_to_world(cells[mini(i, cells.size() - 1)]))
	return units.any(func(u: Unit) -> bool: return u.is_moving())


# --- Drawing -------------------------------------------------------------------

func _draw() -> void:
	if not _dragging:
		return
	var rect := Rect2(_screen_to_world(_press_screen), Vector2.ZERO).expand(_screen_to_world(_drag_screen))
	draw_rect(rect, BOX_FILL, true)
	draw_rect(rect, BOX_LINE, false, 1.0 / get_canvas_transform().get_scale().x)


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	# Canvas transform includes the camera; this also works for synthetic
	# events in tests, unlike get_global_mouse_position().
	return get_canvas_transform().affine_inverse() * screen_pos
