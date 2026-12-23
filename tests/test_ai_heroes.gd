extends SceneTree
## Stage Э4: heroes of the Stone Alliance AI — hiring at its altar, learning,
## casting in a fight, walking home when hurt, revival, the second hero,
## creeping with a party, marching with the attack wave.
##   godot --headless --path . --script res://tests/test_ai_heroes.gd

const TIME_SCALE := 10.0
const G := ResourceType.Type.GOLD
const W := ResourceType.Type.WOOD
const ALTAR_SCENE := preload("res://scenes/buildings/altar.tscn")
const SWORD_SCENE := preload("res://scenes/units/swordsman.tscn")
const KNIGHT := preload("res://data/heroes/ash_knight.tres")
const SEER := preload("res://data/heroes/dawn_seer.tres")

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _ai: AIController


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


func _spawn_near(cell: Vector2i, count: int, team: int) -> Array[Soldier]:
	var list: Array[Soldier] = []
	for c in _world.nav.walkable_cells_around(cell, count):
		var s := _world.spawn_unit(SWORD_SCENE, c, team) as Soldier
		s.command_hold()
		list.append(s)
	return list


func _run() -> void:
	print("AI hero tests (stage Э4)")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_events = false
	_main.spawn_ashen = false   # one rival: the Ashen Order has test_factions.gd   # world events have test_events.gd
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ai = _main.rival
	var profile := _ai.profile
	_ai.ledger.add(G, 6000)
	_ai.ledger.add(W, 3000)
	Engine.time_scale = TIME_SCALE

	# --- The altar in the build order, a hero hired -------------------------------------------
	_check(profile.build_order.has(ALTAR_SCENE), "the altar is in the AI's build order")
	_check(profile.hero_scenes.size() == 2 and profile.hero_hire_times[1] > 0.0, "two heroes planned, the second one later")
	var altar_data: BuildingData = ALTAR_SCENE.instantiate().data
	var altar := _world.place_building(ALTAR_SCENE, _ai._find_spot(altar_data), _ai.ledger, true, profile.team)
	_check(_ai.get_altar() == altar, "the AI finds its altar")
	_ai.think()
	_check(altar.queue.size() == 1 and Building.unit_data_of(altar.queue[0]) == KNIGHT, "the AI hires its first hero, the Ash Knight")
	var hired := await _wait_until(func() -> bool: return not _ai.get_heroes().is_empty(), 60.0)
	var knight: Hero = _ai.get_heroes()[0] if hired else null
	_check(hired and knight.team == profile.team and not knight.is_in_group(&"player_units"), "the hero belongs to the Stone Alliance")
	_ai.think()
	_check(knight.skill_points == 0 and knight.ability_levels.values().reduce(func(a: int, b: int) -> int: return a + b, 0) == 1,
		"its skill point is spent at once")
	_ai.think()
	_check(altar.queue.is_empty(), "the second hero waits for its time (%.0f s)" % profile.hero_hire_times[1])

	# --- Learning: the ultimate first ------------------------------------------------------------
	knight.add_experience(2000 - knight.experience)   # level 6
	_ai.think()
	_check(knight.skill_points == 0 and knight.ability_level(knight.get_abilities()[3]) == 1,
		"at level 6 the AI learns the ultimate and spends every point")
	var levels: Array = knight.get_abilities().slice(0, 3).map(func(a: AbilityData) -> int: return knight.ability_level(a))
	_check(levels.max() - levels.min() <= 1, "basic abilities are learned evenly (%s)" % str(levels))

	# --- Casting in a fight -------------------------------------------------------------------
	knight.mana = knight.get_max_mana()
	var intruders := _spawn_near(knight.get_cell() + Vector2i(2, 1), 3, Unit.PLAYER_TEAM)
	knight.command_attack(intruders[0])
	var mana0 := knight.mana
	var cast := false
	for i in 8:
		_ai.think()
		await _wait(0.3)
		if knight.mana < mana0 - 20:
			cast = true
			break
	_check(cast, "facing enemies, the AI hero casts its abilities (mana %d → %d)" % [mana0, knight.mana])
	_check(knight.get_abilities().any(func(a: AbilityData) -> bool: return knight.get_cooldown(a) > 0.0), "an ability is cooling down")
	for s in intruders:
		if is_instance_valid(s):
			s.take_damage(100000)
	await _wait(1.0)

	# --- Walking home when badly hurt -----------------------------------------------------------
	var away := _world.nav.nearest_walkable(_ai.hall.center_cell + Vector2i(-12, 8), 4)
	knight.global_position = _world.cell_to_world(away)
	knight._cell = away
	knight.command_stop()
	knight.health = roundi(knight.get_max_health() * 0.2)
	_ai.think()
	_check(_ai._resting.has(knight) and knight.is_moving(), "a hero below 30% health walks home")
	knight.heal(knight.get_max_health())
	_ai.think()
	_check(not _ai._resting.has(knight), "healed, it is ready to fight again")

	# --- Revival ---------------------------------------------------------------------------------
	var level := knight.level
	knight.take_damage(100000)
	await _wait(1.0)
	_ai.think()
	_check(altar.reviving == knight, "the AI revives its fallen hero at the altar")
	var back := await _wait_until(func() -> bool: return not knight.is_dead, Building.get_revive_time(knight) + 10.0)
	_check(back and knight.level == level, "the hero returns with its level (%d)" % knight.level)

	# --- The second hero --------------------------------------------------------------------------
	_ai.elapsed = profile.hero_hire_times[1] + 1.0
	_ai.next_attack_time = _ai.elapsed + 10000.0   # no attack during the next checks
	_ai.think()
	_check(altar.queue.size() == 1 and Building.unit_data_of(altar.queue[0]) == SEER, "later the AI hires the Dawn Seer")
	var two := await _wait_until(func() -> bool: return _ai.get_heroes().size() == 2, 60.0)
	_check(two, "the Stone Alliance has two heroes")
	_ai.think()
	_check(altar.queue.is_empty(), "never more than two")

	# --- Creeping ---------------------------------------------------------------------------------
	if _ai.state == AIController.State.CREEPING:
		_ai._end_creeping()   # the AI may already be out creeping on its own
	_ai.state = AIController.State.PEACE
	var cleared0 := _ai.camps_cleared
	for s in _spawn_near(_world.free_cell_near(_ai.hall), profile.creep_party_size, profile.team):
		s.command_stop()   # idle, ready to be picked
	var camp := _ai.find_creep_camp()
	_check(camp != null and camp.data.difficulty <= profile.max_creep_difficulty, "the AI picks an easy camp to creep (%s)"
		% (camp.data.display_name if camp else "—"))
	var player_hall := _world.get_building_at(_world.get_center_cell())
	_check(camp != null and Vector2(camp.cell - player_hall.center_cell).length() >= profile.creep_keep_away,
		"never a camp next to the player's base (the bandit camp is left alone)")
	var xp0 := knight.experience
	_ai.think()
	_check(_ai.creep_party.all(func(u: Soldier) -> bool: return u.ignore_buildings), "the party ignores buildings on the way")
	_check(_ai.state == AIController.State.CREEPING and _ai.creep_party.has(knight)
		and _ai.creep_party.size() == profile.creep_party_size + 1, "the hero leads a party of %d against it" % profile.creep_party_size)
	var cleared := await _wait_until(func() -> bool: return camp.is_cleared and _ai.camps_cleared > cleared0, 200.0)
	_check(cleared, "the party clears the camp")
	_check(knight.experience > xp0 or knight.level > level, "the hero gains experience from creeps")
	var home := await _wait_until(func() -> bool: return _ai.state == AIController.State.PEACE and _ai.creep_party.is_empty(), 5.0)
	_check(home, "and the party goes home")

	# --- The hero marches with the attack wave -------------------------------------------------------
	await _wait_until(func() -> bool:
		return _ai.get_army().filter(func(s: Soldier) -> bool: return s.order == Soldier.Order.IDLE).size() >= profile.attack_army_size, 60.0)
	knight.heal(knight.get_max_health())
	_ai.next_attack_time = _ai.elapsed
	var launched := await _wait_until(func() -> bool: return _ai.state == AIController.State.ATTACKING, 5.0)
	_check(launched and _ai.wave.size() == profile.attack_army_size and not _ai.wave.has(knight),
		"the wave is still exactly %d soldiers" % profile.attack_army_size)
	_check(knight.order == Soldier.Order.ATTACK_MOVE or knight.get_casting() != null, "and the heroes march with it")
	_finish()


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
