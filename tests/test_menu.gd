extends SceneTree
## The main menu: pages and buttons, settings saved to a file and read back,
## difficulty and the number of rivals reaching the game, continue / load
## from the menu, back to the menu from the game.
##   godot --headless --path . --script res://tests/test_menu.gd

const MENU_SCENE := "res://scenes/ui/main_menu.tscn"

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("  PASS  " if condition else "  FAIL  ") + label)
	if not condition:
		_failures += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.pressed = true
	root.push_input(ev)


func _clean() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SaveGame.dir))
	for slot in SaveGame.SLOTS:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path_of(slot)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))


func _run() -> void:
	print("Main menu tests")
	# The player's real settings and saves are never touched.
	GameSettings.path = "user://test_settings.cfg"
	SaveGame.dir = "user://test_menu_saves"
	_clean()
	_check(ProjectSettings.get_setting("application/run/main_scene") == MENU_SCENE, "the game starts with the main menu")
	change_scene_to_file(MENU_SCENE)
	await _frames(3)
	var menu := current_scene as MainMenu
	_check(menu != null and menu.current_page() == &"main", "the menu opens on its main page")
	_check(menu.get_button(&"continue").disabled and menu.get_button(&"load").disabled, "no saves yet: «Продолжить» and «Загрузить» are locked")

	# --- Settings ----------------------------------------------------------------------------------
	menu.get_button(&"settings").pressed.emit()
	_check(menu.current_page() == &"settings", "«Настройки» opens the settings page")
	menu._volume_slider.value = 0.35
	menu._mouse_buttons[1].pressed.emit()
	_check(is_equal_approx(GameSettings.volume, 0.35) and GameSettings.left_click_orders, "volume and mouse scheme change at once")
	_check(FileAccess.file_exists(GameSettings.path), "and are written to the settings file")
	GameSettings.load_file()
	_check(is_equal_approx(GameSettings.volume, 0.35) and GameSettings.left_click_orders, "read back on the next launch")
	_check(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Master"))), 0.35),
		"the volume applies to the sound bus")
	menu._music_slider.value = 0.2
	menu._sfx_slider.value = 0.65
	_check(is_equal_approx(GameSettings.music_volume, 0.2) and is_equal_approx(GameSettings.sfx_volume, 0.65)
		and menu._music_label.text == "20%" and menu._sfx_label.text == "65%", "music and effects sliders change their volumes")
	_check(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Music"))), 0.2)
		and is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"SFX"))), 0.65),
		"and reach the Music and SFX buses")
	GameSettings.load_file()
	_check(is_equal_approx(GameSettings.music_volume, 0.2) and is_equal_approx(GameSettings.sfx_volume, 0.65),
		"music and effects volumes are read back too")
	_key(KEY_ESCAPE)
	await _frames(1)
	_check(menu.current_page() == &"main", "Esc goes back to the main page")

	# --- New game options ------------------------------------------------------------------------------
	menu.get_button(&"new").pressed.emit()
	menu.get_difficulty_button(&"hard").pressed.emit()
	menu.get_rival_button(1).pressed.emit()
	_check(GameSettings.difficulty == &"hard" and GameSettings.rivals == 1 and menu.get_difficulty_button(&"hard").button_pressed,
		"difficulty «Тяжёлая» and one rival are chosen")
	var stone: AIProfile = load("res://data/ai/stone_alliance.tres")
	var hard := GameSettings.tune(stone)
	_check(hard != stone and hard.attack_army_size == 5 and is_equal_approx(hard.first_attack_time, stone.first_attack_time * 0.75)
		and hard.starting_resources[ResourceType.Type.GOLD] == 600 and hard.source_path == stone.resource_path,
		"a hard rival attacks sooner, in bigger waves, with more gold")
	_check(stone.attack_army_size == 4, "the data file itself is not changed")

	# --- Into the game -------------------------------------------------------------------------------
	menu.get_button(&"start").pressed.emit()
	await _frames(4)
	var game := current_scene
	_check(game != null and game.name == "Main", "«Начать» starts a game")
	_check(game.rivals.size() == 1 and game.rival.profile.attack_army_size == 5, "with one hard rival, as chosen")
	_check((game.get_node("SelectionController") as SelectionController).left_click_orders, "and the chosen mouse scheme")
	var error: String = game.save_game("slot_2")
	_check(error == "", "(the game is saved to slot 2)")
	var hud: HUD = game.get_node("HUD")
	hud.toggle_menu()
	var to_menu: Button = null
	for b in hud._menu_panel.find_children("*", "Button", true, false):
		if (b as Button).text == "Главное меню":
			to_menu = b
	_check(to_menu != null, "the in-game menu (F10) has «Главное меню»")
	to_menu.pressed.emit()
	await _frames(4)
	menu = current_scene as MainMenu
	_check(menu != null and not menu.get_button(&"continue").disabled and not menu.get_button(&"load").disabled,
		"back in the menu: the save makes «Продолжить» available")
	_check(menu.latest_slot() == "slot_2", "«Продолжить» picks the newest save")
	GameSettings.difficulty = &"easy"
	menu.get_button(&"continue").pressed.emit()
	await _frames(5)
	game = current_scene
	_check(game != null and game.name == "Main" and (game.get_node("HUD") as HUD)._toast.text == "Игра загружена", "«Продолжить» loads it")
	_check(GameSettings.difficulty == &"hard" and game.rival.profile.attack_army_size == 5, "the save keeps its difficulty")

	# --- Broken settings file --------------------------------------------------------------------------
	var f := FileAccess.open(GameSettings.path, FileAccess.WRITE)
	f.store_string("[settings]\nvolume=\"loud\"\nmusic_volume=7.0\nsfx_volume=-3\nrivals=9\ndifficulty=\"impossible\"\n")
	f.close()
	GameSettings.load_file()
	_check(GameSettings.rivals == 2 and GameSettings.difficulty == &"normal" and GameSettings.volume >= 0.0 and GameSettings.volume <= 1.0
		and GameSettings.music_volume == 1.0 and GameSettings.sfx_volume == 0.0,
		"odd values in the settings file fall back to safe ones")
	_clean()
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
