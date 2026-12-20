class_name TerrainTypes
extends RefCounted
## Terrain identifiers and their mapping to the terrain atlas.
##
## Each terrain is painted on its own TileMapLayer. Layers are stacked in
## enum order, so a higher terrain's ragged fringe overlaps the lower one
## and forms natural transitions without hundreds of hand-made edge tiles.

enum Type { WATER, SAND, ASH, ROCKY, DIRT, PLAINS, GRASS, FOREST_FLOOR }

const ATLAS_SOURCE_ID := 0

## Atlas columns (row 0) per terrain, must match TILE_ORDER in
## tools/art/generate_placeholder_art.py.
const VARIANTS := {
	Type.WATER: [Vector2i(9, 0)],
	Type.SAND: [Vector2i(8, 0)],
	Type.DIRT: [Vector2i(6, 0), Vector2i(6, 0), Vector2i(6, 0), Vector2i(7, 0)],
	Type.GRASS: [
		Vector2i(0, 0), Vector2i(0, 0), Vector2i(0, 0), Vector2i(0, 0),
		Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0),
	],
	Type.FOREST_FLOOR: [Vector2i(4, 0), Vector2i(4, 0), Vector2i(5, 0)],
	Type.PLAINS: [Vector2i(10, 0), Vector2i(10, 0), Vector2i(10, 0), Vector2i(11, 0)],
	Type.ROCKY: [Vector2i(12, 0), Vector2i(12, 0), Vector2i(13, 0)],
	Type.ASH: [Vector2i(14, 0), Vector2i(14, 0), Vector2i(15, 0)],
}

## Node names of the TileMapLayers inside World/Terrain.
const LAYER_NAMES := {
	Type.WATER: "WaterLayer",
	Type.SAND: "SandLayer",
	Type.ASH: "AshLayer",
	Type.ROCKY: "RockyLayer",
	Type.DIRT: "DirtLayer",
	Type.PLAINS: "PlainsLayer",
	Type.GRASS: "GrassLayer",
	Type.FOREST_FLOOR: "ForestFloorLayer",
}


## Minimap colour per terrain.
const MINIMAP_COLORS := {
	Type.WATER: Color("275e78"),
	Type.SAND: Color("c8b27a"),
	Type.ASH: Color("4a4440"),
	Type.ROCKY: Color("6b665c"),
	Type.DIRT: Color("7a5a3c"),
	Type.PLAINS: Color("9a9a46"),
	Type.GRASS: Color("4f7f33"),
	Type.FOREST_FLOOR: Color("2f5229"),
}


## Deterministic variant choice so the map looks the same every run.
static func atlas_coords_for(type: Type, cell: Vector2i) -> Vector2i:
	var variants: Array = VARIANTS[type]
	var h := absi(hash(cell))
	return variants[h % variants.size()]
