extends SceneTree
## Convenience pass: idle workers (button + F8), the Shift order queue, the
## «Нас атакуют!» alert with a minimap mark and Home.
##   godot --headless --path . --script res://tests/test_qol.gd

const TIME_SCALE := 6.0
const SWORDSMAN := preload("res://scenes/units/swordsman.tscn")
const BANDIT := preload("res://scenes/units/bandit.tscn")

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("  PASS  " if condition else "  FAIL  ") + label)
	if not condition:
		_failures += 1


func _wait(seconds: float) -> void:
	await create_timer(seconds, true, false, false).timeout


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await _wait(0.1)
		t += 0.1
	return cond.call()


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.pressed = true
	root.push_input(ev)
	var up := ev.duplicate() as InputEventKey
	up.pressed = false
	root.push_input(up)


func _run() -> void:
	print("Convenience tests")
	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	main.spawn_events = false
	main.spawn_creeps = false
	main.spawn_rival = false
	root.add_child(main)
	await process_frame
	await process_frame
	var world: WorldMap = main.get_node("World")
	var sel: SelectionController = main.get_node("SelectionController")
	var hud: HUD = main.get_node("HUD")
	var camera: RTSCamera = main.get_node("Camera")
	Engine.time_scale = TIME_SCALE

	# --- idle workers -----------------------------------------------------------------
	await _wait(0.6)
	var idle := sel.get_idle_workers()
	_check(idle.size() >= 2, "a new game has idle workers (%d)" % idle.size())
	_check(hud.get_idle_button().visible and hud.get_idle_button().text.begins_with("Без дела: %d" % idle.size()),
		"the button counts them (%s)" % hud.get_idle_button().text)
	camera.global_position = world.get_center_world() + Vector2(600, 300)
	var picked := sel.select_idle_worker()
	_check(picked != null and sel.get_selected() == picked and camera.global_position.distance_to(picked.global_position) < 40.0,
		"the button selects an idle worker and shows it")
	_key(KEY_F8)
	await process_frame
	_check(sel.get_selected() is Worker and sel.get_selected() != picked or idle.size() == 1, "F8 moves on to the next idle worker")
	picked.command_gather(world.get_gold_mines()[0])
	_check(not sel.get_idle_workers().has(picked), "a worker at work is no longer idle")

	# --- Shift order queue -------------------------------------------------------------
	var start := world.nav.nearest_walkable(world.get_center_cell() + Vector2i(6, 6), 4)
	var sw := world.spawn_unit(SWORDSMAN, start, Unit.PLAYER_TEAM) as Soldier
	await process_frame
	var a := world.cell_to_world(world.nav.nearest_walkable(start + Vector2i(4, 0), 3))
	var b := world.cell_to_world(world.nav.nearest_walkable(start + Vector2i(4, 5), 3))
	sel.select(sw)
	sel.queue_order([sw], &"move", a)
	sel.queue_order([sw], &"move", b)
	_check(sel.get_queue(sw).size() == 1, "Shift: the first waypoint starts at once, the second waits")
	var at_b := await _wait_until(func() -> bool: return sw.global_position.distance_to(b) < 12.0, 20.0)
	_check(at_b and sel.get_queue(sw).is_empty(), "the swordsman walks to the first point, then to the second")
	sel.queue_order([sw], &"move", a)
	sel.queue_order([sw], &"move", b)
	sel.clear_queues([sw])
	sw.command_stop()
	_check(sel.get_queue(sw).is_empty(), "an order without Shift (or Stop) clears the queue")

	var w: Worker = sel.get_idle_workers()[0]
	var tree := world.find_resources_near(ResourceType.Type.WOOD, w.get_cell(), 30)[0]
	var via := world.cell_to_world(world.nav.nearest_walkable(w.get_cell() + Vector2i(-3, 2), 3))
	sel.queue_order([w], &"move", via)
	sel.queue_order([w], &"context", tree.global_position)
	var chopping := await _wait_until(func() -> bool: return w.is_gathering() and w.get_gather_type() == ResourceType.Type.WOOD, 25.0)
	_check(chopping, "a worker walks to a point, then goes to chop the tree (context order from the queue)")

	# --- «Нас атакуют!» ----------------------------------------------------------------------
	var far_cell := world.nav.nearest_walkable(world.get_center_cell() + Vector2i(-18, 14), 5)
	var guard := world.spawn_unit(SWORDSMAN, far_cell, Unit.PLAYER_TEAM) as Soldier
	var raider := world.spawn_unit(BANDIT, world.nav.nearest_walkable(far_cell + Vector2i(1, 0), 3), 1) as Soldier
	camera.global_position = world.get_center_world()
	await process_frame
	guard.take_damage(5, raider)
	_check(hud.minimap.get_ping_count() == 1 and main.last_alert_pos.distance_to(guard.global_position) < 1.0,
		"a hit off-screen marks the minimap and remembers the place")
	guard.take_damage(5, raider)
	_check(hud.minimap.get_ping_count() == 1, "…but not again for the same place right away")
	_key(KEY_HOME)
	await process_frame
	_check(camera.global_position.distance_to(guard.global_position) < 60.0, "Home jumps the camera to it")
	var near := world.spawn_unit(SWORDSMAN, world.nav.nearest_walkable(world.world_to_cell(camera.global_position), 3), Unit.PLAYER_TEAM)
	await _wait(4.0)
	var pings := hud.minimap.get_ping_count()
	near.take_damage(1, raider)
	_check(hud.minimap.get_ping_count() == pings, "a hit you are looking at raises no alert")

	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
