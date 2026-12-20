class_name NavGrid
extends RefCounted
## Walkability + pathfinding over map cells (AStarGrid2D).
## Works purely in cell coordinates; WorldMap converts to world space.

## Upper bound on path queries when searching an approach cell, so a
## blocked target can never cause an expensive or endless search.
const MAX_APPROACH_QUERIES := 12
## How many rings a group move order may spread over.
const MAX_GROUP_RADIUS := 6
const NEIGHBORS_8: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1),
]

var _astar := AStarGrid2D.new()


func _init(size: Vector2i) -> void:
	_astar.region = Rect2i(Vector2i.ZERO, size)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.update()


func is_inside(cell: Vector2i) -> bool:
	return _astar.is_in_boundsv(cell)


func is_walkable(cell: Vector2i) -> bool:
	return is_inside(cell) and not _astar.is_point_solid(cell)


func set_blocked(cell: Vector2i, blocked: bool) -> void:
	if is_inside(cell):
		_astar.set_point_solid(cell, blocked)


## Path including `from` and `to`; empty if unreachable.
func find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	if not is_walkable(to) or not is_inside(from):
		return []
	if from == to:
		return [from]
	return _astar.get_id_path(from, to)


## Path to any walkable cell adjacent to `targets` (e.g. a tree or a
## building footprint). Tries the closest candidates first, bounded by
## MAX_APPROACH_QUERIES. Empty if none is reachable.
func find_path_to_adjacent(from: Vector2i, targets: Array[Vector2i]) -> Array[Vector2i]:
	var candidates: Array[Vector2i] = []
	for t in targets:
		for d in NEIGHBORS_8:
			var n := t + d
			if is_walkable(n) and not targets.has(n) and not candidates.has(n):
				candidates.append(n)
	if candidates.has(from):
		return [from]
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a - from).length_squared() < Vector2(b - from).length_squared())
	for i in mini(candidates.size(), MAX_APPROACH_QUERIES):
		var path := find_path(from, candidates[i])
		if not path.is_empty():
			return path
	return []


## Closest walkable cell to `cell` within `max_radius` (Chebyshev rings),
## or Vector2i(-1, -1) if there is none.
func nearest_walkable(cell: Vector2i, max_radius: int) -> Vector2i:
	if is_walkable(cell):
		return cell
	for r in range(1, max_radius + 1):
		var best := Vector2i(-1, -1)
		var best_d := INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var n := cell + Vector2i(dx, dy)
				var d := Vector2(dx, dy).length_squared()
				if is_walkable(n) and d < best_d:
					best_d = d
					best = n
		if best != Vector2i(-1, -1):
			return best
	return Vector2i(-1, -1)


## Up to `count` walkable cells around `cell`, nearest first (the cell
## itself first if walkable). Searches at most MAX_GROUP_RADIUS rings.
func walkable_cells_around(cell: Vector2i, count: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for r in range(0, MAX_GROUP_RADIUS + 1):
		var ring: Array[Vector2i] = []
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) == r and is_walkable(cell + Vector2i(dx, dy)):
					ring.append(cell + Vector2i(dx, dy))
		ring.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return Vector2(a - cell).length_squared() < Vector2(b - cell).length_squared())
		for c in ring:
			result.append(c)
			if result.size() >= count:
				return result
	return result


## Walkable cell closest to `wanted` (within `max_radius`) that has a path
## from `start`, or Vector2i(-1, -1). Bounded: one path query per ring cell.
func nearest_reachable(start: Vector2i, wanted: Vector2i, max_radius: int) -> Vector2i:
	for r in range(0, max_radius + 1):
		var ring: Array[Vector2i] = []
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := wanted + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == r and is_walkable(c):
					ring.append(c)
		ring.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return Vector2(a - wanted).length_squared() < Vector2(b - wanted).length_squared())
		for c in ring:
			if not find_path(start, c).is_empty():
				return c
	return Vector2i(-1, -1)
