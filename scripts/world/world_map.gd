class_name WorldMap
extends Node2D
## Owns the terrain TileMapLayers and the y-sorted object layer.
## Builds the Milestone 0 test map on ready and exposes map geometry
## (bounds polygon, cell <-> world) so other systems never re-implement
## isometric formulas.

signal map_built(size: Vector2i)

## Prop id -> scene. Scenes hold the sprite and its ground pivot.
const PROP_SCENES := {
	&"tree_broadleaf_a": preload("res://scenes/world/props/tree_broadleaf_a.tscn"),
	&"tree_broadleaf_b": preload("res://scenes/world/props/tree_broadleaf_b.tscn"),
	&"tree_pine_a": preload("res://scenes/world/props/tree_pine_a.tscn"),
	&"bush_a": preload("res://scenes/world/props/bush_a.tscn"),
	&"rock_large": preload("res://scenes/world/props/rock_large.tscn"),
	&"rock_small": preload("res://scenes/world/props/rock_small.tscn"),
}

@export var map_size: Vector2i = Vector2i(48, 48)
@export var map_seed: int = 1337

var map_data: MapData

@onready var _terrain_root: Node2D = $Terrain
@onready var _objects: Node2D = $Objects
## Reference layer for coordinate conversion; all layers share one TileSet.
@onready var _grid: TileMapLayer = $Terrain/GrassLayer


func _ready() -> void:
	build(TestMapGenerator.new(map_size, map_seed).generate())


func build(data: MapData) -> void:
	map_data = data
	for layer_name: String in TerrainTypes.LAYER_NAMES.values():
		(_terrain_root.get_node(layer_name) as TileMapLayer).clear()
	for child in _objects.get_children():
		child.queue_free()

	for y in data.size.y:
		for x in data.size.x:
			var cell := Vector2i(x, y)
			var type: TerrainTypes.Type = data.get_terrain(cell) as TerrainTypes.Type
			var layer := _terrain_root.get_node(TerrainTypes.LAYER_NAMES[type]) as TileMapLayer
			layer.set_cell(cell, TerrainTypes.ATLAS_SOURCE_ID, TerrainTypes.atlas_coords_for(type, cell))

	for prop: Dictionary in data.props:
		var scene: PackedScene = PROP_SCENES.get(prop.id)
		if scene == null:
			push_warning("Unknown prop id: %s" % prop.id)
			continue
		var node := scene.instantiate() as Node2D
		node.position = cell_to_world(prop.cell) + prop.offset
		_objects.add_child(node)

	map_built.emit(data.size)


func cell_to_world(cell: Vector2i) -> Vector2:
	return _grid.to_global(_grid.map_to_local(cell))


func world_to_cell(world_pos: Vector2) -> Vector2i:
	return _grid.local_to_map(_grid.to_local(world_pos))


## Diamond through the centres of the four corner cells, in world space.
## The camera keeps its centre inside this polygon.
func get_bounds_polygon() -> PackedVector2Array:
	var last := map_data.size - Vector2i.ONE
	return PackedVector2Array([
		cell_to_world(Vector2i(0, 0)),
		cell_to_world(Vector2i(last.x, 0)),
		cell_to_world(last),
		cell_to_world(Vector2i(0, last.y)),
	])


func get_center_world() -> Vector2:
	return cell_to_world(map_data.size / 2)
