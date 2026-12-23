extends SceneTree
## Stage Э3: neutral creep camps guard the expansion gold mines.
##   godot --headless --path . --script res://tests/test_creeps.gd

const TIME_SCALE := 8.0
const G := ResourceType.Type.GOLD
const SWORD_SCENE := preload("res://scenes/units/swordsman.tscn")
const WOLF := preload("res://data/units/ash_wolf.tres")
const BOAR := preload("res://data/units/tusked_boar.tres")
const WARDEN := preload("res://data/units/stone_warden.tres")

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _ledger: ResourceLedger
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
		await _wait(0.2)
		t += 0.2
	return condition.call()


func _camp(data_name: String) -> CreepCamp:
	for c in _world.get_camps():
		if c.data.resource_path.get_file().get_basename() == data_name:
			return c
	return null


func _squad(near: Vector2i, count: int, team: int = Unit.PLAYER_TEAM) -> Array[Soldier]:
	var squad: Array[Soldier] = []
	for cell in _world.nav.walkable_cells_around(near, count):
		var s := _world.spawn_unit(SWORD_SCENE, cell, team) as Soldier
		s.command_hold()
		squad.append(s)
	return squad


func _run() -> void:
	print("Creep camp tests (stage Э3)")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_events = false   # world events have test_events.gd
	_main.spawn_rival = false
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ledger = _main.get_node("ResourceLedger")
	_hud = _main.get_node("HUD")
	_hud._toast.draw.connect(func() -> void: _messages.append(_hud._toast.text))
	Engine.time_scale = TIME_SCALE

	# --- Camps on the map -------------------------------------------------------------------
	var hall := _world.get_building_at(_world.get_center_cell())
	var mine_camps := _world.get_camps().filter(func(c: CreepCamp) -> bool: return c.mine != null)
	_check(mine_camps.size() == 4 and _camp("bandit_camp") != null, "4 camps at the expansion mines + the bandit camp")
	var guarded := {}
	var near_ok := true
	var reach_ok := true
	var start := _world.get_cells_around(hall, _world.get_center_cell())[0]
	for c: CreepCamp in mine_camps:
		guarded[c.mine] = true
		if Vector2(c.cell - c.mine.center_cell).length() > 7.0:
			near_ok = false
		if _world.nav.find_path(start, c.cell).is_empty():
			reach_ok = false
	var home_mine := _world.find_gold_mines_near(hall.center_cell, 12)[0]
	_check(guarded.size() == 4 and not guarded.has(home_mine), "every expansion mine has its own camp, the home mine has none")
	_check(near_ok, "each camp stands next to its mine")
	_check(reach_ok, "every camp can be reached from the base")
	var mountain := _camp("mountain_camp")
	_check(mountain != null and _world.map_data.get_region(mountain.mine.center_cell) == Regions.Region.IRON_MOUNTAINS
		and mountain.mine.amount == 14000 and mountain.data.difficulty == CampData.Difficulty.DEADLY,
		"the rich mountain mine is guarded by the deadly camp")
	_check(mountain.get_alive().any(func(u: Soldier) -> bool: return u.data == WARDEN), "the Stone Warden guards it")
	var coast := _camp("coast_camp")
	_check(coast.data.difficulty == CampData.Difficulty.EASY and coast.get_alive().size() == 3
		and coast.get_alive().all(func(u: Soldier) -> bool: return u.data == WOLF), "the coast camp: 3 ash wolves (easy)")
	var creeps := coast.get_alive()
	_check(creeps.all(func(u: Soldier) -> bool: return u.team == Unit.NEUTRAL_TEAM and u.leash_radius > 0.0 and not u.visible),
		"creeps are neutral guards, hidden in the fog")
	_check(creeps[0].get_status_text().begins_with("Охраняет лагерь"), "status: «Охраняет лагерь»")
	_check(_hud.minimap.get_camp_markers().all(func(c: CreepCamp) -> bool: return c.mine == null or _world.fog.is_explored(c.cell))
		and not _hud.minimap.get_camp_markers().has(coast), "unexplored camps are not on the minimap")

	# --- Scouting: the camp shows up -------------------------------------------------------------
	var squad := _squad(_world.nav.nearest_walkable(coast.cell + Vector2i(0, 4), 3), 1)
	var scout := squad[0]
	_world.fog.update_now()
	await process_frame
	_check(_hud.minimap.get_camp_markers().has(coast), "an explored camp is marked on the minimap")
	_check(coast.data.get_color() == CampData.DIFFICULTY_COLORS[1], "the marker is green for an easy camp")

	# --- Wake-up: hit one, the camp answers -------------------------------------------------------
	scout.global_position = creeps[0].global_position + Vector2(30, 10)
	creeps[0].take_damage(5, scout)
	await process_frame
	_check(creeps.all(func(u: Soldier) -> bool: return u.target == scout), "hit one creature: the whole camp attacks")
	# --- Leash: run away, they give up and go home ---------------------------------------------------
	var hurt := creeps[1]
	hurt.take_damage(40, scout)
	scout.command_hold()
	scout.global_position = _world.cell_to_world(_world.nav.nearest_walkable(coast.cell + Vector2i(0, 14), 4))
	scout._cell = _world.world_to_cell(scout.global_position)
	var gave_up := await _wait_until(func() -> bool: return creeps.all(func(u: Soldier) -> bool: return u.target == null), 20.0)
	_check(gave_up, "past the leash the creatures give up the chase")
	var home := await _wait_until(func() -> bool:
		return creeps.all(func(u: Soldier) -> bool: return u.global_position.distance_to(u.home) <= CreepCamp.HOME_DISTANCE), 40.0)
	_check(home, "and walk back to the camp")
	var healed := await _wait_until(func() -> bool: return hurt.health == hurt.get_max_health(), 30.0)
	_check(healed, "at home they regain health (%d/%d)" % [hurt.health, hurt.get_max_health()])

	# --- Bounty ---------------------------------------------------------------------------------
	var gold0 := _ledger.get_amount(G)
	creeps[0].take_damage(10000, scout)
	await process_frame
	_check(_ledger.get_amount(G) == gold0 + WOLF.bounty, "killing a wolf gives the killer's team +%d gold" % WOLF.bounty)
	var floating := _world.get_node("Objects").get_children().filter(func(n: Node) -> bool: return n is FloatingText)
	_check(not floating.is_empty(), "a rising «+%d» shows over the spot" % WOLF.bounty)
	var ai_ledger := ResourceLedger.new()
	root.add_child(ai_ledger)
	_world.register_ledger(2, ai_ledger)
	var rival := _squad(_world.nav.nearest_walkable(coast.cell + Vector2i(3, 9), 4), 1, 2)[0]
	creeps[1].take_damage(10000, rival)
	await process_frame
	_check(ai_ledger.get_amount(G) == WOLF.bounty and _ledger.get_amount(G) == gold0 + WOLF.bounty,
		"a rival's kill pays the rival, not the player")
	_check(not coast.is_cleared, "the camp stands while a creature is alive")
	creeps[2].take_damage(10000, scout)
	await process_frame
	_check(coast.is_cleared and _world.get_camp_of(coast.mine) == null, "the last kill clears the camp: the mine is free")
	await _wait(0.3)
	_check(_messages.any(func(m: String) -> bool: return m.contains("Волчье логово зачищен")), "the player is told the camp is cleared")
	_check(not _hud.minimap.get_camp_markers().has(coast), "a cleared camp leaves the minimap")

	# --- A real fight: a squad clears the plains camp ---------------------------------------------
	var plains := _camp("plains_camp")
	var bounty := plains.data.get_bounty()
	_check(bounty == 2 * BOAR.bounty + WOLF.bounty, "the plains camp is worth %d gold" % bounty)
	var army := _squad(_world.nav.nearest_walkable(plains.cell + Vector2i(0, 6), 4), 6)
	var gold1 := _ledger.get_amount(G)
	for s in army:
		s.command_attack_move(plains.get_center())
	var won := await _wait_until(func() -> bool: return plains.is_cleared, 120.0)
	_check(won, "six swordsmen clear the plains camp (%d of 6 alive)" %
		army.filter(func(s: Variant) -> bool: return is_instance_valid(s) and not (s as Soldier).is_dead).size())
	_check(_ledger.get_amount(G) == gold1 + bounty, "the squad earned the whole bounty (+%d)" % (_ledger.get_amount(G) - gold1))
	_check(plains.mine.find_work_path(_world.nav, _world.nav.nearest_walkable(plains.cell, 3)).size() > 0,
		"the freed mine can be worked")
	_finish()


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
