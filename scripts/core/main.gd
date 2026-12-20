extends Node
## Root of the game scene. Wires independent systems together and sets up
## the starting settlement on the test map. Buildings are placed ready-made
## until the construction system (Milestone 3).

const ECONOMY := preload("res://data/balance/economy.tres")
const CATALOG := preload("res://data/buildings/catalog.tres")
const TECH_TREE := preload("res://data/progression/tech_tree.tres")
const WORKER_SCENE := preload("res://scenes/units/worker.tscn")
const SWORDSMAN_SCENE := preload("res://scenes/units/swordsman.tscn")
const BANDIT_SCENE := preload("res://scenes/units/bandit.tscn")
## Test enemy: a bandit camp in the forest (offset from the map centre).
const BANDIT_CAMP_OFFSET := Vector2i(-13, -12)
const BANDIT_COUNT := 4
const RIVAL_PROFILE := preload("res://data/ai/stone_alliance.tres")
## The rival settlement: this far from the centre towards its region anchor.
const RIVAL_DISTANCE := 0.55
## Starting layout: scene and offset (cells) from the map centre.
const STARTING_BUILDINGS := [
	[preload("res://scenes/buildings/town_hall.tscn"), Vector2i(0, 0)],
	[preload("res://scenes/buildings/warehouse.tscn"), Vector2i(0, -6)],
	[preload("res://scenes/buildings/farm.tscn"), Vector2i(6, 2)],
	[preload("res://scenes/buildings/house.tscn"), Vector2i(-5, -1)],
	[preload("res://scenes/buildings/house.tscn"), Vector2i(3, -4)],
]

@onready var _world: WorldMap = $World
@onready var _camera: RTSCamera = $Camera
@onready var _hud: HUD = $HUD
@onready var _ledger: ResourceLedger = $ResourceLedger
@onready var _population: PopulationManager = $PopulationManager
@onready var _selection: SelectionController = $SelectionController
@onready var _placer: BuildPlacer = $BuildPlacer

var _town_hall: Building


func _ready() -> void:
	_camera.set_bounds_polygon(_world.get_bounds_polygon())
	_camera.global_position = _world.get_center_world()
	_camera.zoom_level_changed.connect(_hud.set_zoom_value)
	_hud.set_zoom_value(_camera.get_target_zoom())

	_ledger.amount_changed.connect(_hud.set_resource_amount)
	_ledger.capacity_changed.connect(_hud.set_resource_capacity)
	_world.building_placed.connect(func(b: Building) -> void:
		_update_storage_capacity()
		b.unit_trained.connect(_on_unit_trained)
		b.research_changed.connect(_on_research_changed))
	_world.building_completed.connect(func(_b: Building) -> void: _update_storage_capacity())
	_world.building_removed.connect(func(_b: Building) -> void: _update_storage_capacity())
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
	_spawn_starting_settlement()

	_population.setup(_world, _ledger, ECONOMY, _spawn_inhabitant)
	_population.population_changed.connect(_hud.set_population)
	_population.starvation_changed.connect(_hud.set_starving)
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
	_selection.attack_mode_changed.connect(_hud.set_attack_armed)
	_hud.command_requested.connect(_on_hud_command)
	_spawn_bandit_camp()
	if spawn_rival:
		_spawn_rival()

	_hud.bind_world(_world, _camera)
	_hud.minimap.camera_requested.connect(func(pos: Vector2) -> void:
		_camera.global_position = _camera.clamp_to_bounds(pos))
	_hud.minimap.move_requested.connect(_selection.order_move)
	_world.fog.visibility_updated.connect(_check_discoveries)
	_world.fog.update_now()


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
		&"attack_move":
			_selection.arm_attack_move()
		&"stop":
			_selection.command_stop()
		&"hold":
			_selection.command_hold()


var rival: AIController
## The player's era and researched technologies.
var progression: Progression
## false: no rival faction (tests of other systems run without it).
@export var spawn_rival: bool = true


## The Stone Alliance settles in the Iron Mountains, on a spot the player
## can reach (and that can reach the player).
func _spawn_rival() -> void:
	var anchor := (WorldGenerator.ANCHORS[Regions.Region.IRON_MOUNTAINS] as Vector2) * Vector2(_world.map_data.size)
	var center := Vector2(_world.get_center_cell())
	var wanted := Vector2i(center.lerp(anchor, RIVAL_DISTANCE).round())
	var start := _world.free_cell_near(_town_hall)
	var spot := _world.nav.nearest_reachable(start, wanted, 10)
	if spot == Vector2i(-1, -1):
		push_warning("No reachable spot for the rival settlement")
		return
	rival = AIController.new()
	rival.name = "RivalAI"
	rival.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(rival)
	rival.setup(_world, RIVAL_PROFILE, spot, _town_hall)
	rival.notified.connect(_hud.show_message)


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
	for cell in _world.nav.walkable_cells_around(camp, BANDIT_COUNT):
		_world.spawn_unit(BANDIT_SCENE, cell)


## Research finished: storage and unit stats change, the player is told.
func _on_progression_changed(p: Progression) -> void:
	_update_storage_capacity()
	for node in get_tree().get_nodes_in_group(&"player_units"):
		(node as Unit).refresh_stats()
	_hud.set_era(p.era)


func _on_research_changed(building: Building) -> void:
	if building.research == null and building.team == Unit.PLAYER_TEAM:
		var last := _last_research.get(building) as TechData
		if last and progression.is_researched(last):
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
	_hud.show_message("Обучен: %s" % unit.get_display_name())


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
	_add_starting(ResourceType.Type.WOOD, ECONOMY.starting_wood)
	_add_starting(ResourceType.Type.STONE, ECONOMY.starting_stone)
	_add_starting(ResourceType.Type.FOOD, ECONOMY.starting_food)
	for i in ECONOMY.starting_workers:
		_spawn_inhabitant()
	for i in ECONOMY.starting_soldiers:
		_spawn_inhabitant(SWORDSMAN_SCENE)


func _add_starting(type: ResourceType.Type, amount: int) -> void:
	if amount > 0:
		_ledger.add(type, amount)


func _update_storage_capacity() -> void:
	for type: int in ResourceType.Type.values():
		_ledger.set_capacity(type, _world.get_storage_capacity(type))


## Creates one unit next to the Town Hall (start and population growth).
func _spawn_inhabitant(scene: PackedScene = WORKER_SCENE) -> void:
	var unit := _world.spawn_unit(scene, _world.free_cell_near(_town_hall))
	unit.notified.connect(_hud.show_unit_message)
