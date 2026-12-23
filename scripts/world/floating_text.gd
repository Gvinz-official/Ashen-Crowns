class_name FloatingText
extends Node2D
## Short text that rises and fades over the world, e.g. "+15" gold when a
## creature with a bounty dies.

const RISE := 18.0
const SECONDS := 1.4


static func spawn(parent: Node, world_pos: Vector2, text: String, color: Color) -> FloatingText:
	var node := FloatingText.new()
	node.position = world_pos + Vector2(0, -28)
	node.z_index = 30
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", 9)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_color_override(&"font_outline_color", Color(0.08, 0.05, 0.02))
	label.add_theme_constant_override(&"outline_size", 3)
	label.position = Vector2(-12, -8)
	label.size = Vector2(24, 12)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.add_child(label)
	parent.add_child(node)
	var tween := node.create_tween().set_parallel()
	tween.tween_property(node, "position:y", node.position.y - RISE, SECONDS)
	tween.tween_property(node, "modulate:a", 0.0, SECONDS).set_delay(SECONDS * 0.4)
	tween.chain().tween_callback(node.queue_free)
	return node
