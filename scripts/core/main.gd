extends Node
## Root of the game scene. Wires independent systems together and sets up
## the starting settlement on the test map. Buildings are placed ready-made
## until the construction system (Milestone 3).

const ECONOMY := preload("res://data/balance/economy.tres")
const CATALOG := preload("res://data/buildings/catalog.tres")
const TECH_TREE := preload("res://data/progression/tech_tree.tres")
const WORKER_SCENE := preload("res://scenes/units/worker.tscn")
const SWORDSMAN_SCENE := preload("res://scenes/units/swordsman.tscn")
## Bandit camp in the forest near the start (offset from the map centre).
const BANDIT_CAMP := preload("res://data/creeps/bandit_camp.tres")
const BANDIT_CAMP_OFFSET := Vector2i(-13, -12)
## Creep camps that guard the expansion gold mines, by region (stage Э3).
const MINE_CAMPS := {
	Regions.Region.WESTERN_COAST: preload("res://data/creeps/coast_camp.tres"),
	Regions.Region.GOLDEN_PLAINS: preload("res://data/creeps/plains_camp.tres"),
	Regions.Region.ASHEN_LANDS: preload("res://data/creeps/ashen_camp.tres"),
	Regions.Region.IRON_MOUNTAINS: preload("res://data/creeps/mountain_camp.tres"),
}
## A camp stands this many cells from its mine, towards the player's base.
const CAMP_DISTANCE := 4
## Mines this close to a Town Hall are home ground (no camp next to a base).
const HOME_MINE_RADIUS := 12
const RIVAL_PROFILE := preload("res://data/ai/stone_alliance.tres")
## The second rival faction in the Ashen Lands.
const ASHEN_PROFILE := preload("res://data/ai/ashen_order.tres")
const EVENT_SETTINGS := preload("res://data/events/world_events.tres")
## The rival settlement: this far from the centre towards its region anchor.
const RIVAL_DISTANCE := 0.55
## The Ashen Order settles deeper in its region (the Ashen Lands are small).
const ASHEN_DISTANCE := 0.86
## Starting layout: scene and offset (cells) from the map centre.
const STARTING_BUILDINGS := [
	[preload("res://scenes/buildings/town_hall.tscn"), Vector2i(0, 0)],
	[preload("res://scenes/buildings/house.tscn"), Vector2i(3, -4)],
]
## The starting gold mine (centre offset from the map centre) and its gold.
const START_MINE_OFFSET := Vector2i(-1, -6)
const START_MINE_GOLD := 9000

@onready var _world: WorldMap = $World
@onready var _camera: RTSCamera = $Camera
@onready var _hud: HUD = $HUD
@onready var _ledger: ResourceLedger = $ResourceLedger
@onready var _population: PopulationManager = $PopulationManager
@onready var _selection: SelectionController = $SelectionController
@onready var _placer: BuildPlacer = $BuildPlacer

var _town_hall: Building
## Light and atmosphere: day and night, lights, smoke, weather, shaders.
var atmosphere: Atmosphere


func _ready() -> void:
	diplomacy = Diplomacy.new()
	diplomacy.name = "Diplomacy"
	add_child(diplomacy)
	_world.diplomacy = diplomacy
	_camera.set_bounds_polygon(_world.get_bounds_polygon())
	_camera.global_position = _world.get_center_world()
	_camera.zoom_level_changed.connect(_hud.set_zoom_value)
	_hud.set_zoom_value(_camera.get_target_zoom())

	_ledger.amount_changed.connect(_hud.set_resource_amount)
	_ledger.capacity_changed.connect(_hud.set_resource_capacity)
	_world.building_placed.connect(func(b: Building) -> void:
		b.unit_trained.connect(_on_unit_trained)
		b.hero_revived.connect(_on_hero_revived)
		b.research_changed.connect(_on_research_changed))
	_selection.setup(_world)
	_selection.selection_changed.connect(_hud.show_selection)
	_selection.scheme_changed.connect(_hud.set_control_scheme)
	_selection.notified.connect(_hud.show_message)
	_hud.set_control_scheme(_selection.left_click_orders)

	progression = Progression.new()
	progression.name = "Progression"
	progression.setup(Unit.PLAYER_TEAM, TECH_TREE)
	add_child(progression)
	_world.register_progression(progression)
	progression.changed.connect(_on_progression_changed)
	if GameSettings.loaded:   # chosen in the main menu (tests keep the defaults)
		spawn_ashen = spawn_ashen and GameSettings.rivals >= 2
		_selection.left_click_orders = GameSettings.left_click_orders
		_hud.set_control_scheme(GameSettings.left_click_orders)
	if load_data.is_empty() and not SaveGame.pending.is_empty():
		load_data = SaveGame.pending   # a save is being loaded
		SaveGame.pending = {}
	var restored := {}
	if load_data.is_empty():
		_spawn_starting_settlement()
	else:
		restored = SaveGame.restore_world(self, load_data)

	_population.setup(_world, _ledger, ECONOMY, _spawn_inhabitant)
	_population.population_changed.connect(_hud.set_population)
	_population.upkeep_changed.connect(_hud.set_upkeep)
	_population.notified.connect(_hud.show_message)
	_hud.bind_population(_population)

	_placer.setup(_world, _ledger, CATALOG)
	_hud.bind_build_menu(CATALOG, _ledger)
	_hud.build_requested.connect(_placer.begin)
	_hud.cancel_construction_requested.connect(_cancel_construction)
	_hud.train_requested.connect(_on_train_requested)
	_hud.research_requested.connect(_on_research_requested)
	_hud.cancel_research_requested.connect(func(b: Building) -> void: b.cancel_research())
	_hud.set_era(progression.era)
	_hud.cancel_training_requested.connect(func(b: Building, i: int) -> void: b.cancel_training(i))
	_placer.placement_started.connect(_hud.set_placing)
	_placer.placement_ended.connect(func() -> void: _hud.set_placing(-1))
	_placer.notified.connect(_hud.show_message)
	_placer.site_placed.connect(_on_site_placed)

	_selection.focus_requested.connect(func(pos: Vector2) -> void:
		_camera.global_position = _camera.clamp_to_bounds(pos))
	_world.player_attacked.connect(_on_player_attacked)
	_hud.bind_idle_workers(_selection)
	_selection.target_mode_changed.connect(func(mode: StringName) -> void:
		_hud.set_target_mode(mode, _selection.get_target_hint()))
	_hud.select_requested.connect(func(nodes: Array[Node2D]) -> void: _selection.select_units(nodes))
	_hud.command_requested.connect(_on_hud_command)
	_hud.learn_requested.connect(func(hero: Hero, ability: AbilityData) -> void:
		var error := hero.learn(ability)
		if error != "":
			_hud.show_message(error))
	_hud.cast_requested.connect(_selection.arm_cast)
	_hud.revive_requested.connect(func(altar: Building, hero: Hero) -> void:
		var error := altar.start_revive(hero)
		if error != "":
			_hud.show_message(error))
	_hud.cancel_revive_requested.connect(func(altar: Building) -> void: altar.cancel_revive())
	_hud.hero_focus_requested.connect(func(hero: Hero) -> void:
		_camera.global_position = _camera.clamp_to_bounds(hero.global_position))
	_world.register_ledger(Unit.PLAYER_TEAM, _ledger)
	_world.camp_cleared.connect(_on_camp_cleared)
	if load_data.is_empty():
		_spawn_bandit_camp()
		if spawn_rival:
			_spawn_rival()
			if spawn_ashen:
				_spawn_faction(GameSettings.tune(ASHEN_PROFILE), Regions.Region.ASHEN_LANDS, "AshenAI", ASHEN_DISTANCE)
	diplomacy.notified.connect(_hud.show_message)
	diplomacy.stance_changed.connect(_on_stance_changed)
	_hud.diplomacy_requested.connect(_on_diplomacy_action)
	for ai in rivals:
		diplomacy.register_faction(ai)
	if not rivals.is_empty():
		_hud.bind_diplomacy(diplomacy, rivals)
	match_rules = MatchRules.new()
	match_rules.name = "MatchRules"
	match_rules.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(match_rules)
	match_rules.setup(_world, _town_hall, _ledger, rivals)
	match_rules.notified.connect(_hud.show_message)
	match_rules.game_over.connect(_on_game_over)
	_hud.end_screen_closed.connect(func() -> void: get_tree().paused = false)
	_hud.save_requested.connect(save_game)
	_hud.buy_requested.connect(func(shop: Building, item: ItemData) -> void:
		var customer := shop.find_customer()
		var error := shop.buy(item)
		_hud.show_message(error if error != "" else "%s покупает: %s" % [customer.get_display_name(), item.display_name]))
	_hud.item_use_requested.connect(func(hero: Hero, slot: int) -> void:
		var error := hero.use_item(slot)
		if error != "":
			_hud.show_message(error))
	_hud.load_requested.connect(func(slot: String) -> void:
		var error := SaveGame.load_slot(get_tree(), slot)
		if error != "":
			_hud.show_message("Не удалось загрузить: %s" % error))
	events = WorldEvents.new()
	events.name = "WorldEvents"
	events.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(events)
	events.setup(_world, _ledger, _town_hall, rivals, EVENT_SETTINGS)
	events.scheduling = spawn_events
	events.notified.connect(_hud.show_message)
	_hud.bind_events(events)
	_hud.event_answered.connect(func(ev: Dictionary, accept: bool) -> void: events.answer(ev, accept))
	_hud.event_focus_requested.connect(func(cell: Vector2i) -> void:
		_camera.global_position = _camera.clamp_to_bounds(_world.cell_to_world(cell)))
	if spawn_creeps and load_data.is_empty():
		_spawn_mine_camps()

	_hud.bind_world(_world, _camera)
	_hud.minimap.camera_requested.connect(func(pos: Vector2) -> void:
		_camera.global_position = _camera.clamp_to_bounds(pos))
	_hud.minimap.move_requested.connect(_selection.order_move)
	_world.fog.visibility_updated.connect(_check_discoveries)
	if not load_data.is_empty():
		SaveGame.restore_systems(self, load_data, restored)
		_hud.show_message("Игра загружена")
	_world.fog.update_now()
	if GameSettings.story_pending:
		GameSettings.story_pending = false
		tell_story = GameSettings.story
		teach = GameSettings.tutorial
	var saved_story: Dictionary = load_data.get("state", {}).get("chronicle", {})
	if not load_data.is_empty():
		tell_story = not saved_story.is_empty()   # a save keeps its own choice
	if tell_story:
		chronicle = Chronicle.new()
		chronicle.name = "Chronicle"
		add_child(chronicle)
		chronicle.setup(self)
		if not saved_story.is_empty():
			chronicle.restore(saved_story)
		_hud.bind_chronicle(chronicle)
	var saved_tips: Dictionary = load_data.get("state", {}).get("tutorial", {})
	if not load_data.is_empty():
		teach = not saved_tips.is_empty()
	if teach:
		tutorial = Tutorial.new()
		tutorial.name = "Tutorial"
		add_child(tutorial)
		tutorial.setup(self)
		if not saved_tips.is_empty():
			tutorial.restore(saved_tips)
		_hud.bind_tutorial(tutorial)
	atmosphere = Atmosphere.new()
	atmosphere.name = "Atmosphere"
	add_child(atmosphere)
	move_child(atmosphere, _hud.get_index())   # its screen grade stays under the HUD
	atmosphere.setup(_world, _camera, _hud)
	AudioManager.music(&"game")


## Announces points of interest the first time a player unit sees them.
func _check_discoveries() -> void:
	for poi in _world.get_pois():
		if not poi.is_discovered and _world.fog.is_visible_cell(poi.cell):
			_hud.show_message(poi.discover(_ledger))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()


## Space: freezes the world (units, economy); camera, HUD and selection
## keep working so the player can look around and give orders.
func set_paused(paused: bool) -> void:
	get_tree().paused = paused
	_hud.set_paused(paused)


func _on_hud_command(command: StringName) -> void:
	match command:
		&"attack_move", &"move", &"gather":
			_selection.arm_target(command)
		&"return":
			_selection.command_return()
		&"stop":
			_selection.command_stop()
		&"hold":
			_selection.command_hold()


## The first rival (the Stone Alliance); all of them are in `rivals`.
var rival: AIController
var rivals: Array[AIController] = []
## Stances and relations with the other factions (milestone 7.3).
var diplomacy: Diplomacy
## The player's era and researched technologies.
var progression: Progression
## false: no rival faction (tests of other systems run without it).
@export var spawn_rival: bool = true
## false: only the Stone Alliance (older suites that count camps or factions).
@export var spawn_ashen: bool = true
## false: no creep camps at the expansion mines (older test suites).
@export var spawn_creeps: bool = true
## false: world events never start on their own (older test suites).
@export var spawn_events: bool = true
## «Хроника пепельных корон»: on for a new game started from the main menu
## (GameSettings.story), off for tests and a directly launched scene.
@export var tell_story: bool = false
## The story, when told (docs/STORY.md).
var chronicle: Chronicle
## Step-by-step tips for new players (menu games with GameSettings.tutorial).
@export var teach: bool = false
var tutorial: Tutorial
## A save to restore instead of a new game (SaveGame.capture format).
var load_data: Dictionary = {}
## Random events, threats and requests (milestone 7.4).
var events: WorldEvents
## Victory, defeat and the game's statistics (siege milestone).
var match_rules: MatchRules


## The Stone Alliance settles in the Iron Mountains, on a spot the player
## can reach (and that can reach the player).
func _spawn_rival() -> void:
	rival = _spawn_faction(GameSettings.tune(RIVAL_PROFILE), Regions.Region.IRON_MOUNTAINS, "RivalAI")


## A computer faction settles towards `region`'s anchor on a spot connected
## by land with the player.
func _spawn_faction(profile: AIProfile, region: Regions.Region, node_name: String,
		distance: float = RIVAL_DISTANCE) -> AIController:
	var anchor := (WorldGenerator.ANCHORS[region] as Vector2) * Vector2(_world.map_data.size)
	var center := Vector2(_world.get_center_cell())
	var wanted := Vector2i(center.lerp(anchor, distance).round())
	var start := _world.free_cell_near(_town_hall)
	var spot := _world.nav.nearest_reachable(start, wanted, 10)
	if spot == Vector2i(-1, -1):
		push_warning("No reachable spot for %s" % profile.faction_name)
		return null
	var ai := AIController.new()
	ai.name = node_name
	ai.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(ai)
	ai.setup(_world, profile, spot, _town_hall)
	ai.notified.connect(_hud.show_message)
	rivals.append(ai)
	return ai


## The camp sits on the reachable cell closest to BANDIT_CAMP_OFFSET (dense
## forest can enclose pockets nobody can walk into), in a small clearing.
func _spawn_bandit_camp() -> void:
	var start := _world.get_cells_around(_town_hall, _world.get_center_cell())[0]
	var wanted := _world.get_center_cell() + BANDIT_CAMP_OFFSET
	var camp := _world.nav.nearest_reachable(start, wanted, 10)
	if camp == Vector2i(-1, -1):
		push_warning("No reachable spot for the bandit camp")
		return
	_world.clear_props_around(camp, 2)
	_world.add_camp(BANDIT_CAMP, camp)


## A creep camp in front of every expansion gold mine, on a cell the player
## can reach, between the mine and the player's base.
func _spawn_mine_camps() -> void:
	var start := _world.get_cells_around(_town_hall, _world.get_center_cell())[0]
	for mine in _world.get_gold_mines():
		# Home mines stay free: the player's next to the hall, the rival's own.
		if Vector2(_town_hall.center_cell - mine.center_cell).length() < HOME_MINE_RADIUS or _is_rival_home(mine):
			continue
		var data: CampData = MINE_CAMPS.get(_world.map_data.get_region(mine.center_cell))
		if data == null:
			continue
		var towards := Vector2(_world.get_center_cell() - mine.center_cell).normalized()
		var wanted := mine.center_cell + Vector2i((towards * CAMP_DISTANCE).round())
		var cell := _world.nav.nearest_reachable(start, wanted, 6)
		if cell == Vector2i(-1, -1):
			push_warning("No reachable spot for the camp at %s" % mine.center_cell)
			continue
		_world.clear_props_around(cell, 1)
		_world.add_camp(data, cell, mine)


## A rival's own mine, or one next to a rival's Town Hall.
func _is_rival_home(mine: GoldMine) -> bool:
	for ai in rivals:
		if mine == ai.home_mine or Vector2(ai.hall.center_cell - mine.center_cell).length() < HOME_MINE_RADIUS:
			return true
	return false


func _on_camp_cleared(camp: CreepCamp, by_team: int) -> void:
	if by_team == Unit.PLAYER_TEAM:
		_hud.show_message("%s зачищен: +%d золота%s" % [camp.data.display_name, camp.data.get_bounty(),
			", шахта свободна" if camp.mine else ""])


## Writes the game to `slot` (slot_1..3 or quick) and tells the player.
func save_game(slot: String) -> String:
	var error := SaveGame.save_to_slot(self, slot)
	_hud.show_message("Игра сохранена" if error == "" else error)
	return error


# --- «Нас атакуют!» ----------------------------------------------------------------
## A hit on a player unit or building off-screen raises an alert: a message,
## a horn, a pulsing mark on the minimap. Not again for the same place within
## ALERT_COOLDOWN game seconds. Home jumps the camera to the last alert.
const ALERT_COOLDOWN := 20.0
const ALERT_SPACING := 420.0
var last_alert_pos: Vector2 = Vector2.INF
var _last_alert_time: float = -INF


func _on_player_attacked(pos: Vector2, is_building: bool) -> void:
	var view := Rect2(_camera.get_screen_center_position() - get_viewport().get_visible_rect().size / _camera.zoom / 2.0,
		get_viewport().get_visible_rect().size / _camera.zoom)
	if view.grow(-40.0).has_point(pos):
		return   # the player is looking at it
	var now := _hud.game_time
	if now - _last_alert_time < ALERT_COOLDOWN and pos.distance_to(last_alert_pos) < ALERT_SPACING:
		return
	_last_alert_time = now
	last_alert_pos = pos
	_hud.show_message(("Атакована постройка!" if is_building else "Нас атакуют!") + "  ·  Home — показать")
	AudioManager.ui(&"horn")
	_hud.minimap.ping(pos)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode == KEY_HOME and last_alert_pos != Vector2.INF:
		_camera.global_position = _camera.clamp_to_bounds(last_alert_pos)
		get_viewport().set_input_as_handled()


## The game is decided: the world freezes under the end screen.
func _on_game_over(victory: bool, reason: String) -> void:
	get_tree().paused = true
	AudioManager.stinger(victory)
	_hud.show_end_screen(victory, reason, match_rules.get_summary(_hud.game_time))


## A treaty changed: rings, vision and the minimap follow at once.
func _on_stance_changed(_team: int, _stance: Diplomacy.Stance) -> void:
	for node in get_tree().get_nodes_in_group(&"units"):
		(node as Unit).refresh_ring()
	_world.fog.update_now()


## Buttons of the diplomacy window, for the faction of `team`.
func _on_diplomacy_action(action: StringName, team: int) -> void:
	var found := rivals.filter(func(ai: AIController) -> bool: return ai.profile.team == team)
	if found.is_empty():
		return
	var faction: AIController = found[0]
	var answer := ""
	match action:
		&"gift_gold", &"gift_wood":
			var type := ResourceType.Type.GOLD if action == &"gift_gold" else ResourceType.Type.WOOD
			var before: float = diplomacy.get_relation(faction.profile.team)
			answer = faction.receive_gift(type, HUD.GIFT_AMOUNT, _ledger)
			if answer == "":
				answer = "%s принимает подарок: отношения %+d" % [faction.profile.faction_name,
					roundi(diplomacy.get_relation(faction.profile.team) - before)]
		&"truce", &"alliance":
			answer = faction.propose(action)
		&"war":
			faction.player_declares_war()
		&"break":
			faction.player_breaks_alliance()
		&"accept", &"decline":
			faction.answer_offer(action == &"accept")
	if answer != "":
		_hud.show_message(answer)


## Research finished: unit stats change, the player is told.
func _on_progression_changed(p: Progression) -> void:
	for node in get_tree().get_nodes_in_group(&"player_units"):
		(node as Unit).refresh_stats()
	_hud.set_era(p.era)


func _on_research_changed(building: Building) -> void:
	if building.research == null and building.team == Unit.PLAYER_TEAM:
		var last := _last_research.get(building) as TechData
		if last and progression.is_researched(last):
			AudioManager.ui(&"research_done")
			_hud.show_message(("Новая эпоха: %s!" % Progression.era_name(last.advances_to_era))
				if last.advances_to_era > 0 else "Изучено: %s" % last.display_name)
	_last_research[building] = building.research


var _last_research: Dictionary = {}


func _on_research_requested(building: Building, tech: TechData) -> void:
	var error := building.start_research(tech)
	if error != "":
		_hud.show_message(error)


func _on_unit_trained(_building: Building, unit: Unit) -> void:
	unit.notified.connect(_hud.show_unit_message)
	if unit.team == Unit.PLAYER_TEAM:
		AudioManager.ui(&"unit_trained")
	if unit is Hero:
		_on_hero_hired(unit as Hero)
	else:
		_hud.show_message("Обучен: %s" % unit.get_display_name())


## A new hero of any team: the player hears about its deeds (stage Э4).
func _on_hero_hired(hero: Hero) -> void:
	if hero.team != Unit.PLAYER_TEAM:
		return
	_hud.show_message("Призван герой: %s (%s)" % [hero.get_display_name(), hero.data.display_name])
	hero.leveled_up.connect(func(h: Hero, level: int) -> void:
		_hud.show_message("%s достигает уровня %d — новое очко навыков" % [h.get_display_name(), level]))
	hero.died.connect(func(u: Unit) -> void:
		_hud.show_message("Пал герой: %s — воскресите его в алтаре" % u.get_display_name()))


func _on_hero_revived(_altar: Building, hero: Hero) -> void:
	if hero.team == Unit.PLAYER_TEAM:
		_hud.show_message("Герой вернулся: %s" % hero.get_display_name())


func _on_train_requested(building: Building, scene: PackedScene) -> void:
	var error := building.enqueue(scene)
	if error != "":
		_hud.show_message(error)


## A new site is built by the selected workers, if any.
func _on_site_placed(site: Building) -> void:
	var builders := 0
	for unit in _selection.get_selected_units():
		if unit is Worker:
			(unit as Worker).command_build(site)
			builders += 1
	if builders == 0:
		_hud.show_message("Стройка заложена: выберите рабочих и отдайте приказ по ней")


func _cancel_construction(site: Building) -> void:
	if _world.cancel_construction(site):
		_selection.select(null)
		_hud.show_message("Стройка отменена, ресурсы возвращены")


func _spawn_starting_settlement() -> void:
	var center := _world.get_center_cell()
	for entry: Array in STARTING_BUILDINGS:
		var building := _world.place_building(entry[0], center + entry[1], _ledger)
		if _town_hall == null:
			_town_hall = building
	_world.place_gold_mine(center + START_MINE_OFFSET, START_MINE_GOLD)
	_add_starting(ResourceType.Type.GOLD, ECONOMY.starting_gold)
	_add_starting(ResourceType.Type.WOOD, ECONOMY.starting_wood)
	for i in ECONOMY.starting_workers:
		_spawn_inhabitant()
	for i in ECONOMY.starting_soldiers:
		_spawn_inhabitant(SWORDSMAN_SCENE)


func _add_starting(type: ResourceType.Type, amount: int) -> void:
	if amount > 0:
		_ledger.add(type, amount)


## Creates one unit next to the Town Hall (start and population growth).
func _spawn_inhabitant(scene: PackedScene = WORKER_SCENE) -> void:
	var unit := _world.spawn_unit(scene, _world.free_cell_near(_town_hall))
	unit.notified.connect(_hud.show_unit_message)
