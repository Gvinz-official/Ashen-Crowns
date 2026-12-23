extends SceneTree
## «Хроника пепельных корон»: on only for menu games, opening scene and
## tracker, chapter goals read from the world, reward and next chapter,
## save / restore, the finale on the Ashen Order's town hall.
##   godot --headless --path . --script res://tests/test_story.gd

const WORKER_SCENE := preload("res://scenes/units/worker.tscn")
const HOUSE_SCENE := preload("res://scenes/buildings/house.tscn")
const HOUSE_DATA := preload("res://data/buildings/house.tres")

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("  PASS  " if condition else "  FAIL  ") + label)
	if not condition:
		_failures += 1


func _new_main(story: bool, pending: bool = false) -> Node:
	GameSettings.story = story
	GameSettings.story_pending = pending
	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	main.spawn_events = false
	main.spawn_creeps = false
	root.add_child(main)
	return main


func _run() -> void:
	print("Story tests")
	# --- who gets the story --------------------------------------------------------
	var plain := _new_main(true)
	await process_frame
	_check(plain.chronicle == null, "a directly launched game (tests, F6) has no chronicle")
	plain.free()
	await process_frame
	var off := _new_main(false, true)
	await process_frame
	_check(off.chronicle == null and not GameSettings.story_pending, "«Свободная игра» chosen in the menu: no chronicle")
	off.free()
	await process_frame

	var main := _new_main(true, true)
	await process_frame
	await process_frame
	var ch: Chronicle = main.chronicle
	var hud: HUD = main.get_node("HUD")
	var world: WorldMap = main.get_node("World")
	var ledger: ResourceLedger = main.get_node("ResourceLedger")
	_check(ch != null and ch.chapter == 0, "a menu game with «Хроника» tells the story from chapter I")
	await process_frame
	_check(hud.is_story_open() and hud.get_story_text().begins_with("Летописец: Двадцать лет назад"),
		"the opening scene shows the narrator (%s…)" % hud.get_story_text().left(40))
	_check(not main.get_tree().paused, "scenes do not pause the game")
	var pages := 1
	while hud.is_story_open() and pages < 10:
		hud.advance_story()
		pages += 1
	_check(not hud.is_story_open() and pages == 4, "«Далее» pages through the three lines and closes")
	var lines := hud.get_tracker_lines()
	_check(lines.size() == 3 and lines[0] == "Глава I. Новый очаг" and lines[1].begins_with("• Рабочие:"),
		"the tracker shows the chapter and its goals (%s)" % ", ".join(lines))

	# --- complete chapter I from the world -------------------------------------------
	var hall := world.get_building_at(world.get_center_cell())
	for i in 8:
		world.spawn_unit(WORKER_SCENE, world.free_cell_near(hall))
	_check(not ch.check(), "with one house the chapter is not done yet")
	var spot := Vector2i(-1, -1)
	for r in range(4, 16):
		for dx in range(-r, r + 1):
			var c := world.get_center_cell() + Vector2i(dx, r)
			if spot.x < 0 and world.can_place(HOUSE_DATA, c):
				spot = c
	world.place_building(HOUSE_SCENE, spot, ledger)
	var wood := ledger.get_amount(ResourceType.Type.WOOD)
	_check(ch.check() and ch.chapter == 1, "8 workers and 2 houses complete «Новый очаг»")
	_check(ledger.get_amount(ResourceType.Type.WOOD) == wood + 100, "the reward is paid (+100 wood)")
	_check(hud.is_story_open() and hud.get_story_text().begins_with("Летописец: Над Зеленолесьем"), "the closing line is shown")
	await process_frame
	await process_frame
	_check(ch.get_title() == "Глава II. Мечи Эстерваля" and ch.intro_shown, "chapter II begins with its own scene")
	_check(hud.get_story_text().begins_with("Летописец: Над Зеленолесьем"), "…but only after the closing line is read")
	hud.advance_story()
	_check(hud.get_story_text().begins_with("Летописец: В лесах шныряют разбойники"), "then the new chapter's scene follows")
	while hud.is_story_open():
		hud.advance_story()

	# --- save / restore ------------------------------------------------------------------
	var saved := ch.capture()
	ch.chapter = 0
	ch.restore(saved)
	_check(ch.chapter == 1 and ch.intro_shown, "the chronicle's state round-trips through a save")
	var state: Dictionary = SaveGame.capture(main)["state"]
	_check(state.get("chronicle", {}).get("chapter", -1) == 1, "SaveGame stores the chapter")

	# --- the finale ------------------------------------------------------------------------
	ch.chapter = 5
	ch.intro_shown = true
	var goals := ch.get_goals()
	_check(goals.size() == 1 and goals[0][0] == "Разрушить ратушу Пепельного ордена" and not goals[0][1],
		"chapter VI: destroy the Ashen Order's town hall")
	var ashen: AIController = main.rivals.filter(func(r: AIController) -> bool:
		return r.profile.faction_name == "Пепельный орден")[0]
	ashen.hall.take_damage(1000000)
	await process_frame
	_check(ch.check() and ch.is_finished() and ch.get_title() == "Хроника завершена", "the fallen temple ends the chronicle")
	_check(hud.get_story_text().begins_with("Летописец: Пепельный орден рассеян"), "the epilogue is told")

	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
