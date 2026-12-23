extends SceneTree
## Barracks: buildable by workers, trains swordsmen only once finished,
## costs gold and wood, needs free food (2), trained soldiers fight.
##   godot --headless --path . --script res://tests/test_barracks.gd

const TIME_SCALE := 8.0
const SWORDSMAN_SCENE := preload("res://scenes/units/swordsman.tscn")
const SWORDSMAN := preload("res://data/units/swordsman.tres")
const BARRACKS := preload("res://data/buildings/barracks.tres")
const W := ResourceType.Type.WOOD
const G := ResourceType.Type.GOLD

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
	_main.spawn_events = false   # world events have test_events.gd
	_main.spawn_rival = false   # this suite tests other systems; the AI has test_ai.gd
	_main.spawn_creeps = false   # camps at the expansion mines have test_creeps.gd
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ledger = _main.get_node("ResourceLedger")
	_selection = _main.get_node("SelectionController")
	_hud = _main.get_node("HUD")
	_population = _main.get_node("PopulationManager")
	_placer = _main.get_node("BuildPlacer")
	Engine.time_scale = TIME_SCALE

	var index := -1
	for i in _placer.catalog.size():
		if _placer.catalog.get_data(i) == BARRACKS:
			index = i
	_check(index >= 0, "barracks are in the build menu")
	_check(BARRACKS.trains.has(SWORDSMAN_SCENE), "barracks train swordsmen")

	# --- Build it with a worker -----------------------------------------------------
	_ledger.add(W, 200)
	_ledger.add(G, 200)
	var spot := Vector2i(-1, -1)
	for r in range(4, 16):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := _world.get_center_cell() + Vector2i(dx, dy)
				if spot.x < 0 and _world.can_place(BARRACKS, c):
					spot = c
	var wood0 := _ledger.get_amount(W)
	var gold0 := _ledger.get_amount(G)
	var site := _world.start_construction(_placer.catalog.get_scene(index), BARRACKS, spot, _ledger)
	_check(site != null and _ledger.get_amount(W) == wood0 - 60 and _ledger.get_amount(G) == gold0 - 160,
		"placing barracks costs 160 gold and 60 wood")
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
	_ledger.try_spend({G: _ledger.get_amount(G)})
	_selection.select(site)
	await _wait(0.3)
	_check(_hud.is_production_visible(), "selected barracks show the training panel")
	_check(_hud.get_train_button(0).disabled and site.get_train_error(SWORDSMAN_SCENE).contains("золото"),
		"without gold the swordsman button is disabled and says so")
	_ledger.add(G, 300)
	_ledger.add(W, 100)
	await _wait(0.3)
	_check(not _hud.get_train_button(0).disabled, "with gold and wood the button is enabled")
	var g0 := _ledger.get_amount(G)
	var w0 := _ledger.get_amount(W)
	var food_used0 := _population.get_population()
	var count0 := _soldiers().size()
	_hud.get_train_button(0).emit_signal(&"pressed")
	await process_frame
	_check(_ledger.get_amount(G) == g0 - 120 and _ledger.get_amount(W) == w0 - 20, "a swordsman costs 120 gold and 20 wood")
	var trained := await _wait_until(func() -> bool: return _soldiers().size() == count0 + 1, SWORDSMAN.train_time + 3.0)
	_check(trained, "the swordsman is trained in %.0f s" % SWORDSMAN.train_time)
	var recruit := _soldiers()[-1] as Soldier
	_check(_population.get_population() == food_used0 + 2, "a swordsman takes 2 food")
	_check(recruit.team == Unit.PLAYER_TEAM and recruit.health == SWORDSMAN.max_health, "the recruit is a full-health player swordsman")

	# --- The food limit applies to soldiers too ------------------------------------------
	while _population.get_population() < _population.get_capacity():
		_main._spawn_inhabitant()
	await _wait(0.3)
	_check(site.get_train_error(SWORDSMAN_SCENE).begins_with("Не хватает еды"), "soldiers also need free food")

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
