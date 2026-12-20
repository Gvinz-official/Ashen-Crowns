class_name ResourceNode
extends WorldProp
## Gatherable prop (Milestone 1: trees). Holds a finite amount; when it
## runs out the sprite switches to the depleted look (stump) and the cell
## becomes walkable.

signal depleted(node: ResourceNode)

@export var data: ResourceNodeData
@export var depleted_texture: Texture2D
## Ground contact point inside depleted_texture.
@export var depleted_pivot: Vector2 = Vector2.ZERO

var amount: int = 0

@onready var _sprite: Sprite2D = $Sprite
var _shake_tween: Tween


func _ready() -> void:
	amount = data.amount


func get_resource_type() -> ResourceType.Type:
	return data.resource_type


func is_depleted() -> bool:
	return amount <= 0


## Removes up to `requested` units and returns how many were taken.
func harvest(requested: int) -> int:
	if requested <= 0 or is_depleted():
		return 0
	var taken := mini(requested, amount)
	amount -= taken
	_shake()
	if amount == 0:
		_deplete()
	return taken


# --- Gather-source interface (shared with GoldMine) ----------------------

func get_gather_interval(worker_default: float) -> float:
	return worker_default


func try_reserve(_worker: Node) -> bool:
	return true


func release(_worker: Node) -> void:
	pass


func find_work_path(nav: NavGrid, from: Vector2i) -> Array[Vector2i]:
	return nav.find_path_to_adjacent(from, [cell])


func get_work_focus() -> Vector2:
	return global_position


## Pixel-accurate hit test against the visible sprite.
func hit_test(world_pos: Vector2) -> bool:
	return _sprite.is_pixel_opaque(_sprite.to_local(world_pos))


func _deplete() -> void:
	blocks_movement = false
	if depleted_texture:
		_sprite.texture = depleted_texture
		_sprite.offset = -depleted_pivot
	depleted.emit(self)


func _shake() -> void:
	if _shake_tween:
		_shake_tween.kill()
	_sprite.position = Vector2.ZERO
	_shake_tween = create_tween()
	_shake_tween.tween_property(_sprite, "position", Vector2(1, 0), 0.04)
	_shake_tween.tween_property(_sprite, "position", Vector2(-1, 0), 0.06)
	_shake_tween.tween_property(_sprite, "position", Vector2.ZERO, 0.04)
