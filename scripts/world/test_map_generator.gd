class_name TestMapGenerator
extends RefCounted
## Deterministic generator for the small Milestone 0 test map:
## a Greenwood clearing with a dirt yard in the centre, two dirt paths,
## a winding stream with sandy banks and forest around the edges.
## This is test content, not the final world generator (Milestone 5).

const T := TerrainTypes.Type

var map_size: Vector2i
var map_seed: int

var _rng := RandomNumberGenerator.new()
var _forest_noise := FastNoiseLite.new()
var _detail_noise := FastNoiseLite.new()


func _init(size: Vector2i, seed_value: int) -> void:
	map_size = size
	map_seed = seed_value
	_rng.seed = seed_value
	_forest_noise.seed = seed_value
	_forest_noise.frequency = 0.09
	_detail_noise.seed = seed_value + 17
	_detail_noise.frequency = 0.21


func generate() -> MapData:
	var data := MapData.new(map_size)
	var center := Vector2(map_size) * 0.5
	var clearing_radius := minf(map_size.x, map_size.y) * 0.2

	for y in map_size.y:
		for x in map_size.x:
			var cell := Vector2i(x, y)
			var dist := Vector2(cell).distance_to(center)
			var forest := _forest_noise.get_noise_2d(x, y) + (dist - clearing_radius) * 0.06
			if dist > clearing_radius and forest > 0.12:
				data.set_terrain(cell, T.FOREST_FLOOR)

	_carve_stream(data)
	_smooth_water(data, 2)
	_carve_yard(data, center)
	_carve_path(data, Vector2i(center), Vector2i(0, int(center.y) + 3))
	_carve_path(data, Vector2i(center), Vector2i(int(center.x) - 4, map_size.y - 1))
	_add_banks(data)
	_scatter_props(data, center, clearing_radius)
	return data


func _carve_stream(data: MapData) -> void:
	var base_x := map_size.x * 0.8
	for y in map_size.y:
		var cx := base_x + sin(y * 0.13) * 3.0 + _detail_noise.get_noise_1d(y * 0.8) * 1.5
		var half_width := 1.2 + absf(_detail_noise.get_noise_1d(y * 1.5 + 100.0)) * 0.8
		for x in map_size.x:
			if absf(x - cx) <= half_width:
				data.set_terrain(Vector2i(x, y), T.WATER)


## Cellular smoothing: removes one-cell islands and one-cell water specks,
## which read as broken seams in isometric view.
func _smooth_water(data: MapData, passes: int) -> void:
	for p in passes:
		var to_water: Array[Vector2i] = []
		var to_land: Array[Vector2i] = []
		for y in map_size.y:
			for x in map_size.x:
				var cell := Vector2i(x, y)
				var wet := _count_orthogonal(data, cell, T.WATER)
				var is_water := data.get_terrain(cell) == T.WATER
				if is_water and wet <= 1:
					to_land.append(cell)
				elif not is_water and wet >= 3:
					to_water.append(cell)
		for cell in to_land:
			data.set_terrain(cell, T.GRASS)
		for cell in to_water:
			data.set_terrain(cell, T.WATER)


func _count_orthogonal(data: MapData, cell: Vector2i, type: int) -> int:
	var count := 0
	for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var n := cell + d
		# Treat the map edge as matching so the stream can leave the map.
		if not data.is_inside(n) or data.get_terrain(n) == type:
			count += 1
	return count


func _carve_yard(data: MapData, center: Vector2) -> void:
	for y in map_size.y:
		for x in map_size.x:
			var cell := Vector2i(x, y)
			var d := Vector2(cell).distance_to(center)
			if d < 3.0 + _detail_noise.get_noise_2d(x * 1.2, y * 1.2) * 0.8:
				data.set_terrain(cell, T.DIRT)
			elif d < minf(map_size.x, map_size.y) * 0.16 and data.get_terrain(cell) == T.FOREST_FLOOR:
				data.set_terrain(cell, T.GRASS)


func _carve_path(data: MapData, from: Vector2i, to: Vector2i) -> void:
	var steps := int(Vector2(from).distance_to(Vector2(to))) * 2
	var prev := from
	for i in steps + 1:
		var t := float(i) / maxf(steps, 1)
		var p := Vector2(from).lerp(Vector2(to), t)
		var wobble := _detail_noise.get_noise_1d(i * 1.5 + from.x) * 2.0
		var side := Vector2(to - from).normalized().orthogonal()
		var cell := Vector2i((p + side * wobble).round())
		# Diamond cells touching only at a corner look like a broken path,
		# so diagonal steps get an extra orthogonal cell.
		if cell.x != prev.x and cell.y != prev.y:
			_paint_path_cell(data, Vector2i(cell.x, prev.y))
		_paint_path_cell(data, cell)
		prev = cell


func _paint_path_cell(data: MapData, cell: Vector2i) -> void:
	if data.is_inside(cell) and data.get_terrain(cell) != T.WATER:
		data.set_terrain(cell, T.DIRT)


func _add_banks(data: MapData) -> void:
	var sand_cells: Array[Vector2i] = []
	for y in map_size.y:
		for x in map_size.x:
			var cell := Vector2i(x, y)
			if data.get_terrain(cell) == T.WATER or data.get_terrain(cell) == T.DIRT:
				continue
			if _touches(data, cell, T.WATER) and _detail_noise.get_noise_2d(x * 3.0, y * 3.0) > -0.25:
				sand_cells.append(cell)
	for cell in sand_cells:
		data.set_terrain(cell, T.SAND)


func _touches(data: MapData, cell: Vector2i, type: int) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var n := cell + Vector2i(dx, dy)
			if n != cell and data.is_inside(n) and data.get_terrain(n) == type:
				return true
	return false


func _scatter_props(data: MapData, center: Vector2, clearing_radius: float) -> void:
	var rocky_center := Vector2(map_size.x * 0.22, map_size.y * 0.78)
	for y in map_size.y:
		for x in map_size.x:
			var cell := Vector2i(x, y)
			var terrain := data.get_terrain(cell)
			var dist := Vector2(cell).distance_to(center)
			var offset := Vector2(_rng.randf_range(-10, 10), _rng.randf_range(-4, 4))
			var roll := _rng.randf()
			var rocky := Vector2(cell).distance_to(rocky_center) < 5.0

			if rocky and terrain != T.WATER and roll < 0.35:
				data.add_prop(&"rock_large" if _rng.randf() < 0.45 else &"rock_small", cell, offset)
				continue
			match terrain:
				T.FOREST_FLOOR:
					if roll < 0.62:
						data.add_prop(_pick_tree(x, y), cell, offset)
					elif roll < 0.74:
						data.add_prop(&"bush_a", cell, offset)
				T.GRASS:
					if dist < clearing_radius * 0.75:
						continue
					if roll < 0.035:
						data.add_prop(_pick_tree(x, y), cell, offset)
					elif roll < 0.07:
						data.add_prop(&"bush_a", cell, offset)
					elif roll < 0.08:
						data.add_prop(&"rock_small", cell, offset)
				T.SAND:
					if roll < 0.04:
						data.add_prop(&"rock_small", cell, offset)


func _pick_tree(x: int, y: int) -> StringName:
	# Pines cluster where the forest noise is high, broadleaf elsewhere.
	if _forest_noise.get_noise_2d(x + 300, y) > 0.1:
		return &"tree_pine_a"
	return &"tree_broadleaf_a" if _rng.randf() < 0.5 else &"tree_broadleaf_b"
