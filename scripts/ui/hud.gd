class_name HUD
extends CanvasLayer
## Minimal Milestone 0 HUD: project title, controls hint and debug readout.
## Resource counters, command panel and minimap arrive in later milestones.

const FPS_REFRESH_INTERVAL := 0.5

var _zoom_value: float = 1.0
var _fps_timer: float = 0.0

@onready var _info_label: Label = %InfoLabel


func _ready() -> void:
	_refresh_info()


func set_zoom_value(value: float) -> void:
	_zoom_value = value
	_refresh_info()


func _process(delta: float) -> void:
	_fps_timer += delta
	if _fps_timer >= FPS_REFRESH_INTERVAL:
		_fps_timer = 0.0
		_refresh_info()


func _refresh_info() -> void:
	_info_label.text = "Масштаб x%d   ·   FPS %d" % [roundi(_zoom_value), Engine.get_frames_per_second()]
