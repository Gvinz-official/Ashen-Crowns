extends SceneTree
## Dev tool: runs the main scene (with rendering), optionally sends every
## worker to work, fast-forwards and saves a screenshot.
##   godot --path . --script res://tools/capture_screenshot.gd -- \
##       <out.png> [zoom=2] [seconds=0] [focus_dx=0] [focus_dy=0] [busy=0] [select=worker] [time_of_day]
## time_of_day: 0..1 fraction of the day (0.3 noon, 0.58 dusk, 0.8 night); default: the game clock.
## focus_dx/dy are cell offsets from the map centre. busy=1 sends workers to
## the gold mine and the nearest trees before fast-forwarding. select:
## worker | soldiers | all | hall | none — what is selected for the shot;
## camp:<data name> (e.g. camp:mountain_camp) — a scout squad reveals that
## creep camp, the camera looks at it and its first creature is selected;
## heroes | altar — an altar beside the hall, both heroes (levels 4 and 3,
## abilities learned) and the knight or the altar selected (stage Э4);
## diplomacy — two gifts sent and the diplomacy window open (7.3);
## events — a raid warning and the refugees' question (7.4);
## siege — your swordsmen storm the rival's Town Hall (its health shown);
## victory — the rival's Town Hall has fallen, the end screen is up;
## menu — the game menu (F10) with a save in slot 1 (a separate folder);
## ashen — the Ashen Order's town revealed, a fire priest selected;
## shop — a Merchant's Stall and a hero carrying items, the hero selected;
## construction — three barracks sites at 10%, 40% and 80% (art stages);
## build_menu — the building list with the info panel over the card;
## controls — the «Управление» window (F1) with every key;
## army — era 3: the castle, a watch tower, archers, riders and a ram;
## story — a new game with «Хроника пепельных корон»: the opening scene and the tracker;
## title / title:new_game / title:settings — the main menu and its pages;
## title:cover — key art for the store page (backdrop and title only).

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://screenshot.png"
	var zoom := int(args[1]) if args.size() > 1 else 2
	var seconds := float(args[2]) if args.size() > 2 else 0.0
	var focus := Vector2i(int(args[3]) if args.size() > 3 else 0, int(args[4]) if args.size() > 4 else 0)
	var busy := args.size() > 5 and args[5] == "1"
	var select: String = args[6] if args.size() > 6 else "worker"
	var time_of_day := float(args[7]) if args.size() > 7 else -1.0

	if select.begins_with("title"):   # the main menu: title, or title:new / title:settings
		GameSettings.path = "user://screenshot_settings.cfg"
		var menu := (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate() as MainMenu
		root.add_child(menu)
		await process_frame
		if select == "title:cover":   # key art: the backdrop and the title, no menu panel or footer
			for c in menu.find_children("*", "PanelContainer", true, false):
				(c as Control).visible = false
			for c in menu.find_children("*", "Label", true, false):
				if not (c as Label).text.begins_with("ASHEN") and not (c as Label).text.begins_with("Пепельные"):
					(c as Control).visible = false
		elif select.contains(":"):
			menu.show_page(StringName(select.get_slice(":", 1)))
		await create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png(out)
		print("saved ", out)
		quit()
		return
	if select == "story":   # a menu game with the chronicle: chapter I's opening scene
		GameSettings.story = true
		GameSettings.story_pending = true
	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	(main.get_node("HUD") as HUD).show_fps = false   # store-ready shots
	await process_frame
	var world: WorldMap = main.get_node("World")
	var camera: RTSCamera = main.get_node("Camera")

	if busy:
		_assign_workers(world)
	if seconds > 0.0:
		Engine.time_scale = 6.0
		await create_timer(seconds, true, false, true).timeout
		Engine.time_scale = 1.0
	var selection := main.get_node("SelectionController") as SelectionController
	var workers := get_nodes_in_group(&"workers")
	match select:
		"worker":
			if not workers.is_empty():
				selection.select(workers[0])
		"soldiers":
			selection.select_units(get_nodes_in_group(&"player_units").filter(func(n: Node) -> bool: return n is Soldier))
		"all":
			selection.select_units(get_nodes_in_group(&"player_units"))
		"hall":
			selection.select(world.get_building_at(world.get_center_cell()))
		"diplomacy":
			var ledger: ResourceLedger = main.get_node("ResourceLedger")
			ledger.add(ResourceType.Type.GOLD, 500)
			var rival: AIController = main.rival
			rival.receive_gift(ResourceType.Type.GOLD, 100, ledger)
			rival._last_gift = -INF
			rival.receive_gift(ResourceType.Type.WOOD, 100, ledger)
			(main.get_node("HUD") as HUD).toggle_diplomacy()
		"events":
			var events: WorldEvents = main.events
			events.elapsed = 1000.0
			events.start_event(&"raid")
			events.start_event(&"refugees")
		"shop":
			var ledger: ResourceLedger = main.get_node("ResourceLedger")
			ledger.add(ResourceType.Type.GOLD, 2000)
			var hall := world.get_building_at(world.get_center_cell())
			var data: BuildingData = load("res://data/buildings/merchant_stall.tres")
			var spot := Vector2i(-1, -1)
			for r in range(4, 12):
				for dx in range(-r, r + 1):
					var c := world.get_center_cell() + Vector2i(dx, r)
					if spot.x < 0 and world.can_place(data, c):
						spot = c
			var shop := world.place_building(load("res://scenes/buildings/merchant_stall.tscn"), spot, ledger)
			var hero := world.spawn_unit(preload("res://scenes/heroes/ash_knight.tscn"), world.free_cell_near(shop), Unit.PLAYER_TEAM) as Hero
			for item in ["sword_steel", "shield_guard", "potion_health", "scroll_home"]:
				shop.buy(load("res://data/items/%s.tres" % item))
			focus = shop.center_cell - world.get_center_cell()
			selection.select(hero)
		"army":   # era 3: the castle, a watch tower, archers, riders and a ram
			var p: Progression = world.get_progression(Unit.PLAYER_TEAM)
			p.era = 3
			p.changed.emit(p)
			var ledger: ResourceLedger = main.get_node("ResourceLedger")
			var tdata: BuildingData = load("res://data/buildings/watch_tower.tres")
			for r in range(3, 10):
				var c := world.get_center_cell() + Vector2i(3, r)
				if world.can_place(tdata, c):
					world.place_building(load("res://scenes/buildings/watch_tower.tscn"), c, ledger)
					break
			var kinds := ["archer", "archer", "rider", "rider", "ram"]
			var cells := world.nav.walkable_cells_around(world.get_center_cell() + Vector2i(-1, 4), kinds.size())
			for i in kinds.size():
				(world.spawn_unit(load("res://scenes/units/%s.tscn" % kinds[i]), cells[i], Unit.PLAYER_TEAM) as Soldier).command_hold()
			focus = Vector2i(0, 2)
		"controls":   # the «Управление» window (F1)
			(main.get_node("HUD") as HUD).toggle_controls()
		"build_menu":   # a worker's building list, the barracks button hovered
			if not workers.is_empty():
				selection.select(workers[0])
			var hud := main.get_node("HUD") as HUD
			hud._open_build_list()
			hud.get_build_button(2).mouse_entered.emit()
		"construction":   # three barracks sites: foundation, framework, walls rising
			var ledger: ResourceLedger = main.get_node("ResourceLedger")
			var scene: PackedScene = load("res://scenes/buildings/barracks.tscn")
			var data: BuildingData = load("res://data/buildings/barracks.tres")
			var sites: Array[Building] = []
			for r in range(4, 14):
				for dx in range(-r, r + 1):
					var c := world.get_center_cell() + Vector2i(dx, r)
					if sites.size() < 3 and world.can_place(data, c):
						sites.append(world.place_building(scene, c, ledger, false))
			for i in sites.size():
				sites[i].add_build_progress(data.build_time * [0.1, 0.4, 0.8][i])
			if not sites.is_empty():
				focus = sites[1].center_cell - world.get_center_cell()
				selection.select(sites[1])
		"ashen":
			var ashen: AIController = main.rivals[1]
			for c in world.nav.walkable_cells_around(world.nav.nearest_walkable(ashen.hall.center_cell + Vector2i(4, 5), 3), 2):
				(world.spawn_unit(preload("res://scenes/units/swordsman.tscn"), c, Unit.PLAYER_TEAM) as Soldier).command_hold()
			world.place_building(preload("res://scenes/buildings/fire_sanctum.tscn"), ashen._find_spot(preload("res://data/buildings/fire_sanctum.tres")), ashen.ledger, true, 3)
			world.place_building(preload("res://scenes/buildings/ashen_cell.tscn"), ashen._find_spot(preload("res://data/buildings/ashen_cell.tres")), ashen.ledger, true, 3)
			world.spawn_unit(preload("res://scenes/heroes/ashen_prophet.tscn"), world.free_cell_near(ashen.hall), 3)
			main.diplomacy.set_stance(3, Diplomacy.Stance.TRUCE)
			world.fog.update_now()
			await process_frame
			focus = ashen.hall.center_cell - world.get_center_cell() + Vector2i(1, 2)
			selection.select(ashen.get_army()[0])
		"menu":
			SaveGame.dir = "user://screenshot_saves"
			main.save_game("slot_1")
			var broken := FileAccess.open(SaveGame.path_of("slot_3"), FileAccess.WRITE)
			broken.store_string("{broken")
			broken.close()
			(main.get_node("HUD") as HUD).toggle_menu()
		"siege", "victory":
			var rival: AIController = main.rival
			for c in world.nav.walkable_cells_around(world.free_cell_near(rival.hall), 6):
				var s := world.spawn_unit(preload("res://scenes/units/swordsman.tscn"), c, Unit.PLAYER_TEAM) as Soldier
				s.command_attack_building(rival.hall)
			rival.hall.take_damage(700)
			world.fog.update_now()
			await process_frame
			focus = rival.hall.center_cell - world.get_center_cell() + Vector2i(1, 1)
			selection.select(rival.hall)
			if select == "victory":
				rival.hall.take_damage(100000)
		"heroes", "altar":
			var shown := await _spawn_heroes(main, world)
			focus = world.world_to_cell(shown[0].global_position) - world.get_center_cell() + Vector2i(0, 2)
			selection.select(shown[1] if select == "heroes" else shown[0])
		_:
			if select.begins_with("camp:"):
				for camp in world.get_camps():
					if camp.data.resource_path.get_file().get_basename() == select.substr(5):
						var cells := world.nav.walkable_cells_around(world.nav.nearest_walkable(camp.cell + Vector2i(2, 5), 3), 3)
						for c in cells:
							(world.spawn_unit(preload("res://scenes/units/swordsman.tscn"), c, Unit.PLAYER_TEAM) as Soldier).command_hold()
						world.fog.update_now()
						await process_frame
						focus = camp.cell - world.get_center_cell() + Vector2i(1, 1)
						selection.select(camp.get_alive()[0])
	camera.global_position = camera.clamp_to_bounds(world.cell_to_world(world.get_center_cell() + focus))
	camera.step_zoom(zoom - roundi(camera.get_target_zoom()), Vector2(640, 360))
	if time_of_day >= 0.0 and main.atmosphere:
		main.atmosphere.forced_time_of_day = time_of_day
	await create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()


## [altar, knight, seer] next to the Town Hall, the heroes levelled up.
func _spawn_heroes(main: Node, world: WorldMap) -> Array:
	var ledger: ResourceLedger = main.get_node("ResourceLedger")
	var data: BuildingData = load("res://data/buildings/altar.tres")
	var spot := Vector2i(-1, -1)
	for r in range(4, 14):
		for dx in range(-r, r + 1):
			var c := world.get_center_cell() + Vector2i(dx, r)
			if spot.x < 0 and world.can_place(data, c):
				spot = c
	var altar := world.place_building(load("res://scenes/buildings/altar.tscn"), spot, ledger)
	var heroes := []
	for entry in [["res://scenes/heroes/ash_knight.tscn", 900, [0, 1, 2, 0]], ["res://scenes/heroes/dawn_seer.tscn", 500, [0, 1, 2]]]:
		var hero := world.spawn_unit(load(entry[0]), world.free_cell_near(altar), Unit.PLAYER_TEAM) as Hero
		hero.add_experience(entry[1])
		for i: int in entry[2]:
			hero.learn(hero.get_abilities()[i])
		heroes.append(hero)
	world.fog.update_now()
	await process_frame
	return [altar] + heroes


func _assign_workers(world: WorldMap) -> void:
	var workers := get_nodes_in_group(&"workers")
	for i in workers.size():
		var w := workers[i] as Worker
		if i < 2:
			var mines := world.find_gold_mines_near(w.get_cell(), 20)
			if not mines.is_empty():
				w.command_gather(mines[0])
		else:
			var trees := world.find_resources_near(ResourceType.Type.WOOD, w.get_cell(), 14)
			if trees.size() > i:
				w.command_gather(trees[i])
