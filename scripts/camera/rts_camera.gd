class_name RTSCamera
extends Camera2D
## Strategy camera: smooth WASD/arrow panning, mouse-wheel zoom towards the
## cursor, centre clamped to a world-space bounds polygon.
##
## The camera knows nothing about tiles; whoever owns the map passes a
## polygon via set_bounds_polygon().

signal zoom_level_changed(zoom_value: float)

## Pan speed in screen pixels per second; divided by zoom so it feels the
## same at every zoom level.
@export var pan_speed: float = 900.0
## Higher = snappier start/stop of panning.
@export var pan_responsiveness: float = 12.0
## Integer levels keep pixel art crisp (every texel = N x N screen pixels).
@export var zoom_levels: Array[float] = [1.0, 2.0, 3.0, 4.0]
@export var default_zoom_index: int = 1
@export var zoom_responsiveness: float = 14.0

var _bounds: PackedVector2Array = PackedVector2Array()
var _velocity: Vector2 = Vector2.ZERO
var _zoom_index: int = 0
var _current_zoom: float = 1.0
## World point that must stay under _zoom_anchor_screen while zooming.
var _zoom_anchor_world: Vector2 = Vector2.ZERO
var _zoom_anchor_screen: Vector2 = Vector2.ZERO
var _zoom_anchored: bool = false


func _ready() -> void:
	# The camera must keep working when the game is paused (later milestones).
	process_mode = Node.PROCESS_MODE_ALWAYS
	_zoom_index = clampi(default_zoom_index, 0, zoom_levels.size() - 1)
	_current_zoom = zoom_levels[_zoom_index]
	zoom = Vector2.ONE * _current_zoom
	make_current()


func set_bounds_polygon(polygon: PackedVector2Array) -> void:
	_bounds = polygon
	global_position = clamp_to_bounds(global_position)


func get_target_zoom() -> float:
	return zoom_levels[_zoom_index]


func _unhandled_input(event: InputEvent) -> void:
	# _unhandled_input: wheel events over HUD controls never reach here.
	if event.is_action_pressed("camera_zoom_in"):
		step_zoom(1, _mouse_screen_position())
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("camera_zoom_out"):
		step_zoom(-1, _mouse_screen_position())
		get_viewport().set_input_as_handled()


## Changes the zoom level by `direction` steps, keeping the world point under
## `screen_anchor` (viewport coordinates) fixed on screen.
func step_zoom(direction: int, screen_anchor: Vector2) -> void:
	var new_index := clampi(_zoom_index + direction, 0, zoom_levels.size() - 1)
	if new_index == _zoom_index:
		return
	_zoom_index = new_index
	_zoom_anchor_screen = screen_anchor
	_zoom_anchor_world = _screen_to_world(screen_anchor)
	_zoom_anchored = true
	zoom_level_changed.emit(zoom_levels[_zoom_index])


func _process(delta: float) -> void:
	_update_zoom(delta)
	_update_pan(delta)


func _update_zoom(delta: float) -> void:
	var target := zoom_levels[_zoom_index]
	if is_equal_approx(_current_zoom, target):
		_zoom_anchored = false
		return
	_current_zoom = lerpf(_current_zoom, target, 1.0 - exp(-zoom_responsiveness * delta))
	if absf(_current_zoom - target) < 0.005:
		_current_zoom = target
	zoom = Vector2.ONE * _current_zoom
	if _zoom_anchored:
		global_position = clamp_to_bounds(
			_zoom_anchor_world - (_zoom_anchor_screen - _viewport_center()) / _current_zoom)


func _update_pan(delta: float) -> void:
	var input := Input.get_vector("camera_pan_left", "camera_pan_right", "camera_pan_up", "camera_pan_down")
	var target_velocity := input * pan_speed / _current_zoom
	_velocity = _velocity.lerp(target_velocity, 1.0 - exp(-pan_responsiveness * delta))
	if _velocity.length_squared() < 0.01:
		_velocity = Vector2.ZERO
		return
	global_position = clamp_to_bounds(global_position + _velocity * delta)


## Returns the closest point to `point` inside the bounds polygon.
func clamp_to_bounds(point: Vector2) -> Vector2:
	if _bounds.size() < 3 or Geometry2D.is_point_in_polygon(point, _bounds):
		return point
	var best := point
	var best_dist := INF
	for i in _bounds.size():
		var a := _bounds[i]
		var b := _bounds[(i + 1) % _bounds.size()]
		var candidate := Geometry2D.get_closest_point_to_segment(point, a, b)
		var d := candidate.distance_squared_to(point)
		if d < best_dist:
			best_dist = d
			best = candidate
	return best


func _viewport_center() -> Vector2:
	return get_viewport().get_visible_rect().size * 0.5


func _mouse_screen_position() -> Vector2:
	return get_viewport().get_mouse_position()


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return global_position + (screen_pos - _viewport_center()) / _current_zoom
