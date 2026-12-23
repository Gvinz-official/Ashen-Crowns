extends SceneTree
## Economy checks (GDD section 6, reworked): gold from mines, wood from trees,
## food as the army limit, upkeep, unlimited storage, drop-off rules, HUD.
##   godot --headless --path . --script res://tests/test_milestone2.gd
## Uses Engine.time_scale to fast-forward; exit code 0 = all passed.

const TIME_SCALE := 8.0
const G := ResourceType.Type.GOLD
const W := ResourceType.Type.WOOD
const WAREHOUSE_SCENE := preload("res://scenes/buildings/warehouse.tscn")
const WORKER_SCENE := preload("res://scenes/units/worker.tscn")
const SWORD_SCENE := preload("res://scenes/units/swordsman.tscn")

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


func _building(display_name: String) -> Building:
	for b in _world.get_buildings():
		if b.data.display_name == display_name:
			return b
	return null


func _spot(data: BuildingData, near: Vector2i) -> Vector2i:
	for r in range(2, 16):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := near + Vector2i(dx, dy)
				if _world.can_place(data, c):
					return c
	return Vector2i(-1, -1)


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
	print("Economy tests (Milestone 2, reworked)")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_events = false   # world events have test_events.gd
	_main.spawn_rival = false   # this suite tests other systems; the AI has test_ai.gd
	_main.spawn_creeps = false   # camps at the expansion mines have test_creeps.gd
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ledger = _main.get_node("ResourceLedger")
	_population = _main.get_node("PopulationManager")
	_selection = _main.get_node("SelectionController")
	_camera = _main.get_node("Camera")
	_hud = _main.get_node("HUD")
	var economy := _population.settings
	Engine.time_scale = TIME_SCALE
	for w in _workers():
		w.notified.connect(_on_message)

	# --- Start of the game --------------------------------------------------------
	var hall := _building("Ратуша")
	_check(hall != null and _building("Дом") != null and _world.get_buildings().size() == 2,
		"the settlement starts with a Town Hall and a house")
	_check(_ledger.get_amount(G) == economy.starting_gold and _ledger.get_amount(W) == economy.starting_wood,
		"start: %d gold, %d wood" % [economy.starting_gold, economy.starting_wood])
	_check(_ledger.get_capacity(G) == ResourceLedger.UNLIMITED and _ledger.get_capacity(W) == ResourceLedger.UNLIMITED,
		"storage is unlimited")
	_check(_ledger.add(G, 100000) == 100000, "any amount can be stored")
	_ledger.try_spend({G: 100000})
	await process_frame
	_check(_hud.get_resource_text(G) == str(_ledger.get_amount(G)) and _hud.get_resource_text(W) == str(_ledger.get_amount(W)),
		"HUD shows gold and wood")
	var mines := _world.find_gold_mines_near(hall.center_cell, 12)
	_check(mines.size() == 1, "a gold mine is next to the Town Hall")
	var mine: GoldMine = mines[0] if not mines.is_empty() else null
	_check(hall.accepts(G) and hall.accepts(W), "the Town Hall takes gold and wood")

	# --- Mining: one worker inside, one trip = 10 gold -----------------------------
	var workers := _workers()
	var gold0 := _ledger.get_amount(G)
	var amount0 := mine.amount
	workers[0].command_gather(mine)
	var inside := await _wait_until(func() -> bool: return mine.occupant == workers[0], 30.0)
	_check(inside and not workers[0].visible, "the miner goes inside the mine")
	_check(workers[0].get_status_text().begins_with("Добывает золото"), "status: «Добывает золото»")
	var out := await _wait_until(func() -> bool: return workers[0].carried_amount > 0, 10.0)
	_check(out and workers[0].visible and workers[0].carried_type == G and workers[0].carried_amount == mine.gold_per_trip,
		"the miner comes out with %d gold" % mine.gold_per_trip)
	_check(mine.amount == amount0 - mine.gold_per_trip, "the mine loses what was taken")
	var delivered := await _wait_until(func() -> bool: return _ledger.get_amount(G) > gold0, 40.0)
	_check(delivered and _ledger.get_amount(G) == gold0 + mine.gold_per_trip, "a trip brings exactly +%d gold" % mine.gold_per_trip)
	# A long stay inside makes the queue visible.
	mine.mine_time = 30.0
	var inside_again := await _wait_until(func() -> bool: return mine.occupant == workers[0], 40.0)
	workers[1].command_gather(mine)
	var waited := await _wait_until(func() -> bool: return workers[1]._waiting, 30.0)
	_check(inside_again and waited and mine.occupant == workers[0], "a second worker waits at the entrance (one inside)")
	_check(workers[1].get_status_text().begins_with("Ждёт у шахты"), "status: «Ждёт у шахты»")
	mine.mine_time = 1.0
	var gold1 := _ledger.get_amount(G)
	workers[0].command_gather(mine)
	workers[1].command_gather(mine)
	var most_inside := 0
	for i in 200:
		await _wait(0.1)
		var n := 0
		for wk in [workers[0], workers[1]]:
			if not wk.visible:
				n += 1
		most_inside = maxi(most_inside, n)
	_check(_ledger.get_amount(G) >= gold1 + 4 * mine.gold_per_trip, "two miners keep the gold coming (%+d)" % (_ledger.get_amount(G) - gold1))
	_check(most_inside == 1, "never more than one worker inside")

	# --- Wood and the warehouse -------------------------------------------------------
	var wh_data: BuildingData = load("res://data/buildings/warehouse.tres")
	var warehouse := _world.place_building(WAREHOUSE_SCENE, _spot(wh_data, hall.center_cell + Vector2i(6, 4)), _ledger)
	_check(warehouse.accepts(W) and not warehouse.accepts(G), "the warehouse takes wood only (gold goes to the Town Hall)")
	var lumberjack := workers[2]
	var tree: ResourceNode = null
	for t in _world.find_resources_near(W, lumberjack.get_cell(), 14):
		if not t.find_work_path(_world.nav, lumberjack.get_cell()).is_empty():
			tree = t
			break
	var wood0 := _ledger.get_amount(W)
	lumberjack.command_gather(tree)
	var cap := lumberjack.get_carry_capacity()
	var wood_in := await _wait_until(func() -> bool: return _ledger.get_amount(W) >= wood0 + cap, 90.0)
	_check(wood_in, "wood is chopped and delivered (+%d per load)" % cap)

	# --- Deliver order + building selection ---------------------------------------------
	lumberjack.command_move(lumberjack.global_position)
	lumberjack.carried_type = W
	lumberjack.carried_amount = 5
	var wood_before_click := _ledger.get_amount(W)
	_camera.global_position = warehouse.global_position
	await process_frame
	_selection.select(lumberjack)
	_click(MOUSE_BUTTON_RIGHT, warehouse.global_position + Vector2(0, -20))
	await process_frame
	_check(lumberjack.phase == Worker.Phase.TO_DROPOFF or (lumberjack.carried_amount == 0 and _ledger.get_amount(W) == wood_before_click + 5),
		"RMB on a drop-off while carrying sends the worker to deliver")
	var unloaded := await _wait_until(func() -> bool: return lumberjack.carried_amount == 0, 40.0)
	_check(unloaded and lumberjack.phase == Worker.Phase.IDLE, "manual delivery: the worker unloads and waits")
	_selection.select(warehouse)
	await process_frame
	_check(_selection.get_selected() == warehouse and warehouse.get_status_text().contains("Принимает"),
		"a selected warehouse says what it takes")
	_selection.select(mine)
	await process_frame
	_check(mine.get_status_text().begins_with("Золото:"), "a selected mine shows the gold left")
	_selection.select(null)

	# --- Food: supply limit -----------------------------------------------------------
	_check(_population.get_capacity() == 18, "food = Town Hall 12 + house 6 (%d)" % _population.get_capacity())
	_check(_population.get_population() == 11, "used food = 3 workers x1 + 4 swordsmen x2 (%d)" % _population.get_population())
	await process_frame
	_check(_hud.get_population_text() == "11/18", "HUD shows food used/cap (%s)" % _hud.get_population_text())
	_ledger.add(G, 2000)
	for i in 7:
		_main._spawn_inhabitant(WORKER_SCENE)
	_check(_population.get_population() == 18, "food is full (18/18)")
	_check(hall.get_train_error(WORKER_SCENE).begins_with("Не хватает еды"), "no training without free food")
	var house_data: BuildingData = load("res://data/buildings/house.tres")
	_world.place_building(load("res://scenes/buildings/house.tscn"), _spot(house_data, hall.center_cell + Vector2i(-6, 4)), _ledger)
	_check(_population.get_capacity() == 24 and hall.get_train_error(WORKER_SCENE) == "", "a new house adds 6 food and training works again")

	# --- Upkeep -----------------------------------------------------------------------
	_check(_population.get_upkeep() == PopulationManager.Upkeep.NONE and _hud.get_upkeep_text().contains("нет"),
		"no upkeep with a small army (HUD: %s)" % _hud.get_upkeep_text())
	_check(PopulationManager.upkeep_for(40, economy) == PopulationManager.Upkeep.NONE
		and PopulationManager.upkeep_for(41, economy) == PopulationManager.Upkeep.LOW
		and PopulationManager.upkeep_for(70, economy) == PopulationManager.Upkeep.LOW
		and PopulationManager.upkeep_for(71, economy) == PopulationManager.Upkeep.HIGH,
		"upkeep thresholds: 0-40 none, 41-70 low, 71+ high")
	var g := _ledger.get_amount(G)
	hall.deposit(G, 10)
	_check(_ledger.get_amount(G) == g + 10, "no upkeep: a trip gives 10 gold")
	while _population.get_population() < 41:
		_main._spawn_inhabitant(SWORD_SCENE)
	await _wait(0.3)
	_check(_population.get_upkeep() == PopulationManager.Upkeep.LOW and _hud.get_upkeep_text().contains("низкое"),
		"41+ food: low upkeep (HUD: %s)" % _hud.get_upkeep_text())
	g = _ledger.get_amount(G)
	hall.deposit(G, 10)
	_check(_ledger.get_amount(G) == g + 7, "low upkeep: a trip gives 7 gold")
	while _population.get_population() < 71:
		_main._spawn_inhabitant(SWORD_SCENE)
	await _wait(0.3)
	g = _ledger.get_amount(G)
	hall.deposit(G, 10)
	_check(_population.get_upkeep() == PopulationManager.Upkeep.HIGH and _ledger.get_amount(G) == g + 4,
		"71+ food: high upkeep, a trip gives 4 gold")
	var w := _ledger.get_amount(W)
	hall.deposit(W, 10)
	_check(_ledger.get_amount(W) == w + 10, "upkeep never touches wood")

	# --- Mine depletion -----------------------------------------------------------------
	var miner := workers[0]
	miner.command_gather(mine)
	workers[1].command_move(workers[1].global_position)
	mine.amount = mine.gold_per_trip
	var collapsed := await _wait_until(func() -> bool: return mine.is_depleted(), 40.0)
	_check(collapsed and mine.get_display_name() == "Обрушенная шахта", "an empty mine collapses")
	await _wait(2.0)
	_check(not mine.try_reserve(miner) and not is_instance_valid(mine.occupant), "a collapsed mine takes nobody")
	_check(_ledger.get_amount(G) >= 0 and _ledger.get_amount(W) >= 0, "no resource is negative")
	_finish()


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
