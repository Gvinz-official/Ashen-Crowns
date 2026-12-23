extends SceneTree
## Automated Milestone 3 checks (catalog, menu, preview, placement rules,
## occupancy, cost, construction by workers, completion, cancellation).
##   godot --headless --path . --script res://tests/test_milestone3.gd
## Uses Engine.time_scale to fast-forward; exit code 0 = all passed.

const TIME_SCALE := 8.0
const W := ResourceType.Type.WOOD
const G := ResourceType.Type.GOLD

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _ledger: ResourceLedger
var _population: PopulationManager
var _selection: SelectionController
var _placer: BuildPlacer
var _camera: RTSCamera
var _hud: HUD
var _catalog: BuildingCatalog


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


func _workers() -> Array[Worker]:
	var result: Array[Worker] = []
	for n in get_nodes_in_group(&"workers"):
		result.append(n as Worker)
	return result


func _push_click(button: MouseButton, world_pos: Vector2, shift := false) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	ev.shift_pressed = shift
	ev.position = _camera.get_viewport().get_canvas_transform() * world_pos
	root.push_input(ev, true)
	var up := ev.duplicate() as InputEventMouseButton
	up.pressed = false
	root.push_input(up, true)


func _catalog_index(name: String) -> int:
	for i in _catalog.size():
		if _catalog.get_data(i).display_name == name:
			return i
	return -1


## First cell near the map centre where `data` can be placed.
func _find_free_spot(data: BuildingData, start: Vector2i) -> Vector2i:
	for r in range(0, 14):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c := start + Vector2i(dx, dy)
				if _world.can_place(data, c):
					return c
	return Vector2i(-1, -1)


func _cost_ok(before: Dictionary, cost: Dictionary) -> bool:
	for type: int in cost:
		if _ledger.get_amount(type) != before[type] - cost[type]:
			return false
	return true


func _snapshot() -> Dictionary:
	var d := {}
	for type: int in ResourceType.Type.values():
		d[type] = _ledger.get_amount(type)
	return d


func _run() -> void:
	print("Milestone 3 tests")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_events = false   # world events have test_events.gd
	_main.spawn_rival = false   # this suite tests other systems; the AI has test_ai.gd
	_main.spawn_creeps = false   # camps at the expansion mines have test_creeps.gd
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ledger = _main.get_node("ResourceLedger")
	_population = _main.get_node("PopulationManager")
	_selection = _main.get_node("SelectionController")
	_placer = _main.get_node("BuildPlacer")
	_camera = _main.get_node("Camera")
	_hud = _main.get_node("HUD")
	_catalog = _placer.catalog
	Engine.time_scale = TIME_SCALE

	# --- Catalog + menu ----------------------------------------------------------
	_check(_catalog.size() >= 3, "catalog offers the buildings (%d)" % _catalog.size())
	var house_i := _catalog_index("Дом")
	var barracks_i := _catalog_index("Казармы")
	var wh_i := _catalog_index("Склад")
	var house := _catalog.get_data(house_i)
	_check(house_i >= 0 and barracks_i >= 0 and wh_i >= 0, "house, barracks and warehouse are in the catalog")
	_check(house.cost.get(W, 0) == 50 and house.cost.get(G, 0) == 50 and house.build_time > 0.0, "costs and build times come from data")
	_ledger.try_spend({G: _ledger.get_amount(G), W: _ledger.get_amount(W)})
	await _wait(0.4)
	_check(_hud.get_build_button(house_i).disabled, "build button disabled without resources (empty storage)")
	_check(_hud.get_build_button(house_i).tooltip_text.contains("Не хватает"), "disabled button explains why")
	_placer.begin(house_i)
	_check(not _placer.is_active(), "cannot enter placement without resources")

	_ledger.add(W, 300)
	_ledger.add(G, 400)
	await _wait(0.4)
	_check(not _hud.get_build_button(house_i).disabled, "button enabled once affordable")

	# --- Placement rules ----------------------------------------------------------
	var center := _world.get_center_cell()
	_check(_world.get_placement_error(house, center) == "Место занято зданием", "cannot build over a building")
	_check(_world.get_placement_error(house, Vector2i(-3, 5)) == "За пределами карты", "cannot build outside the map")
	var water := Vector2i(-1, -1)
	for y in _world.map_data.size.y:
		for x in _world.map_data.size.x:
			# Interior water cell, so the 2x2 footprint stays inside the map.
			if water.x < 0 and x > 2 and y > 2 and _world.map_data.get_terrain(Vector2i(x, y)) == TerrainTypes.Type.WATER:
				water = Vector2i(x, y)
	_check(_world.get_placement_error(house, water) == "Нельзя строить на воде", "cannot build on water")
	# The nearest tree whose footprint has no other obstacle (building, road
	# edge with units...), so the check isolates the tree rule.
	var tree_error := ""
	for tree in _world.find_resources_near(W, center, 20):
		tree_error = _world.get_placement_error(house, tree.cell)
		if tree_error in ["Мешают деревья или камни", ""]:
			break
	_check(tree_error == "Мешают деревья или камни", "cannot build on trees (%s)" % tree_error)
	# Footprint origin on the worker's cell, extending away from the hall.
	var unit_cell := _workers()[0].get_cell() + Vector2i(1, 1)
	_check(_world.get_placement_error(house, unit_cell) == "Мешают юниты",
		"cannot build on units (%s)" % _world.get_placement_error(house, unit_cell))

	# --- Placement mode via the HUD button and a click ---------------------------
	_hud.get_build_button(house_i).emit_signal(&"pressed")
	await process_frame
	_check(_placer.is_active() and _hud.get_build_button(house_i).button_pressed, "menu button enters placement mode")
	var spot := _find_free_spot(house, center + Vector2i(-6, 4))
	_check(spot.x >= 0, "a free spot exists for a house")
	_placer.update_hover(_world.cell_to_world(spot))
	_check(_placer.get_hover_error() == "", "preview reports the spot as valid")
	_placer.update_hover(_world.cell_to_world(center))
	_check(_placer.get_hover_error() != "", "preview reports an occupied spot as invalid")
	# RMB cancels placement without side effects.
	var before := _snapshot()
	var n_buildings := _world.get_buildings().size()
	_push_click(MOUSE_BUTTON_RIGHT, _world.cell_to_world(spot))
	await process_frame
	_check(not _placer.is_active() and _world.get_buildings().size() == n_buildings and _snapshot() == before,
		"RMB cancels placement, nothing changes")
	# Invalid click: no site, no cost.
	_placer.begin(house_i)
	_push_click(MOUSE_BUTTON_LEFT, _world.cell_to_world(center))
	await process_frame
	_check(_world.get_buildings().size() == n_buildings and _snapshot() == before and _placer.is_active(),
		"click on an invalid spot places nothing and spends nothing")
	# Valid click with a worker selected: site placed, cost spent, worker builds.
	_placer.cancel()
	var builder := _workers()[0]
	_selection.select(builder)
	_placer.begin(house_i)
	_push_click(MOUSE_BUTTON_LEFT, _world.cell_to_world(spot))
	await process_frame
	var site := _world.get_building_at(spot)
	_check(site != null and not site.is_constructed, "valid click places a construction site")
	_check(_cost_ok(before, house.cost), "exactly the cost is spent (%d wood)" % house.cost[W])
	_check(not _placer.is_active(), "placement mode ends after placing")
	for c in site.get_footprint_cells():
		if _world.get_building_at(c) != site or _world.nav.is_walkable(c):
			_check(false, "site occupies and blocks its cells")
			break
	_check(_world.get_placement_error(house, spot) == "Место занято зданием", "occupied cells reject a second building")
	var housing := _population.get_capacity()
	_check(housing == 18, "unfinished house adds no housing yet")
	_check(builder.phase == Worker.Phase.TO_BUILD, "selected worker is sent to build")

	# --- Construction takes time -------------------------------------------------
	var started := await _wait_until(func() -> bool: return builder.phase == Worker.Phase.BUILDING, 30.0)
	_check(started, "builder reaches the site and starts working")
	await _wait(house.build_time * 0.4)
	_check(not site.is_constructed and site.build_progress > 0.0, "construction progresses over time (%.0f%%)" % (site.get_build_ratio() * 100))
	var done := await _wait_until(func() -> bool: return site.is_constructed, house.build_time)
	_check(done, "building is completed by labour")
	await _wait(0.5)
	_check(_population.get_capacity() == housing + house.population_capacity, "finished house adds housing (+%d)" % house.population_capacity)
	_check(builder.phase == Worker.Phase.IDLE, "builder is free after completion")

	# --- Two builders are faster ------------------------------------------------
	var farm_data := _catalog.get_data(barracks_i)
	var farm_spot := _find_free_spot(farm_data, center + Vector2i(-2, 7))
	var farm_site := _world.start_construction(_catalog.get_scene(barracks_i), farm_data, farm_spot, _ledger)
	_check(farm_site != null, "barracks site placed via API")
	var b1 := _workers()[1]
	var b2 := _workers()[2]
	b1.command_build(farm_site)
	b2.command_build(farm_site)
	await _wait_until(func() -> bool: return farm_site.get_builder_count() == 2, 40.0)
	_check(farm_site.get_builder_count() == 2, "two builders work on one site")
	_check(not farm_site.accepts(W) and farm_site.get_train_error(load("res://scenes/units/swordsman.tscn")) != "", "an unfinished barracks cannot train")
	var t0 := Time.get_ticks_msec()
	await _wait_until(func() -> bool: return farm_site.is_constructed, farm_data.build_time)
	var game_seconds := (Time.get_ticks_msec() - t0) / 1000.0 * TIME_SCALE
	_check(farm_site.is_constructed and game_seconds < farm_data.build_time * 0.8,
		"two builders finish faster (%.1f s for %.0f worker-s)" % [game_seconds, farm_data.build_time])
	_check(farm_site.get_train_error(load("res://scenes/units/swordsman.tscn")) == "", "finished barracks can train")

	# --- Cancel: full refund, world restored ------------------------------------
	var wh := _catalog.get_data(wh_i)
	var wh_spot := _find_free_spot(wh, center + Vector2i(5, -3))
	var before_wh := _snapshot()
	var wh_site := _world.start_construction(_catalog.get_scene(wh_i), wh, wh_spot, _ledger)
	_check(wh_site != null and _cost_ok(before_wh, wh.cost), "warehouse site spends gold and wood")
	_check(not wh_site.accepts(W), "an unfinished warehouse takes no wood")
	b1.command_build(wh_site)
	await _wait_until(func() -> bool: return b1.phase == Worker.Phase.BUILDING, 30.0)
	await _wait(2.0)
	_selection.select(wh_site)
	await _wait(0.4)
	_check(_hud._cancel_build_button.visible, "selection panel offers 'cancel construction'")
	_hud._cancel_build_button.emit_signal(&"pressed")
	await process_frame
	await process_frame
	_check(not is_instance_valid(wh_site) or not _world.get_buildings().has(wh_site), "cancelled site is removed")
	_check(_snapshot() == before_wh, "cancel refunds the full cost")
	var freed := true
	for c in WorldMap.footprint_cells(wh, wh_spot):
		if _world.get_building_at(c) != null or not _world.nav.is_walkable(c):
			freed = false
	_check(freed, "cancelled site frees its cells")
	await _wait(0.5)
	_check(b1.phase == Worker.Phase.IDLE, "builder of a cancelled site stops without errors")
	_check(_world.can_place(wh, wh_spot), "the same spot can be built again")

	# --- Unaffordable via API ---------------------------------------------------
	_ledger.try_spend({W: _ledger.get_amount(W), G: _ledger.get_amount(G)})
	var before_poor := _snapshot()
	var none := _world.start_construction(_catalog.get_scene(house_i), house, _find_free_spot(house, center + Vector2i(6, 6)), _ledger)
	_check(none == null and _world.last_error.begins_with("Не хватает") and _snapshot() == before_poor,
		"no resources -> no site and a clear reason")

	# --- Paths re-plan around a new building -------------------------------------
	var walker := _workers()[0]
	var far := _world.nav.nearest_walkable(walker.get_cell() + Vector2i(0, 9), 4)
	walker.command_move(_world.cell_to_world(far))
	await process_frame
	_ledger.add(W, 100)
	_ledger.add(G, 100)
	var mid := walker._path[mini(4, walker._path.size() - 1)]
	var mid_cell := _world.world_to_cell(mid)
	var blocker := _world.start_construction(_catalog.get_scene(house_i), house, mid_cell, _ledger)
	if blocker != null:
		var arrived := await _wait_until(func() -> bool: return not walker.is_moving(), 30.0)
		_check(arrived and _world.nav.is_walkable(walker.get_cell()), "units re-plan around a new site and never stand inside it")
	else:
		print("  SKIP  re-plan check (%s)" % _world.last_error)

	# --- Health of a site grows with the work (frame-sized steps) ------------------
	_ledger.add(W, 500)
	_ledger.add(G, 500)
	var hp_site := _world.start_construction(_catalog.get_scene(house_i), house,
		_find_free_spot(house, center + Vector2i(-7, 7)), _ledger)
	if hp_site != null:
		var max_hp := hp_site.get_max_health()
		_check(hp_site.health == roundi(max_hp * 0.1), "a new site starts at 10%% health (%d / %d)" % [hp_site.health, max_hp])
		var steps := 0
		while not hp_site.add_build_progress(1.0 / 60.0) and steps < 100000:
			steps += 1
			if steps == int(house.build_time * 60.0 / 2.0):
				_check(absi(hp_site.health - roundi(max_hp * 0.55)) <= 2,
					"half built in 1/60 s steps -> ~55%% health (%d / %d)" % [hp_site.health, max_hp])
		_check(hp_site.is_constructed and hp_site.health == max_hp,
			"finished in 1/60 s steps -> full health, not «broken» (%d / %d)" % [hp_site.health, max_hp])
		_ledger.add(W, 500)
		_ledger.add(G, 500)
		var hurt_site := _world.start_construction(_catalog.get_scene(house_i), house,
			_find_free_spot(house, center + Vector2i(7, -7)), _ledger)
		if hurt_site != null:
			hurt_site.add_build_progress(house.build_time * 0.5)
			hurt_site.take_damage(60)
			while not hurt_site.add_build_progress(1.0 / 60.0):
				pass
			_check(hurt_site.health < max_hp and hurt_site.health >= max_hp - 60 - 1,
				"damage taken during construction is kept (%d / %d)" % [hurt_site.health, max_hp])
		else:
			_check(false, "a second site for the damage check (%s)" % _world.last_error)

	_check(_ledger.get_amount(W) >= 0 and _ledger.get_amount(G) >= 0, "no resource went negative")
	_finish()


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
