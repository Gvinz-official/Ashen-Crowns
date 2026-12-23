extends SceneTree
## Units pass: archer, rider and ram at the barracks with era gates; the
## archer shoots from range; the ram only batters buildings; the watch tower
## shoots enemies once built; the Town Hall's look follows the era (keep,
## castle), in the Stone Alliance's own style for team 2.
##   godot --headless --path . --script res://tests/test_army.gd

const TIME_SCALE := 4.0
const BARRACKS_SCENE := preload("res://scenes/buildings/barracks.tscn")
const TOWER_SCENE := preload("res://scenes/buildings/watch_tower.tscn")
const TOWER_DATA := preload("res://data/buildings/watch_tower.tres")
const ARCHER := preload("res://scenes/units/archer.tscn")
const RIDER := preload("res://scenes/units/rider.tscn")
const RAM := preload("res://scenes/units/ram.tscn")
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


func _spot(world: WorldMap, data: BuildingData, from: Vector2i) -> Vector2i:
	for r in range(3, 18):
		for dx in range(-r, r + 1):
			var c := from + Vector2i(dx, r)
			if world.can_place(data, c):
				return c
	return Vector2i(-1, -1)


func _run() -> void:
	print("Army tests (units pass)")
	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	main.spawn_events = false
	main.spawn_creeps = false
	main.spawn_rival = false
	root.add_child(main)
	await process_frame
	await process_frame
	var world: WorldMap = main.get_node("World")
	var ledger: ResourceLedger = main.get_node("ResourceLedger")
	ledger.add(ResourceType.Type.GOLD, 5000)
	ledger.add(ResourceType.Type.WOOD, 5000)
	var progression := world.get_progression(Unit.PLAYER_TEAM)
	var hall := world.get_building_at(world.get_center_cell())
	var center := world.get_center_cell()
	# the starting swordsmen would join the fights below: send them away
	for node in main.get_tree().get_nodes_in_group(&"player_units"):
		if node is Soldier and not node is Hero:
			(node as Soldier).die()
	await _wait(1.0)

	# --- barracks and era gates -------------------------------------------------------
	var barracks := world.place_building(BARRACKS_SCENE, _spot(world, barracks_data(), center + Vector2i(-6, 0)), ledger)
	_check(barracks.data.trains.size() == 4, "the barracks train swordsmen, archers, riders and rams")
	_check(barracks.get_train_error(ARCHER) == "", "archers from the start")
	_check(barracks.get_train_error(RIDER) == "Нужна эпоха: Возрождение", "riders need «Возрождение» (%s)" % barracks.get_train_error(RIDER))
	_check(barracks.get_train_error(RAM) == "Нужна эпоха: Железный век", "rams need «Железный век»")
	_check(hall.get_era_look() == 1 and (hall.get_node(^"Sprite") as Sprite2D).texture.resource_path.ends_with("town_hall.png"),
		"era 1: the plain Town Hall")
	progression.era = 2
	progression.changed.emit(progression)
	_check(barracks.get_train_error(RIDER) == "" and barracks.get_train_error(RAM) != "", "in era 2 riders unlock, rams still wait")
	_check((hall.get_node(^"Sprite") as Sprite2D).texture.resource_path.ends_with("town_hall_keep.png"), "era 2: the hall grows a keep")
	progression.era = 3
	progression.changed.emit(progression)
	_check(barracks.get_train_error(RAM) == "", "in era 3 rams unlock")
	_check((hall.get_node(^"Sprite") as Sprite2D).texture.resource_path.ends_with("town_hall_castle.png"), "era 3: a castle")

	Engine.time_scale = TIME_SCALE
	# --- the archer shoots from range ----------------------------------------------------
	var field := world.nav.nearest_walkable(center + Vector2i(8, 8), 4)
	var archer := world.spawn_unit(ARCHER, field, Unit.PLAYER_TEAM) as Soldier
	var bandit := world.spawn_unit(BANDIT, world.nav.nearest_walkable(field + Vector2i(3, 3), 3), 1) as Soldier
	bandit.command_hold()
	archer.command_hold()
	archer.command_attack(bandit)
	var hp := bandit.health
	await _wait(1.2)
	_check(bandit.health < hp and archer.global_position.distance_to(bandit.global_position) > 70.0,
		"the archer hits from %.0f px (health %d -> %d)" % [archer.global_position.distance_to(bandit.global_position), hp, bandit.health])
	bandit.die()
	archer.die()

	# --- the ram only batters buildings --------------------------------------------------
	var ram := world.spawn_unit(RAM, world.nav.nearest_walkable(center + Vector2i(-8, 8), 4), 1) as Soldier
	var victim := world.spawn_unit(BANDIT, world.nav.nearest_walkable(center + Vector2i(-8, 9), 3), Unit.PLAYER_TEAM) as Soldier
	victim.command_hold()
	ram.command_attack(victim)
	_check(ram.target == null, "a ram refuses to attack units")
	var vhp := victim.health
	var house_hp := hall.health
	ram.command_attack_building(hall)
	await _wait(14.0)
	_check(victim.health == vhp or not is_instance_valid(victim), "…and never strikes the soldier next to it")
	_check(hall.health < house_hp, "the ram batters the Town Hall (%d -> %d)" % [house_hp, hall.health])
	ram.die()
	victim.die()

	# --- the watch tower ------------------------------------------------------------------
	var spot := _spot(world, TOWER_DATA, center + Vector2i(5, -6))
	var site := world.start_construction(TOWER_SCENE, TOWER_DATA, spot, ledger) as Tower
	_check(site != null and site is Tower, "a watch tower can be built")
	var raider := world.spawn_unit(BANDIT, world.nav.nearest_walkable(spot + Vector2i(2, 2), 3), 1) as Soldier
	raider.command_hold()
	var rhp := raider.health
	await _wait(1.0)
	_check(raider.health == rhp, "an unfinished tower does not shoot")
	site.add_build_progress(TOWER_DATA.build_time)
	await _wait(2.0)
	_check(raider.health < rhp or raider.is_dead, "a finished tower shoots the bandit (%d -> %d)" % [rhp, raider.health])
	var friend := world.spawn_unit(ARCHER, world.nav.nearest_walkable(spot + Vector2i(-2, 2), 3), Unit.PLAYER_TEAM)
	var fhp := friend.health
	await _wait(1.5)
	_check(friend.health == fhp, "it never shoots its own side")

	# --- the Stone Alliance's hall tiers wear granite -------------------------------------
	var skin := FactionSkins.texture_for(load("res://assets/sprites/buildings/town_hall_castle.png"), 2)
	_check(skin != null and skin.resource_path.ends_with("town_hall_castle_stone.png"), "the Stone Alliance has its own castle")
	_check(FactionSkins.texture_for(load("res://assets/sprites/units/rider_sheet.png"), 2) != null,
		"…and its own riders, archers and rams")

	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)


func barracks_data() -> BuildingData:
	return load("res://data/buildings/barracks.tres")
