class_name WorldEvents
extends Node
## World events (GDD 13 / milestone 7.4): random events, local threats,
## requests of neighbours, ancient ruins and regional events.
##
## Fair by design: every threat is announced before it strikes (with a
## place on the minimap and a timer in the event list), nothing is taken
## from the player without warning, a failed request only loses its reward.
##
## A scheduler picks the next event every interval_min..interval_max game
## seconds among the events whose conditions hold, by weight, never the same
## one twice in a row and each with its own cooldown.
##
## Events:
##   raid              bandits gather at the edge of the map and march on the
##                     Town Hall after a warning
##   village_wolves    the village asks to drive off a wolf pack in time
##   ruins_guardians   guardians wake in the discovered Ancient Ruins (once)
##   gold_vein         a mine near the player gains gold
##   ash_storm         a storm slows every unit in the Ashen Lands
##   refugees          refugees ask for shelter (workers, if there is food)
##   alliance_request  a faction not at war with the player asks for wood

signal event_started(event: Dictionary)
signal event_ended(event: Dictionary)
## A question for the player: the HUD shows it with two buttons.
signal choice_requested(event: Dictionary)
signal notified(text: String)

const BANDIT_SCENE := preload("res://scenes/units/bandit.tscn")
const WORKER_SCENE := preload("res://scenes/units/worker.tscn")
const WOLF_SCENE := preload("res://scenes/units/ash_wolf.tscn")
const WARDEN_SCENE := preload("res://scenes/units/stone_warden.tscn")

## id -> [title, kind]; kinds: threat, request, region, good, choice.
const EVENTS := {
	&"raid": ["Набег разбойников", &"threat"],
	&"village_wolves": ["Просьба деревни", &"request"],
	&"ruins_guardians": ["Стражи Древних руин", &"request"],
	&"gold_vein": ["Золотая жила", &"good"],
	&"ash_storm": ["Пепельная буря", &"region"],
	&"refugees": ["Беженцы", &"choice"],
	&"alliance_request": ["Просьба соседей", &"choice"],
}
const KIND_COLORS := {
	&"threat": Color(0.95, 0.42, 0.32), &"request": Color(0.95, 0.82, 0.4), &"region": Color(0.95, 0.6, 0.3),
	&"good": Color(0.55, 0.88, 0.45), &"choice": Color(0.6, 0.78, 1.0),
}

var settings: WorldEventSettings
## Running events (dictionaries, see _make).
var active: Array[Dictionary] = []
## Game seconds since the start and of the next scheduled event.
var elapsed: float = 0.0
var next_time: float = 0.0
var history: Array[StringName] = []
## false: no automatic events (tests start them by hand).
var scheduling: bool = true

var _world: WorldMap
var _ledger: ResourceLedger
var _hall: Building
var _rivals: Array = []    # AIControllers (untyped: avoids a load cycle)
var _rng := RandomNumberGenerator.new()
var _last_started: Dictionary = {}   # id -> elapsed
var _storm_tick: float = 0.0


func setup(world: WorldMap, ledger: ResourceLedger, hall: Building, rivals: Array, event_settings: WorldEventSettings) -> void:
	_world = world
	_ledger = ledger
	_hall = hall
	_rivals = rivals
	settings = event_settings
	_rng.seed = world.map_seed * 7 + 11
	next_time = settings.first_event_time
	world.camp_cleared.connect(_on_camp_cleared)


func _process(delta: float) -> void:
	if _world == null:
		return
	elapsed += delta
	for ev in active.duplicate():
		ev["time"] -= delta
		if ev["id"] == &"ash_storm" and ev["phase"] == &"storm":
			_storm_tick -= delta
			if _storm_tick <= 0.0:
				_storm_tick = 1.0
				_slow_storm_units()
		if ev["id"] == &"raid" and ev["phase"] == &"attack" and _alive(ev).is_empty():
			_end(ev, "Набег отбит! Разбойники больше не вернутся этой дорогой")
			continue
		if ev["time"] <= 0.0:
			_on_timer(ev)
	if scheduling and elapsed >= next_time:
		next_time = elapsed + _rng.randf_range(settings.interval_min, settings.interval_max)
		var id := pick_event()
		if id != &"":
			start_event(id)


# --- Scheduling -------------------------------------------------------------------------

## Why `id` cannot start now, or "".
func get_block_reason(id: StringName) -> String:
	if not EVENTS.has(id):
		return "нет такого события"
	if active.any(func(e: Dictionary) -> bool: return e["id"] == id):
		return "уже идёт"
	if elapsed < settings.min_times.get(id, 0.0):
		return "рано"
	if _last_started.has(id) and elapsed - _last_started[id] < settings.cooldowns.get(id, 0.0):
		return "перерыв"
	match id:
		&"village_wolves":
			if _world.get_poi(&"plains_village") == null:
				return "нет деревни"
		&"ruins_guardians":
			var ruins := _world.get_poi(&"ancient_ruins")
			if ruins == null or not ruins.is_discovered or history.has(id):
				return "руины не открыты или стражи уже были"
		&"gold_vein":
			if _vein_mine() == null:
				return "нет шахты"
		&"refugees", &"alliance_request":
			if active.any(func(e: Dictionary) -> bool: return EVENTS[e["id"]][1] == &"choice"):
				return "уже есть вопрос"
			if id == &"alliance_request" and _peaceful_rivals().is_empty():
				return "все соседи воюют с вами"
	return ""


## Factions standing and not at war with the player (they may ask for help).
func _peaceful_rivals() -> Array:
	var result: Array = []
	for ai: Node in _rivals:
		if is_instance_valid(ai) and not ai.get(&"defeated") and ai.call(&"get_stance") != Diplomacy.Stance.WAR:
			result.append(ai)
	return result


## A cell near any rival's Town Hall.
func _near_rival_town(cell: Vector2i) -> bool:
	for ai: Node in _rivals:
		var hall: Building = ai.get(&"hall") if is_instance_valid(ai) else null
		if is_instance_valid(hall) and Vector2(cell - hall.center_cell).length() < 16.0:
			return true
	return false


## The next event by weight among those that may start (never the last one again).
func pick_event() -> StringName:
	var pool: Array[StringName] = []
	var weights: Array[float] = []
	for id: StringName in EVENTS:
		var w: float = settings.weights.get(id, 1.0)
		if w <= 0.0 or get_block_reason(id) != "" or (not history.is_empty() and history[-1] == id):
			continue
		pool.append(id)
		weights.append(w)
	if pool.is_empty():
		return &""
	return pool[_rng.rand_weighted(PackedFloat32Array(weights))]


## Starts `id` now. Returns false if it cannot (see get_block_reason).
func start_event(id: StringName) -> bool:
	if get_block_reason(id) != "":
		return false
	var ev := _make(id)
	var ok := true
	match id:
		&"raid": ok = _start_raid(ev)
		&"village_wolves": ok = _start_village(ev)
		&"ruins_guardians": ok = _start_ruins(ev)
		&"gold_vein": ok = _start_vein(ev)
		&"ash_storm": ok = _start_storm(ev)
		&"refugees", &"alliance_request": ok = _start_choice(ev)
	if not ok:
		return false
	history.append(id)
	_last_started[id] = elapsed
	event_started.emit(ev)
	return true


func _make(id: StringName) -> Dictionary:
	return {"id": id, "title": EVENTS[id][0], "kind": EVENTS[id][1], "phase": &"", "time": 0.0,
		"cell": Vector2i(-1, -1), "units": [], "camp": null, "text": "", "answered": false}


func _activate(ev: Dictionary, phase: StringName, seconds: float, text: String) -> void:
	ev["phase"] = phase
	ev["time"] = seconds
	ev["text"] = text
	if not active.has(ev):
		active.append(ev)
	notified.emit(text)


func _end(ev: Dictionary, text: String = "") -> void:
	active.erase(ev)
	if text != "":
		notified.emit(text)
	event_ended.emit(ev)


func _alive(ev: Dictionary) -> Array:
	return (ev["units"] as Array).filter(func(u: Variant) -> bool: return is_instance_valid(u) and not (u as Unit).is_dead)


func _on_timer(ev: Dictionary) -> void:
	match [ev["id"], ev["phase"]]:
		[&"raid", &"warning"]:
			_raid_attack(ev)
		[&"raid", &"attack"]:
			for u: Unit in _alive(ev):
				u.queue_free()
			_end(ev, "Разбойники ушли, так и не взяв добычи")
		[&"village_wolves", &"active"]:
			_dismiss_camp(ev)
			_end(ev, "Волки ушли от деревни сами — награды не будет")
		[&"ash_storm", &"warning"]:
			_storm_tick = 0.0
			_activate(ev, &"storm", settings.storm_duration, "Пепельная буря накрыла Пепельные земли: там всё движется медленнее")
		[&"ash_storm", &"storm"]:
			_end(ev, "Пепельная буря утихла")
		[_, &"choice"]:
			answer(ev, false)
		_:
			_end(ev)


# --- Raid --------------------------------------------------------------------------------

func _start_raid(ev: Dictionary) -> bool:
	var spot := _raid_spot()
	if spot == Vector2i(-1, -1):
		return false
	ev["cell"] = spot
	var minutes := elapsed / 60.0
	ev["count"] = mini(settings.raid_base + floori(minutes / settings.raid_growth_minutes), settings.raid_max)
	AudioManager.ui(&"horn")
	_activate(ev, &"warning", settings.raid_warning, "Разведчики видели разбойников: %d идут на ваш город, будут через %d с (место на карте)"
		% [ev["count"], roundi(settings.raid_warning)])
	return true


## A reachable cell raid_distance from the Town Hall, out of sight and away
## from the rival's town.
func _raid_spot() -> Vector2i:
	var start := _world.free_cell_near(_hall)
	var offset := _rng.randf() * TAU
	for i in 12:
		var a := offset + TAU * i / 12.0
		var wanted := _hall.center_cell + Vector2i((Vector2(cos(a), sin(a)) * settings.raid_distance).round())
		var cell := _world.nav.nearest_reachable(start, wanted, 6)
		if cell == Vector2i(-1, -1) or _world.fog.is_visible_cell(cell):
			continue
		if Vector2(cell - _hall.center_cell).length() < settings.raid_distance * 0.7:
			continue
		if _near_rival_town(cell):
			continue
		return cell
	return Vector2i(-1, -1)


func _raid_attack(ev: Dictionary) -> void:
	var units: Array = []
	for c in _world.nav.walkable_cells_around(ev["cell"], ev["count"]):
		var u := _world.spawn_unit(BANDIT_SCENE, c, Unit.NEUTRAL_TEAM) as Soldier
		u.command_attack_move(_hall.global_position)
		units.append(u)
	ev["units"] = units
	AudioManager.ui(&"horn")
	_activate(ev, &"attack", settings.raid_duration, "Разбойники напали! %d идут на вашу ратушу" % units.size())


# --- Camps: the village's wolves, the ruins' guardians ------------------------------------

func _event_camp(name: String, scenes: Array[PackedScene], difficulty: int, cell: Vector2i) -> CreepCamp:
	var data := CampData.new()
	data.display_name = name
	data.units = scenes
	data.difficulty = difficulty
	data.leash_radius = 200.0
	return _world.add_camp(data, cell)


func _start_village(ev: Dictionary) -> bool:
	var village := _world.get_poi(&"plains_village")
	var cell := _world.nav.nearest_reachable(_world.free_cell_near(_hall), village.cell + Vector2i(3, 2), 6)
	if cell == Vector2i(-1, -1):
		return false
	ev["cell"] = cell
	ev["camp"] = _event_camp("Стая у деревни", [WOLF_SCENE, WOLF_SCENE, WOLF_SCENE] as Array[PackedScene], CampData.Difficulty.EASY, cell)
	_activate(ev, &"active", settings.village_time, "%s просит прогнать волков за %d мин. Награда: %s"
		% [village.display_name, roundi(settings.village_time / 60.0), _describe(settings.village_reward)])
	return true


func _start_ruins(ev: Dictionary) -> bool:
	var ruins := _world.get_poi(&"ancient_ruins")
	var cell := _world.nav.nearest_reachable(_world.free_cell_near(_hall), ruins.cell + Vector2i(2, 2), 6)
	if cell == Vector2i(-1, -1):
		return false
	ev["cell"] = cell
	ev["camp"] = _event_camp("Стражи руин", [WARDEN_SCENE, WOLF_SCENE, WOLF_SCENE] as Array[PackedScene], CampData.Difficulty.HARD, cell)
	_activate(ev, &"active", INF, "В Древних руинах пробудились стражи. Победите их — получите реликвию древних: %s"
		% _describe(settings.ruins_reward))
	return true


func _on_camp_cleared(camp: CreepCamp, by_team: int) -> void:
	for ev in active.duplicate():
		if ev["camp"] != camp:
			continue
		var reward: Dictionary = settings.village_reward if ev["id"] == &"village_wolves" else settings.ruins_reward
		if by_team == Unit.PLAYER_TEAM:
			for type: int in reward:
				_ledger.add(type, reward[type])
			_end(ev, ("Деревня благодарит вас: %s" if ev["id"] == &"village_wolves" else "Реликвия древних ваша: %s") % _describe(reward))
		else:
			_end(ev, "Другие опередили вас — награда ушла")


## The pack leaves: its creatures vanish quietly (no bounty, no fight).
func _dismiss_camp(ev: Dictionary) -> void:
	var camp: CreepCamp = ev["camp"]
	if is_instance_valid(camp):
		for u in camp.get_alive():
			u.queue_free()
		camp.is_cleared = true


# --- Gold vein, ash storm ---------------------------------------------------------------------

## The player's richest-in-need mine: the nearest explored one with gold left.
func _vein_mine() -> GoldMine:
	var best: GoldMine = null
	for m in _world.get_gold_mines():
		if m.is_depleted() or not _world.fog.is_explored(m.center_cell):
			continue
		if best == null or Vector2(m.center_cell - _hall.center_cell).length() < Vector2(best.center_cell - _hall.center_cell).length():
			best = m
	return best


func _start_vein(ev: Dictionary) -> bool:
	var mine := _vein_mine()
	mine.amount += settings.vein_gold
	ev["cell"] = mine.center_cell
	ev["mine"] = mine
	_activate(ev, &"done", 20.0, "Обвал открыл в шахте новую жилу: +%d золота в шахте" % settings.vein_gold)
	return true


func _start_storm(ev: Dictionary) -> bool:
	var anchor := (WorldGenerator.ANCHORS[Regions.Region.ASHEN_LANDS] as Vector2) * Vector2(_world.map_data.size)
	ev["cell"] = Vector2i(anchor.round())
	_activate(ev, &"warning", settings.storm_warning, "Над Пепельными землями собирается буря: через %d с там всё замедлится на %d с"
		% [roundi(settings.storm_warning), roundi(settings.storm_duration)])
	return true


func _slow_storm_units() -> void:
	for node in get_tree().get_nodes_in_group(&"units"):
		var u := node as Unit
		if _world.map_data.get_region(u.get_cell()) == Regions.Region.ASHEN_LANDS:
			u.add_buff(&"ash_storm", {"speed_pct": settings.storm_speed_pct}, 1.5)


# --- Questions --------------------------------------------------------------------------------

func _start_choice(ev: Dictionary) -> bool:
	var text := ""
	if ev["id"] == &"refugees":
		text = "К поселению пришли %d беженца и просят приюта. Они станут рабочими, если хватит еды." % settings.refugees
		ev["accept"] = "Приютить"
		ev["decline"] = "Отказать"
	else:
		var asking: Array = _peaceful_rivals()
		var faction: Node = asking[_rng.randi() % asking.size()]
		ev["faction"] = faction
		text = "%s просит %d дерева на ремонт стен. Поможете?" % [(faction.get(&"profile") as AIProfile).faction_name, settings.request_wood]
		ev["accept"] = "Отправить дерево"
		ev["decline"] = "Отказать"
	ev["cell"] = _hall.center_cell
	_activate(ev, &"choice", settings.choice_time, text)
	choice_requested.emit(ev)
	return true


## The player's answer to a question event (no answer in time = decline).
func answer(ev: Dictionary, accept: bool) -> String:
	if not active.has(ev) or ev["phase"] != &"choice":
		return ""
	var result := ""
	match ev["id"]:
		&"refugees":
			if accept:
				var room := _world.get_population_capacity(Unit.PLAYER_TEAM) - _world.get_food_used(Unit.PLAYER_TEAM)
				var n := mini(settings.refugees, room)
				for i in n:
					_world.spawn_unit(WORKER_SCENE, _world.free_cell_near(_hall), Unit.PLAYER_TEAM)
				result = "Беженцы остаются: +%d рабочих" % n if n > 0 else "Еды нет — беженцы ушли искать другой приют"
				if n > 0 and n < settings.refugees:
					result += " (остальным не хватило еды)"
			else:
				result = "Беженцы ушли"
		&"alliance_request":
			var d := _world.diplomacy
			var faction: Node = ev.get("faction")
			if not is_instance_valid(faction):
				_end(ev)
				return ""
			var profile: AIProfile = faction.get(&"profile")
			if accept:
				var cost: Dictionary[ResourceType.Type, int] = {ResourceType.Type.WOOD: settings.request_wood}
				if _ledger.try_spend(cost):
					(faction.get(&"ledger") as ResourceLedger).add(ResourceType.Type.WOOD, settings.request_wood)
					d.change_relation(profile.team, settings.request_help_relation, "Вы помогли с ремонтом")
					result = "%s благодарит за дерево: отношения %+d" % [profile.faction_name, roundi(settings.request_help_relation)]
				else:
					d.change_relation(profile.team, settings.request_refuse_relation, "Вы не помогли с ремонтом")
					result = "Не хватает дерева — %s разочарован" % profile.faction_name
			else:
				d.change_relation(profile.team, settings.request_refuse_relation, "Вы не помогли с ремонтом")
				result = "Вы отказали в помощи: %s, отношения %+d" % [profile.faction_name, roundi(settings.request_refuse_relation)]
	ev["answered"] = true
	_end(ev, result)
	return result


static func _describe(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for type: int in cost:
		parts.append("%d %s" % [cost[type], ResourceType.GENITIVE_NAMES[type]])
	return ", ".join(parts)
