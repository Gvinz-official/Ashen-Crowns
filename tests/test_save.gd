extends SceneTree
## GDD 16: saving and loading. A game is changed in many ways, saved to a
## slot, loaded into a fresh scene and compared piece by piece; broken,
## foreign and old files are refused; the menu shows the slots.
##   godot --headless --path . --script res://tests/test_save.gd

const G := ResourceType.Type.GOLD
const W := ResourceType.Type.WOOD
const ALTAR_SCENE := preload("res://scenes/buildings/altar.tscn")
const BARRACKS_SCENE := preload("res://scenes/buildings/barracks.tscn")
const BARRACKS := preload("res://data/buildings/barracks.tres")
const ACADEMY_SCENE := preload("res://scenes/buildings/academy.tscn")
const KNIGHT_SCENE := preload("res://scenes/heroes/ash_knight.tscn")
const SEER_SCENE := preload("res://scenes/heroes/dawn_seer.tscn")
const SWORD_SCENE := preload("res://scenes/units/swordsman.tscn")
const AXES := preload("res://data/progression/techs/axes.tres")

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("  PASS  " if condition else "  FAIL  ") + label)
	if not condition:
		_failures += 1


func _wait(seconds: float) -> void:
	await create_timer(seconds, true, false, false).timeout


func _spot(world: WorldMap, data: BuildingData, near: Vector2i) -> Vector2i:
	for r in range(3, 16):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := near + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == r and world.can_place(data, c):
					return c
	return Vector2i(-1, -1)


func _new_main(data: Dictionary = {}) -> Node:
	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	main.spawn_events = false
	main.load_data = data
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	root.add_child(main)
	await process_frame
	await process_frame
	return main


## Facts compared before saving and after loading.
func _facts(main: Node) -> Dictionary:
	var world: WorldMap = main.get_node("World")
	var ledger: ResourceLedger = main.get_node("ResourceLedger")
	var f := {}
	f["gold"] = ledger.get_amount(G)
	f["wood"] = ledger.get_amount(W)
	f["buildings"] = world.get_buildings().map(func(b: Building) -> String:
		return "%s@%s t%d %s hp%d q%d r%s" % [b.data.display_name, b.center_cell, b.team, "done" if b.is_constructed else "site%.0f" % b.build_progress,
			b.health, b.queue.size(), b.research.display_name if b.research else "-"])
	f["buildings"].sort()
	var units: Array = []
	for n in get_nodes_in_group(&"units"):
		var u := n as Unit
		units.append("%s t%d hp%d" % [u.data.display_name, u.team, u.health])
	units.sort()
	f["units"] = units
	var heroes: Array = []
	for h in world.get_heroes(Unit.PLAYER_TEAM):
		var abilities: Array = h.ability_levels.keys().map(func(a: AbilityData) -> String: return "%s%d" % [a.display_name, h.ability_levels[a]])
		abilities.sort()
		var items: Array = h.inventory.map(func(it: Variant) -> String: return (it as ItemData).display_name if it else "-")
		heroes.append("%s %s L%d xp%d sp%d mana%d dead%s items %s %s" % [h.data.display_name, h.proper_name, h.level, h.experience,
			h.skill_points, roundi(h.mana), h.is_dead, ",".join(items), ",".join(abilities)])
	heroes.sort()
	f["heroes"] = heroes
	f["mines"] = world.get_gold_mines().map(func(m: GoldMine) -> String: return "%s:%d" % [m.center_cell, m.amount])
	f["mines"].sort()
	f["pois"] = world.get_pois().filter(func(p: PointOfInterest) -> bool: return p.is_discovered).map(func(p: PointOfInterest) -> String: return p.id)
	var explored := 0
	for y in world.map_data.size.y:
		for x in world.map_data.size.x:
			if world.fog.is_explored(Vector2i(x, y)):
				explored += 1
	f["explored"] = explored
	f["era"] = main.progression.era
	f["researched"] = main.progression.researched.keys().map(func(t: TechData) -> String: return t.display_name)
	f["camps"] = world.get_camps().map(func(c: CreepCamp) -> String: return "%s %s alive%d" % [c.data.display_name, c.is_cleared, c.get_alive().size()])
	f["camps"].sort()
	var d: Diplomacy = main.diplomacy
	f["stance"] = d.get_stance(Unit.PLAYER_TEAM, 2)
	f["relation"] = roundi(d.get_relation(2))
	f["events"] = main.events.active.map(func(e: Dictionary) -> String: return "%s %s" % [e["id"], e["phase"]])
	f["stats"] = main.match_rules.stats.duplicate()
	f["ai"] = main.rivals.map(func(ai: AIController) -> String: return "%s %d %d %d %s" % [ai.profile.faction_name, ai.state,
		ai.waves_sent, ai.ledger.get_amount(G), ai.home_mine.center_cell])
	return f


func _run() -> void:
	print("Save and load tests (GDD 16)")
	SaveGame.dir = "user://test_saves"   # the player's real saves are never touched
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SaveGame.dir))
	var main := await _new_main()
	var world: WorldMap = main.get_node("World")
	var ledger: ResourceLedger = main.get_node("ResourceLedger")
	var hall := world.get_building_at(world.get_center_cell())
	ledger.add(G, 2345)
	ledger.add(W, 678)

	# --- A game that changed in many ways ---------------------------------------------------------
	var site := world.start_construction(BARRACKS_SCENE, BARRACKS, _spot(world, BARRACKS, hall.center_cell), ledger)
	site.add_build_progress(10.0)
	var altar := world.place_building(ALTAR_SCENE, _spot(world, load("res://data/buildings/altar.tres"), hall.center_cell), ledger)
	altar.set_rally_point(altar.global_position + Vector2(40, 20))
	var academy := world.place_building(ACADEMY_SCENE, _spot(world, load("res://data/buildings/academy.tres"), hall.center_cell), ledger)
	academy.start_research(AXES)
	academy.research_progress = 5.0
	hall.take_damage(305)
	hall.enqueue(load("res://scenes/units/worker.tscn"))
	var knight := world.spawn_unit(KNIGHT_SCENE, world.free_cell_near(altar), Unit.PLAYER_TEAM) as Hero
	knight.add_experience(600)
	knight.learn(knight.get_abilities()[0])
	knight.learn(knight.get_abilities()[1])
	knight.mana = 77.0
	knight.add_item(load("res://data/items/sword_steel.tres"))
	knight.add_item(load("res://data/items/potion_health.tres"))
	var seer := world.spawn_unit(SEER_SCENE, world.free_cell_near(altar), Unit.PLAYER_TEAM) as Hero
	seer.take_damage(100000)
	var worker: Worker = get_nodes_in_group(&"workers")[0]
	var tree := world.find_resources_near(W, worker.get_cell(), 20)[0]
	worker.command_gather(tree)
	worker.carried_type = W
	worker.carried_amount = 4
	var stump := world.find_resources_near(W, worker.get_cell(), 20)[1]
	stump.harvest(stump.amount)
	var stump_cell := stump.cell
	var ruins_cell := world.get_poi(&"ancient_ruins").cell
	var home_mine := world.find_gold_mines_near(hall.center_cell, 12)[0]
	home_mine.amount -= 1234
	world.get_poi(&"ancient_ruins").discover(null)
	var sword := world.spawn_unit(SWORD_SCENE, world.free_cell_near(hall) + Vector2i(2, 0), Unit.PLAYER_TEAM) as Soldier
	sword.take_damage(30)
	var plains: CreepCamp = null
	for c in world.get_camps():
		if c.data.resource_path.ends_with("plains_camp.tres"):
			plains = c
	plains.get_alive()[0].take_damage(100000)
	var d: Diplomacy = main.diplomacy
	d.change_relation(2, 30.0, "тест")
	main.rival._sign_truce("")
	main.rival.waves_sent = 3
	main.events.elapsed = 1000.0
	main.events.start_event(&"village_wolves")
	main.match_rules.stats["units_lost"] = 4
	(main.get_node("HUD") as HUD).game_time = 754.0
	await _wait(0.3)
	paused = true   # fights go on otherwise: compare a frozen world
	var before := _facts(main)
	_check(before["heroes"].size() == 2 and before["camps"].size() >= 5, "(the game is set up: %d buildings, %d units)" % [before["buildings"].size(), before["units"].size()])

	# --- Saving --------------------------------------------------------------------------------------
	var error: String = main.save_game("slot_1")
	_check(error == "" and FileAccess.file_exists(SaveGame.path_of("slot_1")), "the game is saved to slot 1")
	var read := SaveGame.read_slot("slot_1")
	_check(read["ok"] and int(read["data"]["version"]) == SaveGame.VERSION, "the file has a format version (%d)" % SaveGame.VERSION)
	_check(SaveGame.describe_slot("slot_1").begins_with("12:34 · Поселенцы · "), "the menu line shows game time and era (%s)" % SaveGame.describe_slot("slot_1"))
	var ids: Array = read["data"]["state"]["units"].map(func(u: Dictionary) -> String: return u["id"])
	_check(ids.size() == before["units"].size() + 1, "every unit has an id in the file, the fallen hero too")
	_check(read["data"]["state"]["rivals"].size() == 2, "both rival factions are in the file")

	# --- Loading into a fresh scene ---------------------------------------------------------------------
	main.queue_free()
	await process_frame
	await process_frame
	var loaded := await _new_main(read["data"])
	var after := _facts(loaded)
	for key: String in before:
		_check(str(before[key]) == str(after[key]), "restored: %s" % key + ("" if str(before[key]) == str(after[key])
			else "\n        before %s\n        after  %s" % [str(before[key]), str(after[key])]))
	paused = false
	await _wait(0.3)
	var w2: WorldMap = loaded.get_node("World")
	var stump2: ResourceNode = w2._props_by_cell.get(stump_cell)
	_check(stump2 != null and stump2.is_depleted() and w2.nav.is_walkable(stump_cell), "a felled tree stays a walkable stump")
	var worker2: Worker = null
	for n in get_nodes_in_group(&"workers"):
		if (n as Worker).carried_amount == 4:
			worker2 = n
	_check(worker2 != null and worker2._task_active and worker2.phase != Worker.Phase.IDLE, "the worker keeps its load and goes back to its tree")
	var altar2: Building = null
	var academy2: Building = null
	for b in w2.get_buildings():
		if b.data.revives_heroes:
			altar2 = b
		if b.research != null:
			academy2 = b
	_check(altar2 != null and altar2.has_rally_point and altar2.get_fallen_heroes().size() == 1, "the altar keeps its rally point and can revive the fallen seer")
	_check(academy2 != null and academy2.research_progress >= 5.0 and academy2.research_progress < 7.0 and loaded.progression.in_progress.has(AXES),
		"the research goes on from where it stopped")
	_check(loaded.rival != null and loaded.rival.get_stance() == Diplomacy.Stance.TRUCE and is_instance_valid(loaded.rival.hall),
		"the rival takes over its town, in a truce")
	_check(loaded.events.active.size() == 1 and (loaded.events.active[0]["camp"] as CreepCamp) != null, "the village's request goes on with its wolves")
	var clock := (loaded.get_node("HUD") as HUD).game_time
	_check(clock >= 754.0 and clock < 758.0, "the game clock continues from 12:34 (%.1f)" % clock)
	_check(w2.get_poi(&"ancient_ruins").is_discovered and w2.get_poi(&"ancient_ruins").cell == ruins_cell, "discovered places stay discovered")
	_check(_messages_contains(loaded, "Игра загружена"), "the player is told the game was loaded")

	# --- Broken, foreign and old files -------------------------------------------------------------------
	var f := FileAccess.open(SaveGame.path_of("slot_2"), FileAccess.WRITE)
	f.store_string("{this is not json")
	f.close()
	_check(not SaveGame.read_slot("slot_2")["ok"] and SaveGame.read_slot("slot_2")["error"] == "Файл повреждён", "a broken file is refused: «Файл повреждён»")
	var old: Dictionary = read["data"].duplicate()
	old["version"] = 0
	f = FileAccess.open(SaveGame.path_of("slot_3"), FileAccess.WRITE)
	f.store_string(JSON.stringify(old))
	f.close()
	_check(SaveGame.read_slot("slot_3")["error"].begins_with("Несовместимая версия"), "an old version is refused with a reason")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path_of("quick")))
	_check(SaveGame.read_slot("quick")["error"] == "Пусто", "an empty slot says so")
	var hud: HUD = loaded.get_node("HUD")
	hud.toggle_menu()
	await process_frame
	_check(hud.is_menu_open() and not (hud.get_menu_row("slot_1")[2] as Button).disabled and (hud.get_menu_row("slot_2")[2] as Button).disabled,
		"the menu (F10): slot 1 can be loaded, the broken slot 2 cannot")
	var r := SaveGame.load_slot(self, "slot_2")
	_check(r == "Файл повреждён", "loading a broken slot changes nothing and explains why")
	hud.toggle_menu()
	for slot in SaveGame.SLOTS:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path_of(slot)))
	_finish()


var _seen: Array[String] = []


func _messages_contains(main: Node, text: String) -> bool:
	var hud: HUD = main.get_node("HUD")
	return hud._toast.text.contains(text) or _seen.has(text)


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
