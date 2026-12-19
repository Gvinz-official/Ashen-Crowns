class_name HUD
extends CanvasLayer
## Milestone 1 HUD: wood counter, zoom/FPS readout, toast messages and the
## selected unit panel. Other resources, command panel and minimap arrive
## in later milestones.

const INFO_REFRESH_INTERVAL := 0.25
const TOAST_SECONDS := 2.5

var _zoom_value: float = 1.0
var _refresh_timer: float = 0.0
var _selected: Unit
var _toast_tween: Tween

@onready var _info_label: Label = %InfoLabel
@onready var _wood_label: Label = %WoodLabel
@onready var _toast: Label = %Toast
@onready var _selection_panel: PanelContainer = %SelectionPanel
@onready var _unit_name: Label = %UnitName
@onready var _unit_status: Label = %UnitStatus


func _ready() -> void:
	_refresh_info()


func set_zoom_value(value: float) -> void:
	_zoom_value = value
	_refresh_info()


func set_resource_amount(type: ResourceType.Type, amount: int) -> void:
	if type == ResourceType.Type.WOOD:
		_wood_label.text = str(amount)


func get_resource_text(type: ResourceType.Type) -> String:
	return _wood_label.text if type == ResourceType.Type.WOOD else ""


func show_selection(unit: Unit) -> void:
	_selected = unit
	_selection_panel.visible = unit != null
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
	_info_label.text = "Масштаб x%d   ·   FPS %d" % [roundi(_zoom_value), Engine.get_frames_per_second()]


func _refresh_selection() -> void:
	if not is_instance_valid(_selected):
		return
	_unit_name.text = _selected.get_display_name()
	_unit_status.text = _selected.get_status_text()
