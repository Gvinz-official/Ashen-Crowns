class_name HUD
extends CanvasLayer
## HUD: stock and storage of the early resources (wood, stone, food),
## population/housing, build menu, zoom/FPS readout, toast messages and the
## selection panel. Iron/gold/aether, unit commands and minimap come later.

## The player picked catalog entry `index` in the build menu.
signal build_requested(index: int)
## The player pressed "cancel construction" for `building`.
signal cancel_construction_requested(building: Building)
## A unit command button: &"attack_move", &"stop" or &"hold".
signal command_requested(command: StringName)
## Train `scene` in `building` (production panel button).
signal train_requested(building: Building, scene: PackedScene)
## Cancel queue entry `index` of `building` (click on a queue slot).
signal cancel_training_requested(building: Building, index: int)
## Start researching `tech` in `building`.
signal research_requested(building: Building, tech: TechData)
signal cancel_research_requested(building: Building)

## Command buttons for selected soldiers: [id, label, tooltip].
const COMMANDS := [
	[&"attack_move", "Атака (Q)", "Атака с движением: следующий клик по земле или врагу"],
	[&"stop", "Стоп (X)", "Прекратить текущий приказ"],
	[&"hold", "Держать (H)", "Стоять на месте и бить только тех, кто подошёл вплотную"],
]

const INFO_REFRESH_INTERVAL := 0.25
const TOAST_SECONDS := 2.5
## Resources shown in the top bar, in order.
const SHOWN_RESOURCES: Array[ResourceType.Type] = [
	ResourceType.Type.GOLD, ResourceType.Type.WOOD,
]
const ICONS := {
	ResourceType.Type.GOLD: preload("res://assets/ui/icon_gold.png"),
	ResourceType.Type.WOOD: preload("res://assets/ui/icon_wood.png"),
}
const FOOD_ICON := preload("res://assets/ui/icon_food.png")
const UPKEEP_COLORS := [Color(0.55, 0.85, 0.45), Color(0.95, 0.8, 0.35), Color(0.95, 0.42, 0.32)]
const TEXT_COLOR := Color(0.95, 0.9, 0.78)
const DIM_COLOR := Color(0.62, 0.56, 0.46)
const WARN_COLOR := Color(0.95, 0.42, 0.32)

var _zoom_value: float = 1.0
var _refresh_timer: float = 0.0
var _selection: Array[Node2D] = []
var _left_click_orders: bool = true
var _toast_tween: Tween
var _amount_labels: Dictionary = {}    # type -> Label
var _capacity_labels: Dictionary = {}  # type -> Label
var _boxes: Dictionary = {}            # type -> PanelContainer
var _population_label: Label
var _upkeep_label: Label
var _population_manager: PopulationManager
var _ledger: ResourceLedger
var _catalog: BuildingCatalog
var _build_buttons: Array[Button] = []
var _world: WorldMap
var _camera: RTSCamera
## Building whose production panel is shown, and the scene list behind it.
var _trainer: Building
var _research_buttons: Array[Button] = []
var _research_techs: Array[TechData] = []
var _era: int = 1
## Game time (paused time excluded) shown next to the era.
var game_time: float = 0.0
var _train_buttons: Array[Button] = []
var _queue_buttons: Array[Button] = []
static var _icon_cache: Dictionary = {}

@onready var _resource_bar: HBoxContainer = %ResourceBar
@onready var _info_label: Label = %InfoLabel
@onready var _toast: Label = %Toast
@onready var _selection_panel: PanelContainer = %SelectionPanel
@onready var _unit_name: Label = %UnitName
@onready var _unit_status: Label = %UnitStatus
@onready var _cancel_build_button: Button = %CancelBuildButton
@onready var _build_row: HBoxContainer = %BuildRow
@onready var _hint_label: Label = %HintLabel
@onready var _command_bar: PanelContainer = %CommandBar
@onready var _command_row: HBoxContainer = %CommandRow
@onready var _pause_label: Label = %PauseLabel
@onready var minimap: Minimap = %Minimap
@onready var _build_bar: PanelContainer = %BuildBar
@onready var _production_bar: PanelContainer = %ProductionBar
@onready var _train_row: HBoxContainer = %TrainRow
@onready var _queue_row: HBoxContainer = %QueueRow
@onready var _queue_label: Label = %QueueLabel
@onready var _train_progress: ProgressBar = %TrainProgress
@onready var _research_flow: HFlowContainer = %ResearchFlow
@onready var _research_status: HBoxContainer = %ResearchStatus
@onready var _research_label: Label = %ResearchLabel
@onready var _research_progress: ProgressBar = %ResearchProgress
@onready var _cancel_research_button: Button = %CancelResearchButton
@onready var _era_label: Label = %EraLabel
@onready var _train_column: Array[Control] = [%TrainRow, %QueueLabel, %QueueRow, %TrainProgress]


func _ready() -> void:
	for type in SHOWN_RESOURCES:
		var box := _make_box(ICONS[type], ResourceType.DISPLAY_NAMES[type])
		_amount_labels[type] = box.get_meta(&"amount")
		(box.get_meta(&"capacity") as Label).queue_free()   # storage is unlimited
		_boxes[type] = box
	var food_box := _make_box(FOOD_ICON, "Еда: занято / доступно (дома дают еду, юниты её занимают)")
	_population_label = food_box.get_meta(&"amount")
	(food_box.get_meta(&"capacity") as Label).queue_free()
	_upkeep_label = Label.new()
	_upkeep_label.tooltip_text = "Содержание армии: чем больше занято еды, тем меньше золота за заход в шахту"
	_upkeep_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_resource_bar.add_child(_upkeep_label)
	set_upkeep(PopulationManager.Upkeep.NONE)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.075, 0.055, 0.04)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color(0.85, 0.7, 0.35)
	_train_progress.add_theme_stylebox_override(&"background", bar_bg)
	_train_progress.add_theme_stylebox_override(&"fill", bar_fill)
	_research_progress.add_theme_stylebox_override(&"background", bar_bg)
	var research_fill := StyleBoxFlat.new()
	research_fill.bg_color = Color(0.45, 0.62, 0.9)
	_research_progress.add_theme_stylebox_override(&"fill", research_fill)
	_style_button(_cancel_research_button)
	_cancel_research_button.pressed.connect(func() -> void:
		if is_instance_valid(_trainer):
			cancel_research_requested.emit(_trainer))
	for c in COMMANDS:
		var button := Button.new()
		button.text = c[1]
		button.tooltip_text = c[2]
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(90, 30)
		_style_button(button)
		var id: StringName = c[0]
		button.pressed.connect(func() -> void: command_requested.emit(id))
		_command_row.add_child(button)
	_cancel_build_button.pressed.connect(func() -> void:
		if _selection.size() == 1 and _selection[0] is Building:
			cancel_construction_requested.emit(_selection[0]))
	_refresh_info()


## Builds the build-menu buttons for `catalog`; `ledger` drives availability.
func bind_build_menu(catalog: BuildingCatalog, ledger: ResourceLedger) -> void:
	_catalog = catalog
	_ledger = ledger
	for i in catalog.size():
		var data := catalog.get_data(i)
		var button := Button.new()
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(100, 74)
		button.icon = catalog.get_icon(i)
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.add_theme_constant_override(&"icon_max_width", 56)
		button.text = "%s\n%s" % [data.display_name, _format_cost(data.cost)]
		_style_button(button)
		var index := i
		button.pressed.connect(func() -> void: build_requested.emit(index))
		_build_row.add_child(button)
		_build_buttons.append(button)
	_refresh_build_buttons()


func set_paused(paused: bool) -> void:
	_pause_label.visible = paused


## While armed, a persistent hint explains how to finish the order.
func set_attack_armed(armed: bool) -> void:
	if armed:
		if _toast_tween:
			_toast_tween.kill()
		_toast.text = "Атака с движением: щёлкните по земле или врагу  ·  Esc — отмена"
		_toast.modulate.a = 1.0
		_toast.visible = true
	else:
		_toast.visible = false


## Connects the minimap and the region readout to the world and camera.
func bind_world(world: WorldMap, camera: RTSCamera) -> void:
	_world = world
	_camera = camera
	minimap.setup(world, camera)


## Highlights the button of the building being placed (-1 = none).
func set_placing(index: int) -> void:
	for i in _build_buttons.size():
		_build_buttons[i].set_pressed_no_signal(i == index)


func get_build_button(index: int) -> Button:
	return _build_buttons[index]


static func _format_cost(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for type: int in cost:
		parts.append("%d %s" % [cost[type], ResourceType.GENITIVE_NAMES[type]])
	return ", ".join(parts) if not parts.is_empty() else "бесплатно"


func _refresh_build_buttons() -> void:
	if _catalog == null:
		return
	for i in _build_buttons.size():
		var data := _catalog.get_data(i)
		var button := _build_buttons[i]
		var affordable := _ledger.can_afford(data.cost)
		button.disabled = not affordable and not button.button_pressed
		button.tooltip_text = data.description + ("" if affordable else
			"\nНе хватает: %s" % _ledger.describe_shortfall(data.cost))


func _style_button(button: Button) -> void:
	var states := {
		&"normal": [Color(0.16, 0.115, 0.08), Color(0.45, 0.36, 0.2)],
		&"hover": [Color(0.22, 0.16, 0.1), Color(0.75, 0.6, 0.32)],
		&"pressed": [Color(0.3, 0.22, 0.12), Color(0.9, 0.74, 0.4)],
		&"disabled": [Color(0.1, 0.08, 0.06), Color(0.28, 0.23, 0.16)],
	}
	for state: StringName in states:
		var style := StyleBoxFlat.new()
		style.bg_color = states[state][0]
		style.border_color = states[state][1]
		style.set_border_width_all(1)
		style.set_content_margin_all(4)
		button.add_theme_stylebox_override(state, style)
	button.add_theme_stylebox_override(&"hover_pressed", button.get_theme_stylebox(&"pressed"))
	button.add_theme_color_override(&"font_color", Color(0.92, 0.86, 0.72))
	button.add_theme_color_override(&"font_disabled_color", Color(0.5, 0.45, 0.38))
	button.add_theme_font_size_override(&"font_size", 12)


func bind_population(manager: PopulationManager) -> void:
	_population_manager = manager


func set_zoom_value(value: float) -> void:
	_zoom_value = value
	_refresh_info()


func set_resource_amount(type: ResourceType.Type, amount: int) -> void:
	if _amount_labels.has(type):
		(_amount_labels[type] as Label).text = str(amount)


## Storage is unlimited; kept so a capped scenario could show it later.
func set_resource_capacity(_type: ResourceType.Type, _capacity: int) -> void:
	pass


## Displayed amount (without capacity), used by tests.
func get_resource_text(type: ResourceType.Type) -> String:
	return (_amount_labels[type] as Label).text if _amount_labels.has(type) else ""


func get_population_text() -> String:
	return _population_label.text


func set_population(population: int, capacity: int) -> void:
	_population_label.text = "%d/%d" % [population, capacity]


func set_upkeep(level: PopulationManager.Upkeep) -> void:
	_upkeep_label.text = "Содержание: %s" % PopulationManager.UPKEEP_NAMES[level]
	_upkeep_label.add_theme_color_override(&"font_color", UPKEEP_COLORS[level])


func get_upkeep_text() -> String:
	return _upkeep_label.text


func show_selection(selection: Array[Node2D]) -> void:
	_selection = selection.duplicate()
	_selection_panel.visible = not _selection.is_empty()
	_refresh_selection()


func is_command_bar_visible() -> bool:
	return _command_bar.visible


func is_build_menu_visible() -> bool:
	return _build_bar.visible


func is_production_visible() -> bool:
	return _production_bar.visible


func get_train_button(index: int) -> Button:
	return _train_buttons[index]


func get_queue_button(index: int) -> Button:
	return _queue_buttons[index]


# --- Production panel (buildings that train units) -------------------------------

func _refresh_production() -> void:
	var trainer: Building = null
	if _selection.size() == 1 and _selection[0] is Building and (_selection[0] as Building).team == Unit.PLAYER_TEAM:
		var b := _selection[0] as Building
		if b.can_train() or b.can_research():
			trainer = b
	_production_bar.visible = trainer != null
	if trainer == null:
		_trainer = null
		return
	if trainer != _trainer:
		_trainer = trainer
		_build_train_buttons()
		_build_research_buttons()
	_refresh_research()
	for c in _train_column:
		c.visible = _trainer.can_train()
	if not _trainer.can_train():
		return
	for i in _train_buttons.size():
		var scene: PackedScene = _trainer.data.trains[i]
		var unit := Building.unit_data_of(scene)
		var error := _trainer.get_train_error(scene)
		_train_buttons[i].disabled = error != ""
		_train_buttons[i].tooltip_text = "Обучить: %s (%.0f с)" % [unit.display_name, unit.train_time] + \
			("" if error == "" else "\n" + error)
	for i in _queue_buttons.size():
		var slot := _queue_buttons[i]
		if i < _trainer.queue.size():
			slot.icon = _unit_icon(_trainer.queue[i])
			slot.disabled = false
			slot.tooltip_text = "Отменить (ресурсы вернутся)"
		else:
			slot.icon = null
			slot.disabled = true
			slot.tooltip_text = ""
	if _trainer.queue.is_empty():
		_queue_label.text = "Очередь пуста"
	elif _trainer.waiting_for_housing:
		_queue_label.text = "Ждёт свободного жилья — постройте дом"
	else:
		_queue_label.text = "Обучение: %s" % Building.unit_data_of(_trainer.queue[0]).display_name
	_train_progress.value = _trainer.get_train_ratio()


func _build_train_buttons() -> void:
	for b in _train_buttons:
		b.queue_free()
	for b in _queue_buttons:
		b.queue_free()
	_train_buttons.clear()
	_queue_buttons.clear()
	for scene: PackedScene in _trainer.data.trains:
		var unit := Building.unit_data_of(scene)
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(100, 56)
		button.icon = _unit_icon(scene)
		button.expand_icon = false
		button.text = "%s\n%s" % [unit.display_name, _format_cost(unit.cost)]
		_style_button(button)
		var target := _trainer
		button.pressed.connect(func() -> void: train_requested.emit(target, scene))
		_train_row.add_child(button)
		_train_buttons.append(button)
	for i in Building.MAX_QUEUE:
		var slot := Button.new()
		slot.focus_mode = Control.FOCUS_NONE
		slot.custom_minimum_size = Vector2(30, 32)
		_style_button(slot)
		var index := i
		slot.pressed.connect(func() -> void:
			if is_instance_valid(_trainer):
				cancel_training_requested.emit(_trainer, index))
		_queue_row.add_child(slot)
		_queue_buttons.append(slot)


func _build_research_buttons() -> void:
	for b in _research_buttons:
		b.queue_free()
	_research_buttons.clear()
	_research_techs = _trainer.get_researches()
	for tech in _research_techs:
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(128, 40)
		button.text = "%s\n%s" % [tech.display_name, _format_cost(tech.cost)]
		_style_button(button)
		button.add_theme_font_size_override(&"font_size", 11)
		var target := _trainer
		button.pressed.connect(func() -> void: research_requested.emit(target, tech))
		_research_flow.add_child(button)
		_research_buttons.append(button)


## Research buttons: researched ones hidden, locked ones disabled with the
## reason in the tooltip (next era shown so the player can plan).
func _refresh_research() -> void:
	var progression := _trainer.get_progression()
	for i in _research_buttons.size():
		var tech := _research_techs[i]
		var button := _research_buttons[i]
		var done := progression.is_researched(tech)
		button.visible = not done and tech.era <= progression.era + 1 \
			and not (tech.advances_to_era > 0 and progression.era >= tech.advances_to_era)
		var error := _trainer.get_research_error(tech)
		button.disabled = error != ""
		button.tooltip_text = tech.description + ("" if error == "" else "\n" + error)
	_research_flow.visible = not _research_buttons.is_empty()
	_research_status.visible = not _research_buttons.is_empty()
	_research_progress.visible = _trainer.research != null
	_cancel_research_button.visible = _trainer.research != null
	if _trainer.research:
		_research_label.text = "Исследование: %s" % _trainer.research.display_name
		_research_progress.value = _trainer.get_research_ratio()
	else:
		_research_label.text = "Выберите исследование" if _research_buttons.any(func(b: Button) -> bool: return b.visible) \
			else "Все исследования эпохи изучены"


## First frame of the unit's sprite sheet as a button icon.
static func _unit_icon(scene: PackedScene) -> Texture2D:
	if _icon_cache.has(scene):
		return _icon_cache[scene]
	var node := scene.instantiate() as Unit
	var sprite := node.get_node("Sprite") as Sprite2D
	var atlas := AtlasTexture.new()
	atlas.atlas = sprite.texture
	var size := sprite.texture.get_size() / Vector2(sprite.hframes, sprite.vframes)
	atlas.region = Rect2(Vector2.ZERO, size)
	node.free()
	_icon_cache[scene] = atlas
	return atlas


## Updates the controls hint for the active mouse scheme.
func set_control_scheme(left_click_orders: bool) -> void:
	_left_click_orders = left_click_orders
	_hint_label.text = ("ЛКМ — выбрать / приказ  ·  ПКМ — снять выбор  ·  рамка — группа  ·  Ctrl+1–9 — отряды  ·  Q X H — команды  ·  Пробел — пауза  ·  F2"
		if left_click_orders else
		"ЛКМ — выбрать  ·  ПКМ — приказ / атака  ·  рамка — группа  ·  Ctrl+1–9 — отряды  ·  Q X H — команды  ·  Пробел — пауза  ·  F2")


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


func set_era(era: int) -> void:
	_era = era
	_refresh_era()


func get_era_text() -> String:
	return _era_label.text


func _refresh_era() -> void:
	var t := int(game_time)
	_era_label.text = "%s  ·  %02d:%02d" % [Progression.era_name(_era), t / 60, t % 60]


func get_research_button(index: int) -> Button:
	return _research_buttons[index]


func get_research_techs() -> Array[TechData]:
	return _research_techs


func _process(delta: float) -> void:
	if not get_tree().paused:
		game_time += delta
	_refresh_timer += delta
	if _refresh_timer >= INFO_REFRESH_INTERVAL:
		_refresh_timer = 0.0
		_refresh_info()
		_refresh_selection()
		_refresh_build_buttons()
		_refresh_era()


func _refresh_info() -> void:
	var growth := ""
	var region := ""
	if _world and _camera:
		var r := _world.get_region_at(_camera.global_position)
		if r >= 0:
			region = Regions.NAMES[r] + "   ·   "
	_info_label.text = "%s%sМасштаб x%d   ·   FPS %d" % [region, growth, roundi(_zoom_value), Engine.get_frames_per_second()]


func _refresh_selection() -> void:
	_selection = _selection.filter(func(n: Node2D) -> bool:
		return is_instance_valid(n) and not (n is Unit and (n as Unit).is_dead))
	_command_bar.visible = _selection.any(func(n: Node2D) -> bool:
		return n is Soldier and (n as Unit).team == Unit.PLAYER_TEAM)
	# Construction is a worker's command: the build menu shows only for them.
	_build_bar.visible = _selection.any(func(n: Node2D) -> bool:
		return n is Worker and (n as Unit).team == Unit.PLAYER_TEAM)
	_refresh_production()
	if _selection.is_empty():
		_selection_panel.visible = false
		return
	if _selection.size() == 1:
		var only := _selection[0]
		_unit_name.text = only.get_display_name()
		_unit_status.text = only.get_status_text()
		_cancel_build_button.visible = only is Building and not (only as Building).is_constructed \
			and (only as Building).team == Unit.PLAYER_TEAM
		return
	_cancel_build_button.visible = false
	_unit_name.text = "Выбрано: %d (%s)" % [_selection.size(), _count_text(func(n: Node2D) -> String: return n.get_display_name())]
	# Group by activity: the part of the status before " · ".
	_unit_status.text = _count_text(func(n: Node2D) -> String: return n.get_status_text().get_slice(" · ", 0))


## "Добывает ×3 · Ожидает ×2" — counts of `key` over the selection.
func _count_text(key: Callable) -> String:
	var counts := {}
	for n in _selection:
		var k: String = key.call(n)
		counts[k] = counts.get(k, 0) + 1
	var parts: PackedStringArray = []
	for k: String in counts:
		parts.append("%s ×%d" % [k, counts[k]])
	return " · ".join(parts)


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
