class_name SpellFx
extends Node2D
## Short procedural spell effects in the world (stage Э4): an expanding
## ring, a bolt between two points, a falling star, a rising column of
## light. Pixel-sized lines and squares, no textures; they free themselves.
## Atmosphere pass: spells cast a fading PointLight2D (bright at night),
## melee hits throw sparks, the fallen raise a puff of dust.

enum Kind { RING, BOLT, STAR, PILLAR, SPARKS, DUST, ARROW }

const LIGHT_TEXTURE := preload("res://assets/sprites/fx/light_soft.png")
## Light radius (texture scale) per kind; kinds without a light are absent.
const LIGHT_SCALE := {Kind.RING: 1.4, Kind.BOLT: 0.7, Kind.STAR: 1.0, Kind.PILLAR: 1.2}

var kind: Kind = Kind.RING
var color: Color = Color.WHITE
var radius: float = 40.0
var from: Vector2
var to: Vector2
var seconds: float = 0.5
var _t: float = 0.0
var _light: PointLight2D
var _seed: int = 0


static func _make(parent: Node, k: Kind, pos: Vector2, c: Color, secs: float) -> SpellFx:
	var fx := SpellFx.new()
	fx.kind = k
	fx.color = c
	fx.seconds = secs
	fx.position = pos
	fx.z_index = 25
	fx._seed = randi()
	if LIGHT_SCALE.has(k):
		fx._light = PointLight2D.new()
		fx._light.texture = LIGHT_TEXTURE
		fx._light.texture_scale = LIGHT_SCALE[k]
		fx._light.color = c
		fx._light.energy = 1.3
		fx.add_child(fx._light)
	if parent != null:
		parent.add_child(fx)
	return fx


## An arrow flying from `a` to `b` in a shallow arc (archers, towers). No light.
static func arrow(parent: Node, a: Vector2, b: Vector2, secs: float = 0.22) -> SpellFx:
	var fx := _make(parent, Kind.ARROW, Vector2.ZERO, Color(0.85, 0.78, 0.6), secs)
	fx.from = a
	fx.to = b
	return fx


## Sparks flying off a melee hit.
static func sparks(parent: Node, pos: Vector2, c: Color = Color(1.0, 0.9, 0.6)) -> SpellFx:
	return _make(parent, Kind.SPARKS, pos, c, 0.22)


## A puff of dust where someone fell or a wall collapsed.
static func dust(parent: Node, pos: Vector2, size: float = 10.0) -> SpellFx:
	var fx := _make(parent, Kind.DUST, pos, Color(0.62, 0.56, 0.48), 0.6)
	fx.radius = size
	fx.z_index = 0
	return fx


func get_light() -> PointLight2D:
	return _light


## A flat ring that grows to `r` and fades (auras, war cries, level-ups).
static func ring(parent: Node, pos: Vector2, r: float, c: Color, secs: float = 0.6) -> SpellFx:
	var fx := _make(parent, Kind.RING, pos, c, secs)
	fx.radius = r
	return fx


## A bolt flying from `a` to `b` (spells, ranged attacks).
static func bolt(parent: Node, a: Vector2, b: Vector2, c: Color, secs: float = 0.3) -> SpellFx:
	var fx := _make(parent, Kind.BOLT, Vector2.ZERO, c, secs)
	fx.from = a
	fx.to = b
	return fx


## A star falling onto `pos` and bursting (Starfall waves).
static func star(parent: Node, pos: Vector2, c: Color, secs: float = 0.45) -> SpellFx:
	return _make(parent, Kind.STAR, pos, c, secs)


## A column of light over `pos` (healing, revival, a new level).
static func pillar(parent: Node, pos: Vector2, c: Color, secs: float = 0.7) -> SpellFx:
	return _make(parent, Kind.PILLAR, pos, c, secs)


func _process(delta: float) -> void:
	_t += delta
	if _t >= seconds:
		queue_free()
		return
	if _light:
		var k := _t / seconds
		_light.energy = 1.3 * (1.0 - k * k)
		if kind == Kind.BOLT:
			_light.position = from.lerp(to, minf(k * 1.4, 1.0))
		elif kind == Kind.STAR:
			_light.position = Vector2(lerpf(-40.0, 0.0, minf(k / 0.6, 1.0)), lerpf(-150.0, -6.0, minf(k / 0.6, 1.0)))
	queue_redraw()


func _draw() -> void:
	var k := clampf(_t / seconds, 0.0, 1.0)
	var c := Color(color, 1.0 - k * k)
	match kind:
		Kind.RING:
			var r := radius * (0.25 + 0.75 * k)
			_ellipse(r, c, 2.0)
			_ellipse(r * 0.8, Color(c, c.a * 0.4), 1.0)
		Kind.BOLT:
			var head := from.lerp(to, minf(k * 1.4, 1.0))
			var tail := from.lerp(to, maxf(k * 1.4 - 0.35, 0.0))
			draw_line(tail, head, Color(color, 0.9), 2.0)
			draw_rect(Rect2(head - Vector2(2, 2), Vector2(4, 4)), Color(1, 1, 0.9))
			if k > 0.7:
				_burst(to - position, (k - 0.7) / 0.3)
		Kind.STAR:
			if k < 0.6:
				var y := lerpf(-150.0, -6.0, k / 0.6)
				var p := Vector2(lerpf(-40.0, 0.0, k / 0.6), y)
				draw_line(p + Vector2(-12, -30), p, Color(color, 0.6), 2.0)
				draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(1, 1, 0.95))
			else:
				_burst(Vector2.ZERO, (k - 0.6) / 0.4)
		Kind.PILLAR:
			var h := 60.0 * (1.0 - k * 0.3)
			var w := 10.0 * (1.0 - k)
			draw_rect(Rect2(-w / 2, -h, w, h), Color(color, c.a * 0.5))
			draw_rect(Rect2(-w / 4, -h, w / 2, h), Color(1, 1, 0.9, c.a * 0.6))
			_ellipse(14.0 + 10.0 * k, c, 1.5)
		Kind.ARROW:
			var t := minf(k * 1.15, 1.0)
			var lift := sin(t * PI) * from.distance_to(to) * 0.12
			var head := from.lerp(to, t) - Vector2(0, lift)
			var dir := (to - from).normalized()
			draw_line(head - dir * 6.0, head, Color(0.45, 0.32, 0.2), 1.0)
			draw_rect(Rect2(head - Vector2(1, 1), Vector2(2, 2)), Color(0.85, 0.88, 0.9))
		Kind.SPARKS:
			var rng := RandomNumberGenerator.new()
			rng.seed = _seed
			for i in 6:
				var a := rng.randf_range(-PI, 0.2)
				var d := Vector2(cos(a), sin(a))
				var r0 := 2.0 + 9.0 * k
				draw_line(d * r0, d * (r0 + 3.0 - 2.0 * k), c, 1.0)
		Kind.DUST:
			var rng := RandomNumberGenerator.new()
			rng.seed = _seed
			for i in 7:
				var a := TAU * i / 7.0 + rng.randf() * 0.5
				var d := Vector2(cos(a), sin(a) * 0.45) * radius * (0.3 + 0.9 * k)
				var s := 2.0 + 3.0 * (1.0 - k)
				draw_rect(Rect2(d + Vector2(-s / 2, -s / 2 - 4.0 * k), Vector2(s, s)), Color(c, 0.55 * (1.0 - k)))


func _ellipse(r: float, c: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in 25:
		var a := TAU * i / 24.0
		pts.append(Vector2(cos(a) * r, sin(a) * r * 0.5))
	draw_polyline(pts, c, width)


func _burst(at: Vector2, k: float) -> void:
	var c := Color(color, 1.0 - k)
	for i in 8:
		var a := TAU * i / 8.0
		var d := Vector2(cos(a), sin(a) * 0.6)
		draw_line(at + d * (3.0 + 10.0 * k), at + d * (6.0 + 16.0 * k), c, 2.0)
