extends SceneTree
## Dev tool: runs the main scene (with rendering), optionally sends every
## worker to work, fast-forwards and saves a screenshot.
##   godot --path . --script res://tools/capture_screenshot.gd -- \
##       <out.png> [zoom=2] [seconds=0] [focus_dx=0] [focus_dy=0] [busy=0]
## focus_dx/dy are cell offsets from the map centre. busy=1 sends workers to
## the nearest trees, rocks and the farm before fast-forwarding.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://screenshot.png"
	var zoom := int(args[1]) if args.size() > 1 else 2
	var seconds := float(args[2]) if args.size() > 2 else 0.0
	var focus := Vector2i(int(args[3]) if args.size() > 3 else 0, int(args[4]) if args.size() > 4 else 0)
	var busy := args.size() > 5 and args[5] == "1"

	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	var world: WorldMap = main.get_node("World")
	var camera: RTSCamera = main.get_node("Camera")

	if busy:
		_assign_workers(world)
	if seconds > 0.0:
		Engine.time_scale = 6.0
		await create_timer(seconds, true, false, true).timeout
		Engine.time_scale = 1.0
	var workers := get_nodes_in_group(&"workers")
	if not workers.is_empty():
		(main.get_node("SelectionController") as SelectionController).select(workers[0])
	camera.global_position = camera.clamp_to_bounds(world.cell_to_world(world.get_center_cell() + focus))
	camera.step_zoom(zoom - roundi(camera.get_target_zoom()), Vector2(640, 360))
	await create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()


func _assign_workers(world: WorldMap) -> void:
	var workers := get_nodes_in_group(&"workers")
	var farm: Farm = null
	for b in world.get_buildings():
		if b is Farm:
			farm = b
	for i in workers.size():
		var w := workers[i] as Worker
		if i == 0 and farm:
			w.command_gather(farm)
		elif i == 1:
			var rocks := world.find_resources_near(ResourceType.Type.STONE, w.get_cell(), 20)
			if not rocks.is_empty():
				w.command_gather(rocks[0])
		else:
			var trees := world.find_resources_near(ResourceType.Type.WOOD, w.get_cell(), 14)
			if trees.size() > i:
				w.command_gather(trees[i])
