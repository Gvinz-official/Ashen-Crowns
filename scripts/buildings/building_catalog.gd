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


## First sprite texture of the building, used as the menu icon.
func get_icon(index: int) -> Texture2D:
	var state := scenes[index].get_state()
	for i in state.get_node_count():
		if state.get_node_type(i) == &"Sprite2D":
			for p in state.get_node_property_count(i):
				if state.get_node_property_name(i, p) == &"texture":
					return state.get_node_property_value(i, p)
	return null
