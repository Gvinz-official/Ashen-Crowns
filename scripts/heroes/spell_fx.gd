class_name SpellFx
extends Node2D
## Short procedural spell effects in the world (stage Э4): an expanding
## ring, a bolt between two points, a falling star, a rising column of
## light. Pixel-sized lines and squares, no textures; they free themselves.

enum Kind { RING, BOLT, STAR, PILLAR }

var kind: Kind = Kind.RING
var color: Color = Color.WHITE
var radius: float = 40.0
var from: Vector2
var to: Vector2
var seconds: float = 0.5
var _t: float = 0.0


static func _make(parent: Node, k: Kind, pos: Vector2, c: Color, secs: float) -> SpellFx:
	var fx := SpellFx.new()
	fx.kind = k
	fx.color = c
	fx.seconds = secs
	fx.position = pos
	fx.z_index = 25
	if parent != null:
		parent.add_child(fx)
	return fx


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
