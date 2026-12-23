extends SceneTree
## Milestone 8, part 2: sound. The buses, every sound file, the throttle that
## keeps a crowd quiet, world sounds hidden by the fog of war, music that
## follows the menu and the game, stingers at the end, volume settings on
## the buses. Runs headless (the dummy audio driver plays silently).
##   godot --headless --path . --script res://tests/test_audio.gd

const MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const GAME_SCENE := "res://scenes/main/main.tscn"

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


func _wait(seconds: float) -> void:
	await create_timer(seconds, true, false, true).timeout


func _bus_linear(bus_name: StringName) -> float:
	return db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus_name)))


func _run() -> void:
	print("Audio tests")
	# The player's real settings and saves are never touched.
	GameSettings.path = "user://test_audio_settings.cfg"
	SaveGame.dir = "user://test_audio_saves"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	await _frames(1)
	var audio := root.get_node_or_null(^"Audio") as AudioManager
	_check(audio != null and AudioManager.instance == audio, "the Audio autoload is running")

	# --- Buses ---------------------------------------------------------------------------------------
	var music_bus := AudioServer.get_bus_index(&"Music")
	var sfx_bus := AudioServer.get_bus_index(&"SFX")
	_check(AudioServer.get_bus_index(&"Master") == 0 and music_bus > 0 and sfx_bus > 0, "buses Master, Music and SFX exist")
	_check(AudioServer.get_bus_send(music_bus) == &"Master" and AudioServer.get_bus_send(sfx_bus) == &"Master",
		"Music and SFX feed the Master bus")

	# --- Files ---------------------------------------------------------------------------------------
	var all_ok := true
	for s in AudioManager.SOUNDS:
		var stream := load(AudioManager.SFX_PATH % s) as AudioStream
		if stream == null or stream.get_length() <= 0.0 or stream.get_length() > 6.0 or not audio.has_sound(s):
			all_ok = false
			print("    bad sound: ", s)
	_check(all_ok, "all %d sound effects load (short Ogg files)" % AudioManager.SOUNDS.size())
	for id: StringName in AudioManager.MUSIC:
		var m := load(AudioManager.MUSIC[id]) as AudioStream
		_check(m != null and m.get_length() >= 60.0 and m.get_length() <= 90.0, "music «%s» loads, %d s" % [id, roundi(m.get_length()) if m else 0])
	_check(not audio.play(&"no_such_sound"), "an unknown sound is ignored")

	# --- Throttle -------------------------------------------------------------------------------------
	audio.reset_throttle()
	var started := 0
	for i in 50:
		if audio.play(&"sword_hit"):
			started += 1
	_check(started == 1, "50 hits in one frame start one sound (got %d)" % started)
	var limit: int = AudioManager.LIMITS[&"sword_hit"][0]
	var most := 0
	var total := 0
	for f in 40:
		for i in 50:
			if audio.play(&"sword_hit"):
				total += 1
		most = maxi(most, audio.active_voices(&"sword_hit"))
		await _wait(0.03)
	_check(most <= limit and total > 1, "a battle never has more than %d hits at once (most %d, %d started in 1.2 s)" % [limit, most, total])
	audio.reset_throttle()
	var throttled_before := audio.throttled
	audio.play(&"horn")
	audio.play(&"horn")
	_check(audio.throttled == throttled_before + 1, "a second horn right after the first is held back")

	# --- Menu music, volume settings ------------------------------------------------------------------
	change_scene_to_file(MENU_SCENE)
	await _frames(3)
	var menu := current_scene as MainMenu
	_check(menu != null and audio.current_music == &"menu", "the menu plays the menu theme")
	_check(audio.music_player().playing and audio.music_player().bus == &"Music", "on the Music bus")
	var played := audio.played
	menu.get_button(&"settings").pressed.emit()
	_check(audio.played == played + 1, "a menu button clicks")
	GameSettings.volume = 0.9
	GameSettings.music_volume = 0.25
	GameSettings.sfx_volume = 0.5
	GameSettings.apply_system()
	_check(is_equal_approx(_bus_linear(&"Master"), 0.9) and is_equal_approx(_bus_linear(&"Music"), 0.25)
		and is_equal_approx(_bus_linear(&"SFX"), 0.5), "volume settings reach the Master, Music and SFX buses")
	GameSettings.sfx_volume = 0.0
	GameSettings.apply_system()
	_check(AudioServer.is_bus_mute(sfx_bus), "zero effects volume mutes the SFX bus")
	GameSettings.reset()
	GameSettings.apply_system()

	# --- The game -----------------------------------------------------------------------------------
	menu.get_button(&"start").pressed.emit()
	await _frames(4)
	var game := current_scene
	_check(game != null and game.name == "Main" and audio.current_music == &"game", "a new game crossfades to the game theme")
	await _wait(2.0)
	var players := audio.find_children("*", "AudioStreamPlayer", false, false)
	var loud := players.filter(func(p: Node) -> bool: return (p as AudioStreamPlayer).bus == &"Music" and (p as AudioStreamPlayer).playing)
	_check(loud.size() == 1 and (loud[0] as AudioStreamPlayer).stream.resource_path.ends_with("game_theme.ogg"),
		"after the crossfade only the game theme plays")
	_check((audio.music_player().stream as AudioStreamOggVorbis).loop, "and it loops")

	var world: WorldMap = game.get_node("World")
	var hall: Building = game.get(&"_town_hall")
	var hidden := Vector2i(1, 1)
	_check(not world.fog.is_visible_cell(hidden), "(a far corner of the map is under the fog)")
	audio.reset_throttle()
	var skipped := audio.skipped_in_fog
	_check(not audio.play_at(&"sword_hit", world, world.cell_to_world(hidden)) and audio.skipped_in_fog == skipped + 1,
		"a fight in the fog is not heard")
	audio.reset_throttle()
	_check(audio.play_at(&"sword_hit", world, hall.global_position), "a fight at the Town Hall is heard")

	audio.reset_throttle()
	played = audio.played
	var worker: Unit = null
	for u in tree_units():
		if u.team == Unit.PLAYER_TEAM and u is Worker:
			worker = u
	worker.die()
	_check(audio.played == played + 1, "a visible unit dying makes a sound")
	audio.reset_throttle()
	played = audio.played
	world.award_bounty(Unit.PLAYER_TEAM, 10, hall.global_position)
	_check(audio.played == played + 1, "a bounty jingles a coin")

	# --- The end ----------------------------------------------------------------------------------
	audio.reset_throttle()
	played = audio.played
	(game.get(&"match_rules") as MatchRules).game_over.emit(true, "test")
	await _frames(2)
	_check(paused and audio.current_music == &"" and audio.played == played + 1, "victory: the theme fades, the jingle plays")
	await _wait(1.5)
	_check(not audio.music_player().playing, "the theme has faded out under the end screen")
	paused = false

	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)


func tree_units() -> Array:
	return get_nodes_in_group(&"units")
