extends SceneTree
## Siege and the end of the game: building health and armour, sites that
## grow stronger, soldiers attacking buildings (ordered and on their own,
## units first), destruction, repair by workers, Town Hall warnings,
## military and peaceful victory, defeat, the end screen.
##   godot --headless --path . --script res://tests/test_siege.gd

const TIME_SCALE := 8.0
const G := ResourceType.Type.GOLD
const W := ResourceType.Type.WOOD
const SWORD_SCENE := preload("res://scenes/units/swordsman.tscn")
const HOUSE_SCENE := preload("res://scenes/buildings/house.tscn")
const HOUSE := preload("res://data/buildings/house.tres")
const WAREHOUSE_SCENE := preload("res://scenes/buildings/warehouse.tscn")
const WAREHOUSE := preload("res://data/buildings/warehouse.tres")

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _ledger: ResourceLedger
var _hud: HUD
var _selection: SelectionController
var _rules: MatchRules
var _ai: AIController
var _hall: Building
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
		await _wait(0.25)
		t += 0.25
	return condition.call()


func _heard(fragment: String) -> bool:
	return _messages.any(func(m: String) -> bool: return m.contains(fragment))


func _spot(data: BuildingData, near: Vector2i) -> Vector2i:
	for r in range(3, 16):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := near + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == r and _world.can_place(data, c):
					return c
	return Vector2i(-1, -1)


func _squad(near: Vector2i, count: int, team: int) -> Array[Soldier]:
	var list: Array[Soldier] = []
	for c in _world.nav.walkable_cells_around(_world.nav.nearest_walkable(near, 4), count):
		var s := _world.spawn_unit(SWORD_SCENE, c, team) as Soldier
		s.command_hold()
		list.append(s)
	return list


func _run() -> void:
	print("Siege and victory tests")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_events = false
	_main.spawn_ashen = false   # one rival: the Ashen Order has test_factions.gd
	_main.spawn_creeps = false
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ledger = _main.get_node("ResourceLedger")
	_hud = _main.get_node("HUD")
	_selection = _main.get_node("SelectionController")
	_rules = _main.match_rules
	_ai = _main.rival
	_ai.process_mode = Node.PROCESS_MODE_DISABLED   # the AI stays out of the way
	_hall = _world.get_building_at(_world.get_center_cell())
	_rules.notified.connect(func(t: String) -> void: _messages.append(t))
	_ledger.add(G, 3000)
	_ledger.add(W, 3000)
	for n in get_nodes_in_group(&"player_units"):
		if n is Soldier:
			n.queue_free()   # the starting squad would fight the raiders before the siege is seen
	await process_frame
	Engine.time_scale = TIME_SCALE

	# --- Health and armour ------------------------------------------------------------------------
	_check(_hall.health == 1500 and _hall.get_armor() == 5, "the Town Hall has 1500 health and armour 5")
	_selection.select(_hall)
	await process_frame
	await process_frame
	_check(_hud.get_health_text() == "1500 / 1500" and _hud.get_stats_text().begins_with("Броня 5"), "the panel shows a building's health and armour")
	# Away from the town: raiders would rather fight the workers than a house.
	var site := _world.start_construction(HOUSE_SCENE, HOUSE, _spot(HOUSE, _hall.center_cell + Vector2i(9, 9)), _ledger)
	_check(site.health == roundi(HOUSE.max_health * 0.1), "a fresh construction site has 10%% health (%d)" % site.health)
	site.add_build_progress(HOUSE.build_time / 2.0)
	_check(absi(site.health - roundi(HOUSE.max_health * 0.55)) <= 2, "half built: about 55%% (%d)" % site.health)
	site.add_build_progress(HOUSE.build_time)
	_check(site.is_constructed and site.health == HOUSE.max_health, "finished: full health")

	# --- Enemies attack buildings on their own -----------------------------------------------------------
	var raiders := _squad(site.center_cell + Vector2i(4, 4), 3, Unit.NEUTRAL_TEAM)
	for r in raiders:
		r.command_attack_move(site.global_position)
	var hit := await _wait_until(func() -> bool: return site.health < HOUSE.max_health, 20.0)
	_check(hit and raiders.any(func(r: Variant) -> bool: return is_instance_valid(r) and (r as Soldier).siege == site), "attack-moving enemies besiege a building with no defenders around")
	_check((HOUSE.max_health - site.health) % (12 - HOUSE.armor) == 0, "each hit deals damage − armour (%d)" % (12 - HOUSE.armor))
	var guard := _squad(site.center_cell + Vector2i(2, 3), 1, Unit.PLAYER_TEAM)[0]
	guard.command_stop()
	var switched := await _wait_until(func() -> bool: return raiders.any(func(r: Variant) -> bool: return is_instance_valid(r) and (r as Soldier).target == guard), 6.0)
	_check(switched, "a defender comes: units are attacked first")
	guard.take_damage(100000)
	var cap0 := _world.get_population_capacity()
	var cells := site.get_footprint_cells()
	var destroyed: Array = []
	_world.building_destroyed.connect(func(b: Building, t: int) -> void: destroyed.append([b, t]))
	var fell := await _wait_until(func() -> bool: return site.is_destroyed, 120.0)
	_check(fell and not destroyed.is_empty() and destroyed[0][0] == site, "the house falls")
	_check(not _world.get_buildings().has(site) and _world.get_population_capacity() == cap0 - HOUSE.population_capacity,
		"it is gone from the town and its food with it")
	_check(cells.all(func(c: Vector2i) -> bool: return _world.get_building_at(c) == null and _world.nav.is_walkable(c)),
		"its ground is free again")
	await _wait(0.3)
	_check(raiders.all(func(r: Variant) -> bool: return not is_instance_valid(r) or (r as Soldier).siege != site),
		"the attackers let it go")
	await _wait(1.5)
	_check(not is_instance_valid(site), "the ruin fades away")
	for r in raiders:
		if is_instance_valid(r):
			r.take_damage(100000)

	# --- Repair -------------------------------------------------------------------------------------
	var shed := _world.place_building(WAREHOUSE_SCENE, _spot(WAREHOUSE, _hall.center_cell), _ledger)
	shed.take_damage(300)
	var hurt := shed.health
	var worker: Worker = get_nodes_in_group(&"workers")[0]
	worker.command_move(worker.global_position)
	_selection.select(worker)
	await process_frame
	var gold0 := _ledger.get_amount(G)
	var wood0 := _ledger.get_amount(W)
	_selection.issue_order(shed.global_position + Vector2(0, -10))
	var mending := await _wait_until(func() -> bool: return worker.phase == Worker.Phase.BUILDING and shed.health > hurt, 30.0)
	_check(mending and worker.get_status_text().begins_with("Чинит"), "a worker ordered to a damaged building repairs it")
	var whole := await _wait_until(func() -> bool: return not shed.is_damaged() and worker.phase == Worker.Phase.IDLE, 60.0)
	_check(whole and shed.health == shed.get_max_health(), "until it is whole, then it stops")
	var spent_gold := gold0 - _ledger.get_amount(G)
	var spent_wood := wood0 - _ledger.get_amount(W)
	var expected: float = WAREHOUSE.cost.get(G, 0) * Building.REPAIR_COST_SHARE * (300.0 - 2) / WAREHOUSE.max_health
	_check(spent_gold > 0 and absf(spent_gold - expected) <= 3.0 and spent_wood > 0,
		"repair costs a share of the price (%d gold, %d wood)" % [spent_gold, spent_wood])
	shed.take_damage(300)
	var poor := ResourceLedger.new()
	root.add_child(poor)
	shed._ledger = poor
	worker.command_build(shed)
	var stopped := await _wait_until(func() -> bool: return worker.phase == Worker.Phase.IDLE and worker._site == null, 30.0)
	_check(stopped and shed.is_damaged(), "with no resources the repair stops")
	shed._ledger = _ledger

	# --- Storage destroyed on the way ----------------------------------------------------------------------
	var carrier: Worker = get_nodes_in_group(&"workers")[1]
	carrier.carried_type = W
	carrier.carried_amount = 8
	carrier.command_deliver(shed)
	await _wait(0.2)
	shed.take_damage(100000)
	var delivered := await _wait_until(func() -> bool: return carrier.carried_amount == 0, 40.0)
	_check(delivered, "a worker whose storage fell carries the load to another one")

	# --- Ordering a siege ------------------------------------------------------------------------------
	for u in _ai.get_units(Unit):
		u.queue_free()   # an empty town: a click on the hall hits the hall, not a guard
	await process_frame
	var army := _squad(_world.free_cell_near(_ai.hall), 4, Unit.PLAYER_TEAM)   # right at the hall, it is seen
	_selection.select_units(army)
	await process_frame
	var rel0: float = _main.diplomacy.get_relation(_ai.profile.team)
	_world.fog.update_now()
	await process_frame
	var aim := _ai.hall.global_position + Vector2(0, -20)
	_selection.issue_order(aim)
	_check(army.all(func(s: Soldier) -> bool: return s.siege == _ai.hall and s.order == Soldier.Order.ATTACK),
		"a command on an enemy building: the soldiers besiege it")
	var dented := await _wait_until(func() -> bool: return _ai.hall.health < _ai.hall.get_max_health(), 30.0)
	_check(dented and army[0].get_status_text().begins_with("Штурмует"), "they hit it (%d / %d)" % [_ai.hall.health, _ai.hall.get_max_health()])
	var ai_house: Building = null
	for b in _ai.get_buildings():
		if b != _ai.hall:
			ai_house = b
	if ai_house == null:
		ai_house = _world.place_building(HOUSE_SCENE, _spot(HOUSE, _ai.hall.center_cell), _ai.ledger, true, _ai.profile.team)
	ai_house.take_damage(100000, army[0])
	_check(is_equal_approx(_main.diplomacy.get_relation(_ai.profile.team), rel0 - 5.0), "destroying their buildings angers them (−5)")

	# --- Military victory --------------------------------------------------------------------------------
	var over: Array = []
	_rules.game_over.connect(func(v: bool, why: String) -> void: over.append([v, why]))
	_ai.hall.take_damage(100000, army[0])
	await process_frame
	_check(not over.is_empty() and over[0][0] and _rules.is_over and _ai.defeated, "the rival's Town Hall falls: victory")
	_check(paused and _hud.is_end_screen_open() and _hud.get_end_title() == "ПОБЕДА", "the world freezes under the victory screen")
	_check(_rules.get_summary(_hud.game_time).size() == 8 and _rules.stats["buildings_destroyed"] >= 2 and _rules.stats["buildings_lost"] >= 2,
		"with the game's statistics")
	_hud.get_end_button("Continue").pressed.emit()
	await process_frame
	_check(not paused and not _hud.is_end_screen_open(), "«keep watching» closes it and the world goes on")

	# --- Peaceful victory ---------------------------------------------------------------------------------
	_rules.is_over = false
	_ai.defeated = false   # as if it still stood: now win by treaty
	over.clear()
	var d: Diplomacy = _main.diplomacy
	d.set_stance(_ai.profile.team, Diplomacy.Stance.ALLIANCE)
	d._since[_ai.profile.team] = MatchRules.ALLIANCE_VICTORY_TIME + 1.0
	await process_frame
	await process_frame
	_check(not over.is_empty() and over[0][0] and over[0][1].contains("Союз"), "an alliance that holds %d minutes is a peaceful victory" % roundi(MatchRules.ALLIANCE_VICTORY_TIME / 60.0))
	paused = false
	d.set_stance(_ai.profile.team, Diplomacy.Stance.WAR)

	# --- Town Hall warnings and defeat ------------------------------------------------------------------------
	_rules.is_over = false
	over.clear()
	_hall.take_damage(20)
	_check(_heard("Ратуша атакована"), "the player hears the Town Hall is attacked")
	_hall.take_damage(_hall.health - roundi(_hall.get_max_health() * 0.45))
	_check(_heard("Ратуша в опасности: осталось"), "and a warning when it is at half")
	_hall.take_damage(100000)
	await process_frame
	_check(not over.is_empty() and not over[0][0] and over[0][1] == "Ваша ратуша разрушена", "your Town Hall falls: defeat")
	_check(_hud.get_end_title() == "ПОРАЖЕНИЕ" and _hud.get_end_button("Restart") != null and _hud.get_end_button("Quit") != null,
		"the defeat screen offers a new game or quitting")
	paused = false
	_finish()


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
