class_name Building
extends Node2D
## A placed building occupying a footprint of cells: storage (drop-off),
## housing, or a base for producers (see Farm).
##
## A building starts either finished (starting settlement) or as a
## construction site that workers raise with labour (build_time is in
## worker-seconds). Until finished it provides nothing: no storage, no
## housing, no production.

## Emitted once when construction finishes.
signal constructed(building: Building)

const SCAFFOLD_COLOR := Color(0.36, 0.25, 0.15)
const BAR_BG := Color(0.1, 0.07, 0.05, 0.9)
const BAR_FILL := Color(0.85, 0.7, 0.35)

@export var data: BuildingData

## Cell the building is centred on.
var center_cell: Vector2i
var is_constructed: bool = true
## Worker-seconds of labour invested so far.
var build_progress: float = 0.0

var _ledger: ResourceLedger
var _world: WorldMap
var _builders: Array[Node] = []
var _sprite_offsets: Dictionary = {}   # Sprite2D -> original offset
var _overlay: Node2D


func setup(center: Vector2i, ledger: ResourceLedger, world: WorldMap = null) -> void:
	center_cell = center
	_ledger = ledger
	_world = world


func get_display_name() -> String:
	return data.display_name if is_constructed else "%s (стройка)" % data.display_name


func get_footprint_origin() -> Vector2i:
	return center_cell - data.footprint / 2


func get_footprint_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var origin := get_footprint_origin()
	for y in data.footprint.y:
		for x in data.footprint.x:
			cells.append(origin + Vector2i(x, y))
	return cells


func is_cell_blocking(cell: Vector2i) -> bool:
	return data.blocks_movement or data.blocked_cells.has(cell - get_footprint_origin())


func is_dropoff() -> bool:
	return is_constructed and not data.accepted_resources.is_empty()


func accepts(type: ResourceType.Type) -> bool:
	return is_constructed and data.accepted_resources.has(type)


## Stores up to `amount` of `type`; returns the amount actually accepted
## (less than requested when storage is full).
func deposit(type: ResourceType.Type, amount: int) -> int:
	if amount <= 0 or not accepts(type) or _ledger == null:
		return 0
	return _ledger.add(type, amount)


func set_selected(selected: bool) -> void:
	modulate = Color(1.12, 1.12, 1.05) if selected else Color.WHITE
	if not is_constructed:
		_apply_construction_look()


func get_status_text() -> String:
	if not is_constructed:
		return "Строится: %d%% · строителей: %d" % [roundi(get_build_ratio() * 100.0), get_builder_count()]
	var parts: PackedStringArray = []
	if data.storage_capacity > 0:
		parts.append("Хранилище: +%d каждого ресурса" % data.storage_capacity)
	if data.population_capacity > 0:
		parts.append("Жильё: +%d мест" % data.population_capacity)
	return " · ".join(parts)


## Pixel-accurate hit test over every sprite of the building.
func hit_test(world_pos: Vector2) -> bool:
	for child in get_children():
		var sprite := child as Sprite2D
		if sprite and sprite.visible and sprite.is_pixel_opaque(sprite.to_local(world_pos)):
			return true
	return false


# --- Construction -------------------------------------------------------------

## Turns a freshly instantiated building into an unbuilt construction site.
func begin_construction() -> void:
	is_constructed = false
	build_progress = 0.0
	for child in get_children():
		var sprite := child as Sprite2D
		if sprite:
			_sprite_offsets[sprite] = sprite.offset
			sprite.region_enabled = true
	_overlay = Node2D.new()
	_overlay.z_index = 1
	# Bind the node itself: a draw already queued when the overlay is freed
	# must not touch the (then null) _overlay member.
	_overlay.draw.connect(_draw_overlay.bind(_overlay))
	add_child(_overlay)
	_apply_construction_look()


func get_build_ratio() -> float:
	if is_constructed:
		return 1.0
	return clampf(build_progress / maxf(data.build_time, 0.01), 0.0, 1.0)


func get_builder_count() -> int:
	_builders = _builders.filter(func(w: Node) -> bool: return is_instance_valid(w))
	return _builders.size()


func add_builder(worker: Node) -> void:
	if not _builders.has(worker):
		_builders.append(worker)


func remove_builder(worker: Node) -> void:
	_builders.erase(worker)


## Adds `seconds` of one worker's labour. Returns true when this call
## completed the building.
func add_build_progress(seconds: float) -> bool:
	if is_constructed or seconds <= 0.0:
		return false
	build_progress = minf(build_progress + seconds, data.build_time)
	if build_progress >= data.build_time:
		_finish_construction()
		return true
	_apply_construction_look()
	return false


func _finish_construction() -> void:
	is_constructed = true
	for sprite: Sprite2D in _sprite_offsets:
		sprite.region_enabled = false
		sprite.offset = _sprite_offsets[sprite]
		sprite.self_modulate = Color.WHITE
	_sprite_offsets.clear()
	if _overlay:
		_overlay.queue_free()
		_overlay = null
	_builders.clear()
	constructed.emit(self)


## Reveals the sprites bottom-up with progress and tints them like raw timber.
func _apply_construction_look() -> void:
	var ratio := 0.15 + 0.85 * get_build_ratio()
	for sprite: Sprite2D in _sprite_offsets:
		var size := sprite.texture.get_size()
		var visible_h := floorf(size.y * ratio)
		sprite.region_rect = Rect2(0, size.y - visible_h, size.x, visible_h)
		sprite.offset = _sprite_offsets[sprite] + Vector2(0, size.y - visible_h)
		sprite.self_modulate = Color(0.95, 0.85, 0.7, 0.85)
	if _overlay:
		_overlay.queue_redraw()


## Scaffold posts at the footprint corners and a progress bar.
func _draw_overlay(canvas: Node2D) -> void:
	if _world == null or is_constructed or not is_instance_valid(canvas):
		return
	var origin := get_footprint_origin()
	var last := origin + data.footprint - Vector2i.ONE
	var corners := [
		_world.cell_to_world(origin) + Vector2(0, -16),
		_world.cell_to_world(Vector2i(last.x, origin.y)) + Vector2(32, 0),
		_world.cell_to_world(last) + Vector2(0, 16),
		_world.cell_to_world(Vector2i(origin.x, last.y)) + Vector2(-32, 0),
	]
	var outline := PackedVector2Array()
	for c: Vector2 in corners:
		outline.append(c - global_position)
	outline.append(outline[0])
	canvas.draw_polyline(outline, Color(SCAFFOLD_COLOR, 0.8), 1.0)
	var post_h := 14.0 + 20.0 * get_build_ratio()
	for p in outline.slice(0, 4):
		canvas.draw_rect(Rect2(p + Vector2(-1, -post_h), Vector2(2, post_h)), SCAFFOLD_COLOR)
	var top := outline[0].y - post_h - 10.0
	canvas.draw_rect(Rect2(-22, top, 44, 5), BAR_BG)
	canvas.draw_rect(Rect2(-21, top + 1, 42 * get_build_ratio(), 3), BAR_FILL)
