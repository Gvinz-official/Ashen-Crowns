class_name SaveGame
extends RefCounted
## Saving and loading a game (GDD 16).
##
## A save is one JSON file in user://saves/ (slot_1..slot_3, quick) with a
## format version, a summary for the menu and the full state:
##   world      map seed, props gone, trees and gold left, discovered places, fog
##   buildings  type, owner, place, construction, health, queue, research,
##              revival, rally point
##   units      type, owner, place, health; workers' cargo and task, soldiers'
##              order and target, camp guards' home, heroes' level, experience,
##              abilities, mana, cooldowns and death
##   systems    resources, technologies, camps, the rival AI, diplomacy, world
##              events, match statistics, game time and camera
## Entities are saved with ids local to the file (b3, u17) so references
## (a worker's site, a camp's creatures, the AI's wave) survive; nothing
## depends on the order of nodes in the scene.
##
## Loading rebuilds the map from the seed and restores everything on top of
## it (Main reads SaveGame.pending in its _ready). Not saved: buffs, spells
## in flight, selection and control groups.

## 2: several rival factions (the Ashen Order).
const VERSION := 2
const GAME_ID := "ashen_crowns"
## Folder of the save files (tests point it elsewhere, never at real saves).
static var dir := "user://saves"
const SLOTS: Array[String] = ["slot_1", "slot_2", "slot_3", "quick"]

const GAME_SCENE := "res://scenes/main/main.tscn"

## Set before reloading the main scene: Main restores this state.
static var pending: Dictionary = {}


# --- Files ------------------------------------------------------------------------------

static func path_of(slot: String) -> String:
	return "%s/%s.json" % [dir, slot]


## Writes `main`'s state to `slot`. Returns "" or the error text.
static func save_to_slot(main: Node, slot: String) -> String:
	var data := capture(main)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var tmp := path_of(slot) + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return "Не удалось записать файл (%s)" % error_string(FileAccess.get_open_error())
	file.store_string(JSON.stringify(data))
	file.close()
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path_of(slot)))
	return "" if err == OK else "Не удалось сохранить (%s)" % error_string(err)


## {"ok": true, "data": {...}} or {"ok": false, "error": "..."}.
static func read_slot(slot: String) -> Dictionary:
	if not FileAccess.file_exists(path_of(slot)):
		return {"ok": false, "error": "Пусто"}
	var text := FileAccess.get_file_as_string(path_of(slot))
	var json := JSON.new()
	var parsed: Variant = json.data if json.parse(text) == OK else null
	if not parsed is Dictionary or (parsed as Dictionary).get("game") != GAME_ID:
		return {"ok": false, "error": "Файл повреждён"}
	var data := parsed as Dictionary
	if int(data.get("version", -1)) != VERSION:
		return {"ok": false, "error": "Несовместимая версия (%s, нужна %d)" % [str(data.get("version", "?")), VERSION]}
	if not data.has("state") or not data.has("summary"):
		return {"ok": false, "error": "Файл повреждён"}
	return {"ok": true, "data": data}


## One line for the menu: "00:12:30 · Возрождение · 23.12 18:40", or the error.
static func describe_slot(slot: String) -> String:
	var r := read_slot(slot)
	if not r["ok"]:
		return r["error"]
	var s: Dictionary = r["data"]["summary"]
	var t := int(s.get("game_time", 0))
	return "%d:%02d · %s · %s" % [t / 60, t % 60, s.get("era", ""), s.get("saved_at", "")]


## Loads `slot` by reloading the main scene. Returns "" or the error.
static func load_slot(tree: SceneTree, slot: String) -> String:
	var r := read_slot(slot)
	if not r["ok"]:
		return r["error"]
	var world := tree.current_scene.get_node_or_null(^"World") as WorldMap if tree.current_scene else null
	if world != null and int(r["data"].get("seed", world.map_seed)) != world.map_seed:
		return "Сохранение сделано на другой карте"
	pending = r["data"]
	tree.paused = false
	if world != null:
		tree.reload_current_scene()
	else:
		tree.change_scene_to_file(GAME_SCENE)   # from the main menu
	return ""


# --- Helpers ------------------------------------------------------------------------------

## "23.12 18:40"
static func _now_text() -> String:
	var t := Time.get_datetime_dict_from_system()
	return "%02d.%02d %02d:%02d" % [t.day, t.month, t.hour, t.minute]


static func _v(v: Vector2) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01)]


static func _vi(v: Vector2i) -> Array:
	return [v.x, v.y]


static func _to_v(a: Variant) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


static func _to_vi(a: Variant) -> Vector2i:
	return Vector2i(int(a[0]), int(a[1]))


static func _f(x: float) -> Variant:
	return x if is_finite(x) else null


static func _from_f(x: Variant, fallback: float) -> float:
	return fallback if x == null else float(x)


static func _res(r: Resource) -> String:
	return r.resource_path if r else ""


static func _amounts(ledger: ResourceLedger) -> Dictionary:
	return {"gold": ledger.get_amount(ResourceType.Type.GOLD), "wood": ledger.get_amount(ResourceType.Type.WOOD)}


static func _restore_amounts(ledger: ResourceLedger, d: Dictionary) -> void:
	for pair in [[ResourceType.Type.GOLD, "gold"], [ResourceType.Type.WOOD, "wood"]]:
		var want := int(d.get(pair[1], 0))
		var have := ledger.get_amount(pair[0])
		if want > have:
			ledger.add(pair[0], want - have)
		elif want < have:
			var cost: Dictionary[ResourceType.Type, int] = {}
			cost[pair[0]] = have - want
			ledger.try_spend(cost)


# --- Capture --------------------------------------------------------------------------------

static func capture(main: Node) -> Dictionary:
	var world: WorldMap = main.get_node("World")
	var hud: HUD = main.get_node("HUD")
	var ids := {}   # Node -> id
	var buildings: Array = []
	for b in world.get_buildings():
		ids[b] = "b%d" % buildings.size()
		buildings.append(b)
	var units: Array = []
	for node in main.get_tree().get_nodes_in_group(&"units"):
		if not ids.has(node):
			ids[node] = "u%d" % units.size()
			units.append(node)
	for node in main.get_tree().get_nodes_in_group(&"heroes"):
		if not ids.has(node) and not node.is_queued_for_deletion():
			ids[node] = "u%d" % units.size()
			units.append(node)
	var camps := world.get_camps()
	var state := {
		"world": _capture_world(world),
		"buildings": buildings.map(func(b: Building) -> Dictionary: return _capture_building(b, ids)),
		"units": units.map(func(u: Unit) -> Dictionary: return _capture_unit(u, ids, world)),
		"camps": camps.map(func(c: CreepCamp) -> Dictionary: return _capture_camp(c, ids)),
		"player": {"ledger": _amounts(main.get_node("ResourceLedger")), "hall": ids.get(main._town_hall, ""),
			"progression": _capture_progression(main.progression)},
		"rivals": main.rivals.map(func(ai: AIController) -> Dictionary: return _capture_rival(ai, ids, camps)),
		"diplomacy": _capture_diplomacy(main.diplomacy),
		"events": _capture_events(main.events, ids, camps),
		"match": _capture_match(main.match_rules),
		"hud": {"game_time": hud.game_time},
		"chronicle": main.chronicle.capture() if main.chronicle else {},
		"tutorial": main.tutorial.capture() if main.tutorial else {},
		"difficulty": String(GameSettings.difficulty),
		"camera": {"pos": _v((main.get_node("Camera") as Node2D).global_position),
			"zoom": (main.get_node("Camera") as RTSCamera).get_target_zoom()},
	}
	return {
		"game": GAME_ID, "version": VERSION, "seed": world.map_seed,
		"summary": {"game_time": hud.game_time, "era": Progression.era_name(main.progression.era),
			"saved_at": _now_text()},
		"state": state,
	}


static func _capture_world(world: WorldMap) -> Dictionary:
	var removed: Array = []
	for prop: Dictionary in world.map_data.props:
		if not world._props_by_cell.has(prop.cell):
			removed.append(_vi(prop.cell))
	var trees: Array = []
	for node in world._props_by_cell.values():
		if node is ResourceNode and (node as ResourceNode).amount != (node as ResourceNode).data.amount:
			trees.append([_vi(node.cell), node.amount])
	var mines: Array = []
	for m in world.get_gold_mines():
		mines.append([_vi(m.center_cell), m.amount])
	var pois: Array = []
	for p in world.get_pois():
		if p.is_discovered:
			pois.append(String(p.id))
	return {"removed_props": removed, "trees": trees, "mines": mines, "pois": pois,
		"fog": Marshalls.raw_to_base64(world.fog._state)}


static func _capture_building(b: Building, ids: Dictionary) -> Dictionary:
	return {
		"id": ids[b], "scene": b.scene_file_path, "team": b.team, "center": _vi(b.center_cell),
		"constructed": b.is_constructed, "progress": b.build_progress, "health": b.health,
		"queue": b.queue.map(func(s: PackedScene) -> String: return s.resource_path),
		"train": b.train_progress, "research": _res(b.research), "research_progress": b.research_progress,
		"reviving": ids.get(b.reviving, ""), "revive_progress": b.revive_progress,
		"rally": _v(b.rally_point) if b.has_rally_point else null,
	}


static func _capture_unit(u: Unit, ids: Dictionary, world: WorldMap) -> Dictionary:
	var d := {"id": ids[u], "scene": u.scene_file_path, "team": u.team, "pos": _v(u.global_position),
		"cell": _vi(u.get_cell()), "health": u.health}
	if u is Worker:
		var w := u as Worker
		d["cargo"] = [int(w.carried_type), w.carried_amount]
		if w._site != null and is_instance_valid(w._site) and ids.has(w._site):
			d["task"] = {"build": ids[w._site]}
		elif w._task_active and is_instance_valid(w._target):
			d["task"] = {"mine": _vi((w._target as GoldMine).center_cell)} if w._target is GoldMine \
				else {"tree": _vi((w._target as WorldProp).cell)}
	if u is Soldier:
		var s := u as Soldier
		d["order"] = int(s.order)
		d["leash"] = s.leash_radius
		d["home"] = _v(s.home)
		d["goal"] = _v(s._move_goal if s.order == Soldier.Order.ATTACK_MOVE
			else (s._path[s._path.size() - 1] if not s._path.is_empty() else s.global_position))
		d["target"] = ids.get(s.target, "") if is_instance_valid(s.target) else ""
		d["siege"] = ids.get(s.siege, "") if is_instance_valid(s.siege) else ""
	if u is Hero:
		var h := u as Hero
		var abilities := {}
		var cooldowns := {}
		for a: AbilityData in h.ability_levels:
			abilities[a.resource_path] = h.ability_levels[a]
		for a: AbilityData in h._cooldowns:
			cooldowns[a.resource_path] = h._cooldowns[a]
		d["hero"] = {"level": h.level, "xp": h.experience, "points": h.skill_points, "mana": h.mana,
			"name": h.proper_name, "abilities": abilities, "cooldowns": cooldowns, "dead": h.is_dead,
			"items": h.inventory.map(func(it: Variant) -> String: return (it as ItemData).resource_path if it else "")}
	return d


static func _capture_camp(c: CreepCamp, ids: Dictionary) -> Dictionary:
	var d := {"cell": _vi(c.cell), "cleared": c.is_cleared, "mine": _vi(c.mine.center_cell) if c.mine else null,
		"units": c.units.filter(func(u: Variant) -> bool: return is_instance_valid(u) and ids.has(u)).map(
			func(u: Unit) -> String: return ids[u])}
	if c.data.resource_path != "":
		d["data"] = c.data.resource_path
	else:   # made by a world event
		d["inline"] = {"name": c.data.display_name, "difficulty": c.data.difficulty, "leash": c.data.leash_radius,
			"units": c.data.units.map(func(s: PackedScene) -> String: return s.resource_path)}
	return d


static func _capture_progression(p: Progression) -> Dictionary:
	return {"era": p.era, "researched": p.researched.keys().map(func(t: TechData) -> String: return t.resource_path)}


static func _capture_rival(ai: AIController, ids: Dictionary, camps: Array) -> Dictionary:
	var refused := {}
	for k: StringName in ai._refused:
		refused[String(k)] = ai._refused[k]
	return {
		"profile": ai.profile.resource_path if ai.profile.resource_path != "" else ai.profile.source_path,
		"wave_target": ids.get(ai.wave_target, ""),
		"ledger": _amounts(ai.ledger), "hall": ids.get(ai.hall, ""), "home_mine": _vi(ai.home_mine.center_cell) if ai.home_mine else null,
		"state": int(ai.state), "elapsed": ai.elapsed, "next_attack": ai.next_attack_time, "waves": ai.waves_sent,
		"wave": ai.wave.filter(func(s: Variant) -> bool: return is_instance_valid(s) and ids.has(s)).map(func(s: Unit) -> String: return ids[s]),
		"party": ai.creep_party.filter(func(s: Variant) -> bool: return is_instance_valid(s) and ids.has(s)).map(func(s: Unit) -> String: return ids[s]),
		"creep_camp": camps.find(ai.creep_camp), "camps_cleared": ai.camps_cleared, "defeated": ai.defeated,
		"decisions": ai.decisions, "last_gift": _f(ai._last_gift), "refused": refused, "warned": ai._warned,
		"offer_truce": ai._offer_truce,
	}


static func _capture_diplomacy(d: Diplomacy) -> Dictionary:
	var stances := {}
	for k: Vector2i in d._stances:
		stances["%d:%d" % [k.x, k.y]] = int(d._stances[k])
	var offers := {}
	for t: int in d._offers:
		offers[str(t)] = {"kind": String(d._offers[t]["kind"]), "time": d._offers[t]["time"]}
	var rel := {}
	var since := {}
	var logs := {}
	for t: int in d._relations:
		rel[str(t)] = d._relations[t]
		since[str(t)] = d._since[t]
		logs[str(t)] = d._logs[t]
	return {"stances": stances, "relations": rel, "since": since, "logs": logs, "offers": offers}


static func _capture_events(ev: WorldEvents, ids: Dictionary, camps: Array) -> Dictionary:
	var last := {}
	for k: StringName in ev._last_started:
		last[String(k)] = ev._last_started[k]
	var active: Array = []
	for e in ev.active:
		active.append({"id": String(e["id"]), "phase": String(e["phase"]), "time": _f(e["time"]), "cell": _vi(e["cell"]),
			"count": e.get("count", 0), "text": e["text"], "accept": e.get("accept", ""), "decline": e.get("decline", ""),
			"units": (e["units"] as Array).filter(func(u: Variant) -> bool: return is_instance_valid(u) and ids.has(u)).map(
				func(u: Unit) -> String: return ids[u]),
			"camp": camps.find(e["camp"]) if e["camp"] != null else -1})
	return {"elapsed": ev.elapsed, "next": ev.next_time, "history": ev.history.map(func(s: StringName) -> String: return String(s)),
		"last": last, "active": active, "rng": ev._rng.state}


static func _capture_match(m: MatchRules) -> Dictionary:
	return {"stats": m.stats, "over": m.is_over, "victory": m.victory, "reason": m.reason, "elapsed": m.elapsed,
		"warned": m._warned_levels}


# --- Restore ---------------------------------------------------------------------------------

## Phase 1 (instead of the starting settlement): the world, buildings, units,
## camps and the rival AI. Returns {"units": id -> Unit, "buildings": id -> Building}.
static func restore_world(main: Node, data: Dictionary) -> Dictionary:
	var world: WorldMap = main.get_node("World")
	var st: Dictionary = data["state"]
	var w: Dictionary = st["world"]
	for c in w["removed_props"]:
		world._remove_prop_at(_to_vi(c))
	for t in w["trees"]:
		var node: Node = world._props_by_cell.get(_to_vi(t[0]))
		if node is ResourceNode:
			(node as ResourceNode).amount = int(t[1])
			if int(t[1]) <= 0:
				(node as ResourceNode)._deplete()
	for m in w["mines"]:
		var center := _to_vi(m[0])
		var mine: GoldMine = null
		for gm in world.get_gold_mines():
			if gm.center_cell == center:
				mine = gm
		if mine == null:
			mine = world.place_gold_mine(center, int(m[1]))
		mine.amount = int(m[1])
		if mine.amount <= 0:
			mine._collapse.call_deferred()
	for id in w["pois"]:
		var poi := world.get_poi(StringName(id))
		if poi:
			poi.is_discovered = true
	var fog := Marshalls.base64_to_raw(w["fog"])
	if fog.size() == world.fog._state.size():
		for i in fog.size():
			if fog[i] != 0:   # visible or explored: explored until units see it again
				world.fog._set_state(Vector2i(i % world.fog._size.x, i / world.fog._size.x), FogOfWar.State.EXPLORED, {})
		world.fog._texture.update(world.fog._image)

	var player_ledger: ResourceLedger = main.get_node("ResourceLedger")
	_restore_amounts(player_ledger, st["player"]["ledger"])
	var prog: Progression = main.progression
	prog.era = int(st["player"]["progression"]["era"])
	for path in st["player"]["progression"]["researched"]:
		prog.researched[load(path)] = true
	prog._bonus_cache.clear()

	# Each rival's ledger must exist before its buildings are placed.
	var ledgers := {Unit.PLAYER_TEAM: player_ledger}
	for rd: Dictionary in st["rivals"]:
		var l := ResourceLedger.new()
		l.name = "Ledger"
		ledgers[(load(rd["profile"]) as AIProfile).team] = l
	var buildings := {}
	for bd: Dictionary in st["buildings"]:
		var team := int(bd["team"])
		var ledger: ResourceLedger = ledgers.get(team, player_ledger)
		var b := world.place_building(load(bd["scene"]), _to_vi(bd["center"]), ledger, bool(bd["constructed"]), team)
		if not b.is_constructed:
			b.build_progress = float(bd["progress"])
			b._apply_construction_look()
		b.health = int(bd["health"])
		for path in bd["queue"]:
			b.queue.append(load(path))
		b.train_progress = float(bd["train"])
		if bd["research"] != "":
			b.research = load(bd["research"])
			b.research_progress = float(bd["research_progress"])
			if team == Unit.PLAYER_TEAM:
				prog.mark_started(b.research, b)
		if bd["rally"] != null:
			b.set_rally_point(_to_v(bd["rally"]))
		buildings[bd["id"]] = b
	var units := {}
	for ud: Dictionary in st["units"]:
		var u := world.spawn_unit(load(ud["scene"]), _to_vi(ud["cell"]), int(ud["team"]))
		u.global_position = _to_v(ud["pos"])
		units[ud["id"]] = u
		if ud.has("hero"):
			_restore_hero(u as Hero, ud["hero"])
		u.health = mini(int(ud["health"]), u.get_max_health())
		u._known_max_health = u.get_max_health()
		if u is Soldier:
			(u as Soldier).leash_radius = float(ud["leash"])
			(u as Soldier).home = _to_v(ud["home"])
		if u is Worker:
			(u as Worker).carried_type = int(ud["cargo"][0]) as ResourceType.Type
			(u as Worker).carried_amount = int(ud["cargo"][1])
		if u.team == Unit.PLAYER_TEAM:
			u.notified.connect(main._hud.show_unit_message)
	for bd: Dictionary in st["buildings"]:
		if bd["reviving"] != "" and units.has(bd["reviving"]):
			buildings[bd["id"]].reviving = units[bd["reviving"]]
			buildings[bd["id"]].revive_progress = float(bd["revive_progress"])
	for cd: Dictionary in st["camps"]:
		var cdata: CampData
		if cd.has("data"):
			cdata = load(cd["data"])
		else:
			cdata = CampData.new()
			cdata.display_name = cd["inline"]["name"]
			cdata.difficulty = int(cd["inline"]["difficulty"])
			cdata.leash_radius = float(cd["inline"]["leash"])
			var scenes: Array[PackedScene] = []
			for p in cd["inline"]["units"]:
				scenes.append(load(p))
			cdata.units = scenes
		var mine: GoldMine = null
		if cd["mine"] != null:
			for gm in world.get_gold_mines():
				if gm.center_cell == _to_vi(cd["mine"]):
					mine = gm
		var members: Array[Soldier] = []
		for id in cd["units"]:
			if units.has(id):
				members.append(units[id])
		world.adopt_camp(cdata, _to_vi(cd["cell"]), mine, members, bool(cd["cleared"]))
	main._town_hall = buildings.get(st["player"]["hall"])
	GameSettings.difficulty = StringName(st.get("difficulty", "normal"))
	if not GameSettings.DIFFICULTIES.has(GameSettings.difficulty):
		GameSettings.difficulty = &"normal"
	for rd: Dictionary in st["rivals"]:
		var profile: AIProfile = GameSettings.tune(load(rd["profile"]))
		var ai := AIController.new()
		ai.name = "RivalAI" if main.rivals.is_empty() else "AshenAI"
		ai.process_mode = Node.PROCESS_MODE_PAUSABLE
		main.add_child(ai)
		ai.restore_state(world, profile, main._town_hall, ledgers[profile.team], rd, units, buildings)
		ai.notified.connect(main._hud.show_message)
		main.rivals.append(ai)
	main.rival = main.rivals[0] if not main.rivals.is_empty() else null
	return {"units": units, "buildings": buildings}


static func _restore_hero(h: Hero, d: Dictionary) -> void:
	h.level = int(d["level"])
	h.experience = int(d["xp"])
	h.skill_points = int(d["points"])
	h.proper_name = d["name"]
	for path: String in d["abilities"]:
		h.ability_levels[load(path)] = int(d["abilities"][path])
	for path: String in d["cooldowns"]:
		h._cooldowns[load(path)] = float(d["cooldowns"][path])
	var items: Array = d.get("items", [])
	for i in mini(items.size(), Hero.INVENTORY_SIZE):
		h.inventory[i] = load(items[i]) if items[i] != "" else null
	h.mana = float(d["mana"])
	if bool(d["dead"]):
		h.restore_fallen()


## Phase 2 (after every system exists): orders and tasks that point at other
## entities, diplomacy, events, match, time and camera.
static func restore_systems(main: Node, data: Dictionary, refs: Dictionary) -> void:
	var st: Dictionary = data["state"]
	var world: WorldMap = main.get_node("World")
	var units: Dictionary = refs["units"]
	var buildings: Dictionary = refs["buildings"]
	for ud: Dictionary in st["units"]:
		var u: Unit = units[ud["id"]]
		if u.is_dead:
			continue
		if u is Worker and ud.has("task"):
			var task: Dictionary = ud["task"]
			if task.has("build") and buildings.has(task["build"]):
				(u as Worker).command_build(buildings[task["build"]])
			elif task.has("mine"):
				for gm in world.get_gold_mines():
					if gm.center_cell == _to_vi(task["mine"]) and not gm.is_depleted():
						(u as Worker).command_gather(gm)
			elif task.has("tree"):
				var tree: ResourceNode = world.get_resource_at(_to_vi(task["tree"]))
				if tree != null and not tree.is_depleted():
					(u as Worker).command_gather(tree)
		if u is Soldier:
			var s := u as Soldier
			var order := int(ud["order"]) as Soldier.Order
			if ud["target"] != "" and units.has(ud["target"]) and not (units[ud["target"]] as Unit).is_dead:
				if order == Soldier.Order.ATTACK:
					s.command_attack(units[ud["target"]])
				else:
					s.target = units[ud["target"]]
			elif ud["siege"] != "" and buildings.has(ud["siege"]) and order == Soldier.Order.ATTACK:
				s.command_attack_building(buildings[ud["siege"]])
			match order:
				Soldier.Order.ATTACK_MOVE:
					s.command_attack_move(_to_v(ud["goal"]))
				Soldier.Order.HOLD:
					s.command_hold()
				Soldier.Order.MOVE:
					if _to_v(ud["goal"]).distance_to(s.global_position) > 2.0:
						s.command_move(_to_v(ud["goal"]))
	_restore_diplomacy(main.diplomacy, st["diplomacy"])
	_restore_events(main.events, st["events"], units, world.get_camps())
	var m: MatchRules = main.match_rules
	var md: Dictionary = st["match"]
	for k: String in md["stats"]:
		m.stats[k] = int(md["stats"][k])
	m.is_over = bool(md["over"])
	m.victory = bool(md["victory"])
	m.reason = md["reason"]
	m.elapsed = float(md["elapsed"])
	for x in md["warned"]:
		m._warned_levels.append(float(x))
	var hud: HUD = main.get_node("HUD")
	hud.game_time = float(st["hud"]["game_time"])
	hud.set_era(main.progression.era)
	var cam: RTSCamera = main.get_node("Camera")
	cam.global_position = cam.clamp_to_bounds(_to_v(st["camera"]["pos"]))
	cam.step_zoom(roundi(float(st["camera"]["zoom"]) - cam.get_target_zoom()), cam.get_viewport().get_visible_rect().size / 2.0)
	for node in main.get_tree().get_nodes_in_group(&"units"):
		(node as Unit).refresh_ring()
	world.fog.update_now()


static func _restore_diplomacy(d: Diplomacy, data: Dictionary) -> void:
	for k: String in data["stances"]:
		var parts := k.split(":")
		d._stances[Vector2i(int(parts[0]), int(parts[1]))] = int(data["stances"][k]) as Diplomacy.Stance
	for t: String in data["relations"]:
		d._relations[int(t)] = float(data["relations"][t])
		d._since[int(t)] = float(data["since"][t])
		d._logs[int(t)] = data["logs"][t]
	for t: String in data["offers"]:
		d._offers[int(t)] = {"kind": StringName(data["offers"][t]["kind"]), "time": float(data["offers"][t]["time"])}


static func _restore_events(ev: WorldEvents, data: Dictionary, units: Dictionary, camps: Array[CreepCamp]) -> void:
	ev.elapsed = float(data["elapsed"])
	ev.next_time = float(data["next"])
	ev.history.clear()
	for h in data["history"]:
		ev.history.append(StringName(h))
	for k: String in data["last"]:
		ev._last_started[StringName(k)] = float(data["last"][k])
	ev._rng.state = int(data["rng"])
	for e: Dictionary in data["active"]:
		var id := StringName(e["id"])
		if not WorldEvents.EVENTS.has(id):
			continue
		var made := ev._make(id)
		made["phase"] = StringName(e["phase"])
		made["time"] = _from_f(e["time"], INF)
		made["cell"] = _to_vi(e["cell"])
		made["count"] = int(e["count"])
		made["text"] = e["text"]
		if e["accept"] != "":
			made["accept"] = e["accept"]
			made["decline"] = e["decline"]
		made["units"] = (e["units"] as Array).filter(func(x: String) -> bool: return units.has(x)).map(func(x: String) -> Unit: return units[x])
		var ci := int(e["camp"])
		made["camp"] = camps[ci] if ci >= 0 and ci < camps.size() else null
		ev.active.append(made)
		ev.event_started.emit(made)
		if made["phase"] == &"choice":
			ev.choice_requested.emit(made)
