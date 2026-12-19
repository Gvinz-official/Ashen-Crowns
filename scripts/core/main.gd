extends Node
## Root of the game scene. Only wires independent systems together:
## world geometry -> camera bounds, camera zoom -> HUD.

@onready var _world: WorldMap = $World
@onready var _camera: RTSCamera = $Camera
@onready var _hud: HUD = $HUD


func _ready() -> void:
	_camera.set_bounds_polygon(_world.get_bounds_polygon())
	_camera.global_position = _world.get_center_world()
	_camera.zoom_level_changed.connect(_hud.set_zoom_value)
	_hud.set_zoom_value(_camera.get_target_zoom())
