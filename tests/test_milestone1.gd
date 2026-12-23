extends SceneTree
## Automated Milestone 1 checks (worker, selection, gather/deliver loop).
##   godot --headless --path . --script res://tests/test_milestone1.gd
## Uses Engine.time_scale to fast-forward; exit code 0 = all passed.

const TIME_SCALE := 8.0

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _ledger: ResourceLedger
var _selection: SelectionController
var _camera: RTSCamera
var _hud: HUD
var _messages: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("  PASS  " if condition else "  FAIL  ") + label)
	if not condition:
		_failures += 1


## Waits `seconds` of game time (scaled by Engine.time_scale).
func _wait(seconds: float) -> void:
	await create_timer(seconds, true, false, false).timeout


## Polls `condition` every 0.1 game-seconds up to `timeout` game-seconds.
func _wait_until(condition: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if condition.call():
			return true
		await _wait(0.1)
		t += 0.1
	return condition.call()


func _workers() -> Array[Worker]:
	var result: Array[Worker] = []
	for n in get_nodes_in_group(&"units"):
		if n is Worker:
			result.append(n)
	return result


func _total_wood_in_world() -> int:
	var total := _ledger.get_amount(ResourceType.Type.WOOD)
	for w in _workers():
		total += w.carried_amount
	for y in _world.map_data.size.y:
		for x in _world.map_data.size.x:
			var r := _world.get_resource_at(Vector2i(x, y))
			if r != null:
				total += r.amount
	return total


func _click(button: MouseButton, world_pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	ev.position = _camera.get_viewport().get_canvas_transform() * world_pos
	# Viewport-local coordinates: the headless window is tiny and stretched,
	# so window-space events would be rescaled and miss.
	root.push_input(ev, true)
	var up := ev.duplicate() as InputEventMouseButton
	up.pressed = false
	root.push_input(up, true)


func _run() -> void:
	print("Milestone 1 tests")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_events = false   # world events have test_events.gd
	_main.spawn_rival = false   # this suite tests other systems; the AI has test_ai.gd
	_main.spawn_creeps = false   # camps at the expansion mines have test_creeps.gd
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ledger = _main.get_node("ResourceLedger")
	_selection = _main.get_node("SelectionController")
	_camera = _main.get_node("Camera")
	_hud = _main.get_node("HUD")
	Engine.time_scale = TIME_SCALE

	var workers := _workers()
	_check(workers.size() == 3, "3 starting workers spawned")
	for w in workers:
		w.notified.connect(func(_u: Unit, text: String) -> void: _messages.append(text))
	_check(_world.find_dropoff(ResourceType.Type.WOOD, Vector2i.ZERO) != null, "Town Hall is a wood drop-off")
	_check(not _world.nav.is_walkable(_world.get_center_cell()), "Town Hall footprint blocks movement")
	var wood_start := _ledger.get_amount(ResourceType.Type.WOOD)
	_check(wood_start == 150 and _hud.get_resource_text(ResourceType.Type.WOOD) == "150",
		"wood starts at 150 in ledger and HUD")

	# --- Selection by clicking ------------------------------------------------
	var worker := workers[0]
	await process_frame
	_click(MOUSE_BUTTON_LEFT, worker.global_position + Vector2(0, -8))
	await process_frame
	_check(_selection.get_selected() == worker and worker.is_selected(), "LMB on worker selects it")
	_click(MOUSE_BUTTON_LEFT, _world.cell_to_world(Vector2i(2, 2)))
	await process_frame
	_check(_selection.get_selected() == null, "LMB on empty ground clears selection")
	_click(MOUSE_BUTTON_LEFT, worker.global_position + Vector2(0, -8))
	await process_frame

	# --- Move order -------------------------------------------------------------
	# A free ground cell: nothing clickable (building, resource) under it.
	var target_cell := Vector2i(-1, -1)
	for offset: Vector2i in [Vector2i(4, 0), Vector2i(0, 4), Vector2i(-3, 3), Vector2i(4, 4), Vector2i(-4, 2)]:
		var c := _world.get_center_cell() + offset
		var p := _world.cell_to_world(c)
		if _world.nav.is_walkable(c) and _world.pick_building(p) == null and _world.pick_resource(p) == null:
			target_cell = c
			break
	_click(MOUSE_BUTTON_RIGHT, _world.cell_to_world(target_cell))
	await process_frame
	_check(worker.is_moving(), "RMB on ground starts moving")
	var arrived := await _wait_until(func() -> bool: return not worker.is_moving(), 20.0)
	_check(arrived and worker.get_cell() == target_cell, "worker arrives at the clicked cell %s" % target_cell)

	# Move order onto water goes to the nearest walkable cell instead.
	var water_cell := Vector2i(-1, -1)
	for y in _world.map_data.size.y:
		for x in _world.map_data.size.x:
			if _world.map_data.get_terrain(Vector2i(x, y)) == TerrainTypes.Type.WATER and water_cell.x < 0:
				water_cell = Vector2i(x, y)
	worker.command_move(_world.cell_to_world(water_cell))
	_check(worker.is_moving() or not _messages.is_empty(), "move onto water is redirected or reported")
	worker.command_move(worker.global_position)
	await _wait(0.5)

	# --- Gather loop ------------------------------------------------------------
	var total_before := _total_wood_in_world()
	var trees := _world.find_resources_near(ResourceType.Type.WOOD, worker.get_cell(), 14)
	_check(not trees.is_empty(), "there are trees near the settlement (%d)" % trees.size())
	var tree: ResourceNode = null
	for t in trees:
		if not _world.nav.find_path_to_adjacent(worker.get_cell(), [t.cell]).is_empty():
			tree = t
			break
	_check(tree != null, "a reachable tree exists")
	if tree == null:
		_finish()
		return
	var tree_amount_before := tree.amount

	_click(MOUSE_BUTTON_RIGHT, tree.global_position + Vector2(0, -30))  # click the canopy
	await process_frame
	_check(worker.phase == Worker.Phase.TO_RESOURCE, "RMB on tree canopy starts a gather task")
	var gathering := await _wait_until(func() -> bool: return worker.phase == Worker.Phase.GATHERING, 30.0)
	_check(gathering, "worker reaches the tree and starts chopping")
	var capacity := worker.data.carry_capacity
	var full := await _wait_until(func() -> bool: return worker.phase == Worker.Phase.TO_DROPOFF, capacity * 2.0)
	_check(full and worker.carried_amount == capacity, "worker fills its load (%d)" % worker.carried_amount)
	_check(tree.amount == tree_amount_before - capacity, "tree lost exactly the carried amount")
	_check(_ledger.get_amount(ResourceType.Type.WOOD) == wood_start, "nothing is credited before delivery")
	var delivered := await _wait_until(func() -> bool: return _ledger.get_amount(ResourceType.Type.WOOD) > wood_start, 30.0)
	_check(delivered and _ledger.get_amount(ResourceType.Type.WOOD) == wood_start + capacity,
		"delivery credits exactly one load (+%d)" % (_ledger.get_amount(ResourceType.Type.WOOD) - wood_start))
	await process_frame
	_check(_hud.get_resource_text(ResourceType.Type.WOOD) == str(wood_start + capacity), "HUD wood counter updated")
	_check(worker.carried_amount == 0, "worker is empty after delivery")
	var returning := await _wait_until(func() -> bool: return worker.phase == Worker.Phase.GATHERING, 30.0)
	_check(returning, "worker returns to the tree automatically")
	_check(_total_wood_in_world() == total_before, "wood is conserved (no duplication or loss)")

	# --- Depletion: the tree becomes a stump and the worker moves on ------------
	tree.amount = 2
	var depleted := await _wait_until(func() -> bool: return tree.is_depleted(), 10.0)
	_check(depleted, "tree depletes")
	_check(_world.get_resource_at(tree.cell) == null and _world.nav.is_walkable(tree.cell),
		"depleted tree is unregistered and its cell walkable")
	var moved_on := await _wait_until(
		func() -> bool: return worker.phase != Worker.Phase.GATHERING or worker._target != tree, 5.0)
	_check(moved_on and worker.phase != Worker.Phase.IDLE, "worker continues with another tree or delivers")

	# --- Several workers on the same tree never over-harvest --------------------
	var shared := _world.find_resources_near(ResourceType.Type.WOOD, workers[1].get_cell(), 14)
	var shared_tree: ResourceNode = null
	for t in shared:
		if t != tree and not _world.nav.find_path_to_adjacent(workers[1].get_cell(), [t.cell]).is_empty():
			shared_tree = t
			break
	if shared_tree:
		shared_tree.amount = 3
		workers[1].command_gather(shared_tree)
		workers[2].command_gather(shared_tree)
		await _wait_until(func() -> bool: return shared_tree.is_depleted(), 40.0)
		await _wait(3.0)
		_check(shared_tree.amount == 0, "shared tree never goes negative")

	# --- Unreachable resource: reported, no endless loop ------------------------
	var lone := workers[2]
	lone.command_move(lone.global_position)
	await _wait(0.2)
	var island := _make_unreachable_tree()
	if island:
		_messages.clear()
		lone.command_gather(island)
		await _wait(1.0)
		_check(lone.phase != Worker.Phase.GATHERING or lone._target != island,
			"unreachable tree is not 'gathered'")
		_check(lone.phase == Worker.Phase.IDLE or lone._target != island,
			"worker gives up or switches target instead of looping")

	_check(_ledger.get_amount(ResourceType.Type.WOOD) >= 0, "ledger never negative")
	_check(not _ledger.try_spend({ResourceType.Type.WOOD: 1_000_000}), "cannot spend more than available")
	var before_spend := _ledger.get_amount(ResourceType.Type.WOOD)
	_check(_ledger.try_spend({ResourceType.Type.WOOD: 1}) and _ledger.get_amount(ResourceType.Type.WOOD) == before_spend - 1,
		"spending a valid amount works")
	_finish()


## Surrounds the nearest tree's free neighbours with blocked cells so it
## cannot be reached, returning it (test-only manipulation of the NavGrid).
func _make_unreachable_tree() -> ResourceNode:
	var candidates := _world.find_resources_near(ResourceType.Type.WOOD, _world.get_center_cell(), 20)
	for t in candidates:
		if t.is_depleted():
			continue
		for d in NavGrid.NEIGHBORS_8:
			_world.nav.set_blocked(t.cell + d, true)
		return t
	return null


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
