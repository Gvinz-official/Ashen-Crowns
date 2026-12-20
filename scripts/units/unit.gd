class_name Unit
extends Node2D
## Base for every controllable unit: path movement on the NavGrid,
## selection highlight, sprite-sheet animation and facing.
##
## Sprite sheet layout (see docs/ART_STYLE_GUIDE.md): 8 columns x 2 rows,
## row 0 faces the camera (SE, flipped for SW), row 1 faces away (NE/NW).

## Text for the player (e.g. "no path"); HUD shows it as a toast.
signal notified(unit: Unit, text: String)

const ARRIVE_DISTANCE := 1.0
## Animation name -> [first column, frame count, frames per second].
const ANIMATIONS := {
	&"idle": [0, 1, 1.0],
	&"walk": [1, 4, 8.0],
	&"work": [5, 3, 3.0],
}

@export var data: UnitData

var world: WorldMap

var _path: PackedVector2Array = PackedVector2Array()
var _path_index: int = 0
var _anim: StringName = &"idle"
var _anim_time: float = 0.0
var _anim_fps_override: float = 0.0
var _facing_back: bool = false
var _cell: Vector2i = Vector2i.ZERO
## True when the last path point is a free spot (see append_path_point).
var _free_tail: bool = false

@onready var _sprite: Sprite2D = $Sprite
@onready var _ring: Sprite2D = $SelectionRing


func _ready() -> void:
	add_to_group(&"units")
	_cell = world.world_to_cell(global_position) if world else Vector2i.ZERO
	_apply_frame()


func setup(world_map: WorldMap) -> void:
	world = world_map


func get_display_name() -> String:
	return data.display_name


## The unit's logical cell: the last path cell it reached. Visual offsets
## (e.g. a worker stepping up to a trunk) never move it into a blocked cell.
func get_cell() -> Vector2i:
	return _cell


func set_selected(selected: bool) -> void:
	_ring.visible = selected


func is_selected() -> bool:
	return _ring.visible


## Pixel-accurate hit test, plus a small radius around the feet so tiny
## sprites stay easy to click.
func hit_test(world_pos: Vector2) -> bool:
	if world_pos.distance_to(global_position + Vector2(0, -6)) <= 7.0:
		return true
	return _sprite.is_pixel_opaque(_sprite.to_local(world_pos))


func is_moving() -> bool:
	return _path_index < _path.size()


## Player move order. Subclasses cancel their tasks before calling super.
func command_move(world_pos: Vector2) -> void:
	var target := world.nav.nearest_walkable(world.world_to_cell(world_pos), 4)
	if target == Vector2i(-1, -1) or not move_to_cell(target):
		stop_moving()
		notify("Туда не пройти")


## Starts walking to `target`; false if there is no path.
func move_to_cell(target: Vector2i) -> bool:
	return follow_cell_path(world.nav.find_path(get_cell(), target))


func follow_cell_path(cells: Array[Vector2i]) -> bool:
	if cells.is_empty():
		return false
	_path = PackedVector2Array()
	for c in cells:
		_path.append(world.cell_to_world(c))
	_path_index = 0
	_free_tail = false
	return true


## Adds a final free-standing point after the cell path (e.g. a spot next
## to a trunk). It may lie inside a blocked cell's diamond, so it is not
## re-validated and does not change the unit's logical cell.
func append_path_point(point: Vector2) -> void:
	_path.append(point)
	_free_tail = true


func stop_moving() -> void:
	_path = PackedVector2Array()
	_path_index = 0
	_free_tail = false


func notify(text: String) -> void:
	notified.emit(self, text)


## Short status line for the HUD selection panel.
func get_status_text() -> String:
	return "Идёт" if is_moving() else "Ожидает"


func face_towards(world_pos: Vector2) -> void:
	var dir := world_pos - global_position
	if dir.length_squared() < 0.01:
		return
	_facing_back = dir.y < -0.01
	_sprite.flip_h = dir.x < 0.0


func play(anim: StringName, fps_override: float = 0.0) -> void:
	_anim_fps_override = fps_override
	if anim == _anim:
		return
	_anim = anim
	_anim_time = 0.0
	_apply_frame()


func _process(delta: float) -> void:
	if is_moving():
		_step_along_path(delta)
	_anim_time += delta
	_apply_frame()


func _step_along_path(delta: float) -> void:
	var remaining := data.move_speed * delta
	while remaining > 0.0 and _path_index < _path.size():
		var target := _path[_path_index]
		# The map changed under the path (e.g. a new building): re-plan once.
		var is_free_tail := _free_tail and _path_index == _path.size() - 1
		if not is_free_tail and not world.nav.is_walkable(world.world_to_cell(target)) and not _replan():
			return
		var to_target := target - global_position
		var dist := to_target.length()
		if dist <= ARRIVE_DISTANCE:
			global_position = target
			if not is_free_tail:
				_cell = world.world_to_cell(target)
			_path_index += 1
			continue
		face_towards(target)
		var step := minf(remaining, dist)
		global_position += to_target / dist * step
		remaining -= step
	if _path_index >= _path.size():
		stop_moving()
		_on_path_finished()
	else:
		play(&"walk")


## Re-plans from the current cell to the path's destination. On failure
## the unit stops and reports it; returns false in that case.
func _replan() -> bool:
	var tail_index := _path.size() - (2 if _free_tail and _path.size() > 1 else 1)
	var goal := world.world_to_cell(_path[tail_index])
	var path := world.nav.find_path(get_cell(), goal)
	if path.is_empty():
		stop_moving()
		play(&"idle")
		_on_path_blocked()
		return false
	follow_cell_path(path)
	return true


## Called when the path became blocked and no detour exists.
func _on_path_blocked() -> void:
	notify("Путь перекрыт")


## Called once when the current path is completed.
func _on_path_finished() -> void:
	play(&"idle")


func _apply_frame() -> void:
	var a: Array = ANIMATIONS[_anim]
	var fps: float = _anim_fps_override if _anim_fps_override > 0.0 else a[2]
	var index := int(_anim_time * fps) % int(a[1])
	_sprite.frame = (1 if _facing_back else 0) * _sprite.hframes + int(a[0]) + index
