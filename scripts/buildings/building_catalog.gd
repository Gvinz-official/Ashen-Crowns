class_name BuildingCatalog
extends Resource
## List of buildings offered in the build menu (data/buildings/catalog.tres).
## Each scene's root is a Building whose `data` holds cost and build time.

@export var scenes: Array[PackedScene] = []

var _data_cache: Array[BuildingData] = []


func size() -> int:
	return scenes.size()


func get_scene(index: int) -> PackedScene:
	return scenes[index]


## BuildingData of entry `index` (read once from the scene, then cached).
func get_data(index: int) -> BuildingData:
	if _data_cache.size() != scenes.size():
		_data_cache.clear()
		for scene in scenes:
			var node := scene.instantiate() as Building
			_data_cache.append(node.data)
			node.free()
	return _data_cache[index]


## Menu icon: assets/ui/buildings/<sprite name>.png (32x32, made by
## tools/art/generate_icons_art.py), else the building's first sprite texture.
func get_icon(index: int) -> Texture2D:
	var state := scenes[index].get_state()
	for i in state.get_node_count():
		if state.get_node_type(i) == &"Sprite2D":
			for p in state.get_node_property_count(i):
				if state.get_node_property_name(i, p) == &"texture":
					var texture: Texture2D = state.get_node_property_value(i, p)
					var icon_path := "res://assets/ui/buildings/%s.png" % texture.resource_path.get_file().get_basename()
					return load(icon_path) if ResourceLoader.exists(icon_path) else texture
	return null
