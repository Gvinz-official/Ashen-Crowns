class_name ClickIndicator
extends Node2D
## Short ground animation at the point the player ordered (Dota-style):
## four chevrons converge on the point while a ring shrinks and fades.
## Colour tells the order: move, action (gather/build/work), invalid, attack.

enum Kind { MOVE, ACTION, INVALID, ATTACK }

const COLORS := {
	Kind.MOVE: Color(0.55, 0.92, 0.42),
	Kind.ACTION: Color(0.98, 0.8, 0.32),
	Kind.INVALID: Color(0.95, 0.32, 0.26),
	Kind.ATTACK: Color(1.0, 0.45, 0.2),
}
const DURATION := 0.5
## Iso-squashed ellipse radii at the start of the animation.
const START_RADIUS := Vector2(18, 9)

var kind: Kind = Kind.MOVE
var _t: float = 0.0


func _process(delta: float) -> void:
	_t += delta
	if _t >= DURATION:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var p := clampf(_t / DURATION, 0.0, 1.0)
	var ease_p := 1.0 - pow(1.0 - p, 2.0)
	var color: Color = COLORS[kind]
	color.a = 1.0 - p * 0.8
	var r := START_RADIUS.lerp(START_RADIUS * 0.35, ease_p)
	# Ring (iso ellipse), drawn as a pixel-thin polyline.
	var ring := PackedVector2Array()
	for i in 25:
		var a := TAU * i / 24.0
		ring.append(Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_polyline(ring, color, 1.0)
	# Four chevrons pointing at the centre, sliding inwards.
	var reach := lerpf(1.6, 0.9, ease_p)
	for dir: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var tip := Vector2(dir.x * r.x, dir.y * r.y) * reach
		var side := Vector2(-dir.y, dir.x)
		var size := 4.0 if dir.x != 0.0 else 3.0
		draw_polyline(PackedVector2Array([
			tip + dir * size + side * size, tip, tip + dir * size - side * size]), color, 1.0)
	if kind == Kind.INVALID:
		var s := 4.0
		draw_line(Vector2(-s, -s * 0.5), Vector2(s, s * 0.5), color, 1.0)
		draw_line(Vector2(-s, s * 0.5), Vector2(s, -s * 0.5), color, 1.0)
