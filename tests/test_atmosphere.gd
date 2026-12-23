extends SceneTree
## Light and atmosphere (visual only): day/night cycle, building lights,
## construction sites dark, fog never lit, water and wind shaders, ash over
## the Ashen Lands, and the game clock unchanged.
##   godot --headless --path . --script res://tests/test_atmosphere.gd

const HOUSE_SCENE := preload("res://scenes/buildings/house.tscn")
const HOUSE_DATA := preload("res://data/buildings/house.tres")

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("  PASS  " if condition else "  FAIL  ") + label)
	if not condition:
		_failures += 1


func _wait(seconds: float) -> void:
	await create_timer(seconds, true, false, false).timeout


func _lights(node: Node) -> Array:
	var atmo := node.get_node_or_null(^"Atmo")
	return atmo.get_children().filter(func(c: Node) -> bool: return c is PointLight2D) if atmo else []


func _run() -> void:
	print("Atmosphere tests")
	# --- the cycle itself ------------------------------------------------------
	var noon: Array = Atmosphere.sample_day(0.3)
	var night: Array = Atmosphere.sample_day(0.8)
	var dusk: Array = Atmosphere.sample_day(0.58)
	var nc: Color = noon[0]
	var ng: Color = night[0]
	_check(nc.r > 0.95 and nc.g > 0.95 and nc.b > 0.9 and noon[1] == 0.0, "noon: full daylight, no lamps")
	_check(ng.b > ng.r and ng.r < 0.6 and night[1] == 1.0, "night: blue and darker, lamps at full strength")
	_check(ng.r > 0.3 and ng.g > 0.35, "night stays readable (not black)")
	_check((dusk[0] as Color).r > (dusk[0] as Color).b and dusk[1] > 0.0 and dusk[1] < 1.0, "dusk: warm, lamps coming on")
	_check(Atmosphere.sample_day(0.0)[0].is_equal_approx(Atmosphere.sample_day(1.0)[0]), "the cycle loops without a jump")

	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	main.spawn_events = false
	main.spawn_creeps = false
	root.add_child(main)
	await process_frame
	await process_frame
	var world: WorldMap = main.get_node("World")
	var hud: HUD = main.get_node("HUD")
	var camera: RTSCamera = main.get_node("Camera")
	var atmo: Atmosphere = main.atmosphere
	_check(atmo != null and atmo.get_node_or_null(^"DayNight") is CanvasModulate, "the world has a day/night CanvasModulate")
	_check(main.get_children().find(atmo) < main.get_children().find(hud), "the screen grade layer is under the HUD")
	_check(atmo.get_time_of_day() < 0.05, "a new game starts in the morning (%.3f)" % atmo.get_time_of_day())
	hud.game_time = Atmosphere.DAY_LENGTH * 0.8
	await process_frame
	_check(atmo.is_night(), "the game clock drives the cycle: 80% of a day is night")
	hud.game_time = 0.0

	# --- lights -------------------------------------------------------------------
	var hall := world.get_building_at(world.get_center_cell())
	var lights := _lights(hall)
	_check(lights.size() >= 4, "the Town Hall has lights at its windows and lamps (%d)" % lights.size())
	_check(hall.has_node(^"Atmo/Smoke"), "the Town Hall chimney smokes")
	atmo.forced_time_of_day = 0.3
	await process_frame
	await process_frame
	_check(lights.all(func(l: PointLight2D) -> bool: return not l.enabled), "by day the windows are dark")
	atmo.forced_time_of_day = 0.8
	await process_frame
	await process_frame
	_check(lights.all(func(l: PointLight2D) -> bool: return l.enabled and l.energy > 0.5), "at night every window and lamp shines")
	_check(world.fog.light_mask == 0, "lights never brighten the fog of war")
	var mine := world.get_gold_mines()[0]
	_check(_lights(mine).size() == 1, "the gold mine's lantern is lit")

	# A construction site stays dark until it is finished.
	var ledger: ResourceLedger = main.get_node("ResourceLedger")
	ledger.add(ResourceType.Type.GOLD, 1000)
	ledger.add(ResourceType.Type.WOOD, 1000)
	var site: Building = null
	for r in range(4, 16):
		for dx in range(-r, r + 1):
			var c := world.get_center_cell() + Vector2i(dx, r)
			if site == null and world.can_place(HOUSE_DATA, c):
				site = world.place_building(HOUSE_SCENE, c, ledger, false)
	await _wait(0.6)
	_check(site != null and site.has_node(^"Atmo") and not (site.get_node(^"Atmo") as Node2D).visible,
		"a construction site has no lights or smoke yet")
	var finished_house: Building = world.get_buildings().filter(func(b: Building) -> bool:
		return b.data == HOUSE_DATA and b.is_constructed)[0]
	var site_light: PointLight2D = _lights(site)[0]
	var built_light: PointLight2D = _lights(finished_house)[0]
	_check(site_light.position.distance_to(built_light.position) < 0.5,
		"its lights sit where a finished house has them (%s vs %s)" % [site_light.position, built_light.position])
	site.add_build_progress(HOUSE_DATA.build_time)
	await _wait(0.6)
	_check((site.get_node(^"Atmo") as Node2D).visible and _lights(site).all(func(l: PointLight2D) -> bool: return l.enabled),
		"once built, its windows light up")
	atmo.forced_time_of_day = -1.0

	# --- shaders and weather --------------------------------------------------------
	var water := world.get_node(^"Terrain/WaterLayer") as CanvasItem
	_check(water.material is ShaderMaterial, "the water is animated by a shader")
	var swaying := 0
	for node in world.get_node(^"Objects").get_children():
		var sprite := node.get_node_or_null(^"Sprite") as Sprite2D
		if sprite and sprite.material == atmo.get_wind_material():
			swaying += 1
	_check(swaying > 20, "trees and bushes sway in the wind (%d)" % swaying)
	camera.global_position = world.get_center_world()
	await _wait(0.6)
	_check(not atmo.is_ash_falling(), "no ash over Greenwood")
	var ashen_cell := Vector2i(-1, -1)
	for y in world.map_data.size.y:
		for x in world.map_data.size.x:
			if ashen_cell.x < 0 and world.map_data.get_region(Vector2i(x, y)) == Regions.Region.ASHEN_LANDS:
				ashen_cell = Vector2i(x, y) + Vector2i(6, 6)
	camera.global_position = world.cell_to_world(ashen_cell)
	await _wait(0.7)
	_check(atmo.is_ash_falling(), "ash falls over the Ashen Lands")
	_check(atmo.get_ambience_id(Regions.Region.ASHEN_LANDS) == &"amb_ash", "ash wind is heard over the Ashen Lands")
	atmo.forced_time_of_day = 0.8
	await process_frame
	await process_frame
	_check(atmo.get_ambience_id(Regions.Region.GREENWOOD) == &"amb_night", "crickets at night")
	atmo.forced_time_of_day = 0.3
	await process_frame
	await process_frame
	_check(atmo.get_ambience_id(Regions.Region.GREENWOOD) == &"amb_day", "wind and birds by day")
	atmo.forced_time_of_day = -1.0
	var beds := AudioManager.AMBIENCE.values().filter(func(path: String) -> bool: return load(path) is AudioStream)
	_check(beds.size() == 3, "the three ambience loops load")

	# --- combat and spell effects ---------------------------------------------------------
	var fx := world.get_fx_layer()
	var ring := SpellFx.ring(fx, world.get_center_world(), 40.0, Color(1, 0.8, 0.3))
	_check(ring.get_light() != null and ring.get_light().energy > 1.0, "a spell lights its surroundings")
	await _wait(0.4)
	_check(is_instance_valid(ring) and ring.get_light().energy < 1.0, "the spell light fades with the effect")
	var sparks := SpellFx.sparks(fx, world.get_center_world())
	var dust := SpellFx.dust(fx, world.get_center_world())
	_check(sparks.get_light() == null and dust.get_light() == null, "sparks and dust cast no light")
	await _wait(0.8)
	_check(not is_instance_valid(sparks) and not is_instance_valid(dust), "sparks and dust free themselves")
	var before := fx.get_children().filter(func(n: Node) -> bool: return n is SpellFx and n.kind == SpellFx.Kind.DUST).size()
	var victim := world.spawn_unit(preload("res://scenes/units/bandit.tscn"), world.free_cell_near(hall), 1)
	victim.take_damage(10000)
	await process_frame
	var after := fx.get_children().filter(func(n: Node) -> bool: return n is SpellFx and n.kind == SpellFx.Kind.DUST).size()
	_check(after == before + 1, "a fallen unit raises a puff of dust")

	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
