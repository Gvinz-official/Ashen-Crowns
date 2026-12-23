extends SceneTree
## Milestone 6: the Stone Alliance AI — economy, construction, training,
## defence, limited attacks, retreat, thinking on a timer.
##   godot --headless --path . --script res://tests/test_ai.gd

const TIME_SCALE := 10.0
const SWORDSMAN_SCENE := preload("res://scenes/units/swordsman.tscn")

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _ledger: ResourceLedger
var _population: PopulationManager
var _ai: AIController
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


func _built(name: String) -> int:
	return _ai.get_buildings().filter(func(b: Building) -> bool: return b.data.display_name == name and b.is_constructed).size()


func _run() -> void:
	print("AI tests")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_events = false
	_main.spawn_ashen = false   # one rival: the Ashen Order has test_factions.gd   # world events have test_events.gd
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ledger = _main.get_node("ResourceLedger")
	_population = _main.get_node("PopulationManager")
	_ai = _main.rival
	_ai.notified.connect(func(t: String) -> void: _messages.append(t))
	var profile := _ai.profile

	# --- The rival settlement -----------------------------------------------------------
	_check(_ai != null and is_instance_valid(_ai.hall), "the Stone Alliance has a Town Hall")
	_check(_ai.hall.team == profile.team and profile.team != Unit.PLAYER_TEAM, "it belongs to team %d" % profile.team)
	_check(_world.map_data.get_region(_ai.hall.center_cell) == Regions.Region.IRON_MOUNTAINS
		or _world.map_data.get_region(_ai.hall.center_cell) == Regions.Region.GREENWOOD,
		"it stands towards the Iron Mountains (%s)" % Regions.NAMES[_world.map_data.get_region(_ai.hall.center_cell)])
	var player_hall := _world.get_building_at(_world.get_center_cell())
	_check(not _world.nav.find_path(_world.free_cell_near(player_hall), _world.free_cell_near(_ai.hall)).is_empty(),
		"the two settlements are connected by land")
	var camps := _world.get_camps().filter(func(c: CreepCamp) -> bool: return c.mine != null)
	_check(camps.size() == 4 and camps.all(func(c: CreepCamp) -> bool:
			return c.mine != _ai.home_mine and Vector2(c.cell - _ai.hall.center_cell).length() >= 12.0),
		"4 creep camps guard the expansion mines, none next to the rival's base or at its own mine")
	_check(_ai.ledger != _ledger and _ai.ledger.get_amount(ResourceType.Type.GOLD) <= profile.starting_resources[ResourceType.Type.GOLD]
		and _ai.ledger.get_amount(ResourceType.Type.GOLD) >= profile.starting_resources[ResourceType.Type.GOLD] - 200,
		"the AI has its own resources")
	var ai_mines := _world.find_gold_mines_near(_ai.hall.center_cell, 10)
	_check(not ai_mines.is_empty(), "the AI has its own gold mine near its Town Hall")
	_check(_ai.get_units(Worker).size() == profile.starting_workers and _ai.get_units(Soldier).size() == profile.starting_soldiers,
		"it starts with %d workers and %d soldiers" % [profile.starting_workers, profile.starting_soldiers])
	_check(_ai.get_units(Unit).all(func(u: Unit) -> bool: return not u.is_in_group(&"player_units") and not u.visible),
		"its units are not the player's and hidden in the fog")
	_check(_population.get_population() == 11, "player food unaffected by the AI (11)")
	var player_wood := _ledger.get_amount(ResourceType.Type.WOOD)

	Engine.time_scale = TIME_SCALE
	# --- Thinking on a timer -----------------------------------------------------------
	var d0 := _ai.decisions
	var frames := 0
	var t_end := Time.get_ticks_msec() + int(10.0 / TIME_SCALE * 1000.0)
	while Time.get_ticks_msec() < t_end:
		await process_frame
		frames += 1
	var made := _ai.decisions - d0
	_check(made >= 7 and made <= 13 and frames > made * 3, "decisions every %.1f s, not every frame (%d decisions, %d frames)" % [profile.tick_interval, made, frames])

	# --- Economy and construction -----------------------------------------------------------
	var economy := await _wait_until(func() -> bool:
		return not ai_mines.is_empty() and ai_mines[0].amount < profile.home_mine_gold - 30, 90.0)
	_check(economy, "AI workers mine its gold")
	var built := await _wait_until(func() -> bool: return _built("Дом") >= 2 and _built("Казармы") >= 1, 240.0)
	_check(built, "the AI builds houses and barracks (build order)")
	var staffed := await _wait_until(func() -> bool: return _ai.get_units(Worker).size() >= profile.target_workers, 300.0)
	_check(staffed, "the AI trains workers up to %d" % profile.target_workers)
	var armed := await _wait_until(func() -> bool: return _ai.get_units(Soldier).size() >= profile.attack_army_size + 1, 300.0)
	_check(armed, "the AI trains swordsmen in its barracks (%d)" % _ai.get_units(Soldier).size())
	var busy := _ai.get_units(Worker).filter(func(w: Worker) -> bool: return w.phase != Worker.Phase.IDLE).size()
	_check(busy >= _ai.get_units(Worker).size() - 2, "AI workers are kept busy (%d of %d)" % [busy, _ai.get_units(Worker).size()])
	_check(_ledger.get_amount(ResourceType.Type.WOOD) == player_wood, "the AI never touches the player's storage")

	# --- Defence -------------------------------------------------------------------------------
	var intruders: Array[Unit] = []
	for i in 3:
		var cell := _world.nav.nearest_walkable(_ai.hall.center_cell + Vector2i(-6, 4 + i), 3)
		var u := _world.spawn_unit(SWORDSMAN_SCENE, cell, Unit.PLAYER_TEAM)
		(u as Soldier).command_hold()
		intruders.append(u)
	var defending := await _wait_until(func() -> bool:
		return _ai.state == AIController.State.DEFENDING and _ai.get_units(Soldier).any(
			func(s: Soldier) -> bool: return intruders.has(s.target)), 5.0)
	_check(defending, "intruders near the Town Hall trigger the defence")
	var repelled := await _wait_until(func() -> bool:
		return intruders.all(func(u) -> bool: return not is_instance_valid(u) or u.is_dead), 60.0)
	_check(repelled, "the AI army destroys the intruders")
	var calm := await _wait_until(func() -> bool: return _ai.state == AIController.State.PEACE, 5.0)
	_check(calm, "the AI returns to peace after the threat")

	# --- A limited attack ------------------------------------------------------------------------
	await _wait_until(func() -> bool:
		return _ai.get_units(Soldier).filter(func(s: Soldier) -> bool: return s.order == Soldier.Order.IDLE).size() >= profile.attack_army_size, 120.0)
	_ai.next_attack_time = _ai.elapsed   # attack now instead of minute 7
	var launched := await _wait_until(func() -> bool: return _ai.state == AIController.State.ATTACKING, 5.0)
	_check(launched and _ai.wave.size() == profile.attack_army_size, "an attack wave of exactly %d is launched" % profile.attack_army_size)
	_check(_messages.any(func(m: String) -> bool: return m.contains("поход")), "the player is warned about the attack")
	_check(_ai.get_units(Soldier).size() > _ai.wave.size(), "the rest of the army stays home (limited attack)")
	var d_start := _ai.wave[0].global_position.distance_to(player_hall.global_position)
	await _wait(20.0)
	var alive := _ai.wave.filter(func(s) -> bool: return is_instance_valid(s) and not s.is_dead)
	_check(not alive.is_empty() and alive[0].global_position.distance_to(player_hall.global_position) < d_start - 150.0,
		"the wave marches on the player's Town Hall")
	_check(_ai.next_attack_time > _ai.elapsed + 60.0 and _ai.waves_sent == 1, "the next wave waits for the cooldown")

	# --- Retreat when the wave is broken ---------------------------------------------------------
	var survivors := _ai.wave.duplicate()
	for i in survivors.size() - floori(profile.attack_army_size * profile.retreat_ratio):
		(survivors[i] as Unit).take_damage(100000)
	var retreated := await _wait_until(func() -> bool: return _ai.state == AIController.State.PEACE and _ai.wave.is_empty(), 5.0)
	_check(retreated, "a broken wave retreats")
	_check(_messages.any(func(m: String) -> bool: return m.contains("отступает")), "the player sees the retreat")
	_finish()


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
