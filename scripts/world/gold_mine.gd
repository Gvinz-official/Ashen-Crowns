class_name GoldMine
extends Node2D
## Neutral gold mine (GDD section 6) on 3x3 cells with a finite amount.
## One worker at a time goes inside for `mine_time` seconds and comes out
## with `gold_per_trip`; the others wait at the entrance. Upkeep is applied
## when the gold is delivered (Building.deposit). An empty mine collapses.
##
## Implements the gather-source interface used by Worker.

signal depleted(mine: GoldMine)

const FOOTPRINT := Vector2i(3, 3)
## Entrance, relative to the mine's centre (matches the sprite's door).
const ENTRANCE_OFFSET := Vector2(-19, 5)

@export var amount: int = 8000
@export var gold_per_trip: int = 10
@export var mine_time: float = 1.0
@export var depleted_texture: Texture2D

var center_cell: Vector2i
## Worker currently inside (or null).
var occupant: Node

@onready var _sprite: Sprite2D = $Sprite


func get_display_name() -> String:
	return "Золотая шахта" if not is_depleted() else "Обрушенная шахта"


func get_status_text() -> String:
	if is_depleted():
		return "Золото выработано"
	return "Золото: %d%s" % [amount, " · внутри рабочий" if is_instance_valid(occupant) else ""]


func set_selected(selected: bool) -> void:
	modulate = Color(1.12, 1.12, 1.05) if selected else Color.WHITE


func get_footprint_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var origin := center_cell - FOOTPRINT / 2
	for y in FOOTPRINT.y:
		for x in FOOTPRINT.x:
			cells.append(origin + Vector2i(x, y))
	return cells


func hit_test(world_pos: Vector2) -> bool:
	return _sprite.is_pixel_opaque(_sprite.to_local(world_pos))


# --- Gather-source interface -------------------------------------------------------

func get_resource_type() -> ResourceType.Type:
	return ResourceType.Type.GOLD


func is_depleted() -> bool:
	return amount <= 0


## A full trip of gold comes out at once.
func harvest(_requested: int) -> int:
	if is_depleted():
		return 0
	var taken := mini(gold_per_trip, amount)
	amount -= taken
	if amount == 0:
		_collapse()
	return taken


func get_gather_interval(_worker_default: float) -> float:
	return mine_time


## Only one worker fits inside; the rest wait.
func try_reserve(worker: Node) -> bool:
	if is_depleted():
		return false
	if is_instance_valid(occupant) and occupant != worker:
		return false
	occupant = worker
	return true


func release(worker: Node) -> void:
	if occupant == worker:
		occupant = null


func is_busy() -> bool:
	return is_instance_valid(occupant)


func find_work_path(nav: NavGrid, from: Vector2i) -> Array[Vector2i]:
	return nav.find_path_to_adjacent(from, get_footprint_cells())


func get_work_focus() -> Vector2:
	return global_position + ENTRANCE_OFFSET


func _collapse() -> void:
	if depleted_texture:
		_sprite.texture = depleted_texture
	if is_instance_valid(occupant):
		occupant = null
	depleted.emit(self)
