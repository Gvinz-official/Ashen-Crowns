class_name CommandCard
extends GridContainer
## Command card (stage Э2): a 4x3 grid of square buttons in the right part
## of the bottom console, as in classic RTS games. The HUD decides which
## buttons stand in which slot; the card only holds them.
##
## Buttons are reused objects owned by the HUD: show_buttons() moves them in
## and out of the 12 cells. A button's hotkey is read by physical key, so it
## works on any keyboard layout; the HUD presses the card's button for a key
## (find_hotkey) only while that button is on the card.

const COLUMNS := 4
const SLOTS := 12
const BUTTON_SIZE := Vector2(46, 46)

## A card button. Its description is shown by the HUD's info panel above the
## card (instantly, and pinned while a building is being placed), so the
## engine's delayed tooltip is suppressed; `tooltip_text` still holds the text.
class CardButton extends Button:
	var uses_info_panel := true

	func _get_tooltip(_at_position: Vector2) -> String:
		return "" if uses_info_panel else tooltip_text


var _cells: Array[Control] = []
var _shown: Array = []   # Button or null per slot


func _ready() -> void:
	columns = COLUMNS
	add_theme_constant_override(&"h_separation", 4)
	add_theme_constant_override(&"v_separation", 4)
	for i in SLOTS:
		var cell := Control.new()
		cell.custom_minimum_size = BUTTON_SIZE
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(cell)
		_cells.append(cell)
		_shown.append(null)


## `layout`: slot index (0..11, row by row) -> Button. Other slots are empty.
func show_buttons(layout: Dictionary) -> void:
	for i in SLOTS:
		var wanted: Button = layout.get(i)
		if _shown[i] == wanted:
			continue
		var old: Button = _shown[i]
		if old != null and old.get_parent() == _cells[i]:
			_cells[i].remove_child(old)
		_shown[i] = null
	for i in SLOTS:
		var wanted: Button = layout.get(i)
		if wanted == null or _shown[i] == wanted:
			continue
		if wanted.get_parent() != null:
			wanted.get_parent().remove_child(wanted)
			for j in SLOTS:
				if _shown[j] == wanted:
					_shown[j] = null
		_cells[i].add_child(wanted)
		wanted.position = Vector2.ZERO
		wanted.size = BUTTON_SIZE
		_shown[i] = wanted


func get_button_at(slot: int) -> Button:
	return _shown[slot]


func get_slot_of(button: Button) -> int:
	return _shown.find(button)


func is_showing(button: Button) -> bool:
	return _shown.has(button)


## A square command button with an icon and, in the corner, its hotkey.
## `key` is a Latin letter or "Esc" (empty: no hotkey).
static func make_button(icon: Texture2D, key: String) -> Button:
	var b := CardButton.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = BUTTON_SIZE
	b.icon = icon
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	b.add_theme_constant_override(&"icon_max_width", 32)
	UiStyle.style_button(b)
	set_hotkey(b, key)
	return b


static func set_hotkey(b: Button, key: String) -> void:
	var label: Label = b.get_node_or_null(^"Hotkey")
	if key == "":
		b.remove_meta(&"hotkey")
		b.remove_meta(&"hotkey_code")
		if label:
			label.queue_free()
		return
	b.set_meta(&"hotkey", key)
	b.set_meta(&"hotkey_code", KEY_ESCAPE if key == "Esc" else OS.find_keycode_from_string(key.to_upper()))
	if label == null:
		label = Label.new()
		label.name = "Hotkey"
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.position = Vector2(4, 1)
		label.add_theme_font_size_override(&"font_size", 11)
		label.add_theme_color_override(&"font_color", UiStyle.HOTKEY)
		label.add_theme_color_override(&"font_outline_color", Color(0.05, 0.03, 0.02))
		label.add_theme_constant_override(&"outline_size", 4)
		b.add_child(label)
	label.text = "Esc" if key == "Esc" else key.to_upper()


## The button on the card whose hotkey is `physical_keycode`, or null.
func find_hotkey(physical_keycode: Key) -> Button:
	for b: Button in _shown:
		if b != null and b.get_meta(&"hotkey_code", KEY_NONE) == physical_keycode:
			return b
	return null


static func hotkey_of(b: Button) -> String:
	return b.get_meta(&"hotkey", "")


## Small text in the bottom-right corner (ability level, skill points);
## empty hides it.
static func set_badge(b: Button, text: String) -> void:
	var label: Label = b.get_node_or_null(^"Badge")
	if label == null:
		if text == "":
			return
		label = Label.new()
		label.name = "Badge"
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.position = Vector2(BUTTON_SIZE.x - 22, BUTTON_SIZE.y - 18)
		label.size = Vector2(18, 14)
		label.add_theme_font_size_override(&"font_size", 11)
		label.add_theme_color_override(&"font_color", Color(1.0, 0.92, 0.6))
		label.add_theme_color_override(&"font_outline_color", Color(0.05, 0.03, 0.02))
		label.add_theme_constant_override(&"outline_size", 4)
		b.add_child(label)
	label.text = text
	label.visible = text != ""


## Cooldown shade over the button: `ratio` (0..1) of it stays dark and the
## seconds left are written in the middle; ratio 0 removes it.
static func set_cooldown(b: Button, ratio: float, seconds: float) -> void:
	var shade: ColorRect = b.get_node_or_null(^"Cooldown")
	if shade == null:
		if ratio <= 0.0:
			return
		shade = ColorRect.new()
		shade.name = "Cooldown"
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shade.color = Color(0.0, 0.0, 0.0, 0.55)
		var label := Label.new()
		label.name = "Seconds"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.position = Vector2.ZERO
		label.size = BUTTON_SIZE
		label.add_theme_font_size_override(&"font_size", 14)
		label.add_theme_color_override(&"font_outline_color", Color(0.05, 0.03, 0.02))
		label.add_theme_constant_override(&"outline_size", 4)
		shade.add_child(label)
		b.add_child(shade)
	shade.visible = ratio > 0.0
	var h := roundf(BUTTON_SIZE.y * clampf(ratio, 0.0, 1.0))
	shade.position = Vector2(3, 3)
	shade.size = Vector2(BUTTON_SIZE.x - 6, maxf(h - 6.0, 0.0))
	(shade.get_node(^"Seconds") as Label).text = str(ceili(seconds)) if ratio > 0.0 else ""
	(shade.get_node(^"Seconds") as Label).position = Vector2(-3, -3)
