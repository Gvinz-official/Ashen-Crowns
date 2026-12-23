class_name Atmosphere
extends Node2D
## Light and atmosphere (visual only, no effect on gameplay):
## - a day/night cycle driven by the saved game clock (HUD.game_time):
##   CanvasModulate over the world, from warm day through dusk to a blue,
##   still readable night;
## - lights at night: lit windows, lamps and flickering fires of buildings
##   and the gold mine (points generated with the art, FxPoints);
## - chimney smoke and brazier embers, ash falling over the Ashen Lands,
##   fireflies in Greenwood at night;
## - shaders: living water, trees and bushes swaying in the wind, a vignette
##   with a faint per-region tint under the HUD.
## The fog of war is never lit, so lights do not reveal hidden buildings.

const FX_DIR := "res://assets/sprites/fx/"
const WATER_SHADER := preload("res://assets/shaders/water.gdshader")
const WIND_SHADER := preload("res://assets/shaders/wind_sway.gdshader")
const GRADE_SHADER := preload("res://assets/shaders/screen_grade.gdshader")
const LIGHT_TEXTURE := preload("res://assets/sprites/fx/light_soft.png")
const SMOKE_TEXTURE := preload("res://assets/sprites/fx/smoke_puff.png")
const EMBER_TEXTURE := preload("res://assets/sprites/fx/ember.png")
const ASH_TEXTURE := preload("res://assets/sprites/fx/ash_flake.png")
const FIREFLY_TEXTURE := preload("res://assets/sprites/fx/firefly.png")

## Seconds of game time per full day. The game starts in the morning.
const DAY_LENGTH := 480.0
## Keyframes over the day: [fraction, world colour, light strength 0..1].
const DAY_KEYS := [
	[0.00, Color(0.96, 0.93, 0.88), 0.25],   # morning
	[0.10, Color(1.00, 0.99, 0.96), 0.0],
	[0.45, Color(1.00, 1.00, 0.98), 0.0],    # noon
	[0.56, Color(1.00, 0.86, 0.72), 0.35],   # dusk
	[0.64, Color(0.52, 0.54, 0.80), 0.9],
	[0.70, Color(0.40, 0.46, 0.76), 1.0],    # night
	[0.90, Color(0.40, 0.46, 0.76), 1.0],
	[0.97, Color(0.82, 0.76, 0.86), 0.55],   # dawn
	[1.00, Color(0.96, 0.93, 0.88), 0.25],
]
## Per point kind: light colour, texture scale, energy at full night.
const LIGHTS := {
	&"window": [Color(1.0, 0.72, 0.38), 0.6, 1.1],
	&"lamp": [Color(1.0, 0.82, 0.48), 0.9, 1.1],
	&"fire": [Color(1.0, 0.55, 0.2), 1.1, 1.3],
}
## Faint screen tint per region (alpha is the strength).
const REGION_TINTS := {
	Regions.Region.GREENWOOD: Color(0.10, 0.22, 0.06, 0.04),
	Regions.Region.IRON_MOUNTAINS: Color(0.22, 0.28, 0.40, 0.08),
	Regions.Region.GOLDEN_PLAINS: Color(0.50, 0.40, 0.12, 0.06),
	Regions.Region.ASHEN_LANDS: Color(0.45, 0.16, 0.06, 0.12),
	Regions.Region.WESTERN_COAST: Color(0.10, 0.30, 0.42, 0.06),
}

var world: WorldMap
var camera: Camera2D
var hud: HUD

## Overrides the clock when >= 0 (screenshots, tests): fraction of the day.
var forced_time_of_day: float = -1.0

var _modulate: CanvasModulate
var _grade: ColorRect
var _grade_material: ShaderMaterial
var _wind_material: ShaderMaterial
var _ash: CPUParticles2D
var _fireflies: CPUParticles2D
var _decorated: Array[Node2D] = []   # buildings / mines with an "Atmo" node
var _region_timer := 0.0
var _tint := Color(0, 0, 0, 0)
var _target_tint := Color(0, 0, 0, 0)
var _light_strength := 0.0


func setup(p_world: WorldMap, p_camera: Camera2D, p_hud: HUD) -> void:
	world = p_world
	camera = p_camera
	hud = p_hud
	_modulate = CanvasModulate.new()
	_modulate.name = "DayNight"
	add_child(_modulate)
	world.fog.light_mask = 0   # lights never brighten the fog of war
	_setup_water()
	_setup_wind()
	_setup_grade()
	_setup_weather()
	for b in world.get_buildings():
		decorate(b)
	for m in world.get_gold_mines():
		decorate(m)
	world.building_placed.connect(decorate)
	_apply_time(true)


# --- Day and night --------------------------------------------------------------

func get_time_of_day() -> float:
	if forced_time_of_day >= 0.0:
		return fposmod(forced_time_of_day, 1.0)
	var t := hud.game_time if hud else 0.0
	return fposmod(t / DAY_LENGTH, 1.0)


## World colour and light strength (0 by day, 1 at night) for a fraction of the day.
static func sample_day(f: float) -> Array:
	f = fposmod(f, 1.0)
	for i in DAY_KEYS.size() - 1:
		var a: Array = DAY_KEYS[i]
		var b: Array = DAY_KEYS[i + 1]
		if f >= a[0] and f <= b[0]:
			var k := smoothstep(0.0, 1.0, (f - a[0]) / maxf(b[0] - a[0], 0.0001))
			return [(a[1] as Color).lerp(b[1], k), lerpf(a[2], b[2], k)]
	return [DAY_KEYS[0][1], DAY_KEYS[0][2]]


func get_world_color() -> Color:
	return _modulate.color if _modulate else Color.WHITE


func get_light_strength() -> float:
	return _light_strength


func is_night() -> bool:
	return _light_strength >= 0.8


func _apply_time(force: bool = false) -> void:
	var s := sample_day(get_time_of_day())
	_modulate.color = s[0]
	var strength: float = s[1]
	if force or absf(strength - _light_strength) > 0.002:
		_light_strength = strength
		for node in _decorated:
			if is_instance_valid(node):
				_update_lights(node)


func _process(delta: float) -> void:
	if world == null:
		return
	_apply_time()
	_flicker()
	_region_timer -= delta
	if _region_timer <= 0.0:
		_region_timer = 0.5
		_refresh_region()
		_refresh_construction()
	_tint = _tint.lerp(_target_tint, clampf(delta * 1.5, 0.0, 1.0))
	_grade_material.set_shader_parameter(&"tint", _tint)


# --- Lights, smoke and embers of buildings -------------------------------------------

## Adds lights and particles at the effect points of `node`'s sprite.
func decorate(node: Node2D) -> void:
	if not is_instance_valid(node) or node.has_node(^"Atmo"):
		return
	var sprite := node.get_node_or_null(^"Sprite") as Sprite2D
	if sprite == null or sprite.texture == null:
		return
	var key := sprite.texture.resource_path.get_file().get_basename()
	# a construction site shifts its sprite while revealing it: use the real offset
	var base_offset: Vector2 = (node as Building).get_sprite_base_offset(sprite) if node is Building else sprite.offset
	var points: Array = FxPoints.POINTS.get(key, [])
	if points.is_empty():
		return
	var atmo := Node2D.new()
	atmo.name = "Atmo"
	atmo.set_meta(&"key", key)
	node.add_child(atmo)
	for p: Array in points:
		var kind: StringName = p[0]
		var local: Vector2 = (base_offset + p[1]) * sprite.scale + sprite.position
		if LIGHTS.has(kind):
			atmo.add_child(_make_light(kind, local))
		if kind == &"smoke":
			atmo.add_child(_make_smoke(local))
		elif kind == &"fire":
			atmo.add_child(_make_embers(local))
	_decorated.append(node)
	if node is GoldMine:
		(node as GoldMine).depleted.connect(func(_m: GoldMine) -> void: atmo.queue_free())
	_update_lights(node)


func _make_light(kind: StringName, pos: Vector2) -> PointLight2D:
	var spec: Array = LIGHTS[kind]
	var light := PointLight2D.new()
	light.texture = LIGHT_TEXTURE
	light.color = spec[0]
	light.texture_scale = spec[1]
	light.position = pos
	light.set_meta(&"kind", kind)
	light.set_meta(&"energy", spec[2])
	light.set_meta(&"phase", randf() * TAU)
	return light


func _make_smoke(pos: Vector2) -> CPUParticles2D:
	var p := _particles(SMOKE_TEXTURE, 8, 4.0, Vector2(0.35, -1), 12.0, 5.0, 8.0, Vector2(2.5, -1.0))
	p.name = "Smoke"
	p.position = pos
	p.scale_amount_min = 0.55
	p.scale_amount_max = 0.8
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 1.4))
	p.scale_amount_curve = curve
	p.color_ramp = _ramp(Color(0.7, 0.68, 0.66, 0.8), Color(0.55, 0.53, 0.52, 0.0))
	return p


func _make_embers(pos: Vector2) -> CPUParticles2D:
	var p := _particles(EMBER_TEXTURE, 7, 1.3, Vector2(0, -1), 25.0, 8.0, 16.0, Vector2(1.5, -4.0))
	p.name = "Embers"
	p.position = pos
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.1
	p.color_ramp = _ramp(Color(1.0, 0.85, 0.4, 1.0), Color(1.0, 0.35, 0.1, 0.0))
	return p


func _particles(tex: Texture2D, amount: int, life: float, dir: Vector2, spread: float, vmin: float,
		vmax: float, gravity: Vector2) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = tex
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = vmin
	p.initial_velocity_max = vmax
	p.gravity = gravity
	return p


static func _ramp(a: Color, b: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, a)
	g.set_color(1, b)
	return g


## Lights follow the night; nothing burns on an unfinished building.
func _update_lights(node: Node2D) -> void:
	var atmo := node.get_node_or_null(^"Atmo") as Node2D
	if atmo == null:
		return
	var built := not (node is Building) or (node as Building).is_constructed
	atmo.visible = built
	for child in atmo.get_children():
		if child is PointLight2D:
			var light := child as PointLight2D
			var night := _light_strength
			if light.get_meta(&"kind") == &"fire":
				night = maxf(night, 0.35)   # fires glow a little by day too
			light.energy = light.get_meta(&"energy") * night
			light.enabled = built and light.energy > 0.02


func _refresh_construction() -> void:
	_decorated.assign(_decorated.filter(func(n: Node2D) -> bool: return is_instance_valid(n)))
	for node in _decorated:
		var atmo := node.get_node_or_null(^"Atmo") as Node2D
		if atmo and node is Building and atmo.visible != (node as Building).is_constructed:
			_update_lights(node)


func _flicker() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for node in _decorated:
		if not is_instance_valid(node):
			continue
		var atmo := node.get_node_or_null(^"Atmo")
		if atmo == null or not atmo.visible:
			continue
		for child in atmo.get_children():
			if child is PointLight2D and child.get_meta(&"kind") == &"fire" and child.enabled:
				var ph: float = child.get_meta(&"phase")
				var f := 0.82 + 0.12 * sin(t * 9.0 + ph) + 0.06 * sin(t * 23.0 + ph * 2.0)
				child.energy = child.get_meta(&"energy") * maxf(_light_strength, 0.35) * f


func get_decorated_count() -> int:
	return _decorated.filter(func(n: Node2D) -> bool: return is_instance_valid(n)).size()


# --- Shaders -------------------------------------------------------------------------

func _setup_water() -> void:
	var water := world.get_node_or_null(^"Terrain/WaterLayer") as CanvasItem
	if water:
		var m := ShaderMaterial.new()
		m.shader = WATER_SHADER
		water.material = m


func _setup_wind() -> void:
	_wind_material = ShaderMaterial.new()
	_wind_material.shader = WIND_SHADER
	for node in world.get_node(^"Objects").get_children():
		_add_wind(node)


func _add_wind(node: Node) -> void:
	var sprite := node.get_node_or_null(^"Sprite") as Sprite2D
	if sprite == null or sprite.texture == null:
		return
	var file := sprite.texture.resource_path.get_file()
	if not (file.begins_with("tree_broadleaf") or file.begins_with("tree_pine") or file.begins_with("bush")):
		return
	sprite.material = _wind_material
	if node is ResourceNode:
		(node as ResourceNode).depleted.connect(func(_n: ResourceNode) -> void: sprite.material = null)


func get_wind_material() -> ShaderMaterial:
	return _wind_material


func _setup_grade() -> void:
	var layer := CanvasLayer.new()
	layer.name = "ScreenGrade"
	layer.layer = hud.layer if hud else 1
	add_child(layer)
	_grade = ColorRect.new()
	_grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_grade_material = ShaderMaterial.new()
	_grade_material.shader = GRADE_SHADER
	_grade.material = _grade_material
	layer.add_child(_grade)


# --- Weather: ash over the Ashen Lands, fireflies at night in Greenwood ------------------

func _setup_weather() -> void:
	_ash = _make_weather(ASH_TEXTURE, 170, 7.0, Vector2(0.4, 1), 6.0, 12.0, Color(0.82, 0.78, 0.74, 0.9))
	_fireflies = _make_weather(FIREFLY_TEXTURE, 40, 5.0, Vector2(0, -1), 1.0, 4.0, Color(0.85, 1.0, 0.45, 0.9))
	_fireflies.gravity = Vector2.ZERO
	_fireflies.spread = 180.0


func _make_weather(tex: Texture2D, amount: int, life: float, dir: Vector2, vmin: float, vmax: float,
		color: Color) -> CPUParticles2D:
	var p := _particles(tex, amount, life, dir, 20.0, vmin, vmax, Vector2(0, 2))
	p.emitting = false
	p.z_index = 20
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(700, 400)
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.2
	p.color = color
	add_child(p)
	return p


func _refresh_region() -> void:
	var center := camera.get_screen_center_position() if camera else Vector2.ZERO
	var region := world.get_region_at(center)
	_target_tint = REGION_TINTS.get(region, Color(0, 0, 0, 0))
	var view := get_viewport_rect().size / (camera.zoom if camera else Vector2.ONE)
	for p in [_ash, _fireflies]:
		p.global_position = center
		(p as CPUParticles2D).emission_rect_extents = view * 0.6
	_ash.emitting = region == Regions.Region.ASHEN_LANDS
	AudioManager.ambience(get_ambience_id(region))
	_fireflies.emitting = region == Regions.Region.GREENWOOD and _light_strength >= 0.6


## Ambience bed for the view: ash wind over the Ashen Lands, crickets at
## night, wind and birds by day.
func get_ambience_id(region: int) -> StringName:
	if region == Regions.Region.ASHEN_LANDS:
		return &"amb_ash"
	return &"amb_night" if _light_strength >= 0.6 else &"amb_day"


func _exit_tree() -> void:
	AudioManager.ambience(&"")


func is_ash_falling() -> bool:
	return _ash.emitting


func are_fireflies_out() -> bool:
	return _fireflies.emitting
