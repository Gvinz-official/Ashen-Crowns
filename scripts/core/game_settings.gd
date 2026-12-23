class_name GameSettings
extends RefCounted
## Player preferences kept between launches (user://settings.cfg) and the
## options of the next game chosen in the main menu.
##
## The game reads them only after the menu loaded them (`loaded`), so tests
## and a scene started straight from the editor always use the defaults and
## never depend on the player's own file.

const SECTION := "settings"
## Difficulty -> AI tuning: multipliers for the first attack and the pause
## between waves, the wave size, the AI's starting gold, its army limit.
const DIFFICULTIES := {
	&"easy": {"name": "Лёгкая", "first_attack": 1.5, "cooldown": 1.4, "wave": 3, "gold": 300, "army": 6},
	&"normal": {"name": "Обычная", "first_attack": 1.0, "cooldown": 1.0, "wave": 4, "gold": 400, "army": 8},
	&"hard": {"name": "Тяжёлая", "first_attack": 0.75, "cooldown": 0.8, "wave": 5, "gold": 600, "army": 10},
}

static var path := "user://settings.cfg"
static var loaded: bool = false

static var difficulty: StringName = &"normal"
## 1: only the Stone Alliance; 2: also the Ashen Order.
static var rivals: int = 2
static var fullscreen: bool = false
## Master volume, 0..1.
static var volume: float = 0.8
## Music and effects volume (the Music and SFX buses, under the master), 0..1.
static var music_volume: float = 0.6
static var sfx_volume: float = 0.8
static var left_click_orders: bool = false
## «Хроника пепельных корон» (the story) in new games started from the menu.
static var story: bool = true
## Step-by-step tips («Обучение») in new games started from the menu.
static var tutorial: bool = true
## Set by the main menu when it starts a new game: the game scene then runs
## the chronicle (tests and a directly launched scene do not).
static var story_pending: bool = false


static func reset() -> void:
	difficulty = &"normal"
	rivals = 2
	fullscreen = false
	volume = 0.8
	music_volume = 0.6
	sfx_volume = 0.8
	left_click_orders = false
	story = true
	tutorial = true


## Reads the file (missing or broken values keep their defaults).
static func load_file() -> void:
	reset()
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		var d := StringName(str(cfg.get_value(SECTION, "difficulty", "normal")))
		difficulty = d if DIFFICULTIES.has(d) else &"normal"
		rivals = clampi(int(cfg.get_value(SECTION, "rivals", 2)), 1, 2)
		fullscreen = bool(cfg.get_value(SECTION, "fullscreen", false))
		volume = clampf(float(cfg.get_value(SECTION, "volume", 0.8)), 0.0, 1.0)
		music_volume = clampf(float(cfg.get_value(SECTION, "music_volume", 0.6)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value(SECTION, "sfx_volume", 0.8)), 0.0, 1.0)
		left_click_orders = bool(cfg.get_value(SECTION, "left_click_orders", false))
		story = bool(cfg.get_value(SECTION, "story", true))
		tutorial = bool(cfg.get_value(SECTION, "tutorial", true))
	loaded = true


static func save_file() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value(SECTION, "difficulty", String(difficulty))
	cfg.set_value(SECTION, "rivals", rivals)
	cfg.set_value(SECTION, "story", story)
	cfg.set_value(SECTION, "tutorial", tutorial)
	cfg.set_value(SECTION, "fullscreen", fullscreen)
	cfg.set_value(SECTION, "volume", volume)
	cfg.set_value(SECTION, "music_volume", music_volume)
	cfg.set_value(SECTION, "sfx_volume", sfx_volume)
	cfg.set_value(SECTION, "left_click_orders", left_click_orders)
	return cfg.save(path)


## Window mode and the volume of the Master, Music and SFX buses.
static func apply_system() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	_set_bus(&"Master", volume)
	_set_bus(&"Music", music_volume)
	_set_bus(&"SFX", sfx_volume)


static func _set_bus(bus_name: StringName, value: float) -> void:
	var bus := AudioServer.get_bus_index(bus_name)
	if bus < 0:
		return
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(value, 0.0001)))
	AudioServer.set_bus_mute(bus, value <= 0.001)


static func difficulty_name() -> String:
	return DIFFICULTIES[difficulty]["name"]


## A copy of `profile` tuned for the chosen difficulty (normal: unchanged).
static func tune(profile: AIProfile) -> AIProfile:
	var d: Dictionary = DIFFICULTIES[difficulty]
	if difficulty == &"normal":
		return profile
	var p := profile.duplicate() as AIProfile
	p.source_path = profile.resource_path
	p.first_attack_time = profile.first_attack_time * d["first_attack"]
	p.attack_cooldown = profile.attack_cooldown * d["cooldown"]
	p.attack_army_size = d["wave"]
	p.max_army = d["army"]
	p.starting_resources = profile.starting_resources.duplicate()
	p.starting_resources[ResourceType.Type.GOLD] = d["gold"]
	return p
