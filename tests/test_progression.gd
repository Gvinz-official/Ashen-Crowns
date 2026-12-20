extends SceneTree
## Milestone 7.1: eras and technologies (GDD section 12).
##   godot --headless --path . --script res://tests/test_progression.gd

const TIME_SCALE := 10.0
const ACADEMY_SCENE := preload("res://scenes/buildings/academy.tscn")
const BARRACKS_SCENE := preload("res://scenes/buildings/barracks.tscn")
const T := "res://data/progression/techs/%s.tres"
const W := ResourceType.Type.WOOD
const S := ResourceType.Type.STONE
const I := ResourceType.Type.IRON
const F := ResourceType.Type.FOOD

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _ledger: ResourceLedger
var _selection: SelectionController
var _hud: HUD
var _progression: Progression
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


func _tech(id: String) -> TechData:
	return load(T % id) as TechData


func _spot(data: BuildingData) -> Vector2i:
	for r in range(4, 16):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := _world.get_center_cell() + Vector2i(dx, dy)
				if _world.can_place(data, c):
					return c
	return Vector2i(-1, -1)


func _research(building: Building, id: String) -> bool:
	var tech := _tech(id)
	var error := building.start_research(tech)
	if error != "":
		print("    cannot start %s: %s" % [id, error])
		return false
	return await _wait_until(func() -> bool: return _progression.is_researched(tech), tech.research_time + 5.0)


func _run() -> void:
	print("Progression tests")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_rival = false
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ledger = _main.get_node("ResourceLedger")
	_selection = _main.get_node("SelectionController")
	_hud = _main.get_node("HUD")
	_progression = _main.progression
	_main.get_node("PopulationManager").settings.food_per_person_per_minute = 0.0
	_hud._toast.visibility_changed.connect(func() -> void: _messages.append(_hud._toast.text))
	_hud._toast.draw.connect(func() -> void: _messages.append(_hud._toast.text))
	Engine.time_scale = TIME_SCALE
	for k in [W, S, I, F]:
		_ledger.add(k, 600)

	# --- Start of the game ----------------------------------------------------------
	_check(_progression.era == 1 and _hud.get_era_text().begins_with("Поселенцы"), "the game starts in the Settlers era")
	await _wait(5.0)
	_check(_hud.get_era_text().contains(":"), "the top bar shows the game time (%s)" % _hud.get_era_text())
	var hall := _world.get_building_at(_world.get_center_cell())
	_check(hall.can_research() and hall.get_researches().all(func(t: TechData) -> bool: return t.advances_to_era > 0),
		"the Town Hall holds the era advances")

	# --- Academy --------------------------------------------------------------------------
	var academy_data: BuildingData = load("res://data/buildings/academy.tres")
	var academy := _world.place_building(ACADEMY_SCENE, _spot(academy_data), _ledger)
	_check(academy.can_research() and academy.get_researches().size() == 8, "the Academy researches 8 technologies")
	_selection.select(academy)
	await _wait(0.5)
	_check(_hud.is_production_visible() and not _hud.get_research_techs().is_empty(), "selecting the Academy shows the research panel")

	# --- Rules: era, prerequisites, one at a time, cancel --------------------------------------
	_check(academy.get_research_error(_tech("granaries")).begins_with("Нужна эпоха"), "era-2 techs are locked in era 1")
	_check(academy.get_research_error(_tech("carts")) != "", "a tech needs its prerequisites (carts need axes)")
	_check(hall.get_research_error(_tech("era_renaissance")).contains("0 из 2"), "an era needs 2 technologies of the current era")
	var wood0 := _ledger.get_amount(W)
	_check(academy.start_research(_tech("axes")) == "" and _ledger.get_amount(W) == wood0 - 60, "research is paid when it starts")
	_check(academy.get_research_error(_tech("picks")).begins_with("Уже идёт"), "one research at a time per Academy")
	_check(academy.cancel_research() and _ledger.get_amount(W) == wood0, "cancel refunds the full cost")

	# --- Axes: workers chop faster --------------------------------------------------------------
	var worker: Worker = null
	for n in get_nodes_in_group(&"workers"):
		worker = n
	var tree_node: ResourceNode = null
	for t in _world.find_resources_near(W, worker.get_cell(), 14):
		if not t.find_work_path(_world.nav, worker.get_cell()).is_empty():
			tree_node = t
			break
	worker.command_gather(tree_node)
	await _wait_until(func() -> bool: return worker.phase == Worker.Phase.GATHERING, 30.0)
	var slow := worker._gather_interval
	_check(await _research(academy, "axes"), "Заточенные топоры researched")
	_check(_messages_contain("Изучено: Заточенные топоры"), "the player is told when research finishes")
	_check(academy.get_research_error(_tech("axes")) == "Уже изучено", "a tech cannot be researched twice")
	worker.command_gather(tree_node)
	await _wait_until(func() -> bool: return worker.phase == Worker.Phase.GATHERING, 30.0)
	_check(is_equal_approx(worker._gather_interval, slow / 1.25), "chopping is 25%% faster (%.2f s -> %.2f s)" % [slow, worker._gather_interval])

	# --- Era 2 ---------------------------------------------------------------------------------
	_check(await _research(academy, "crop_rotation"), "Севооборот researched")
	_check(await _research(hall, "era_renaissance"), "the Town Hall advances to the Renaissance")
	_check(_progression.era == 2 and _hud.get_era_text().begins_with("Возрождение"), "era 2: the HUD shows «Возрождение»")
	var cap0 := _ledger.get_capacity(W)
	_check(await _research(academy, "granaries"), "Большие склады researched")
	_check(_ledger.get_capacity(W) == roundi(cap0 * 1.5), "storage +50%% (%d -> %d)" % [cap0, _ledger.get_capacity(W)])
	_check(await _research(academy, "carts"), "Тачки researched (needs axes)")
	_check(worker.get_carry_capacity() == worker.data.carry_capacity + 5, "workers carry 5 more (%d)" % worker.get_carry_capacity())
	var sword: Soldier = null
	for n in get_nodes_in_group(&"player_units"):
		if n is Soldier:
			sword = n
	var hp0 := sword.health
	_check(await _research(academy, "drill"), "Строевая подготовка researched")
	_check(sword.get_max_health() == sword.data.max_health + 30 and sword.health == hp0 + 30,
		"swordsmen get +30 health, also those already trained")

	# --- Era 3 needs barracks -------------------------------------------------------------
	_check(hall.get_research_error(_tech("era_iron")).begins_with("Нужно здание"), "the Iron Age needs barracks")
	var barracks_data: BuildingData = load("res://data/buildings/barracks.tres")
	_world.place_building(BARRACKS_SCENE, _spot(barracks_data), _ledger)
	_check(await _research(hall, "era_iron"), "with barracks the Iron Age is reached")
	_check(_progression.era == 3 and _messages_contain("Новая эпоха: Железный век"), "the player is told about the new era")
	_check(await _research(academy, "tempered_blades"), "Закалённые клинки researched")
	_check(await _research(academy, "chainmail"), "Кольчужные доспехи researched")
	_check(sword.get_attack_damage() == sword.data.attack_damage + 4 and sword.get_armor() == sword.data.armor + 2,
		"swordsmen deal +4 damage and have +2 armour")
	# A bandit hit (8) against upgraded armour (2 + 2) takes 4.
	var bandit_damage: int = (load("res://data/units/bandit.tres") as UnitData).attack_damage
	var dealt := sword.take_damage(bandit_damage)
	_check(dealt == maxi(bandit_damage - sword.get_armor(), 1) and dealt == 4, "armour reduces a bandit hit to %d" % dealt)
	_check(_world.bonus(2, "swordsman_damage") == 0.0, "other teams do not get the player's technologies")
	_finish()


func _messages_contain(text: String) -> bool:
	return _hud._toast.text.contains(text) or _messages.any(func(m: String) -> bool: return m.contains(text))


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
