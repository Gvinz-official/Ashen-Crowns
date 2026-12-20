extends SceneTree
## Automated Milestone 5 checks: regions/biomes, resource zones (iron,
## fertile plains), fog of war, hidden enemies, points of interest,
## minimap, chunks, fog performance.
##   godot --headless --path . --script res://tests/test_milestone5.gd

const TIME_SCALE := 8.0
const T := TerrainTypes.Type
const R := Regions.Region

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _ledger: ResourceLedger
var _selection: SelectionController
var _camera: RTSCamera
var _hud: HUD
var _population: PopulationManager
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


## Minimap pixels are 8-bit: compare colours with a small tolerance.
func _is_unknown(c: Color) -> bool:
	var u := Minimap.UNKNOWN_COLOR
	return absf(c.r - u.r) < 0.01 and absf(c.g - u.g) < 0.01 and absf(c.b - u.b) < 0.01


func _poi(id_name: String) -> PointOfInterest:
	for p in _world.get_pois():
		if p.display_name == id_name:
			return p
	return null


func _run() -> void:
	print("Milestone 5 tests")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_rival = false   # this suite tests other systems; the AI has test_ai.gd
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ledger = _main.get_node("ResourceLedger")
	_selection = _main.get_node("SelectionController")
	_camera = _main.get_node("Camera")
	_hud = _main.get_node("HUD")
	_population = _main.get_node("PopulationManager")
	_population.settings.food_per_person_per_minute = 0.0
	_population.settings.growth_interval = 1.0e9
	Engine.time_scale = TIME_SCALE
	var data := _world.map_data

	# --- Regions and biomes ---------------------------------------------------------
	_check(data.size == Vector2i(96, 96), "the world is 96x96 cells")
	var region_cells := {}
	var terrain_in := {}
	for y in data.size.y:
		for x in data.size.x:
			var c := Vector2i(x, y)
			var r := data.get_region(c)
			region_cells[r] = region_cells.get(r, 0) + 1
			var key := Vector2i(r, data.get_terrain(c))
			terrain_in[key] = terrain_in.get(key, 0) + 1
	_check(region_cells.size() == 5 and region_cells.values().all(func(n: int) -> bool: return n > 600),
		"all 5 regions of Asterion are present %s" % str(region_cells.values()))
	var share := func(r: int, t: int) -> float: return float(terrain_in.get(Vector2i(r, t), 0)) / region_cells[r]
	_check(share.call(R.IRON_MOUNTAINS, T.ROCKY) > 0.5, "Iron Mountains are mostly rocky ground")
	_check(share.call(R.ASHEN_LANDS, T.ASH) > 0.5, "Ashen Lands are mostly ash")
	_check(share.call(R.GOLDEN_PLAINS, T.PLAINS) > 0.5, "Golden Plains are mostly plains")
	_check(share.call(R.WESTERN_COAST, T.WATER) > 0.15, "Western Coast has the sea")
	_check(data.get_region(_world.get_center_cell()) == R.GREENWOOD, "the settlement stands in the Greenwood")
	_check(data.chunk_count() == Vector2i(6, 6), "the map is split into 6x6 chunks of 16x16")

	# --- Points of interest, reachability ---------------------------------------
	_check(_world.get_pois().size() == 3, "3 points of interest (ruins, mine, village)")
	var hall := _world.get_building_at(_world.get_center_cell())
	var start := _world.get_cells_around(hall, _world.get_center_cell())[0]
	var all_reachable := true
	for p in _world.get_pois():
		var region := data.get_region(p.cell)
		var cells: Array[Vector2i] = []
		for o in p.blocked_cells:
			cells.append(p.cell + o)
		var path := _world.nav.find_path_to_adjacent(start, cells)
		if path.is_empty():
			all_reachable = false
			print("    unreachable: %s in %s" % [p.display_name, Regions.NAMES[region]])
	_check(all_reachable, "every point of interest can be reached from the Town Hall")
	_check(_world.get_pois().all(func(p: PointOfInterest) -> bool: return not p.is_discovered),
		"points of interest start undiscovered")

	# --- Fog of war at start ------------------------------------------------------
	var fog := _world.fog
	_check(fog.get_state(_world.get_center_cell()) == FogOfWar.State.VISIBLE, "the settlement is visible")
	_check(fog.get_state(Vector2i(2, 2)) == FogOfWar.State.UNKNOWN, "far corners start unexplored")
	var bandits := _units(1, Soldier)
	_check(not bandits.is_empty() and bandits.all(func(b: Unit) -> bool: return not b.visible),
		"bandits in the fog are hidden")
	_check(_world.pick_unit(bandits[0].global_position + Vector2(0, -8)) == null, "hidden enemies cannot be clicked")

	# --- Minimap ----------------------------------------------------------------------
	var minimap := _hud.minimap
	_check(_is_unknown(minimap.get_terrain_color(Vector2i(2, 2))), "minimap: unexplored is dark")
	var c0 := minimap.get_terrain_color(_world.get_center_cell() + Vector2i(0, 3))
	_check(not _is_unknown(c0), "minimap: the settlement area is drawn")
	var round_trip := minimap.minimap_to_cell(minimap.cell_to_minimap(Vector2(30, 70)))
	_check(round_trip.distance_to(Vector2(30, 70)) < 0.01, "minimap coordinates convert both ways")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = minimap.cell_to_minimap(Vector2(70, 40) + Vector2(0.5, 0.5))
	minimap._gui_input(click)
	var up := click.duplicate() as InputEventMouseButton
	up.pressed = false
	minimap._gui_input(up)
	var expect := _camera.clamp_to_bounds(_world.cell_to_world(Vector2i(70, 40)))
	_check(_camera.global_position.distance_to(expect) < 2.0, "LMB on the minimap moves the camera")

	# --- Exploration: vision moves with units; enemies appear ---------------------------
	var soldiers := _units(0, Soldier)
	var squad_dest := bandits[0].global_position
	for s in soldiers:
		(s as Soldier).command_attack_move(squad_dest)
	var seen := await _wait_until(func() -> bool: return bandits.any(func(b) -> bool: return is_instance_valid(b) and b.visible), 60.0)
	_check(seen, "enemies become visible when the squad comes close")
	await _wait_until(func() -> bool: return bandits.all(func(b) -> bool: return not is_instance_valid(b) or b.is_dead), 80.0)

	# --- POI discovery: scout to the ruins --------------------------------------------
	var ruins := _poi("Древние руины")
	var stone_before := _ledger.get_amount(ResourceType.Type.STONE)
	var aether_before := _ledger.get_amount(ResourceType.Type.AETHER)
	var scout := soldiers.filter(func(s) -> bool: return is_instance_valid(s) and not s.is_dead)[0] as Soldier
	_selection.select_units([scout])
	# RMB on the minimap orders a move there.
	var rmb := InputEventMouseButton.new()
	rmb.button_index = MOUSE_BUTTON_RIGHT
	rmb.pressed = true
	rmb.position = minimap.cell_to_minimap(Vector2(ruins.cell) + Vector2(0.5, 2.5))
	minimap._gui_input(rmb)
	await process_frame
	_check(scout.is_moving(), "RMB on the minimap sends the selected unit there")
	var found := await _wait_until(func() -> bool: return ruins.is_discovered, 120.0)
	_check(found, "walking to the ruins discovers them")
	_check(_ledger.get_amount(ResourceType.Type.STONE) == stone_before + 40 and
		_ledger.get_amount(ResourceType.Type.AETHER) == aether_before + 5, "the ruins grant their reward (40 stone, 5 aether)")
	_check(ruins.discover(_ledger) == "" and _ledger.get_amount(ResourceType.Type.STONE) == stone_before + 40,
		"a reward is granted only once")
	var ruins_cell := ruins.cell
	_check(fog.get_state(ruins_cell) == FogOfWar.State.VISIBLE, "cells around the scout are visible")
	scout.command_move(_world.cell_to_world(_world.get_center_cell() + Vector2i(2, 3)))
	await _wait_until(func() -> bool: return not scout.is_moving(), 120.0)
	await _wait(0.5)
	_check(fog.get_state(ruins_cell) == FogOfWar.State.EXPLORED, "after leaving, the area stays explored (dimmed)")
	_check(not _is_unknown(minimap.get_terrain_color(ruins_cell)), "the minimap remembers explored land")

	# --- Iron: mined in the mountains, shown in the HUD ---------------------------------
	var mine := _poi("Заброшенная шахта")
	var workers := _units(0, Worker)
	var miner := workers[0] as Worker
	var deposits := _world.find_resources_near(ResourceType.Type.IRON, mine.cell, 12)
	_check(not deposits.is_empty() and data.get_region(deposits[0].cell) == R.IRON_MOUNTAINS,
		"iron deposits lie in the Iron Mountains (%d near the mine)" % deposits.size())
	var reachable: ResourceNode = null
	for d in deposits:
		if not d.find_work_path(_world.nav, miner.get_cell()).is_empty():
			reachable = d
			break
	_check(reachable != null, "an iron deposit can be reached")
	if reachable:
		# Record every iron income: the delivery (+10) and possibly the
		# mine's discovery reward (+30) on the way.
		var gains: Array[int] = []
		var last := [_ledger.get_amount(ResourceType.Type.IRON)]
		_ledger.amount_changed.connect(func(type: ResourceType.Type, amount: int) -> void:
			if type == ResourceType.Type.IRON:
				gains.append(amount - last[0])
				last[0] = amount)
		miner.command_gather(reachable)
		var iron := await _wait_until(func() -> bool: return gains.has(miner.data.carry_capacity), 300.0)
		_check(iron, "iron is mined and delivered (+%d), incomes: %s" % [miner.data.carry_capacity, str(gains)])
		await _wait(0.4)
		_check(_hud.get_resource_text(ResourceType.Type.IRON) == str(_ledger.get_amount(ResourceType.Type.IRON)), "HUD shows iron")
		_check(mine.is_discovered, "the miner's trip discovered the abandoned mine")

	# --- Fertile plains: farms work faster -------------------------------------------
	var catalog: BuildingCatalog = (_main.get_node("BuildPlacer") as BuildPlacer).catalog
	var farm_i := -1
	for i in catalog.size():
		if catalog.get_data(i).display_name == "Ферма":
			farm_i = i
	var village := _poi("Деревня Тихий Брод")
	var spot := Vector2i(-1, -1)
	for r in range(4, 14):
		for dx in range(-r, r + 1):
			var c := village.cell + Vector2i(dx, r)
			if spot.x < 0 and data.is_inside(c) and data.get_terrain(c) == T.PLAINS and _world.can_place(catalog.get_data(farm_i), c):
				spot = c
	_check(spot.x >= 0, "a free plains spot for a farm exists")
	_ledger.add(ResourceType.Type.WOOD, 100)
	var plains_farm := _world.start_construction(catalog.get_scene(farm_i), catalog.get_data(farm_i), spot, _ledger) as Farm
	plains_farm.add_build_progress(1000.0)
	var home_farm: Farm = null
	for b in _world.get_buildings():
		if b is Farm and b != plains_farm:
			home_farm = b
	_check(plains_farm.is_on_fertile_soil() and not home_farm.is_on_fertile_soil(), "a farm on the plains stands on fertile soil")
	_check(plains_farm.get_gather_interval(1.0) < home_farm.get_gather_interval(1.0),
		"fertile farms produce faster (%.2f s vs %.2f s per food)" % [plains_farm.get_gather_interval(1.0), home_farm.get_gather_interval(1.0)])

	# --- Fog performance --------------------------------------------------------------
	var t0 := Time.get_ticks_usec()
	for i in 20:
		fog.update_now()
	var per_update := (Time.get_ticks_usec() - t0) / 20.0 / 1000.0
	_check(per_update < 4.0, "fog update is cheap (%.2f ms per update, every 0.2 s)" % per_update)
	fog.set_enabled(false)
	_check(fog.is_visible_cell(Vector2i(1, 1)), "debug switch reveals the whole map")
	fog.set_enabled(true)
	_finish()


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
