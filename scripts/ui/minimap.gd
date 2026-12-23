class_name Minimap
extends Control
## Strategic minimap (GDD section 11): terrain shaped like the isometric
## map, fog of war (unknown black, explored dimmed), player buildings and
## units, visible enemies, discovered points of interest, explored creep
## camps (coloured by difficulty), camera frame.
##
## Terrain pixels are redrawn only for chunks the fog reports as changed;
## dynamic markers are drawn every frame on top. LMB (or drag) moves the
## camera, RMB orders the selected units to move there.

signal camera_requested(world_pos: Vector2)
signal move_requested(world_pos: Vector2)

const SCALE := 1.0            # minimap pixels per cell along the iso axes
const UNKNOWN_COLOR := Color(0.035, 0.04, 0.035)
const EXPLORED_FACTOR := 0.5
const OWN_UNIT := Color(0.55, 0.95, 0.45)
const ENEMY_UNIT := Color(1.0, 0.32, 0.25)
const OWN_BUILDING := Color(0.95, 0.8, 0.4)
const ENEMY_BUILDING := Color(0.75, 0.3, 0.3)
const POI_TEXTURE := preload("res://assets/ui/icon_poi.png")

var _world: WorldMap
var _camera: RTSCamera
var _size: Vector2i
var _image: Image
var _texture: ImageTexture
var _dragging: bool = false


func setup(world: WorldMap, camera: RTSCamera) -> void:
	_world = world
	_camera = camera
	_size = world.map_data.size
	# Diamond of the map: width 2N, height N (+1 to be safe).
	_image = Image.create(_size.x + _size.y, (_size.x + _size.y) / 2 + 1, false, Image.FORMAT_RGBA8)
	_image.fill(Color(0, 0, 0, 0))
	for y in _size.y:
		for x in _size.x:
			_paint_cell(Vector2i(x, y))
	_texture = ImageTexture.create_from_image(_image)
	world.fog.chunks_changed.connect(_on_chunks_changed)
	custom_minimum_size = Vector2(_image.get_size())
	queue_redraw()


## Minimap pixel (top-left of the image) of a fractional cell position.
func cell_to_minimap(cell: Vector2) -> Vector2:
	return Vector2(cell.x - cell.y + _size.y, (cell.x + cell.y) * 0.5) * SCALE


func minimap_to_cell(p: Vector2) -> Vector2:
	var a := p / SCALE
	# a.x = x - y + N, a.y = (x + y) / 2
	var sum := a.y * 2.0
	var diff := a.x - _size.y
	return Vector2((sum + diff) * 0.5, (sum - diff) * 0.5)


func get_terrain_color(cell: Vector2i) -> Color:
	return _image.get_pixelv(Vector2i(cell_to_minimap(Vector2(cell) + Vector2(0.5, 0.5))))


func _paint_cell(cell: Vector2i) -> void:
	var color: Color = TerrainTypes.MINIMAP_COLORS[_world.map_data.get_terrain(cell)]
	if _world.get_resource_at(cell) != null and _world.get_resource_at(cell).blocks_movement:
		color = color.darkened(0.25)   # forests and boulders read darker
	match _world.fog.get_state(cell) if _world.fog else FogOfWar.State.VISIBLE:
		FogOfWar.State.UNKNOWN:
			color = UNKNOWN_COLOR
		FogOfWar.State.EXPLORED:
			color = color.darkened(1.0 - EXPLORED_FACTOR)
	# Each cell covers two pixels in its row so the diamond has no gaps.
	var p := cell_to_minimap(Vector2(cell) + Vector2(0.5, 0.5))
	for dx in [-1, 0]:
		var px := Vector2i(int(p.x) + dx, int(p.y))
		if px.x >= 0 and px.y >= 0 and px.x < _image.get_width() and px.y < _image.get_height():
			_image.set_pixelv(px, color)


func _on_chunks_changed(chunks: Array[Vector2i]) -> void:
	for chunk in chunks:
		var origin := chunk * MapData.CHUNK_SIZE
		for y in range(origin.y, mini(origin.y + MapData.CHUNK_SIZE, _size.y)):
			for x in range(origin.x, mini(origin.x + MapData.CHUNK_SIZE, _size.x)):
				_paint_cell(Vector2i(x, y))
	_texture.update(_image)


func _process(delta: float) -> void:
	for p: Array in _pings:
		p[1] -= delta
	_pings = _pings.filter(func(p: Array) -> bool: return p[1] > 0.0)
	if _world != null and is_visible_in_tree():
		queue_redraw()


## Alert marks: [world position, seconds left].
var _pings: Array = []
const PING_SECONDS := 5.0


## A pulsing red ring where the player is being attacked.
func ping(world_pos: Vector2) -> void:
	_pings.append([world_pos, PING_SECONDS])


func get_ping_count() -> int:
	return _pings.size()


func _draw_pings() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for p: Array in _pings:
		var c := cell_to_minimap(_world.world_to_cell_f(p[0]) + Vector2(0.5, 0.5))
		var pulse := fposmod(t * 1.6, 1.0)
		draw_arc(c, 3.0 + pulse * 9.0, 0.0, TAU, 20, Color(1.0, 0.25, 0.2, 1.0 - pulse), 1.5)
		draw_circle(c, 2.0, Color(1.0, 0.3, 0.25))


func _draw() -> void:
	if _texture == null:
		return
	draw_texture(_texture, Vector2.ZERO)
	for b in _world.get_buildings():
		if not b.visible:
			continue   # enemy building not explored yet
		var p := cell_to_minimap(_world.world_to_cell_f(b.global_position) + Vector2(0.5, 0.5))
		draw_rect(Rect2(p - Vector2(2, 1), Vector2(4, 3)),
			OWN_BUILDING if b.team == Unit.PLAYER_TEAM else _faction_color(b.team, ENEMY_BUILDING))
	for poi in _world.get_pois():
		if poi.is_discovered:
			var p := cell_to_minimap(Vector2(poi.cell) + Vector2(0.5, 0.5))
			draw_texture(POI_TEXTURE, p - Vector2(4, 4))
	# Creep camps: a dot coloured by difficulty once the spot is explored.
	for camp in get_camp_markers():
		var p := cell_to_minimap(Vector2(camp.cell) + Vector2(0.5, 0.5))
		draw_circle(p, 3.5, Color(0.05, 0.03, 0.02))
		draw_circle(p, 2.5, camp.data.get_color())
	for node in get_tree().get_nodes_in_group(&"units"):
		var unit := node as Unit
		if unit.team != Unit.PLAYER_TEAM and not unit.visible:
			continue
		var p := cell_to_minimap(_world.world_to_cell_f(unit.global_position) + Vector2(0.5, 0.5))
		draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)),
			OWN_UNIT if unit.team == Unit.PLAYER_TEAM else _faction_color(unit.team, ENEMY_UNIT))
	_draw_event_marks()
	_draw_pings()
	_draw_camera_frame()


var _events: WorldEvents


func bind_events(events: WorldEvents) -> void:
	_events = events


## Running world events: a pulsing ring in the event's colour (milestone 7.4).
func _draw_event_marks() -> void:
	if _events == null:
		return
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 180.0)
	for ev in _events.active:
		if ev["cell"] == Vector2i(-1, -1):
			continue
		var p := cell_to_minimap(Vector2(ev["cell"]) + Vector2(0.5, 0.5))
		var c: Color = WorldEvents.KIND_COLORS[ev["kind"]]
		draw_arc(p, 4.0 + 3.0 * pulse, 0.0, TAU, 16, Color(c, 0.9), 1.5)
		draw_circle(p, 1.5, c)


## Other factions by stance: hostile `enemy`, truce gold, allies blue.
func _faction_color(team: int, enemy: Color) -> Color:
	if _world.are_enemies(Unit.PLAYER_TEAM, team):
		return enemy
	return Color(0.45, 0.75, 1.0) if _world.shares_vision(team) else Color(0.95, 0.82, 0.4)


## Camps shown on the minimap: standing and on explored ground.
func get_camp_markers() -> Array[CreepCamp]:
	var shown: Array[CreepCamp] = []
	for camp in _world.get_camps():
		if not camp.is_cleared and _world.fog.is_explored(camp.cell):
			shown.append(camp)
	return shown


func _draw_camera_frame() -> void:
	var half := get_viewport().get_visible_rect().size * 0.5 / _camera.zoom
	var c := _camera.global_position
	var corners := [c + Vector2(-half.x, -half.y), c + Vector2(half.x, -half.y),
		c + Vector2(half.x, half.y), c + Vector2(-half.x, half.y)]
	var pts := PackedVector2Array()
	for w: Vector2 in corners:
		pts.append(cell_to_minimap(_world.world_to_cell_f(w) + Vector2(0.5, 0.5)))
	pts.append(pts[0])
	draw_polyline(pts, Color(1, 1, 1, 0.85), 1.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if mb.pressed:
				camera_requested.emit(_minimap_to_world(mb.position))
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			move_requested.emit(_minimap_to_world(mb.position))
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		camera_requested.emit(_minimap_to_world((event as InputEventMouseMotion).position))
		accept_event()


func _minimap_to_world(p: Vector2) -> Vector2:
	var cell := minimap_to_cell(p) - Vector2(0.5, 0.5)
	var o := _world.cell_to_world(Vector2i.ZERO)
	var ex := _world.cell_to_world(Vector2i(1, 0)) - o
	var ey := _world.cell_to_world(Vector2i(0, 1)) - o
	return o + ex * cell.x + ey * cell.y
