class_name WorldMap
extends Node2D
## Owns the terrain TileMapLayers, the y-sorted object layer and the
## NavGrid. Builds the test map on ready and is the single place that knows
## map geometry (cell <-> world), occupancy and what stands where, so other
## systems never re-implement isometric formulas or scan the scene tree.

signal map_built(size: Vector2i)
## Emitted after a building is placed (storage/housing totals may change).
signal building_placed(building: Building)

## Prop id -> scene. Scenes hold the sprite, its ground pivot and flags.
const PROP_SCENES := {
	&"tree_broadleaf_a": preload("res://scenes/world/props/tree_broadleaf_a.tscn"),
	&"tree_broadleaf_b": preload("res://scenes/world/props/tree_broadleaf_b.tscn"),
	&"tree_pine_a": preload("res://scenes/world/props/tree_pine_a.tscn"),
	&"bush_a": preload("res://scenes/world/props/bush_a.tscn"),
	&"rock_large": preload("res://scenes/world/props/rock_large.tscn"),
	&"rock_small": preload("res://scenes/world/props/rock_small.tscn"),
}
const MARKER_TEXTURE := preload("res://assets/ui/move_marker.png")

@export var map_size: Vector2i = Vector2i(48, 48)
@export var map_seed: int = 1337

var map_data: MapData
var nav: NavGrid

var _props_by_cell: Dictionary = {}      # Vector2i -> WorldProp
var _resources_by_cell: Dictionary = {}  # Vector2i -> ResourceNode (not depleted)
var _buildings: Array[Building] = []
var _marker: Sprite2D
var _marker_tween: Tween

@onready var _terrain_root: Node2D = $Terrain
@onready var _ground_fx: Node2D = $GroundFX
@onready var _objects: Node2D = $Objects
## Reference layer for coordinate conversion; all layers share one TileSet.
@onready var _grid: TileMapLayer = $Terrain/GrassLayer


func _ready() -> void:
	_marker = Sprite2D.new()
	_marker.texture = MARKER_TEXTURE
	_marker.visible = false
	_ground_fx.add_child(_marker)
	build(TestMapGenerator.new(map_size, map_seed).generate())


func build(data: MapData) -> void:
	map_data = data
	nav = NavGrid.new(data.size)
	_props_by_cell.clear()
	_resources_by_cell.clear()
	_buildings.clear()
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
			if type == TerrainTypes.Type.WATER:
				nav.set_blocked(cell, true)

	for prop: Dictionary in data.props:
		_spawn_prop(prop)

	map_built.emit(data.size)


func _spawn_prop(prop: Dictionary) -> void:
	var scene: PackedScene = PROP_SCENES.get(prop.id)
	if scene == null:
		push_warning("Unknown prop id: %s" % prop.id)
		return
	var node := scene.instantiate() as WorldProp
	node.cell = prop.cell
	node.position = cell_to_world(prop.cell) + prop.offset
	_objects.add_child(node)
	_props_by_cell[node.cell] = node
	if node.blocks_movement:
		nav.set_blocked(node.cell, true)
	if node is ResourceNode:
		_resources_by_cell[node.cell] = node
		(node as ResourceNode).depleted.connect(_on_resource_depleted)


func _on_resource_depleted(node: ResourceNode) -> void:
	_resources_by_cell.erase(node.cell)
	nav.set_blocked(node.cell, false)  # the stump is walkable


# --- Geometry ---------------------------------------------------------------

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


func get_center_cell() -> Vector2i:
	return map_data.size / 2


func get_center_world() -> Vector2:
	return cell_to_world(get_center_cell())


# --- Placement ---------------------------------------------------------------

## Places a pre-built building centred on `center` (no construction yet,
## that is Milestone 3). Props under the footprint are removed.
func place_building(scene: PackedScene, center: Vector2i, ledger: ResourceLedger) -> Building:
	var building := scene.instantiate() as Building
	building.setup(center, ledger)
	for cell in building.get_footprint_cells():
		_remove_prop_at(cell)
		nav.set_blocked(cell, building.is_cell_blocking(cell))
	building.position = _footprint_center_world(building)
	_objects.add_child(building)
	_buildings.append(building)
	building_placed.emit(building)
	return building


## World position of the footprint centre (between cells for even sizes).
func _footprint_center_world(building: Building) -> Vector2:
	var origin := building.get_footprint_origin()
	var last := origin + building.data.footprint - Vector2i.ONE
	return (cell_to_world(origin) + cell_to_world(last)) * 0.5


func get_buildings() -> Array[Building]:
	return _buildings


## Sum of housing provided by all buildings.
func get_population_capacity() -> int:
	var total := 0
	for b in _buildings:
		total += b.data.population_capacity
	return total


## Sum of storage for `type` over all buildings that accept it.
func get_storage_capacity(type: ResourceType.Type) -> int:
	var total := 0
	for b in _buildings:
		if b.accepts(type):
			total += b.data.storage_capacity
	return total


func spawn_unit(scene: PackedScene, cell: Vector2i) -> Unit:
	var unit := scene.instantiate() as Unit
	unit.setup(self)
	unit.position = cell_to_world(cell)
	_objects.add_child(unit)
	return unit


func _remove_prop_at(cell: Vector2i) -> void:
	var prop: WorldProp = _props_by_cell.get(cell)
	if prop == null:
		return
	_props_by_cell.erase(cell)
	_resources_by_cell.erase(cell)
	nav.set_blocked(cell, false)
	prop.queue_free()


## Walkable cells around a building footprint, closest to `toward` first.
func get_cells_around(building: Building, toward: Vector2i) -> Array[Vector2i]:
	var footprint := building.get_footprint_cells()
	var result: Array[Vector2i] = []
	for c in footprint:
		for d in NavGrid.NEIGHBORS_8:
			var n := c + d
			if nav.is_walkable(n) and not footprint.has(n) and not result.has(n):
				result.append(n)
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a - toward).length_squared() < Vector2(b - toward).length_squared())
	return result


# --- Queries -----------------------------------------------------------------

func get_resource_at(cell: Vector2i) -> ResourceNode:
	return _resources_by_cell.get(cell)


## Non-depleted resources of `type` within `radius` cells, nearest first.
func find_resources_near(type: ResourceType.Type, cell: Vector2i, radius: int) -> Array[ResourceNode]:
	var found: Array[ResourceNode] = []
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var node: ResourceNode = _resources_by_cell.get(cell + Vector2i(dx, dy))
			if node != null and node.get_resource_type() == type and not node.is_depleted():
				found.append(node)
	found.sort_custom(func(a: ResourceNode, b: ResourceNode) -> bool:
		return Vector2(a.cell - cell).length_squared() < Vector2(b.cell - cell).length_squared())
	return found


func find_dropoff(type: ResourceType.Type, from_cell: Vector2i) -> Building:
	var best: Building = null
	var best_d := INF
	for b in _buildings:
		if not b.accepts(type):
			continue
		var d := Vector2(b.center_cell - from_cell).length_squared()
		if d < best_d:
			best_d = d
			best = b
	return best


## Front-most unit under `world_pos`, or null.
func pick_unit(world_pos: Vector2) -> Unit:
	var best: Unit = null
	for node in get_tree().get_nodes_in_group(&"units"):
		var unit := node as Unit
		if unit.hit_test(world_pos) and (best == null or unit.global_position.y > best.global_position.y):
			best = unit
	return best


## Front-most building under `world_pos`, or null.
func pick_building(world_pos: Vector2) -> Building:
	var best: Building = null
	for b in _buildings:
		if b.hit_test(world_pos) and (best == null or b.global_position.y > best.global_position.y):
			best = b
	return best


## Front-most resource under `world_pos` (sprite pixels first, then the
## cell under the cursor), or null.
func pick_resource(world_pos: Vector2) -> ResourceNode:
	var best: ResourceNode = null
	var near := world_to_cell(world_pos)
	# Sprites reach at most ~2 cells above their cell; scan a small window.
	for dy in range(-1, 4):
		for dx in range(-1, 4):
			var node: ResourceNode = _resources_by_cell.get(near + Vector2i(dx, dy))
			if node != null and node.hit_test(world_pos):
				if best == null or node.global_position.y > best.global_position.y:
					best = node
	return best if best != null else get_resource_at(near)


func show_move_marker(world_pos: Vector2) -> void:
	if _marker_tween:
		_marker_tween.kill()
	_marker.position = world_pos
	_marker.visible = true
	_marker.modulate.a = 1.0
	_marker_tween = create_tween()
	_marker_tween.tween_property(_marker, "modulate:a", 0.0, 0.6)
	_marker_tween.tween_callback(_marker.hide)
