class_name MapData
extends RefCounted
## Plain, serialisable description of a map: terrain per cell and props.
## Kept separate from nodes so generation, rendering and (later) saving
## do not depend on each other.

var size: Vector2i
var terrain: PackedByteArray
## Each prop: { "id": StringName, "cell": Vector2i, "offset": Vector2 }
var props: Array[Dictionary] = []


func _init(map_size: Vector2i) -> void:
	size = map_size
	terrain.resize(size.x * size.y)
	terrain.fill(TerrainTypes.Type.GRASS)


func is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y


func get_terrain(cell: Vector2i) -> int:
	return terrain[cell.y * size.x + cell.x]


func set_terrain(cell: Vector2i, type: int) -> void:
	terrain[cell.y * size.x + cell.x] = type


func add_prop(id: StringName, cell: Vector2i, offset: Vector2 = Vector2.ZERO) -> void:
	props.append({"id": id, "cell": cell, "offset": offset})
