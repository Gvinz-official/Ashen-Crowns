extends SceneTree
## «Обучение»: off for tests and when unticked in the menu; each of the seven
## steps waits for the real action; the tip over the console follows; skip;
## save / restore.
##   godot --headless --path . --script res://tests/test_tutorial.gd

const HOUSE_SCENE := preload("res://scenes/buildings/house.tscn")
const HOUSE_DATA := preload("res://data/buildings/house.tres")
const WORKER_SCENE := preload("res://scenes/units/worker.tscn")

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("  PASS  " if condition else "  FAIL  ") + label)
	if not condition:
		_failures += 1


func _new_main(pending: bool, tutorial: bool) -> Node:
	GameSettings.story = false
	GameSettings.tutorial = tutorial
	GameSettings.story_pending = pending
	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	main.spawn_events = false
	main.spawn_creeps = false
	main.spawn_rival = false
	root.add_child(main)
	return main


func _run() -> void:
	print("Tutorial tests")
	var plain := _new_main(false, true)
	await process_frame
	_check(plain.tutorial == null, "tests and a directly launched scene have no tutorial")
	plain.free()
	var off := _new_main(true, false)
	await process_frame
	_check(off.tutorial == null, "«Без обучения» in the menu: no tutorial")
	off.free()

	var main := _new_main(true, true)
	await process_frame
	await process_frame
	var tut: Tutorial = main.tutorial
	var hud: HUD = main.get_node("HUD")
	var world: WorldMap = main.get_node("World")
	var sel: SelectionController = main.get_node("SelectionController")
	var ledger: ResourceLedger = main.get_node("ResourceLedger")
	_check(tut != null and tut.step == 0 and hud.get_tip_text().begins_with("Выберите рабочего"),
		"a menu game teaches from step 1 (%s)" % hud.get_tip_text().left(30))
	_check(not tut.check(), "nothing happens until the player acts")

	var workers := main.get_tree().get_nodes_in_group(&"workers").filter(func(n: Node) -> bool: return (n as Unit).team == Unit.PLAYER_TEAM)
	sel.select(workers[0])
	_check(tut.check() and tut.get_step_id() == &"gold", "selecting a worker -> «send it for gold»")
	_check(hud.get_tip_text().contains("ПКМ по золотой шахте"), "the tip names the order button of the mouse scheme")
	(workers[0] as Worker).command_gather(world.get_gold_mines()[0])
	_check(tut.check() and tut.get_step_id() == &"wood", "a worker at the mine -> «and one for wood»")
	var hall := world.get_building_at(world.get_center_cell())
	var trees := world.find_resources_near(ResourceType.Type.WOOD, hall.center_cell, 30)
	(workers[1] as Worker).command_gather(trees[0])
	_check(tut.check() and tut.get_step_id() == &"build", "a woodcutter -> «build a house»")
	ledger.add(ResourceType.Type.WOOD, 500)
	ledger.add(ResourceType.Type.GOLD, 500)
	var spot := Vector2i(-1, -1)
	for r in range(4, 16):
		for dx in range(-r, r + 1):
			var c := world.get_center_cell() + Vector2i(dx, r)
			if spot.x < 0 and world.can_place(HOUSE_DATA, c):
				spot = c
	world.start_construction(HOUSE_SCENE, HOUSE_DATA, spot, ledger)
	_check(tut.check() and tut.get_step_id() == &"train", "a construction site -> «train a worker»")
	hall.enqueue(WORKER_SCENE)
	_check(tut.check() and tut.get_step_id() == &"box", "a worker in the hall's queue -> «select with a box»")
	sel.select_units([workers[1], workers[2]])
	_check(tut.check() and tut.get_step_id() == &"group", "two units selected -> «Ctrl+1»")

	# save / restore in the middle
	var saved := tut.capture()
	tut.step = 0
	tut.restore(saved)
	_check(tut.get_step_id() == &"group", "the step round-trips through a save")
	_check(SaveGame.capture(main)["state"].get("tutorial", {}).get("step", -1) == 6, "SaveGame stores the step")

	sel.assign_group(1)
	_check(tut.check() and not tut.is_active() and hud.get_tip_text().contains("F1"), "Ctrl+1 finishes it; the last tip points to F1")

	var again := _new_main(true, true)
	await process_frame
	await process_frame
	again.tutorial.skip()
	await process_frame
	_check(not again.tutorial.is_active() and again.get_node("HUD").get_tip_text() == "", "«Пропустить обучение» hides it at once")

	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
