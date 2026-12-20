class_name MapData
extends RefCounted
## Plain, serialisable description of a map: terrain and region per cell,
## props and points of interest. Kept separate from nodes so generation,
## rendering and (later) saving do not depend on each other.
##
## Chunks: the map is split into CHUNK_SIZE x CHUNK_SIZE blocks. Fog of war
## and the minimap update per dirty chunk; later, distant chunks can be
## simulated in a simplified way or streamed (GDD section 4 / 17).

const CHUNK_SIZE := 16

var size: Vector2i
var terrain: PackedByteArray
var regions: PackedByteArray
## Each prop: { "id": StringName, "cell": Vector2i, "offset": Vector2 }
var props: Array[Dictionary] = []
## Each POI: { "id": StringName, "cell": Vector2i }
var pois: Array[Dictionary] = []
## Each gold mine: { "cell": Vector2i (centre of 3x3), "amount": int }
var gold_mines: Array[Dictionary] = []


func _init(map_size: Vector2i) -> void:
	size = map_size
	terrain.resize(size.x * size.y)
	terrain.fill(TerrainTypes.Type.GRASS)
	regions.resize(size.x * size.y)
	regions.fill(Regions.Region.GREENWOOD)


func is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y


func get_terrain(cell: Vector2i) -> int:
	return terrain[cell.y * size.x + cell.x]


func set_terrain(cell: Vector2i, type: int) -> void:
	terrain[cell.y * size.x + cell.x] = type


func get_region(cell: Vector2i) -> int:
	return regions[cell.y * size.x + cell.x]


func set_region(cell: Vector2i, region: int) -> void:
	regions[cell.y * size.x + cell.x] = region


func add_prop(id: StringName, cell: Vector2i, offset: Vector2 = Vector2.ZERO) -> void:
	props.append({"id": id, "cell": cell, "offset": offset})


func add_gold_mine(cell: Vector2i, amount: int) -> void:
	gold_mines.append({"cell": cell, "amount": amount})


func add_poi(id: StringName, cell: Vector2i) -> void:
	pois.append({"id": id, "cell": cell})


func chunk_count() -> Vector2i:
	return Vector2i(ceili(float(size.x) / CHUNK_SIZE), ceili(float(size.y) / CHUNK_SIZE))


static func chunk_of(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / CHUNK_SIZE), floori(float(cell.y) / CHUNK_SIZE))
