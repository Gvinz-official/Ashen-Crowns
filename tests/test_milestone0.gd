extends SceneTree
## Automated Milestone 0 checks. Run:
##   godot --headless --path . --script res://tests/test_milestone0.gd
## Exit code 0 = all checks passed.

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("  PASS  " if condition else "  FAIL  ") + label)
	if not condition:
		_failures += 1


func _frames(count: int) -> void:
	for i in count:
		await process_frame


## Headless frames are not capped, so smoothing must be awaited in real time.
func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _run() -> void:
	print("Milestone 0 tests")
	_check(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter") == 0,
		"default canvas texture filter is Nearest")
	_check(ProjectSettings.get_setting("rendering/renderer/rendering_method") == "gl_compatibility",
		"renderer is Compatibility")
	for action in ["camera_pan_up", "camera_pan_down", "camera_pan_left", "camera_pan_right",
			"camera_zoom_in", "camera_zoom_out"]:
		_check(InputMap.has_action(action) and InputMap.action_get_events(action).size() > 0,
			"input action '%s' is bound" % action)

	_check(load(ProjectSettings.get_setting("application/run/main_scene")) is PackedScene, "the start scene (main menu) loads")
	var main_scene := load("res://scenes/main/main.tscn") as PackedScene
	_check(main_scene != null, "the game scene loads")
	if main_scene == null:
		_finish()
		return
	var main := main_scene.instantiate()
	main.spawn_events = false
	main.spawn_rival = false   # this suite tests other systems; the AI has test_ai.gd
	root.add_child(main)
	await _frames(3)

	var world := main.get_node("World") as WorldMap
	var camera := main.get_node("Camera") as RTSCamera
	_check(world != null and camera != null, "World and Camera nodes exist")

	var painted := 0
	for layer: TileMapLayer in world.get_node("Terrain").get_children():
		painted += layer.get_used_cells().size()
	_check(painted == world.map_size.x * world.map_size.y, "every map cell painted (%d)" % painted)
	_check(world.get_node("Objects").get_child_count() > 50,
		"props spawned (%d)" % world.get_node("Objects").get_child_count())
	_check(camera.is_current(), "camera is current")

	var bounds := world.get_bounds_polygon()
	_check(Geometry2D.is_point_in_polygon(camera.global_position, bounds), "camera starts inside bounds")

	# Pan right with D held.
	var start := camera.global_position
	Input.action_press("camera_pan_right")
	await _wait(0.4)
	Input.action_release("camera_pan_right")
	await _wait(0.4)
	_check(camera.global_position.x > start.x + 20.0, "pan right moves camera (+%.1f px)" % (camera.global_position.x - start.x))
	var after_pan := camera.global_position
	await _wait(0.2)
	_check(camera.global_position.distance_to(after_pan) < 0.5, "camera stops after key release")

	# Pan up with W held.
	start = camera.global_position
	Input.action_press("camera_pan_up")
	await _wait(0.4)
	Input.action_release("camera_pan_up")
	await _wait(0.4)
	_check(camera.global_position.y < start.y - 20.0, "pan up moves camera")

	# Zoom in / out via input events (the same path as the mouse wheel).
	var zoom_before := camera.get_target_zoom()
	_send_action("camera_zoom_in")
	await _wait(0.8)
	_check(camera.get_target_zoom() > zoom_before and is_equal_approx(camera.zoom.x, camera.get_target_zoom()),
		"zoom in reaches next level (x%.1f)" % camera.zoom.x)
	for i in 10:
		_send_action("camera_zoom_out")
	await _wait(0.8)
	_check(is_equal_approx(camera.zoom.x, camera.zoom_levels[0]), "zoom out clamps at min level")
	for i in 10:
		_send_action("camera_zoom_in")
	await _wait(0.8)
	_check(is_equal_approx(camera.zoom.x, camera.zoom_levels[-1]), "zoom in clamps at max level")

	# Bounds: push the camera far away in each direction.
	camera.step_zoom(-10, Vector2(640, 360))
	await _wait(0.8)
	for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var action: String = {Vector2.LEFT: "camera_pan_left", Vector2.RIGHT: "camera_pan_right",
			Vector2.UP: "camera_pan_up", Vector2.DOWN: "camera_pan_down"}[dir]
		Input.action_press(action)
		await _wait(3.0)
		Input.action_release(action)
		await _wait(0.3)
		var p := camera.global_position
		var inside := Geometry2D.is_point_in_polygon(p, bounds) or _distance_to_polygon(p, bounds) < 1.0
		_check(inside, "holding %s keeps camera within map bounds (%s)" % [action, p])

	camera.global_position = Vector2(1e6, -1e6)
	camera.set_bounds_polygon(bounds)
	_check(_distance_to_polygon(camera.global_position, bounds) < 1.0, "out-of-map position is clamped back")

	_finish()


func _send_action(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)


func _distance_to_polygon(p: Vector2, poly: PackedVector2Array) -> float:
	var best := INF
	for i in poly.size():
		var c := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
		best = minf(best, c.distance_to(p))
	return best


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
