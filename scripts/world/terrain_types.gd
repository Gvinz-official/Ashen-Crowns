class_name TerrainTypes
extends RefCounted
## Terrain identifiers and their mapping to the terrain atlas.
##
## Each terrain is painted on its own TileMapLayer. Layers are stacked in
## enum order, so a higher terrain's ragged fringe overlaps the lower one
## and forms natural transitions without hundreds of hand-made edge tiles.

enum Type { WATER, SAND, DIRT, GRASS, FOREST_FLOOR }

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
}

## Node names of the TileMapLayers inside World/Terrain.
const LAYER_NAMES := {
	Type.WATER: "WaterLayer",
	Type.SAND: "SandLayer",
	Type.DIRT: "DirtLayer",
	Type.GRASS: "GrassLayer",
	Type.FOREST_FLOOR: "ForestFloorLayer",
}


## Deterministic variant choice so the map looks the same every run.
static func atlas_coords_for(type: Type, cell: Vector2i) -> Vector2i:
	var variants: Array = VARIANTS[type]
	var h := absi(hash(cell))
	return variants[h % variants.size()]
