class_name FogOfWar
extends Node2D
## Fog of war (GDD section 14).
##
## Every cell is UNKNOWN (black), EXPLORED (seen before: dimmed, terrain and
## buildings stay on the map) or VISIBLE (seen now by a player unit or
## building). Enemy units outside VISIBLE cells are hidden.
##
## Rendering: one pixel per cell in an Image; the node's transform maps
## texture pixels onto the isometric cells (basis from the TileMapLayer, no
## hand-written iso formula), linear filtering softens the edge.
## Updating: every UPDATE_INTERVAL only the cells around vision sources are
## touched, changes are reported per MapData chunk (minimap redraws those).

signal visibility_updated
## Chunks (MapData.CHUNK_SIZE) whose cells changed state.
signal chunks_changed(chunks: Array[Vector2i])

enum State { UNKNOWN, EXPLORED, VISIBLE }

const UPDATE_INTERVAL := 0.2
## Vision of a building (world pixels).
const BUILDING_SIGHT := 200.0
const UNKNOWN_COLOR := Color(0.035, 0.04, 0.035, 1.0)
const EXPLORED_COLOR := Color(0.035, 0.04, 0.035, 0.55)

var _world: WorldMap
var _size: Vector2i
var _state: PackedByteArray
var _visible_cells: Dictionary = {}   # Vector2i -> true (currently VISIBLE)
var _image: Image
var _texture: ImageTexture
var _timer: float = 0.0
var _enabled: bool = true


func setup(world: WorldMap) -> void:
	_world = world
	_size = world.map_data.size
	_state = PackedByteArray()
	_state.resize(_size.x * _size.y)
	_state.fill(State.UNKNOWN)
	_visible_cells.clear()
	_image = Image.create(_size.x, _size.y, false, Image.FORMAT_RGBA8)
	_image.fill(UNKNOWN_COLOR)
	_texture = ImageTexture.create_from_image(_image)
	var o := world.cell_to_world(Vector2i.ZERO)
	var ex := world.cell_to_world(Vector2i(1, 0)) - o
	var ey := world.cell_to_world(Vector2i(0, 1)) - o
	# Pixel (i, j) covers the diamond of cell (i, j).
	transform = Transform2D(ex, ey, o - (ex + ey) * 0.5)
	queue_redraw()


func get_state(cell: Vector2i) -> State:
	if cell.x < 0 or cell.y < 0 or cell.x >= _size.x or cell.y >= _size.y:
		return State.UNKNOWN
	return _state[cell.y * _size.x + cell.x] as State


func is_visible_cell(cell: Vector2i) -> bool:
	return not _enabled or get_state(cell) == State.VISIBLE


func is_explored(cell: Vector2i) -> bool:
	return not _enabled or get_state(cell) != State.UNKNOWN


## Debug/tests: false reveals everything and stops hiding units.
func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	visible = enabled
	update_now()


func _process(delta: float) -> void:
	if _world == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = UPDATE_INTERVAL
		update_now()


func update_now() -> void:
	if _world == null:
		return
	var now := {}
	for node in get_tree().get_nodes_in_group(&"player_units"):
		var unit := node as Unit
		_add_vision(now, unit.global_position, unit.data.sight_range)
	for b in _world.get_buildings():
		_add_vision(now, b.global_position, BUILDING_SIGHT)

	var dirty := {}
	for cell: Vector2i in _visible_cells:
		if not now.has(cell):
			_set_state(cell, State.EXPLORED, dirty)
	for cell: Vector2i in now:
		if not _visible_cells.has(cell):
			_set_state(cell, State.VISIBLE, dirty)
	_visible_cells = now
	if not dirty.is_empty():
		_texture.update(_image)
		var chunks: Array[Vector2i] = []
		for c: Vector2i in dirty:
			chunks.append(c)
		chunks_changed.emit(chunks)

	# Enemies are only drawn (and clickable) where the player sees them.
	for node in get_tree().get_nodes_in_group(&"units"):
		var unit := node as Unit
		if unit.team != Unit.PLAYER_TEAM:
			unit.visible = is_visible_cell(_world.world_to_cell(unit.global_position))
	visibility_updated.emit()


func _add_vision(into: Dictionary, pos: Vector2, radius: float) -> void:
	var center := _world.world_to_cell(pos)
	var r := ceili(radius / 32.0) + 1
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var cell := center + Vector2i(dx, dy)
			if cell.x < 0 or cell.y < 0 or cell.x >= _size.x or cell.y >= _size.y:
				continue
			if _world.cell_to_world(cell).distance_to(pos) <= radius:
				into[cell] = true


func _set_state(cell: Vector2i, state: State, dirty: Dictionary) -> void:
	_state[cell.y * _size.x + cell.x] = state
	_image.set_pixel(cell.x, cell.y,
		Color(0, 0, 0, 0) if state == State.VISIBLE else EXPLORED_COLOR)
	dirty[MapData.chunk_of(cell)] = true


func _draw() -> void:
	if _texture:
		draw_texture(_texture, Vector2.ZERO)
