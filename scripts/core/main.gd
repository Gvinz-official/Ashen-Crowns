extends Node
## Root of the game scene. Wires independent systems together and sets up
## the starting settlement on the test map. Buildings are placed ready-made
## until the construction system (Milestone 3).

const ECONOMY := preload("res://data/balance/economy.tres")
const CATALOG := preload("res://data/buildings/catalog.tres")
const WORKER_SCENE := preload("res://scenes/units/worker.tscn")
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
	_world.building_placed.connect(func(_b: Building) -> void: _update_storage_capacity())
	_world.building_completed.connect(func(_b: Building) -> void: _update_storage_capacity())
	_world.building_removed.connect(func(_b: Building) -> void: _update_storage_capacity())
	_selection.setup(_world)
	_selection.selection_changed.connect(_hud.show_selection)
	_selection.scheme_changed.connect(_hud.set_control_scheme)
	_selection.notified.connect(_hud.show_message)
	_hud.set_control_scheme(_selection.left_click_orders)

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
	_placer.placement_started.connect(_hud.set_placing)
	_placer.placement_ended.connect(func() -> void: _hud.set_placing(-1))
	_placer.notified.connect(_hud.show_message)
	_placer.site_placed.connect(_on_site_placed)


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


func _add_starting(type: ResourceType.Type, amount: int) -> void:
	if amount > 0:
		_ledger.add(type, amount)


func _update_storage_capacity() -> void:
	for type: int in ResourceType.Type.values():
		_ledger.set_capacity(type, _world.get_storage_capacity(type))


## Creates one worker next to the Town Hall (start and population growth).
func _spawn_inhabitant() -> void:
	var center := _world.get_center_cell()
	var cells := _world.get_cells_around(_town_hall, center + Vector2i(3, 3))
	var occupied := {}
	for w in get_tree().get_nodes_in_group(&"workers"):
		occupied[(w as Unit).get_cell()] = true
	var cell: Vector2i = cells[0]
	for c in cells:
		if not occupied.has(c):
			cell = c
			break
	var worker := _world.spawn_unit(WORKER_SCENE, cell)
	worker.notified.connect(_hud.show_unit_message)
