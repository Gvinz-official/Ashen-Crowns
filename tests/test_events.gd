extends SceneTree
## Milestone 7.4: world events — the scheduler, a warned bandit raid, the
## village's request, the ruins' guardians, a gold vein, an ash storm,
## refugees, the Stone Alliance's request, the event list, the question
## window and the minimap marks.
##   godot --headless --path . --script res://tests/test_events.gd

const TIME_SCALE := 8.0
const G := ResourceType.Type.GOLD
const W := ResourceType.Type.WOOD
const SWORD_SCENE := preload("res://scenes/units/swordsman.tscn")

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _ledger: ResourceLedger
var _hud: HUD
var _ev: WorldEvents
var _hall: Building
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
		await _wait(0.25)
		t += 0.25
	return condition.call()


func _heard(fragment: String) -> bool:
	return _messages.any(func(m: String) -> bool: return m.contains(fragment))


func _event(id: StringName) -> Dictionary:
	for e in _ev.active:
		if e["id"] == id:
			return e
	return {}


## Lets an event start now: past its earliest time and cooldown.
func _allow(id: StringName) -> void:
	_ev.elapsed = maxf(_ev.elapsed, _ev.settings.min_times.get(id, 0.0) + 1.0)
	_ev._last_started.erase(id)


func _squad(near: Vector2i, count: int) -> Array[Soldier]:
	var list: Array[Soldier] = []
	for c in _world.nav.walkable_cells_around(_world.nav.nearest_walkable(near, 4), count):
		var s := _world.spawn_unit(SWORD_SCENE, c, Unit.PLAYER_TEAM) as Soldier
		s.command_hold()
		list.append(s)
	return list


func _run() -> void:
	print("World event tests (milestone 7.4)")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_events = false
	_main.spawn_ashen = false   # one rival: the Ashen Order has test_factions.gd   # started by hand below
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ledger = _main.get_node("ResourceLedger")
	_hud = _main.get_node("HUD")
	_ev = _main.events
	_hall = _world.get_building_at(_world.get_center_cell())
	_ev.notified.connect(func(t: String) -> void: _messages.append(t))
	var s := _ev.settings

	# --- Scheduler -----------------------------------------------------------------------------
	_check(_ev != null and not _ev.scheduling, "world events exist (scheduling off in tests)")
	_check(_ev.pick_event() == &"" or _ev.elapsed >= s.first_event_time, "nothing can happen in the first minutes")
	_check(_ev.get_block_reason(&"raid") == "рано", "no raid before minute %d" % roundi(s.min_times[&"raid"] / 60.0))
	_check(_ev.get_block_reason(&"ruins_guardians") != "", "the ruins wake only after they are discovered")
	_ev.elapsed = 1000.0
	var picks := {}
	for i in 30:
		picks[_ev.pick_event()] = true
	_check(picks.size() >= 3 and not picks.has(&"ruins_guardians"), "the scheduler picks among several events (%s)" % str(picks.keys()))
	_ev.history.append(&"gold_vein")
	var repeat := false
	for i in 30:
		if _ev.pick_event() == &"gold_vein":
			repeat = true
	_check(not repeat, "never the same event twice in a row")
	_ev.elapsed = 0.0
	_ev.history.clear()

	# --- Raid: warning, then an attack ---------------------------------------------------------------
	_allow(&"raid")
	_check(_ev.start_event(&"raid"), "a bandit raid starts")
	var raid := _event(&"raid")
	_check(raid["phase"] == &"warning" and _heard("будут через") and raid["cell"] != Vector2i(-1, -1),
		"first a warning: how many, when and where")
	_check(not _world.fog.is_visible_cell(raid["cell"]) and Vector2(raid["cell"] - _hall.center_cell).length() >= s.raid_distance * 0.7,
		"they gather far away, out of sight")
	_check(not _world.nav.find_path(_world.free_cell_near(_hall), raid["cell"]).is_empty(), "their road leads to your town")
	await process_frame
	_hud._refresh_events()
	_check(_hud.get_event_lines().size() == 1 and _hud.get_event_lines()[0].begins_with("Набег разбойников — скоро"),
		"the event list shows it with a timer (%s)" % ",".join(_hud.get_event_lines()))
	_check(_hud.minimap._events == _ev, "and the minimap marks the place")
	_check(_ev.get_block_reason(&"raid") == "уже идёт", "one raid at a time")
	Engine.time_scale = TIME_SCALE
	var came := await _wait_until(func() -> bool: return raid["phase"] == &"attack", s.raid_warning + 5.0)
	_check(came and raid["units"].size() == raid["count"] and _heard("напали"), "after %d s the raiders appear (%d)" % [roundi(s.raid_warning), raid["count"]])
	var marching := (raid["units"] as Array).all(func(u: Soldier) -> bool: return u.order == Soldier.Order.ATTACK_MOVE)
	_check(marching, "and march on your Town Hall")
	var defenders := _squad(_world.free_cell_near(_hall) + Vector2i(2, 2), 6)
	for d in defenders:
		d.command_attack_move(_world.cell_to_world(raid["cell"]))
	var repelled := await _wait_until(func() -> bool: return not _ev.active.has(raid), 200.0)
	_check(repelled and _heard("Набег отбит"), "killing the raiders ends the raid")

	# --- The village's request ---------------------------------------------------------------------
	_allow(&"village_wolves")
	var gold0 := _ledger.get_amount(G)
	_check(_ev.start_event(&"village_wolves"), "the village asks for help")
	var village := _event(&"village_wolves")
	var camp: CreepCamp = village["camp"]
	_check(camp != null and camp.get_alive().size() == 3 and _heard("просит прогнать волков"), "a wolf pack stands near the village, with a deadline and a reward")
	for w in camp.get_alive():
		w.take_damage(100000, defenders[0])
	await _wait(0.5)
	_check(not _ev.active.has(village) and _heard("Деревня благодарит"), "the pack is gone: the village thanks you")
	_check(_ledger.get_amount(G) >= gold0 + s.village_reward[G], "and pays %d gold (+ bounty)" % s.village_reward[G])
	_allow(&"village_wolves")
	_ev.start_event(&"village_wolves")
	var late := _event(&"village_wolves")
	late["time"] = 0.05
	await _wait(0.3)
	_check(not _ev.active.has(late) and (late["camp"] as CreepCamp).get_alive().is_empty() and _heard("награды не будет"),
		"too late: the wolves leave, only the reward is lost")

	# --- The ruins' guardians ------------------------------------------------------------------------
	var ruins := _world.get_poi(&"ancient_ruins")
	ruins.discover(_ledger)
	_allow(&"ruins_guardians")
	_check(_ev.start_event(&"ruins_guardians"), "discovered ruins: the guardians wake")
	var guardians := _event(&"ruins_guardians")
	var gcamp: CreepCamp = guardians["camp"]
	_check(gcamp.get_alive().size() == 3 and gcamp.data.difficulty == CampData.Difficulty.HARD and is_inf(guardians["time"]),
		"a Stone Warden and two wolves, no time limit")
	var wood0 := _ledger.get_amount(W)
	for u in gcamp.get_alive():
		u.take_damage(100000, defenders[0])
	await _wait(0.5)
	_check(_heard("Реликвия древних") and _ledger.get_amount(W) == wood0 + s.ruins_reward[W], "the relic: %d gold and %d wood" % [s.ruins_reward[G], s.ruins_reward[W]])
	_allow(&"ruins_guardians")
	_check(_ev.get_block_reason(&"ruins_guardians") != "", "the guardians wake only once")

	# --- Gold vein ---------------------------------------------------------------------------------
	_allow(&"gold_vein")
	var mine := _ev._vein_mine()
	var amount0 := mine.amount
	_check(_ev.start_event(&"gold_vein") and mine.amount == amount0 + s.vein_gold, "a gold vein: +%d gold in the nearest mine" % s.vein_gold)

	# --- Ash storm ------------------------------------------------------------------------------------
	var anchor := (WorldGenerator.ANCHORS[Regions.Region.ASHEN_LANDS] as Vector2) * Vector2(_world.map_data.size)
	var walker := _squad(Vector2i(anchor.round()), 1)[0]
	var outsider := defenders[1]
	_allow(&"ash_storm")
	_check(_ev.start_event(&"ash_storm") and _heard("собирается буря"), "an ash storm is announced first")
	_check(is_equal_approx(walker.get_move_speed(), walker.data.move_speed), "before it comes nobody is slowed")
	var storm := _event(&"ash_storm")
	var hit := await _wait_until(func() -> bool: return storm["phase"] == &"storm" and walker.has_buff(&"ash_storm"), s.storm_warning + 5.0)
	_check(hit and walker.get_move_speed() < walker.data.move_speed * 0.7, "in the storm units in the Ashen Lands slow down (%.0f → %.0f)"
		% [walker.data.move_speed, walker.get_move_speed()])
	_check(not outsider.has_buff(&"ash_storm"), "units elsewhere are not affected")
	var calm := await _wait_until(func() -> bool: return not _ev.active.has(storm), s.storm_duration + 5.0)
	await _wait(2.0)   # the last storm slow lasts up to 1.5 s
	_check(calm and _heard("утихла") and not walker.has_buff(&"ash_storm"), "the storm passes and the slow wears off")
	Engine.time_scale = 1.0

	# --- Questions: refugees ----------------------------------------------------------------------------
	_allow(&"refugees")
	var workers0 := get_nodes_in_group(&"workers").size()
	_check(_ev.start_event(&"refugees") and _hud.is_choice_open(), "refugees ask for shelter: a question window opens")
	_check(_hud.get_choice_button(true).text == "Приютить" and _hud.get_choice_button(false).text == "Отказать", "with two answers")
	_allow(&"alliance_request")
	_check(_ev.get_block_reason(&"alliance_request") != "", "one question at a time")
	for i in 2:   # food for the refugees
		var house: BuildingData = load("res://data/buildings/house.tres")
		for r in range(4, 16):
			var spot := Vector2i(-1, -1)
			for dx in range(-r, r + 1):
				var c := _world.get_center_cell() + Vector2i(dx, -r)
				if spot.x < 0 and _world.can_place(house, c):
					spot = c
			if spot.x >= 0:
				_world.place_building(load("res://scenes/buildings/house.tscn"), spot, _ledger)
				break
	var room := _world.get_population_capacity() - _world.get_food_used()
	_hud.get_choice_button(true).pressed.emit()
	await process_frame
	var joined := get_nodes_in_group(&"workers").size() - workers0
	_check(room > 0 and joined == clampi(room, 0, s.refugees) and not _hud.is_choice_open(), "accepted: %d new workers (as much as food allows)" % joined)
	_allow(&"refugees")
	_ev.start_event(&"refugees")
	var ignored := _event(&"refugees")
	ignored["time"] = 0.05
	await _wait(0.3)
	_check(not _ev.active.has(ignored) and not _hud.is_choice_open() and _heard("Беженцы ушли"), "no answer in time counts as «no»")

	# --- Questions: the Stone Alliance asks for wood -------------------------------------------------------
	var rival: AIController = _main.rival
	var d: Diplomacy = _main.diplomacy
	_allow(&"alliance_request")
	_check(_ev.get_block_reason(&"alliance_request") == "все соседи воюют с вами", "at war the Stone Alliance asks nothing")
	d.set_stance(rival.profile.team, Diplomacy.Stance.TRUCE)
	var rel0 := d.get_relation(rival.profile.team)
	var wood1 := _ledger.get_amount(W)
	_check(_ev.start_event(&"alliance_request") and _hud.is_choice_open(), "in a truce they ask for %d wood" % s.request_wood)
	_hud.get_choice_button(true).pressed.emit()
	await process_frame
	_check(_ledger.get_amount(W) == wood1 - s.request_wood and is_equal_approx(d.get_relation(rival.profile.team), rel0 + s.request_help_relation),
		"helping costs the wood and raises the relation by %d" % roundi(s.request_help_relation))
	_allow(&"alliance_request")
	_ev.start_event(&"alliance_request")
	var rel1 := d.get_relation(rival.profile.team)
	_hud.get_choice_button(false).pressed.emit()
	await process_frame
	_check(is_equal_approx(d.get_relation(rival.profile.team), rel1 + s.request_refuse_relation), "refusing: %+d" % roundi(s.request_refuse_relation))

	# --- Automatic schedule --------------------------------------------------------------------------------
	_ev.scheduling = true
	_ev.elapsed = 2000.0
	_ev.next_time = _ev.elapsed
	var started: Array[StringName] = []   # lambdas capture locals by value: use an array
	_ev.event_started.connect(func(e: Dictionary) -> void: started.append(e["id"]))
	await _wait(0.5)
	_check(started.size() == 1 and _ev.next_time >= _ev.elapsed + s.interval_min - 1.0, "with scheduling on, an event starts on time and the next one waits %d–%d s"
		% [roundi(s.interval_min), roundi(s.interval_max)])
	_finish()


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
