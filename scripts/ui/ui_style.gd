class_name UiStyle
extends RefCounted
## Shared look of the bottom console (stage Э2): carved frame, sunken slots,
## bevelled command buttons. Textures come from tools/art/generate_ui_art.py.

const TEXT := Color(0.95, 0.9, 0.78)
const DIM := Color(0.62, 0.56, 0.46)
const TITLE := Color(0.88, 0.74, 0.44)
const WARN := Color(0.95, 0.42, 0.32)
const HOTKEY := Color(1.0, 0.86, 0.45)

const CONSOLE_FRAME := preload("res://assets/ui/console_frame.png")
const SLOT_FRAME := preload("res://assets/ui/slot_frame.png")
const BUTTON_FRAMES := {
	&"normal": preload("res://assets/ui/button_normal.png"),
	&"hover": preload("res://assets/ui/button_hover.png"),
	&"pressed": preload("res://assets/ui/button_pressed.png"),
	&"disabled": preload("res://assets/ui/button_disabled.png"),
}


static func frame_box(texture: Texture2D, margin: int, content: int) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = texture
	box.set_texture_margin_all(margin)
	box.set_content_margin_all(content)
	return box


## Carved wooden panel (console, windows). The 28 px plank centre of the
## texture is tiled, not stretched, so large windows stay even.
static func console_box() -> StyleBoxTexture:
	var box := frame_box(CONSOLE_FRAME, 10, 10)
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return box


static func slot_box() -> StyleBoxTexture:
	return frame_box(SLOT_FRAME, 4, 6)


## Bevelled button (command card, queue slots, group icons).
static func style_button(button: Button, font_size: int = 12) -> void:
	for state: StringName in BUTTON_FRAMES:
		button.add_theme_stylebox_override(state, frame_box(BUTTON_FRAMES[state], 3, 3))
	button.add_theme_stylebox_override(&"hover_pressed", button.get_theme_stylebox(&"pressed"))
	button.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	button.add_theme_color_override(&"font_color", Color(0.92, 0.86, 0.72))
	button.add_theme_color_override(&"font_disabled_color", Color(0.5, 0.45, 0.38))
	button.add_theme_color_override(&"icon_disabled_color", Color(0.45, 0.42, 0.4, 0.75))
	button.add_theme_font_size_override(&"font_size", font_size)


## Thin progress bar in the console palette.
static func style_bar(bar: ProgressBar, fill: Color) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.035, 0.025)
	bg.border_color = Color(0.25, 0.19, 0.12)
	bg.set_border_width_all(1)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	bar.add_theme_stylebox_override(&"background", bg)
	bar.add_theme_stylebox_override(&"fill", fg)


static func health_color(ratio: float) -> Color:
	if ratio > 0.6:
		return Color(0.35, 0.8, 0.3)
	if ratio > 0.3:
		return Color(0.9, 0.75, 0.25)
	return Color(0.9, 0.3, 0.22)
