extends SceneTree
## Automated Milestone 4 checks: swordsmen, multi-selection, control
## groups, Move/Attack/Attack-Move/Hold/Stop, health, damage, death, the
## bandit test enemy, pause.
##   godot --headless --path . --script res://tests/test_milestone4.gd

const TIME_SCALE := 8.0
const SWORDSMAN := preload("res://data/units/swordsman.tres")
const BANDIT := preload("res://data/units/bandit.tres")
const BANDIT_SCENE := preload("res://scenes/units/bandit.tscn")

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _selection: SelectionController
var _camera: RTSCamera
var _hud: HUD
var _population: PopulationManager

var _deaths: Dictionary = {}          # Unit -> times died emitted
var _bad_hits: Array[String] = []     # hits that broke the rules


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


func _units(team: int, script_type: Variant) -> Array[Unit]:
	var result: Array[Unit] = []
	for n in get_nodes_in_group(&"units"):
		var u := n as Unit
		if u.team == team and is_instance_of(u, script_type):
			result.append(u)
	return result


func _to_screen(p: Vector2) -> Vector2:
	return _camera.get_viewport().get_canvas_transform() * p


func _mouse(button: MouseButton, world_pos: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = pressed
		ev.position = _to_screen(world_pos)
		root.push_input(ev, true)


func _key(code: Key, ctrl := false) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.ctrl_pressed = ctrl
	ev.pressed = true
	root.push_input(ev, true)
	var up := ev.duplicate() as InputEventKey
	up.pressed = false
	root.push_input(up, true)


func _action(action: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	root.push_input(ev, true)


## Watches every unit: deaths counted, and each hit validated (damage after
## armour, attacker within reach).
func _watch(unit: Unit) -> void:
	_deaths[unit] = 0
	var last := [unit.health]
	unit.died.connect(func(u: Unit) -> void: _deaths[u] = _deaths[u] + 1)
	unit.health_changed.connect(func(u: Unit, hp: int, _max: int) -> void:
		var dealt: int = last[0] - hp
		last[0] = hp
		var attacker := _nearest_attacker(u)
		if attacker == null:
			return   # test-applied damage
		var expected := maxi(attacker.data.attack_damage - u.data.armor, 1)
		if dealt != expected and hp > 0:
			_bad_hits.append("%s took %d, expected %d" % [u.name, dealt, expected])
		var d := attacker.global_position.distance_to(u.global_position)
		if d > attacker.data.attack_range + 0.5:
			_bad_hits.append("%s hit from %.1f px (range %.0f)" % [attacker.name, d, attacker.data.attack_range]))


func _nearest_attacker(victim: Unit) -> Soldier:
	var best: Soldier = null
	for n in get_nodes_in_group(&"units"):
		var s := n as Soldier
		if s and s.target == victim and (best == null or
				s.global_position.distance_to(victim.global_position) < best.global_position.distance_to(victim.global_position)):
			best = s
	return best


func _run() -> void:
	print("Milestone 4 tests")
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
	_hud = _main.get_node("HUD")
	_population = _main.get_node("PopulationManager")
	Engine.time_scale = TIME_SCALE
	for n in get_nodes_in_group(&"units"):
		_watch(n as Unit)

	var soldiers := _units(0, Soldier)
	var bandits := _units(1, Soldier)
	_check(soldiers.size() == 4 and soldiers[0].data == SWORDSMAN, "4 swordsmen start near the Town Hall")
	_check(bandits.size() == 4 and bandits[0].data == BANDIT, "bandit camp with 4 hostile units")
	_check(bandits.all(func(b: Unit) -> bool: return not b.is_in_group(&"player_units")), "bandits are not player units")
	_check(_population.get_population() == 11, "food counts workers (1) and soldiers (2): 11")
	_check(soldiers[0].health == SWORDSMAN.max_health, "health comes from data (%d)" % SWORDSMAN.max_health)

	# --- Box selection of the squad + command bar ---------------------------------
	var lo := soldiers[0].global_position
	var hi := lo
	for s in soldiers:
		lo = Vector2(minf(lo.x, s.global_position.x), minf(lo.y, s.global_position.y))
		hi = Vector2(maxf(hi.x, s.global_position.x), maxf(hi.y, s.global_position.y))
	_selection.select_units(soldiers)
	await _wait(0.4)
	_check(_selection.get_own_soldiers().size() == 4, "the squad is selected together")
	_check(_hud.is_command_bar_visible(), "command bar (Attack/Stop/Hold) appears for soldiers")

	# --- Control groups --------------------------------------------------------------
	_key(KEY_1, true)
	await process_frame
	_selection.select(null)
	_key(KEY_1)
	await process_frame
	_check(_selection.get_own_soldiers().size() == 4, "Ctrl+1 stores the squad, 1 recalls it")
	_camera.global_position = _world.cell_to_world(Vector2i(2, 2))
	_camera.global_position = _camera.clamp_to_bounds(_camera.global_position)
	_key(KEY_1)
	await process_frame
	var squad_center := Vector2.ZERO
	for s in soldiers:
		squad_center += s.global_position
	squad_center /= soldiers.size()
	_check(_camera.global_position.distance_to(_camera.clamp_to_bounds(squad_center)) < 1.0,
		"pressing 1 twice centres the camera on the group")

	# --- Inspecting an enemy ----------------------------------------------------------
	_selection.select(bandits[0])
	await _wait(0.4)
	_check(_selection.get_own_units().is_empty() and not _hud.is_command_bar_visible(),
		"an enemy can be inspected but never commanded")
	_selection.select_units(soldiers)

	# --- Hold: no chase, no hits on an enemy out of reach ------------------------------
	var holder := soldiers[0] as Soldier
	var far_cell := _world.nav.nearest_walkable(holder.get_cell() + Vector2i(3, 0), 3)
	var dummy := _world.spawn_unit(BANDIT_SCENE, far_cell) as Soldier
	_watch(dummy)
	dummy.command_hold()
	for s in soldiers:
		(s as Soldier).command_hold()
	var hold_pos := holder.global_position
	await _wait(4.0)
	_check(holder.global_position.distance_to(hold_pos) < 0.5 and dummy.health == dummy.data.max_health,
		"Hold: soldiers stay put and ignore an enemy out of reach")

	# --- Attack order: chase, hit only in range, kill ----------------------------------
	_selection.select_units(soldiers)
	_mouse(MOUSE_BUTTON_RIGHT, dummy.global_position + Vector2(0, -8))
	await process_frame
	_check(soldiers.all(func(s: Unit) -> bool: return (s as Soldier).order == Soldier.Order.ATTACK and (s as Soldier).target == dummy),
		"RMB on an enemy orders every selected soldier to attack it")
	var killed := await _wait_until(func() -> bool: return dummy.is_dead, 20.0)
	_check(killed, "the enemy is killed")
	await _wait(0.3)
	_check(soldiers.all(func(s: Unit) -> bool: return (s as Soldier).target != dummy and (s as Soldier).order != Soldier.Order.ATTACK),
		"the attack order ends when the target dies")
	_check(dummy.take_damage(50) == 0, "a dead unit takes no more damage")
	await _wait(1.2)
	_check(not is_instance_valid(dummy), "the body is removed after the death fade")

	# --- Stop -----------------------------------------------------------------------------
	soldiers[1].command_move(_world.cell_to_world(soldiers[1].get_cell() + Vector2i(0, 6)))
	await _wait(0.3)
	_selection.select_units([soldiers[1]])
	_action(&"command_stop")
	await process_frame
	_check(not soldiers[1].is_moving() and (soldiers[1] as Soldier).order == Soldier.Order.IDLE, "X stops the unit")

	# --- Pause ------------------------------------------------------------------------------
	soldiers[2].command_move(_world.cell_to_world(soldiers[2].get_cell() + Vector2i(0, 6)))
	await _wait(0.2)
	_action(&"pause")
	await process_frame
	var paused_pos := soldiers[2].global_position
	await create_timer(0.5, true, false, true).timeout
	_check(paused and soldiers[2].global_position == paused_pos, "Space pauses the world")
	_action(&"pause")
	await process_frame
	_check(not paused, "Space resumes")

	# --- Attack-move through the bandit camp ------------------------------------------------
	# Regroup first (as a player would), then attack-move together.
	_selection.select_units(soldiers)
	_mouse(MOUSE_BUTTON_RIGHT, _world.cell_to_world(_world.get_center_cell() + Vector2i(-3, -2)))
	await _wait_until(func() -> bool: return soldiers.all(func(s: Unit) -> bool: return not s.is_moving()), 30.0)
	var camp_center := Vector2.ZERO
	for b in bandits:
		camp_center += b.global_position
	camp_center /= bandits.size()
	var beyond := camp_center + (camp_center - soldiers[0].global_position).normalized() * 64.0
	_action(&"attack_move")
	await process_frame
	_check(_selection.is_attack_armed(), "Q arms attack-move")
	_mouse(MOUSE_BUTTON_LEFT, beyond)
	await process_frame
	_check(soldiers.all(func(s: Unit) -> bool: return (s as Soldier).order == Soldier.Order.ATTACK_MOVE),
		"click gives the attack-move order")
	var camp_cleared := await _wait_until(func() -> bool:
		# Untyped: freed units cannot be passed to a typed `Unit` parameter.
		return bandits.all(func(b) -> bool: return not is_instance_valid(b) or b.is_dead), 80.0)
	_check(camp_cleared, "attack-move engages and destroys the bandit camp")
	if not camp_cleared:
		for b in bandits:
			if is_instance_valid(b) and not b.is_dead:
				print("    alive bandit cell=%s hp=%d order=%d target=%s home_d=%.0f" % [b.get_cell(), b.health, (b as Soldier).order, (b as Soldier).target, b.global_position.distance_to((b as Soldier).home)])
		for s2 in soldiers:
			print("    soldier cell=%s order=%d target=%s moving=%s d_beyond=%.0f" % [s2.get_cell(), (s2 as Soldier).order, (s2 as Soldier).target, s2.is_moving(), s2.global_position.distance_to(beyond)])
	var alive := soldiers.filter(func(s) -> bool: return is_instance_valid(s) and not s.is_dead)
	_check(not alive.is_empty(), "the squad survives (%d/4)" % alive.size())
	_check(alive.any(func(s: Unit) -> bool: return s.health < s.data.max_health), "soldiers took damage from bandits")

	# --- Death of a worker -------------------------------------------------------------------
	var workers := _units(0, Worker)
	var pop_before := _population.get_population()
	var victim := workers[0] as Worker
	var mine: GoldMine = _world.find_gold_mines_near(_world.get_center_cell(), 12)[0]
	victim.command_gather(mine)
	await _wait_until(func() -> bool: return mine.occupant == victim, 30.0)
	_selection.select_units([victim])
	victim.take_damage(10000)
	await process_frame
	await process_frame
	_check(victim.is_dead and _population.get_population() == pop_before - 1, "a killed worker leaves the population")
	_check(not is_instance_valid(mine.occupant), "a killed miner frees the gold mine")
	_check(_selection.get_selected_units().is_empty(), "dead units drop out of the selection")

	# --- Rules over the whole fight ----------------------------------------------------------
	var double := _deaths.keys().filter(func(u: Variant) -> bool: return _deaths[u] > 1)
	_check(double.is_empty(), "every unit died at most once (%d deaths seen)" % _deaths.values().reduce(func(a: int, b: int) -> int: return a + b, 0))
	_check(_bad_hits.is_empty(), "every hit: damage = attack - armour, attacker within range %s" % str(_bad_hits.slice(0, 3)))
	_finish()


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
