extends SceneTree
## Training in the Town Hall and context menus:
## - the build menu shows only for workers, the production panel only for a
##   building that trains units;
## - queueing pays the cost, cancelling refunds it, the queue holds 5;
## - training takes time, needs housing and food, units step out at the
##   rally point;
## - no automatic population growth; food is a supply limit.
##   godot --headless --path . --script res://tests/test_production.gd

const TIME_SCALE := 8.0
const G := ResourceType.Type.GOLD
const WORKER_SCENE := preload("res://scenes/units/worker.tscn")
const WORKER := preload("res://data/units/worker.tres")
const HOUSE_SCENE := preload("res://scenes/buildings/house.tscn")
const HOUSE := preload("res://data/buildings/house.tres")

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _ledger: ResourceLedger
var _selection: SelectionController
var _camera: RTSCamera
var _hud: HUD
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


func _units(script_type: Variant) -> Array[Unit]:
	var result: Array[Unit] = []
	for n in get_nodes_in_group(&"player_units"):
		if is_instance_of(n, script_type):
			result.append(n)
	return result


func _rmb(world_pos: Vector2) -> void:
	_camera.global_position = world_pos
	_camera.force_update_scroll()
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_RIGHT
		ev.pressed = pressed
		ev.position = _camera.get_viewport().get_canvas_transform() * world_pos
		root.push_input(ev, true)


func _run() -> void:
	print("Production tests")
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
	_population = _main.get_node("PopulationManager")
	Engine.time_scale = TIME_SCALE
	var hall := _world.get_building_at(_world.get_center_cell())

	# --- Context menus ----------------------------------------------------------
	await _wait(0.3)
	_check(not _hud.is_build_menu_visible() and not _hud.is_production_visible(), "nothing selected: no build menu, no production panel")
	_selection.select(_units(Worker)[0])
	await _wait(0.3)
	_check(_hud.is_build_menu_visible() and not _hud.is_production_visible(), "worker selected: the build menu appears")
	_selection.select(_units(Soldier)[0])
	await _wait(0.3)
	_check(not _hud.is_build_menu_visible(), "soldier selected: no build menu")
	_selection.select_units([_units(Worker)[0], _units(Soldier)[0]])
	await _wait(0.3)
	_check(_hud.is_build_menu_visible(), "a mixed group with a worker shows the build menu")
	_selection.select(hall)
	await _wait(0.3)
	_check(_hud.is_production_visible() and not _hud.is_build_menu_visible(), "Town Hall selected: the training panel appears")
	var warehouse := _world.place_building(load("res://scenes/buildings/warehouse.tscn"),
		_free_spot(load("res://data/buildings/warehouse.tres")), _ledger)
	_selection.select(warehouse)
	await _wait(0.3)
	_check(not _hud.is_production_visible(), "a warehouse has no training panel")
	_selection.select(hall)
	await _wait(0.3)

	# --- No automatic growth -------------------------------------------------------
	var pop0 := _population.get_population()
	await _wait(30.0)
	_check(_population.get_population() == pop0, "no automatic growth: population only changes by training")

	# --- Train a worker via the HUD button ----------------------------------------------
	var food0 := _ledger.get_amount(G)
	var cost: int = WORKER.cost[G]
	_hud.get_train_button(0).emit_signal(&"pressed")
	await process_frame
	_check(hall.queue.size() == 1 and _ledger.get_amount(G) == food0 - cost, "queueing a worker pays %d gold at once" % cost)
	await _wait(WORKER.train_time * 0.5)
	_check(hall.get_train_ratio() > 0.3 and _population.get_population() == pop0, "training takes time (%.0f%%)" % (hall.get_train_ratio() * 100))
	var trained := await _wait_until(func() -> bool: return _population.get_population() == pop0 + 1, WORKER.train_time)
	_check(trained and hall.queue.is_empty(), "the worker steps out when training ends")
	var newest := _units(Worker)[-1] as Worker
	_check(_world.nav.is_walkable(newest.get_cell()), "the new worker stands on a free walkable cell")

	# --- Queue: 5 max, cancel refunds -----------------------------------------------
	_ledger.add(G, 400)
	var food1 := _ledger.get_amount(G)
	for i in 6:
		_hud.get_train_button(0).emit_signal(&"pressed")
	await process_frame
	_check(hall.queue.size() == Building.MAX_QUEUE, "the queue holds at most %d" % Building.MAX_QUEUE)
	_check(_ledger.get_amount(G) == food1 - cost * Building.MAX_QUEUE, "only queued units are paid for")
	await _wait(0.3)
	_hud.get_queue_button(4).emit_signal(&"pressed")
	_hud.get_queue_button(0).emit_signal(&"pressed")
	await process_frame
	_check(hall.queue.size() == 3 and _ledger.get_amount(G) == food1 - cost * 3 and hall.train_progress == 0.0,
		"clicking queue slots cancels them with a full refund")

	# --- Housing limit ------------------------------------------------------------------
	for i in 3:
		hall.cancel_training(0)
	while _population.get_population() < _population.get_capacity():
		_main._spawn_inhabitant()
	await _wait(0.3)
	_check(hall.get_train_error(WORKER_SCENE).begins_with("Не хватает еды") and _hud.get_train_button(0).disabled,
		"with no free food the button is disabled and explains why")
	var house := _world.start_construction(HOUSE_SCENE, HOUSE,
		_free_house_spot(), _ledger)
	if house == null:
		_ledger.add(ResourceType.Type.WOOD, 100)
		_ledger.add(G, 100)
		house = _world.start_construction(HOUSE_SCENE, HOUSE, _free_house_spot(), _ledger)
	house.add_build_progress(1000.0)
	await _wait(0.3)
	_check(hall.get_train_error(WORKER_SCENE) == "", "a new house allows training again")

	# --- Not enough gold --------------------------------------------------------------
	_ledger.try_spend({G: _ledger.get_amount(G)})
	await _wait(0.3)
	_check(hall.get_train_error(WORKER_SCENE).begins_with("Не хватает") and not hall.get_train_error(WORKER_SCENE).contains("еды")
		and _hud.get_train_button(0).disabled,
		"without gold the button is disabled and explains why")
	_check(hall.enqueue(WORKER_SCENE) != "" and hall.queue.is_empty(), "nothing is queued or paid without gold")

	# --- Rally point --------------------------------------------------------------------
	_ledger.add(G, 100)
	_selection.select(hall)
	var rally := _world.cell_to_world(_world.nav.nearest_walkable(_world.get_center_cell() + Vector2i(0, 7), 3))
	_rmb(rally)
	await process_frame
	_check(hall.has_rally_point and hall.rally_point == rally, "RMB with the Town Hall selected sets a rally point")
	var pop2 := _population.get_population()
	hall.enqueue(WORKER_SCENE)
	await _wait_until(func() -> bool: return _population.get_population() == pop2 + 1, WORKER.train_time + 2.0)
	var walker := _units(Worker)[-1]
	var arrived := await _wait_until(func() -> bool: return not walker.is_moving(), 30.0)
	_check(arrived and walker.global_position.distance_to(rally) < 40.0, "the trained worker walks to the rally point")
	_finish()


func _free_house_spot() -> Vector2i:
	return _free_spot(HOUSE)


func _free_spot(data: BuildingData) -> Vector2i:
	for r in range(3, 14):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := _world.get_center_cell() + Vector2i(dx, dy)
				if _world.can_place(data, c):
					return c
	return Vector2i(-1, -1)


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
