extends SceneTree
## Automated checks for selection and order controls: box selection,
## Shift add/remove, double click, group orders, click indicators, both
## mouse schemes (F2), and workers standing at the trunk.
##   godot --headless --path . --script res://tests/test_controls.gd

const TIME_SCALE := 8.0

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _selection: SelectionController
var _camera: RTSCamera
var _population: PopulationManager


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("  PASS  " if condition else "  FAIL  ") + label)
	if not condition:
		_failures += 1


func _wait(seconds: float) -> void:
	await create_timer(seconds, true, false, false).timeout


func _wait_until(condition: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if condition.call():
			return true
		await _wait(0.1)
		t += 0.1
	return condition.call()


func _units_of(script_type: Variant) -> Array[Unit]:
	var result: Array[Unit] = []
	for n in get_nodes_in_group(&"player_units"):
		if is_instance_of(n, script_type):
			result.append(n)
	return result


func _workers() -> Array[Worker]:
	var result: Array[Worker] = []
	for n in get_nodes_in_group(&"workers"):
		result.append(n as Worker)
	return result


func _to_screen(world_pos: Vector2) -> Vector2:
	return _camera.get_viewport().get_canvas_transform() * world_pos


func _button(button: MouseButton, world_pos: Vector2, pressed: bool, shift := false, double := false) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = pressed
	ev.shift_pressed = shift
	ev.double_click = double
	ev.position = _to_screen(world_pos)
	root.push_input(ev, true)


func _click(button: MouseButton, world_pos: Vector2, shift := false, double := false) -> void:
	# Keep the click in the middle of the screen, never under a HUD panel
	# (HUD panels rightly swallow clicks).
	_camera.global_position = world_pos
	_camera.force_update_scroll()
	_button(button, world_pos, true, shift, double)
	_button(button, world_pos, false, shift)


func _drag(from_world: Vector2, to_world: Vector2, shift := false) -> void:
	_button(MOUSE_BUTTON_LEFT, from_world, true, shift)
	var motion := InputEventMouseMotion.new()
	motion.position = _to_screen(to_world)
	root.push_input(motion, true)
	_button(MOUSE_BUTTON_LEFT, to_world, false, shift)


func _markers(kind: ClickIndicator.Kind) -> int:
	var n := 0
	for child in _world.get_node("GroundFX").get_children():
		if child is ClickIndicator and (child as ClickIndicator).kind == kind:
			n += 1
	return n


func _free_ground_near(cell: Vector2i) -> Vector2:
	for r in range(0, 8):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := cell + Vector2i(dx, dy)
				var p := _world.cell_to_world(c)
				if _world.nav.is_walkable(c) and _world.pick_building(p) == null \
						and _world.pick_resource(p) == null and _world.pick_unit(p) == null:
					return p
	return _world.cell_to_world(cell)


func _run() -> void:
	print("Controls tests")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_events = false   # world events have test_events.gd
	_main.spawn_rival = false   # this suite tests other systems; the AI has test_ai.gd
	_main.spawn_creeps = false   # camps at the expansion mines have test_creeps.gd
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_selection = _main.get_node("SelectionController")
	_camera = _main.get_node("Camera")
	_population = _main.get_node("PopulationManager")
	Engine.time_scale = TIME_SCALE
	var workers := _workers()

	_check(not _selection.left_click_orders, "default scheme: LMB selects, RMB orders (Dota / Warcraft III)")

	# --- Box selection ------------------------------------------------------------
	var lo := workers[0].global_position
	var hi := workers[0].global_position
	for w in workers:
		lo = Vector2(minf(lo.x, w.global_position.x), minf(lo.y, w.global_position.y))
		hi = Vector2(maxf(hi.x, w.global_position.x), maxf(hi.y, w.global_position.y))
	_drag(lo - Vector2(12, 24), hi + Vector2(12, 8))
	await process_frame
	_check(_selection.get_selected_units().size() == workers.size(), "box selection picks every worker inside (%d)" % _selection.get_selected_units().size())
	_check(workers.all(func(w: Worker) -> bool: return w.is_selected()), "every boxed worker shows its ring")

	# --- Shift click removes / adds -----------------------------------------------
	_click(MOUSE_BUTTON_LEFT, workers[0].global_position + Vector2(0, -8), true)
	await process_frame
	_check(_selection.get_selected_units().size() == workers.size() - 1 and not workers[0].is_selected(),
		"Shift+click removes a unit from the selection")
	_click(MOUSE_BUTTON_LEFT, workers[0].global_position + Vector2(0, -8), true)
	await process_frame
	_check(_selection.get_selected_units().size() == workers.size(), "Shift+click adds it back")

	# --- Click selects one, double click selects all of the type on screen ---------
	_click(MOUSE_BUTTON_LEFT, workers[1].global_position + Vector2(0, -8))
	await process_frame
	var only := _selection.get_selected_units()
	_check(only.size() == 1 and only[0] == workers[1], "plain click selects only that unit")
	_click(MOUSE_BUTTON_LEFT, workers[1].global_position + Vector2(0, -8), false, true)
	await process_frame
	_check(_selection.get_selected_units().size() == workers.size(), "double click selects all workers on screen")

	# --- Group move: spread over distinct cells, Dota-style indicator --------------
	var target := _free_ground_near(_world.get_center_cell() + Vector2i(0, 6))
	_click(MOUSE_BUTTON_RIGHT, target)
	await process_frame
	_check(workers.all(func(w: Worker) -> bool: return w.is_moving()), "RMB moves the whole group")
	_check(_markers(ClickIndicator.Kind.MOVE) >= 1, "a move indicator appears where you clicked")
	await _wait_until(func() -> bool: return workers.all(func(w: Worker) -> bool: return not w.is_moving()), 30.0)
	var cells := {}
	for w in workers:
		cells[w.get_cell()] = true
	_check(cells.size() == workers.size(), "group spreads over distinct cells")
	await _wait(1.0)
	_check(_markers(ClickIndicator.Kind.MOVE) == 0, "indicator disappears after its animation")

	# --- Group gather + standing at the trunk ---------------------------------------
	var tree: ResourceNode = null
	for t in _world.find_resources_near(ResourceType.Type.WOOD, workers[0].get_cell(), 14):
		if not t.find_work_path(_world.nav, workers[0].get_cell()).is_empty():
			tree = t
			break
	_click(MOUSE_BUTTON_RIGHT, tree.global_position + Vector2(0, -30))
	await process_frame
	_check(workers.all(func(w: Worker) -> bool: return w.phase == Worker.Phase.TO_RESOURCE), "RMB on a tree sends all selected workers to gather")
	_check(_markers(ClickIndicator.Kind.ACTION) >= 1, "gather order shows an action indicator")
	# Track the largest single-frame jump while walking up: no teleports.
	var max_jump := 0.0
	var last := workers[0].global_position
	var deadline := Time.get_ticks_msec() + 10000
	while workers[0].phase != Worker.Phase.GATHERING and Time.get_ticks_msec() < deadline:
		await process_frame
		max_jump = maxf(max_jump, workers[0].global_position.distance_to(last))
		last = workers[0].global_position
	var chopping := workers[0].phase == Worker.Phase.GATHERING
	await process_frame
	max_jump = maxf(max_jump, workers[0].global_position.distance_to(last))
	var dist := workers[0].global_position.distance_to(tree.global_position)
	_check(chopping and absf(dist - Worker.WORK_STAND_DISTANCE) <= 1.5,
		"worker stops ~%d px from the trunk (%.1f px)" % [Worker.WORK_STAND_DISTANCE, dist])
	_check(max_jump < 4.0, "worker walks up smoothly, no teleport (max step %.2f px/frame)" % max_jump)

	# --- No stepping back when an order is (re)issued -----------------------------
	var runner := _units_of(Soldier)[0] as Soldier
	runner.command_stop()
	var goal := _world.cell_to_world(_world.nav.nearest_walkable(runner.get_cell() + Vector2i(0, 8), 2))
	_selection.select_units([runner])
	_click(MOUSE_BUTTON_RIGHT, goal)
	await _wait(0.35)               # mid-way between cells
	var worst_back := 0.0
	var prev := runner.global_position.distance_to(goal)
	_click(MOUSE_BUTTON_RIGHT, goal) # same order again
	var until := Time.get_ticks_msec() + 600
	while Time.get_ticks_msec() < until:
		await process_frame
		var d := runner.global_position.distance_to(goal)
		worst_back = maxf(worst_back, d - prev)
		prev = d
	_check(worst_back < 0.5, "re-issued order: no step back (worst %.2f px)" % worst_back)
	# A unit nudged off its cell centre (stacked units separate) moves straight on.
	var a := _units_of(Soldier)[1] as Soldier
	var b := _units_of(Soldier)[2] as Soldier
	a.command_stop()
	b.command_stop()
	b.global_position = a.global_position
	await _wait(1.0)                # separation pushes them apart
	var away := a.global_position - _world.cell_to_world(a.get_cell())
	var goal2 := _world.cell_to_world(_world.nav.nearest_walkable(a.get_cell() + Vector2i(6, 0), 2))
	if away.length() > 1.0:
		_selection.select_units([a])
		prev = a.global_position.distance_to(goal2)
		_click(MOUSE_BUTTON_RIGHT, goal2)
		worst_back = 0.0
		until = Time.get_ticks_msec() + 600
		while Time.get_ticks_msec() < until:
			await process_frame
			var d := a.global_position.distance_to(goal2)
			worst_back = maxf(worst_back, d - prev)
			prev = d
		_check(worst_back < 0.5, "nudged unit: no step back towards its old cell (worst %.2f px)" % worst_back)
	else:
		print("  SKIP  nudged-unit check (separation did not move the unit)")

	# --- Esc clears -------------------------------------------------------------------
	var esc := InputEventAction.new()
	esc.action = &"selection_clear"
	esc.pressed = true
	root.push_input(esc, true)
	await process_frame
	_check(_selection.get_selected_units().is_empty(), "Esc clears the selection")

	# --- Switch to the LMB-orders scheme (F2) ---------------------------------------
	var f2 := InputEventAction.new()
	f2.action = &"toggle_mouse_scheme"
	f2.pressed = true
	root.push_input(f2, true)
	await process_frame
	_check(_selection.left_click_orders, "F2 switches to LMB orders")
	# Workers overlap at the shared tree: the front-most one under the cursor wins.
	_click(MOUSE_BUTTON_LEFT, workers[2].global_position + Vector2(0, -8))
	await process_frame
	var picked := _selection.get_selected() as Worker
	_check(picked != null and _selection.get_selected_units().size() == 1, "LMB on a unit still selects it")
	var target2 := _free_ground_near(picked.get_cell() + Vector2i(3, 3))
	_click(MOUSE_BUTTON_LEFT, target2)
	await process_frame
	_check(picked.is_moving() and _selection.get_selected() == picked, "LMB on ground orders a move and keeps the selection")
	var hall := _world.get_building_at(_world.get_center_cell())
	# A soldier has no order for a Town Hall (a loaded worker would deliver).
	_selection.select_units([_units_of(Soldier)[0]])
	# A point on the hall's sprite with no unit in front of it.
	var on_hall := hall.global_position
	for dy in range(20, 120, 4):
		var pt := hall.global_position + Vector2(0, -dy)
		if hall.hit_test(pt) and _world.pick_unit(pt) == null:
			on_hall = pt
			break
	_click(MOUSE_BUTTON_LEFT, on_hall)
	await process_frame
	_check(_selection.get_selected() == hall, "LMB on a building with no order selects the building")
	_click(MOUSE_BUTTON_LEFT, picked.global_position + Vector2(0, -8))
	await process_frame
	_click(MOUSE_BUTTON_RIGHT, target2)
	await process_frame
	_check(_selection.get_selection().is_empty(), "RMB deselects in the LMB scheme")
	_selection.toggle_scheme()
	_check(not _selection.left_click_orders, "F2 switches back")

	_finish()


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
