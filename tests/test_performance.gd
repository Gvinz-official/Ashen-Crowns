extends SceneTree
## Performance stress test (GDD: test with a growing number of units).
## 80 player swordsmen and 80 rival swordsmen clash in the open while the
## economy, AI, fog and minimap keep running. Measures the wall-clock time
## per frame with headless frame pacing switched off (headless sleeps
## 6.9 ms per frame by default, and Performance.TIME_PROCESS is not a
## per-frame CPU time), so this is the real logic cost; rendering is
## measured separately in the window (see the dev log).
##   godot --headless --path . --script res://tests/test_performance.gd

const PER_SIDE := 80
## Average logic per frame must leave most of a 60 FPS frame for rendering.
const LOGIC_BUDGET_MS := 8.0
## No single frame may stall longer than two 60 FPS frames.
const WORST_FRAME_MS := 33.0
const SWORDSMAN_SCENE := preload("res://scenes/units/swordsman.tscn")

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("  PASS  " if condition else "  FAIL  ") + label)
	if not condition:
		_failures += 1


func _run() -> void:
	print("Performance tests")
	OS.low_processor_usage_mode_sleep_usec = 0
	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	main.spawn_events = false
	root.add_child(main)
	await process_frame
	await process_frame
	var world: WorldMap = main.get_node("World")
	var rival: AIController = main.rival
	var center := world.get_center_cell()
	var west := world.nav.walkable_cells_around(world.nav.nearest_walkable(center + Vector2i(-6, 12), 4), PER_SIDE)
	var east := world.nav.walkable_cells_around(world.nav.nearest_walkable(center + Vector2i(8, 12), 4), PER_SIDE)
	var blue: Array[Unit] = []
	var red: Array[Unit] = []
	for c in west:
		blue.append(world.spawn_unit(SWORDSMAN_SCENE, c, Unit.PLAYER_TEAM))
	for c in east:
		red.append(world.spawn_unit(SWORDSMAN_SCENE, c, rival.profile.team))
	var units := get_nodes_in_group(&"units").size()
	_check(blue.size() == PER_SIDE and red.size() == PER_SIDE, "spawned %d + %d swordsmen (%d units in total)" % [blue.size(), red.size(), units])
	var meet := world.cell_to_world(world.nav.nearest_walkable(center + Vector2i(1, 12), 3))
	for u in blue:
		(u as Soldier).command_attack_move(meet)
	for u in red:
		(u as Soldier).command_attack_move(meet)

	# Measure 8 s of real time at normal speed.
	await process_frame
	var frames := 0
	var worst_ms := 0.0
	var t0 := Time.get_ticks_usec()
	var last := t0
	while Time.get_ticks_usec() - t0 < 8_000_000:
		await process_frame
		var now := Time.get_ticks_usec()
		worst_ms = maxf(worst_ms, (now - last) / 1000.0)
		last = now
		frames += 1
	var avg_ms := (Time.get_ticks_usec() - t0) / 1000.0 / frames
	var dead := (blue + red).filter(func(u) -> bool: return not is_instance_valid(u) or u.is_dead).size()
	print("    frames %d, average logic %.2f ms, worst %.2f ms, deaths %d" % [frames, avg_ms, worst_ms, dead])
	_check(dead > 0, "the armies actually fight (%d fell)" % dead)
	_check(avg_ms < LOGIC_BUDGET_MS, "average logic time per frame %.2f ms < %.0f ms with ~%d units" % [avg_ms, LOGIC_BUDGET_MS, units])
	_check(worst_ms < WORST_FRAME_MS, "worst frame %.2f ms < %.0f ms (no stalls)" % [worst_ms, WORST_FRAME_MS])
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
