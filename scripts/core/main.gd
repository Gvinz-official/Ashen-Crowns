extends Node
## Root of the game scene. Wires independent systems together and sets up
## the starting settlement (Town Hall + workers) on the test map.

const TOWN_HALL_SCENE := preload("res://scenes/buildings/town_hall.tscn")
const WORKER_SCENE := preload("res://scenes/units/worker.tscn")

@export var starting_workers: int = 3

@onready var _world: WorldMap = $World
@onready var _camera: RTSCamera = $Camera
@onready var _hud: HUD = $HUD
@onready var _ledger: ResourceLedger = $ResourceLedger
@onready var _selection: SelectionController = $SelectionController


func _ready() -> void:
	_camera.set_bounds_polygon(_world.get_bounds_polygon())
	_camera.global_position = _world.get_center_world()
	_camera.zoom_level_changed.connect(_hud.set_zoom_value)
	_hud.set_zoom_value(_camera.get_target_zoom())

	_ledger.amount_changed.connect(_hud.set_resource_amount)
	_selection.setup(_world)
	_selection.selection_changed.connect(_hud.show_selection)
	_spawn_starting_settlement()


func _spawn_starting_settlement() -> void:
	var center := _world.get_center_cell()
	var hall := _world.place_building(TOWN_HALL_SCENE, center, _ledger)
	# Workers stand in front of the hall (towards the camera).
	var spawn_cells := _world.get_cells_around(hall, center + Vector2i(3, 3))
	for i in mini(starting_workers, spawn_cells.size()):
		var worker := _world.spawn_unit(WORKER_SCENE, spawn_cells[i])
		worker.notified.connect(_hud.show_unit_message)
