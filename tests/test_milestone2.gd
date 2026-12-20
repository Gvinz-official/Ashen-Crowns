extends SceneTree
## Automated Milestone 2 checks (storage, delivery, farm, stone, population,
## food consumption, HUD).
##   godot --headless --path . --script res://tests/test_milestone2.gd
## Uses Engine.time_scale to fast-forward; exit code 0 = all passed.

const TIME_SCALE := 8.0
const W := ResourceType.Type.WOOD
const S := ResourceType.Type.STONE
const F := ResourceType.Type.FOOD

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _ledger: ResourceLedger
var _population: PopulationManager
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


func _workers() -> Array[Worker]:
	var result: Array[Worker] = []
	for n in get_nodes_in_group(&"workers"):
		result.append(n as Worker)
	return result


func _building(script_name: String) -> Building:
	for b in _world.get_buildings():
		if b.data.display_name == script_name:
			return b
	return null


func _click(button: MouseButton, world_pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	ev.position = _camera.get_viewport().get_canvas_transform() * world_pos
	root.push_input(ev, true)
	var up := ev.duplicate() as InputEventMouseButton
	up.pressed = false
	root.push_input(up, true)


func _on_message(_u: Unit, text: String) -> void:
	_messages.append(text)


func _run() -> void:
	print("Milestone 2 tests")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_rival = false   # this suite tests other systems; the AI has test_ai.gd
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ledger = _main.get_node("ResourceLedger")
	_population = _main.get_node("PopulationManager")
	_selection = _main.get_node("SelectionController")
	_camera = _main.get_node("Camera")
	_hud = _main.get_node("HUD")
	var settings := _population.settings
	# Isolate systems: no eating and no growth unless a test enables them.
	settings.food_per_person_per_minute = 0.0
	settings.growth_interval = 1.0e9
	Engine.time_scale = TIME_SCALE
	for w in _workers():
		w.notified.connect(_on_message)

	var hall := _building("Ратуша")
	var warehouse := _building("Склад")
	var farm := _building("Ферма") as Farm
	_check(hall != null and warehouse != null and farm != null and _world.get_buildings().size() == 5,
		"starting buildings placed (hall, warehouse, farm, 2 houses)")

	# --- Storage -------------------------------------------------------------
	_check(_ledger.get_capacity(W) == 600 and _ledger.get_capacity(F) == 600,
		"storage = Town Hall 200 + Warehouse 400")
	await process_frame
	_check((_hud._capacity_labels[W] as Label).text == "/600", "HUD shows storage capacity")
	_check(_ledger.get_amount(F) == settings.starting_food and _hud.get_resource_text(F) == str(settings.starting_food),
		"starting food in ledger and HUD")
	_check(_world.find_dropoff(W, warehouse.center_cell + Vector2i(0, -2)) == warehouse,
		"nearest storage is chosen for delivery")

	# --- Farm cells ----------------------------------------------------------
	var origin := farm.get_footprint_origin()
	_check(not _world.nav.is_walkable(origin) and _world.nav.is_walkable(origin + Vector2i(1, 1)),
		"farm field is walkable, shed cell blocked")
	_check(not _world.nav.is_walkable(warehouse.center_cell), "warehouse blocks movement")

	# --- Farm production -----------------------------------------------------
	var workers := _workers()
	var farmer := workers[0]
	var food_before := _ledger.get_amount(F)
	await _wait(3.0)
	_check(_ledger.get_amount(F) == food_before, "an empty farm produces nothing")
	farmer.command_gather(farm)
	var farming := await _wait_until(func() -> bool: return farmer.phase == Worker.Phase.GATHERING, 30.0)
	_check(farming and farm.get_worker_count() == 1, "worker walks into the field and farms")
	var cap := farmer.data.carry_capacity
	var full := await _wait_until(func() -> bool: return farmer.phase == Worker.Phase.TO_DROPOFF, cap * farm.data.production_interval + 5.0)
	_check(full and farmer.carried_amount == cap and farmer.carried_type == F, "farmer harvests a full load of food")
	_check(farm.get_worker_count() == 0, "farm slot is released while carrying")
	var delivered := await _wait_until(func() -> bool: return _ledger.get_amount(F) > food_before, 30.0)
	_check(delivered and _ledger.get_amount(F) == food_before + cap, "food is credited only on delivery (+%d)" % cap)
	var back := await _wait_until(func() -> bool: return farmer.phase == Worker.Phase.GATHERING, 30.0)
	_check(back, "farmer returns to the field")

	# Slot limit: two more workers, max_workers = 2.
	workers[1].command_gather(farm)
	workers[2].command_gather(farm)
	await _wait_until(func() -> bool: return workers[1].phase == Worker.Phase.GATHERING and workers[2].phase != Worker.Phase.TO_RESOURCE, 30.0)
	await _wait(1.0)
	_check(farm.get_worker_count() <= farm.data.max_workers, "farm never exceeds max workers (%d)" % farm.get_worker_count())
	_check(workers[2].phase == Worker.Phase.IDLE and _messages.has("Здесь уже работает максимум рабочих"),
		"extra worker is told the farm is full")

	# --- Stone ---------------------------------------------------------------
	var mason := workers[2]
	var rocks := _world.find_resources_near(S, mason.get_cell(), 30)
	var rock: ResourceNode = null
	for r in rocks:
		if not r.find_work_path(_world.nav, mason.get_cell()).is_empty():
			rock = r
			break
	_check(rock != null, "a reachable rock exists")
	if rock:
		var stone_before := _ledger.get_amount(S)
		mason.command_gather(rock)
		var got_stone := await _wait_until(func() -> bool: return _ledger.get_amount(S) > stone_before, 120.0)
		_check(got_stone and _ledger.get_amount(S) == stone_before + cap, "stone is mined and delivered (+%d)" % cap)
		await process_frame
		_check(_hud.get_resource_text(S) == str(_ledger.get_amount(S)), "HUD stone counter updated")

	# --- Storage full: nothing is lost -----------------------------------------
	for w in workers:
		w.command_move(w.global_position)
	var lumberjack := workers[1]
	var trees := _world.find_resources_near(W, lumberjack.get_cell(), 14)
	var tree: ResourceNode = null
	for t in trees:
		if not t.find_work_path(_world.nav, lumberjack.get_cell()).is_empty():
			tree = t
			break
	_ledger.set_capacity(W, 5)
	_messages.clear()
	lumberjack.command_gather(tree)
	var stalled := await _wait_until(func() -> bool: return _ledger.get_amount(W) == 5 and lumberjack.phase == Worker.Phase.IDLE, 60.0)
	_check(stalled and lumberjack.carried_amount == cap - 5, "full storage: 5 stored, worker keeps the other 5")
	_check(_messages.any(func(m: String) -> bool: return m.begins_with("Склад заполнен")), "player is told storage is full")
	_ledger.set_capacity(W, _world.get_storage_capacity(W))

	# --- Deliver order + building selection ------------------------------------
	_click(MOUSE_BUTTON_LEFT, lumberjack.global_position + Vector2(0, -8))
	await process_frame
	_click(MOUSE_BUTTON_RIGHT, warehouse.global_position + Vector2(0, -20))
	await process_frame
	_check(lumberjack.phase == Worker.Phase.TO_DROPOFF, "RMB on storage while carrying sends the worker to deliver")
	var unloaded := await _wait_until(func() -> bool: return lumberjack.carried_amount == 0, 40.0)
	_check(unloaded and _ledger.get_amount(W) == cap and lumberjack.phase == Worker.Phase.IDLE,
		"manual delivery stores the rest and the worker waits")
	_click(MOUSE_BUTTON_LEFT, warehouse.global_position + Vector2(0, -20))
	await process_frame
	_check(_selection.get_selected() == warehouse and warehouse.get_status_text().contains("Хранилище"),
		"LMB on a building selects it and shows its info")
	_selection.select(null)

	# --- Population growth -------------------------------------------------------
	_check(_population.get_capacity() == 14, "housing = Town Hall 6 + 2 houses x 4")
	await process_frame
	_check(_hud.get_population_text() == "%d/14" % _population.get_population(), "HUD shows population/housing")
	var pop_before := _population.get_population()
	_ledger.add(F, 100)
	var food_pre_growth := _ledger.get_amount(F)
	settings.auto_growth = true   # optional mode; default is training in the Town Hall
	settings.growth_interval = 5.0
	var grew := await _wait_until(func() -> bool: return _population.get_population() == pop_before + 1, 8.0)
	_check(grew, "population grows when there is housing and food")
	_check(_ledger.get_amount(F) == food_pre_growth - settings.growth_food_cost,
		"growth costs exactly %d food" % settings.growth_food_cost)
	# Fill housing: growth must stop.
	while _population.get_population() < _population.get_capacity():
		_main._spawn_inhabitant()
	await _wait(12.0)
	_check(_population.get_population() == _population.get_capacity() and _population.get_growth_block_reason() == "Нет свободного жилья",
		"no growth beyond housing")
	settings.growth_interval = 1.0e9
	settings.auto_growth = false

	# --- Food consumption and hunger -------------------------------------------
	var pop := _population.get_population()
	settings.food_per_person_per_minute = 6.0   # 14 people -> 1.4 food/s
	var food_start := _ledger.get_amount(F)
	await _wait(10.0)
	var eaten := food_start - _ledger.get_amount(F)
	var expected := pop * 6.0 / 60.0 * 10.0
	_check(absf(eaten - expected) <= 3.0, "consumption matches population (%d eaten, ~%.0f expected)" % [eaten, expected])
	_ledger.try_spend({F: _ledger.get_amount(F)})
	var starving := await _wait_until(func() -> bool: return _population.is_starving, 5.0)
	_check(starving and _ledger.get_amount(F) == 0, "empty storage -> hunger, food never negative")
	_check(_population.get_growth_block_reason() != "", "hunger blocks growth")
	_check(_population.get_population() == pop, "hunger does not kill inhabitants")
	_ledger.add(F, 50)
	var fed := await _wait_until(func() -> bool: return not _population.is_starving, 5.0)
	_check(fed, "hunger ends when food arrives")
	settings.food_per_person_per_minute = 0.0

	_check(_ledger.get_amount(W) >= 0 and _ledger.get_amount(S) >= 0 and _ledger.get_amount(F) >= 0,
		"no resource is negative")
	var free := _ledger.get_free_space(F)
	_check(_ledger.add(F, 100000) == free and _ledger.get_amount(F) == _ledger.get_capacity(F),
		"adding beyond capacity stores only the free space")
	_finish()


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
