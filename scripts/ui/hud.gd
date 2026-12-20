class_name HUD
extends CanvasLayer
## Milestone 2 HUD: stock and storage of the early resources (wood, stone,
## food), population/housing, zoom/FPS readout, toast messages and the
## selection panel. Iron/gold/aether, command panel and minimap come later.

const INFO_REFRESH_INTERVAL := 0.25
const TOAST_SECONDS := 2.5
## Resources shown in the top bar, in order.
const SHOWN_RESOURCES: Array[ResourceType.Type] = [
	ResourceType.Type.WOOD, ResourceType.Type.STONE, ResourceType.Type.FOOD,
]
const ICONS := {
	ResourceType.Type.WOOD: preload("res://assets/ui/icon_wood.png"),
	ResourceType.Type.STONE: preload("res://assets/ui/icon_stone.png"),
	ResourceType.Type.FOOD: preload("res://assets/ui/icon_food.png"),
}
const POPULATION_ICON := preload("res://assets/ui/icon_population.png")
const TEXT_COLOR := Color(0.95, 0.9, 0.78)
const DIM_COLOR := Color(0.62, 0.56, 0.46)
const WARN_COLOR := Color(0.95, 0.42, 0.32)

var _zoom_value: float = 1.0
var _refresh_timer: float = 0.0
var _selected: Node2D
var _toast_tween: Tween
var _amount_labels: Dictionary = {}    # type -> Label
var _capacity_labels: Dictionary = {}  # type -> Label
var _boxes: Dictionary = {}            # type -> PanelContainer
var _population_label: Label
var _population_manager: PopulationManager

@onready var _resource_bar: HBoxContainer = %ResourceBar
@onready var _info_label: Label = %InfoLabel
@onready var _toast: Label = %Toast
@onready var _selection_panel: PanelContainer = %SelectionPanel
@onready var _unit_name: Label = %UnitName
@onready var _unit_status: Label = %UnitStatus


func _ready() -> void:
	for type in SHOWN_RESOURCES:
		var box := _make_box(ICONS[type], ResourceType.DISPLAY_NAMES[type])
		_amount_labels[type] = box.get_meta(&"amount")
		_capacity_labels[type] = box.get_meta(&"capacity")
		_boxes[type] = box
	var pop_box := _make_box(POPULATION_ICON, "Население / жильё")
	_population_label = pop_box.get_meta(&"amount")
	(pop_box.get_meta(&"capacity") as Label).queue_free()
	_refresh_info()


func bind_population(manager: PopulationManager) -> void:
	_population_manager = manager


func set_zoom_value(value: float) -> void:
	_zoom_value = value
	_refresh_info()


func set_resource_amount(type: ResourceType.Type, amount: int) -> void:
	if _amount_labels.has(type):
		(_amount_labels[type] as Label).text = str(amount)


func set_resource_capacity(type: ResourceType.Type, capacity: int) -> void:
	if _capacity_labels.has(type):
		(_capacity_labels[type] as Label).text = "/%d" % capacity


## Displayed amount (without capacity), used by tests.
func get_resource_text(type: ResourceType.Type) -> String:
	return (_amount_labels[type] as Label).text if _amount_labels.has(type) else ""


func get_population_text() -> String:
	return _population_label.text


func set_population(population: int, capacity: int) -> void:
	_population_label.text = "%d/%d" % [population, capacity]


func set_starving(starving: bool) -> void:
	var label: Label = _amount_labels[ResourceType.Type.FOOD]
	label.add_theme_color_override(&"font_color", WARN_COLOR if starving else TEXT_COLOR)


func show_selection(target: Node2D) -> void:
	_selected = target
	_selection_panel.visible = target != null
	_refresh_selection()


func show_message(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast.modulate.a = 1.0
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(TOAST_SECONDS)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5)
	_toast_tween.tween_callback(_toast.hide)


## Adapter for Unit.notified(unit, text).
func show_unit_message(_unit: Unit, text: String) -> void:
	show_message(text)


func _process(delta: float) -> void:
	_refresh_timer += delta
	if _refresh_timer >= INFO_REFRESH_INTERVAL:
		_refresh_timer = 0.0
		_refresh_info()
		_refresh_selection()


func _refresh_info() -> void:
	var growth := ""
	if _population_manager:
		var reason := _population_manager.get_growth_block_reason()
		growth = ("Рост: %s" % reason) if reason != "" else ("Рост населения: %d%%" % roundi(_population_manager.growth_progress * 100.0))
		growth += "   ·   "
	_info_label.text = "%sМасштаб x%d   ·   FPS %d" % [growth, roundi(_zoom_value), Engine.get_frames_per_second()]


func _refresh_selection() -> void:
	if not is_instance_valid(_selected):
		if _selection_panel.visible:
			_selection_panel.visible = false
		return
	_unit_name.text = _selected.get_display_name()
	_unit_status.text = _selected.get_status_text()


func _make_box(icon: Texture2D, tooltip: String) -> PanelContainer:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.055, 0.04)
	style.border_color = Color(0.36, 0.28, 0.16)
	style.set_border_width_all(1)
	style.content_margin_left = 6
	style.content_margin_right = 8
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	var box := PanelContainer.new()
	box.tooltip_text = tooltip
	box.add_theme_stylebox_override(&"panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 4)
	box.add_child(row)
	var tex := TextureRect.new()
	tex.texture = icon
	tex.custom_minimum_size = Vector2(16, 16)
	tex.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	tex.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(tex)
	var amount := Label.new()
	amount.text = "0"
	amount.add_theme_color_override(&"font_color", TEXT_COLOR)
	row.add_child(amount)
	var capacity := Label.new()
	capacity.text = "/0"
	capacity.add_theme_color_override(&"font_color", DIM_COLOR)
	row.add_child(capacity)
	box.set_meta(&"amount", amount)
	box.set_meta(&"capacity", capacity)
	_resource_bar.add_child(box)
	return box
