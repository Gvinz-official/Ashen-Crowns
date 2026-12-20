extends SceneTree
## Barracks: buildable by workers, trains swordsmen only once finished,
## costs food and iron, needs housing, trained soldiers fight.
##   godot --headless --path . --script res://tests/test_barracks.gd

const TIME_SCALE := 8.0
const SWORDSMAN_SCENE := preload("res://scenes/units/swordsman.tscn")
const SWORDSMAN := preload("res://data/units/swordsman.tres")
const BARRACKS := preload("res://data/buildings/barracks.tres")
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
var _population: PopulationManager
var _placer: BuildPlacer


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


func _soldiers() -> Array[Unit]:
	var result: Array[Unit] = []
	for n in get_nodes_in_group(&"player_units"):
		if n is Soldier:
			result.append(n)
	return result


func _run() -> void:
	print("Barracks tests")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_rival = false   # this suite tests other systems; the AI has test_ai.gd
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ledger = _main.get_node("ResourceLedger")
	_selection = _main.get_node("SelectionController")
	_hud = _main.get_node("HUD")
	_population = _main.get_node("PopulationManager")
	_placer = _main.get_node("BuildPlacer")
	_population.settings.food_per_person_per_minute = 0.0
	Engine.time_scale = TIME_SCALE

	var index := -1
	for i in _placer.catalog.size():
		if _placer.catalog.get_data(i) == BARRACKS:
			index = i
	_check(index >= 0, "barracks are in the build menu")
	_check(BARRACKS.trains.has(SWORDSMAN_SCENE), "barracks train swordsmen")

	# --- Build it with a worker -----------------------------------------------------
	_ledger.add(W, 200)
	_ledger.add(S, 100)
	var spot := Vector2i(-1, -1)
	for r in range(4, 16):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := _world.get_center_cell() + Vector2i(dx, dy)
				if spot.x < 0 and _world.can_place(BARRACKS, c):
					spot = c
	var wood0 := _ledger.get_amount(W)
	var stone0 := _ledger.get_amount(S)
	var site := _world.start_construction(_placer.catalog.get_scene(index), BARRACKS, spot, _ledger)
	_check(site != null and _ledger.get_amount(W) == wood0 - 60 and _ledger.get_amount(S) == stone0 - 20,
		"placing barracks costs 60 wood and 20 stone")
	_selection.select(site)
	await _wait(0.3)
	_check(not _hud.is_production_visible(), "unfinished barracks show no training panel")
	_check(site.get_train_error(SWORDSMAN_SCENE) != "", "unfinished barracks cannot train")
	var builder: Worker = null
	for n in get_nodes_in_group(&"player_units"):
		if n is Worker and builder == null:
			builder = n
	builder.command_build(site)
	var built := await _wait_until(func() -> bool: return site.is_constructed, 120.0)
	_check(built, "a worker builds the barracks")

	# --- Train a swordsman -------------------------------------------------------------
	_selection.select(site)
	await _wait(0.3)
	_check(_hud.is_production_visible(), "selected barracks show the training panel")
	_check(_hud.get_train_button(0).disabled and site.get_train_error(SWORDSMAN_SCENE).contains("железо"),
		"without iron the swordsman button is disabled and says so")
	_ledger.add(I, 50)
	_ledger.add(F, 100)
	await _wait(0.3)
	_check(not _hud.get_train_button(0).disabled, "with food and iron the button is enabled")
	var iron0 := _ledger.get_amount(I)
	var food0 := _ledger.get_amount(F)
	var count0 := _soldiers().size()
	_hud.get_train_button(0).emit_signal(&"pressed")
	await process_frame
	_check(_ledger.get_amount(I) == iron0 - 10 and _ledger.get_amount(F) == food0 - 30, "a swordsman costs 30 food and 10 iron")
	var trained := await _wait_until(func() -> bool: return _soldiers().size() == count0 + 1, SWORDSMAN.train_time + 3.0)
	_check(trained, "the swordsman is trained in %.0f s" % SWORDSMAN.train_time)
	var recruit := _soldiers()[-1] as Soldier
	_check(recruit.team == Unit.PLAYER_TEAM and recruit.health == SWORDSMAN.max_health, "the recruit is a full-health player swordsman")

	# --- Housing limit applies to soldiers too ------------------------------------------
	while _population.get_population() < _population.get_capacity():
		_main._spawn_inhabitant()
	await _wait(0.3)
	_check(site.get_train_error(SWORDSMAN_SCENE).begins_with("Нет свободного жилья"), "soldiers also need free housing")

	# --- The recruit fights ----------------------------------------------------------------
	var bandit := _world.spawn_unit(preload("res://scenes/units/bandit.tscn"),
		_world.nav.nearest_walkable(recruit.get_cell() + Vector2i(2, 0), 2)) as Soldier
	var won := await _wait_until(func() -> bool: return bandit.is_dead, 40.0)
	_check(won, "the recruit engages and kills a bandit that comes close")
	_finish()


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
