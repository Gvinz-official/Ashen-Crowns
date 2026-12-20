class_name Farm
extends Building
## Food producer. A farm yields food only while workers labour in its
## field; each worker carries the harvest to storage like any gatherer.
## Implements the gather-source interface used by Worker (see resource_node.gd).

var _workers: Array[Node] = []


func get_resource_type() -> ResourceType.Type:
	return data.produced_resource


## Fields never run out; an unfinished farm cannot be worked.
func is_depleted() -> bool:
	return not is_constructed


func harvest(requested: int) -> int:
	return maxi(requested, 0)


## Fertile soil of the Golden Plains speeds up farming.
const PLAINS_INTERVAL_FACTOR := 0.7


func is_on_fertile_soil() -> bool:
	return _world != null and _world.map_data.get_terrain(center_cell) == TerrainTypes.Type.PLAINS


func get_gather_interval(_worker_default: float) -> float:
	return data.production_interval * (PLAINS_INTERVAL_FACTOR if is_on_fertile_soil() else 1.0)


func get_worker_count() -> int:
	_workers = _workers.filter(func(w: Node) -> bool: return is_instance_valid(w))
	return _workers.size()


func try_reserve(worker: Node) -> bool:
	if not is_constructed or (worker as Unit).team != team:
		return false
	if _workers.has(worker):
		return true
	if get_worker_count() >= data.max_workers:
		return false
	_workers.append(worker)
	return true


func release(worker: Node) -> void:
	_workers.erase(worker)


## Path to a free walkable cell inside the field.
func find_work_path(nav: NavGrid, from: Vector2i) -> Array[Vector2i]:
	var cells := get_footprint_cells().filter(func(c: Vector2i) -> bool: return nav.is_walkable(c))
	if cells.has(from):
		return [from]
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a - from).length_squared() < Vector2(b - from).length_squared())
	for c: Vector2i in cells:
		var path := nav.find_path(from, c)
		if not path.is_empty():
			return path
	return []


func get_work_focus() -> Vector2:
	return global_position


func get_status_text() -> String:
	if not is_constructed:
		return super.get_status_text()
	var n := get_worker_count()
	if n == 0:
		return "Нет работников — производство стоит" + (" · плодородная почва" if is_on_fertile_soil() else "")
	var text := "Работников %d/%d · 1 еда за %.1f с на работника" % [n, data.max_workers, get_gather_interval(0.0)]
	if is_on_fertile_soil():
		text += " · плодородная почва"
	return text
