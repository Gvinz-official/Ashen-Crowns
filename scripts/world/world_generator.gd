class_name WorldGenerator
extends RefCounted
## Deterministic generator of the Milestone 5 world: the Greenwood with the
## starting clearing in the centre, surrounded by four regions of Asterion
## (GDD section 4) laid out by compass direction on screen:
##   north (top)    Ashen Lands      ash, dead trees, ancient ruins
##   east (right)   Iron Mountains   rocky ground, boulder ridges, rich gold mine
##   south (bottom) Golden Plains    fertile plains, sparse trees, a village
##   west (left)    Western Coast    sea, sandy shore
## Dirt roads lead from the centre into every region and ford the stream,
## so every region is reachable.
##
## The centre keeps the Milestone 0-4 layout (clearing, yard, stream,
## rocky patch, forest ring) at fixed offsets from the map centre.

const T := TerrainTypes.Type
const R := Regions.Region

## Region anchors in cells for a 96x96 map (scaled for other sizes).
const ANCHORS := {
	R.GREENWOOD: Vector2(0.5, 0.5),
	R.ASHEN_LANDS: Vector2(0.17, 0.17),
	R.IRON_MOUNTAINS: Vector2(0.88, 0.14),
	R.GOLDEN_PLAINS: Vector2(0.84, 0.84),
	R.WESTERN_COAST: Vector2(0.12, 0.88),
}
## Larger weight = smaller region. The Greenwood is the biggest.
const WEIGHTS := {
	R.GREENWOOD: 0.78,
	R.ASHEN_LANDS: 1.0,
	R.IRON_MOUNTAINS: 1.0,
	R.GOLDEN_PLAINS: 1.0,
	R.WESTERN_COAST: 1.0,
}
const CLEARING_RADIUS := 9.6
const STREAM_OFFSET := 14.0
const ROCKY_PATCH_OFFSET := Vector2(-13.4, 13.4)

var map_size: Vector2i
var map_seed: int

var _rng := RandomNumberGenerator.new()
var _forest_noise := FastNoiseLite.new()
var _detail_noise := FastNoiseLite.new()
var _region_noise := FastNoiseLite.new()
var _center: Vector2
## Road and ford cells: props are never placed on them, so every road
## stays open end to end.
var _road_cells: Dictionary = {}


func _init(size: Vector2i, seed_value: int) -> void:
	map_size = size
	map_seed = seed_value
	_rng.seed = seed_value
	_forest_noise.seed = seed_value
	_forest_noise.frequency = 0.09
	_detail_noise.seed = seed_value + 17
	_detail_noise.frequency = 0.21
	_region_noise.seed = seed_value + 99
	_region_noise.frequency = 0.05
	_center = Vector2(map_size) * 0.5


func generate() -> MapData:
	var data := MapData.new(map_size)
	_assign_regions(data)
	_paint_regions(data)
	_carve_stream(data)
	_smooth_water(data, 2)
	_carve_yard(data)
	for region: int in [R.ASHEN_LANDS, R.IRON_MOUNTAINS, R.GOLDEN_PLAINS, R.WESTERN_COAST]:
		_carve_path(data, Vector2i(_center), _poi_cell(region))
	_add_banks(data)
	_place_pois(data)
	_place_gold_mines(data)
	_scatter_props(data)
	return data


# --- Regions ----------------------------------------------------------------------

func _anchor(region: int) -> Vector2:
	return (ANCHORS[region] as Vector2) * Vector2(map_size)


func _assign_regions(data: MapData) -> void:
	for y in map_size.y:
		for x in map_size.x:
			var p := Vector2(x, y)
			var best := R.GREENWOOD
			var best_d := INF
			for region: int in ANCHORS:
				var d: float = p.distance_to(_anchor(region)) * float(WEIGHTS[region])
				d += _region_noise.get_noise_2d(x + region * 50.0, y) * 7.0
				if d < best_d:
					best_d = d
					best = region
			# The starting clearing always belongs to the Greenwood.
			if p.distance_to(_center) < CLEARING_RADIUS + 6.0:
				best = R.GREENWOOD
			data.set_region(Vector2i(x, y), best)


func _paint_regions(data: MapData) -> void:
	for y in map_size.y:
		for x in map_size.x:
			var cell := Vector2i(x, y)
			match data.get_region(cell):
				R.GREENWOOD:
					var dist := Vector2(cell).distance_to(_center)
					var forest := _forest_noise.get_noise_2d(x, y) + (dist - CLEARING_RADIUS) * 0.06
					data.set_terrain(cell, T.FOREST_FLOOR if dist > CLEARING_RADIUS and forest > 0.12 else T.GRASS)
				R.GOLDEN_PLAINS:
					data.set_terrain(cell, T.PLAINS if _region_noise.get_noise_2d(x * 3.0, y * 3.0) > -0.35 else T.GRASS)
				R.IRON_MOUNTAINS:
					data.set_terrain(cell, T.ROCKY if _region_noise.get_noise_2d(x * 3.0 + 200.0, y * 3.0) > -0.4 else T.DIRT)
				R.ASHEN_LANDS:
					data.set_terrain(cell, T.ASH if _region_noise.get_noise_2d(x * 3.0 + 400.0, y * 3.0) > -0.3 else T.ROCKY)
				R.WESTERN_COAST:
					_paint_coast(data, cell)


## The sea fills the far west corner; a sandy shore separates it from land.
func _paint_coast(data: MapData, cell: Vector2i) -> void:
	var corner := Vector2(0, map_size.y - 1)
	var d := Vector2(cell).distance_to(corner) + _region_noise.get_noise_2d(cell.x * 2.0, cell.y * 2.0) * 4.0
	var sea := map_size.x * 0.2
	if d < sea:
		data.set_terrain(cell, T.WATER)
	elif d < sea + 3.5:
		data.set_terrain(cell, T.SAND)
	else:
		data.set_terrain(cell, T.GRASS)


# --- Greenwood features (same as Milestones 0-4, fixed offsets) ----------------

func _carve_stream(data: MapData) -> void:
	var base_x := _center.x + STREAM_OFFSET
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
		# Treat the map edge as matching so water can leave the map.
		if not data.is_inside(n) or data.get_terrain(n) == type:
			count += 1
	return count


func _carve_yard(data: MapData) -> void:
	for y in map_size.y:
		for x in map_size.x:
			var cell := Vector2i(x, y)
			var d := Vector2(cell).distance_to(_center)
			if d < 3.0 + _detail_noise.get_noise_2d(x * 1.2, y * 1.2) * 0.8:
				data.set_terrain(cell, T.DIRT)
			elif d < 7.7 and data.get_terrain(cell) == T.FOREST_FLOOR:
				data.set_terrain(cell, T.GRASS)


func _carve_path(data: MapData, from: Vector2i, to: Vector2i) -> void:
	var steps := int(Vector2(from).distance_to(Vector2(to))) * 2
	var prev := from
	for i in steps + 1:
		var t := float(i) / maxf(steps, 1)
		var p := Vector2(from).lerp(Vector2(to), t)
		var wobble := _detail_noise.get_noise_1d(i * 1.5 + from.x + to.y) * 2.0
		var side := Vector2(to - from).normalized().orthogonal()
		var cell := Vector2i((p + side * wobble).round())
		# Diamond cells touching only at a corner look like a broken path,
		# so diagonal steps get an extra orthogonal cell.
		if cell.x != prev.x and cell.y != prev.y:
			_paint_path_cell(data, Vector2i(cell.x, prev.y))
		_paint_path_cell(data, cell)
		prev = cell


## Roads are dirt; where they cross water they become a sandy ford.
func _paint_path_cell(data: MapData, cell: Vector2i) -> void:
	if not data.is_inside(cell):
		return
	_road_cells[cell] = true
	data.set_terrain(cell, T.SAND if data.get_terrain(cell) == T.WATER else T.DIRT)


func _add_banks(data: MapData) -> void:
	var sand_cells: Array[Vector2i] = []
	for y in map_size.y:
		for x in map_size.x:
			var cell := Vector2i(x, y)
			var t := data.get_terrain(cell)
			if t in [T.WATER, T.DIRT, T.SAND, T.ROCKY, T.ASH]:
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


# --- Points of interest -----------------------------------------------------------

## Where the road of a region ends: its point of interest (or the shore).
func _poi_cell(region: int) -> Vector2i:
	var a := _anchor(region)
	match region:
		R.WESTERN_COAST:
			# Stop on the shore, not in the sea.
			return Vector2i(_center.lerp(a, 0.62).round())
		_:
			return Vector2i(_center.lerp(a, 0.82).round())


func _place_pois(data: MapData) -> void:
	data.add_poi(&"ancient_ruins", _poi_cell(R.ASHEN_LANDS) + Vector2i(1, 1))
	data.add_poi(&"abandoned_mine", _poi_cell(R.IRON_MOUNTAINS) + Vector2i(0, -2))
	data.add_poi(&"plains_village", _poi_cell(R.GOLDEN_PLAINS) + Vector2i(2, 2))
	for poi in data.pois:
		var c: Vector2i = poi.cell
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var n := c + Vector2i(dx, dy)
				if data.is_inside(n) and data.get_terrain(n) == T.WATER:
					data.set_terrain(n, T.SAND)


## Expansion gold mines, one per outer region near its point of interest
## (guarded by neutral monsters in a later stage). Richer in the mountains.
## Their cells are kept clear like roads.
const EXPANSION_MINES := {
	R.ASHEN_LANDS: [Vector2i(5, -2), 9000],
	R.IRON_MOUNTAINS: [Vector2i(4, -4), 14000],   # beyond the abandoned mine, away from the rival's base
	R.GOLDEN_PLAINS: [Vector2i(-6, -3), 9000],
	R.WESTERN_COAST: [Vector2i(-3, 4), 9000],
}


func _place_gold_mines(data: MapData) -> void:
	for region: int in EXPANSION_MINES:
		var entry: Array = EXPANSION_MINES[region]
		var cell: Vector2i = _poi_cell(region) + entry[0]
		cell = Vector2i(clampi(cell.x, 2, map_size.x - 3), clampi(cell.y, 2, map_size.y - 3))
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var c := cell + Vector2i(dx, dy)
				if data.get_terrain(c) == T.WATER:
					data.set_terrain(c, T.SAND)
				_road_cells[c] = true   # no props on or right around the mine
		data.add_gold_mine(cell, entry[1])


func _near_poi(data: MapData, cell: Vector2i, radius: int) -> bool:
	for poi in data.pois:
		var c: Vector2i = poi.cell
		if absi(cell.x - c.x) <= radius and absi(cell.y - c.y) <= radius:
			return true
	return false


# --- Props -----------------------------------------------------------------------

func _scatter_props(data: MapData) -> void:
	var rocky_center := _center + ROCKY_PATCH_OFFSET
	for y in map_size.y:
		for x in map_size.x:
			var cell := Vector2i(x, y)
			var terrain := data.get_terrain(cell)
			if terrain == T.WATER or terrain == T.DIRT or _road_cells.has(cell) or _near_poi(data, cell, 2):
				continue
			var offset := Vector2(_rng.randf_range(-10, 10), _rng.randf_range(-4, 4))
			var roll := _rng.randf()
			match data.get_region(cell):
				R.GREENWOOD:
					_greenwood_prop(data, cell, terrain, offset, roll, rocky_center)
				R.IRON_MOUNTAINS:
					_mountain_prop(data, cell, offset, roll)
				R.ASHEN_LANDS:
					if roll < 0.07:
						data.add_prop(&"dead_tree_a" if _rng.randf() < 0.5 else &"dead_tree_b", cell, offset)
					elif roll < 0.1:
						data.add_prop(&"rock_small", cell, offset)
				R.GOLDEN_PLAINS:
					if roll < 0.025:
						data.add_prop(_pick_tree(x, y), cell, offset)
					elif roll < 0.06:
						data.add_prop(&"bush_a", cell, offset)
				R.WESTERN_COAST:
					if terrain == T.SAND and roll < 0.03:
						data.add_prop(&"rock_small", cell, offset)
					elif terrain == T.GRASS and roll < 0.05:
						data.add_prop(&"bush_a", cell, offset)
					elif terrain == T.GRASS and roll < 0.08:
						data.add_prop(_pick_tree(x, y), cell, offset)


func _greenwood_prop(data: MapData, cell: Vector2i, terrain: int, offset: Vector2, roll: float,
		rocky_center: Vector2) -> void:
	var dist := Vector2(cell).distance_to(_center)
	if Vector2(cell).distance_to(rocky_center) < 5.0 and roll < 0.35:
		data.add_prop(&"rock_large" if _rng.randf() < 0.45 else &"rock_small", cell, offset)
		return
	match terrain:
		T.FOREST_FLOOR:
			if roll < 0.62:
				data.add_prop(_pick_tree(cell.x, cell.y), cell, offset)
			elif roll < 0.74:
				data.add_prop(&"bush_a", cell, offset)
		T.GRASS:
			if dist < CLEARING_RADIUS * 0.75:
				return
			if roll < 0.035:
				data.add_prop(_pick_tree(cell.x, cell.y), cell, offset)
			elif roll < 0.07:
				data.add_prop(&"bush_a", cell, offset)
			elif roll < 0.08:
				data.add_prop(&"rock_small", cell, offset)
		T.SAND:
			if roll < 0.04:
				data.add_prop(&"rock_small", cell, offset)


## Boulder ridges with passes between them, rock piles and a few pines.
func _mountain_prop(data: MapData, cell: Vector2i, offset: Vector2, roll: float) -> void:
	var ridge := _forest_noise.get_noise_2d(cell.x * 1.4 + 500.0, cell.y * 1.4)
	var ore := _detail_noise.get_noise_2d(cell.x * 0.9 + 300.0, cell.y * 0.9)
	if ridge > 0.22 and roll < 0.75:
		data.add_prop(&"rock_large", cell, offset * 0.4)
	elif ore > 0.3 and roll < 0.2:
		data.add_prop(&"rock_small", cell, offset * 0.3)
	elif roll < 0.05:
		data.add_prop(&"tree_pine_a", cell, offset)
	elif roll < 0.09:
		data.add_prop(&"rock_small", cell, offset)


func _pick_tree(x: int, y: int) -> StringName:
	# Pines cluster where the forest noise is high, broadleaf elsewhere.
	if _forest_noise.get_noise_2d(x + 300, y) > 0.1:
		return &"tree_pine_a"
	return &"tree_broadleaf_a" if _rng.randf() < 0.5 else &"tree_broadleaf_b"
