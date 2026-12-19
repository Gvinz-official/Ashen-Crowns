extends SceneTree
## Builds res://assets/tilesets/terrain_tileset.tres from terrain_atlas.png.
## Run after regenerating the atlas:
##   godot --headless --path . --script res://tools/build_tileset.gd
## The tools/ folder has .gdignore, so this file is loaded by path only.

const ATLAS_PATH := "res://assets/tilesets/terrain_atlas.png"
const OUT_PATH := "res://assets/tilesets/terrain_tileset.tres"
const TILE_SIZE := Vector2i(64, 32)
const REGION_SIZE := Vector2i(72, 40)  # diamond + 4px ragged fringe per side


func _initialize() -> void:
	var texture := load(ATLAS_PATH) as Texture2D
	if texture == null:
		push_error("Atlas not found or not imported: %s" % ATLAS_PATH)
		quit(1)
		return

	var source := TileSetAtlasSource.new()
	source.texture = texture
	source.texture_region_size = REGION_SIZE
	var columns := texture.get_width() / REGION_SIZE.x
	for x in columns:
		source.create_tile(Vector2i(x, 0))

	var tile_set := TileSet.new()
	tile_set.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	tile_set.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	tile_set.tile_size = TILE_SIZE
	tile_set.add_source(source, 0)

	var err := ResourceSaver.save(tile_set, OUT_PATH)
	if err != OK:
		push_error("Failed to save tileset: %s" % error_string(err))
		quit(1)
		return
	print("Saved %s with %d tiles" % [OUT_PATH, columns])
	quit(0)
