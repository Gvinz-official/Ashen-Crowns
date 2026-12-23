class_name HUD
extends CanvasLayer
## HUD (stage Э2, laid out like a classic RTS console):
##   top bar     — gold, wood, food used/cap, upkeep, era and time, region;
##   console     — along the bottom edge:
##     left      minimap;
##     centre    portrait + name, health, stats, status, production queue,
##               or, for a group, a grid of unit icons;
##     right     command card: 4x3 buttons with hotkeys (CommandCard).
## Toasts, the pause label and a one-line controls hint float above.
##
## The card shows what the selection can do: unit orders (move, stop,
## hold, attack, gather, return cargo, build -> building list), a
## building's training and research, or "cancel" for a construction site.
##
## Heroes (stage Э4): the card adds "learn abilities" (O) and the four
## abilities on the bottom row; the panel shows level, mana and experience;
## the altar card hires heroes and revives the fallen. Portraits of the
## player's heroes stand in the top-left corner (click selects, double
## click centres the camera).

## The player picked catalog entry `index` in the build list.
signal build_requested(index: int)
## The player pressed "cancel construction" for `building`.
signal cancel_construction_requested(building: Building)
## A unit order: &"move", &"stop", &"hold", &"attack_move", &"gather", &"return".
signal command_requested(command: StringName)
## Train `scene` in `building`.
signal train_requested(building: Building, scene: PackedScene)
## Cancel queue entry `index` of `building`.
signal cancel_training_requested(building: Building, index: int)
## Start researching `tech` in `building`.
signal research_requested(building: Building, tech: TechData)
signal cancel_research_requested(building: Building)
## A click on a unit icon in the group grid: select these instead.
signal select_requested(nodes: Array[Node2D])
## Hero abilities (stage Э4).
signal learn_requested(hero: Hero, ability: AbilityData)
signal cast_requested(hero: Hero, ability: AbilityData)
signal revive_requested(building: Building, hero: Hero)
signal cancel_revive_requested(building: Building)
## Double click on a hero portrait in the top-left corner.
signal hero_focus_requested(hero: Hero)
## A button of the diplomacy window: &"gift_gold", &"gift_wood", &"truce",
## &"alliance", &"war", &"break", &"accept", &"decline" (milestone 7.3),
## for the faction of `team`.
signal diplomacy_requested(action: StringName, team: int)
## The player answered a question event (milestone 7.4).
signal event_answered(event: Dictionary, accept: bool)
## A click on an event in the list: look at its place.
signal event_focus_requested(cell: Vector2i)
## The player closed the end screen to keep watching the world.
signal end_screen_closed
## Game menu (F10) and quick keys F5 / F9: save or load `slot` (GDD 16).
signal save_requested(slot: String)
## Item shop: buy `item` at `building`; use the item in a hero's `slot`.
signal buy_requested(building: Building, item: ItemData)
signal item_use_requested(hero: Hero, slot: int)
signal load_requested(slot: String)

const ICON_DIR := "res://assets/ui/commands/%s.png"
## Unit orders: [id, icon, hotkey, title, description, slot].
const UNIT_COMMANDS := [
	[&"move", "move", "M", "Идти", "Следующий клик по земле: идти туда, не отвлекаясь на врагов.", 0],
	[&"stop", "stop", "X", "Стоп", "Прекратить текущий приказ.", 1],
	[&"hold", "hold", "H", "Держать позицию", "Стоять на месте и бить только тех, кто подошёл вплотную.", 2],
	[&"attack_move", "attack", "Q", "Атака", "Атака с движением: следующий клик по земле или врагу. По пути бьют всех встречных.", 3],
	[&"gather", "gather", "G", "Добывать", "Следующий клик по золотой шахте или дереву.", 4],
	[&"return", "return", "R", "Отнести груз", "Отнести ношу в ближайшее хранилище: золото — в ратушу, дерево — в ратушу или склад.", 5],
	[&"build", "build", "B", "Строить", "Открыть список зданий.", 8],
]
## Slot of "back" / "cancel" on the card (bottom right).
const LAST_SLOT := 11
## Hero card: "learn abilities" and the four abilities (bottom row).
const LEARN_SLOT := 7
const ABILITY_SLOTS: Array[int] = [8, 9, 10, 11]
const HERO_ICON_SIZE := Vector2(44, 44)
const MANA_COLOR := Color(0.35, 0.55, 1.0)
const XP_COLOR := Color(0.75, 0.55, 0.95)
## Resources per gift in the diplomacy window.
const GIFT_AMOUNT := 100
const GROUP_ICONS := 27
const GROUP_ICON_SIZE := Vector2(38, 38)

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

var _zoom_value: float = 1.0
var _refresh_timer: float = 0.0
var _selection: Array[Node2D] = []
var _left_click_orders: bool = true
var _toast_tween: Tween
var _amount_labels: Dictionary = {}    # type -> Label
var _population_label: Label
var _upkeep_label: Label
var _population_manager: PopulationManager
var _ledger: ResourceLedger
var _catalog: BuildingCatalog
var _world: WorldMap
var _camera: RTSCamera
var _era: int = 1
## Game time (paused time excluded) shown next to the era.
var game_time: float = 0.0
## The FPS counter in the top bar: a developer aid, off in release builds.
var show_fps: bool = OS.is_debug_build()
## Building whose training / research is on the card.
var _trainer: Building
## The worker card shows the building list instead of the orders.
var _build_open: bool = false
var _placing: int = -1

# Command card buttons.
var _orders: Dictionary = {}          # id -> Button
var _build_buttons: Array[Button] = []
var _train_buttons: Array[Button] = []
var _research_buttons: Array[Button] = []
var _research_techs: Array[TechData] = []
var _shop_buttons: Array[Button] = []
var _inventory_row: HBoxContainer
var _inventory_buttons: Array[Button] = []
var _inventory_hero: Hero
var _back_button: Button
var _cancel_button: Button            # cancels research or the last queued unit
var _cancel_build_button: Button
# Centre panel.
var _queue_buttons: Array[Button] = []
var _group_buttons: Array[Button] = []
var _group_units: Array[Node2D] = []
# Heroes.
var _card_hero: Hero
var _learn_open: bool = false
var _learn_button: Button
var _ability_buttons: Array[Button] = []
var _learn_buttons: Array[Button] = []
var _revive_buttons: Array[Button] = []
var _revive_heroes: Array[Hero] = []
var _revive_altar: Building
var _mana_row: HBoxContainer
var _mana_bar: ProgressBar
var _mana_label: Label
var _xp_row: HBoxContainer
var _xp_bar: ProgressBar
var _xp_label: Label
var _hero_bar: VBoxContainer
var _hero_bar_buttons: Array[Button] = []
var _hero_bar_heroes: Array[Hero] = []
# Diplomacy.
var _diplomacy: Diplomacy
var _rival: AIController          # the faction shown in the window
var _rivals: Array = []
var _diplo_button: Button          # the first faction's button
var _diplo_buttons: Array[Button] = []
var _diplo_panel: PanelContainer
var _diplo_widgets: Dictionary = {}   # name -> Control
# World events.
var _events: WorldEvents
var _event_list: VBoxContainer
var _event_buttons: Array[Button] = []
var _choice_panel: PanelContainer
var _choice_event: Dictionary = {}
static var _icon_cache: Dictionary = {}

@onready var _resource_bar: HBoxContainer = %ResourceBar
@onready var _info_label: Label = %InfoLabel
@onready var _toast: Label = %Toast
@onready var _hint_label: Label = %HintLabel
@onready var _pause_label: Label = %PauseLabel
@onready var _era_label: Label = %EraLabel
@onready var _console: PanelContainer = %Console
@onready var minimap: Minimap = %Minimap
@onready var _card: CommandCard = %CommandCard
@onready var _portrait_slot: PanelContainer = %PortraitSlot
@onready var _portrait: TextureRect = %Portrait
@onready var _details: VBoxContainer = %Details
@onready var _unit_name: Label = %UnitName
@onready var _health_row: HBoxContainer = %HealthRow
@onready var _health_bar: ProgressBar = %HealthBar
@onready var _health_label: Label = %HealthLabel
@onready var _stats_label: Label = %StatsLabel
@onready var _unit_status: Label = %UnitStatus
@onready var _production: VBoxContainer = %Production
@onready var _queue_row: HBoxContainer = %QueueRow
@onready var _queue_label: Label = %QueueLabel
@onready var _train_progress: ProgressBar = %TrainProgress
@onready var _research_label: Label = %ResearchLabel
@onready var _research_progress: ProgressBar = %ResearchProgress
@onready var _group_grid: GridContainer = %GroupGrid


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_top_bar()
	_console.add_theme_stylebox_override(&"panel", UiStyle.console_box())
	for slot: PanelContainer in [%MinimapSlot, %InfoSlot, %CardSlot, _portrait_slot]:
		slot.add_theme_stylebox_override(&"panel", UiStyle.slot_box())
	UiStyle.style_bar(_health_bar, UiStyle.health_color(1.0))
	UiStyle.style_bar(_train_progress, Color(0.85, 0.7, 0.35))
	UiStyle.style_bar(_research_progress, Color(0.45, 0.62, 0.9))
	_group_grid.get_parent().move_child(_group_grid, 0)
	_build_card_info()
	_build_card_buttons()
	_build_centre_buttons()
	_build_hero_widgets()
	_refresh_info()
	_refresh_selection()


## Card buttons that are not on the card live outside the tree: free them.
func _exit_tree() -> void:
	var pool: Array[Button] = [_back_button, _cancel_button, _cancel_build_button, _learn_button]
	pool.append_array(_ability_buttons)
	pool.append_array(_learn_buttons)
	pool.append_array(_revive_buttons)
	pool.append_array(_shop_buttons)
	pool.append_array(_orders.values())
	pool.append_array(_build_buttons)
	pool.append_array(_train_buttons)
	pool.append_array(_research_buttons)
	for b in pool:
		if is_instance_valid(b) and not b.is_inside_tree():
			b.free()
	_icon_cache.clear()


## Hotkeys of the command card. They are read before the world's own keys,
## so a key used by the card (Esc for "back" / "cancel") does not also clear
## the selection. A disabled button explains why instead (Esc then falls
## through to its usual meaning).
func _shortcut_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return
	if key.physical_keycode == KEY_F1 or (is_controls_open() and key.physical_keycode == KEY_ESCAPE):
		toggle_controls()
		get_viewport().set_input_as_handled()
		return
	if key.physical_keycode in [KEY_F10, KEY_F5, KEY_F9] or (is_menu_open() and key.physical_keycode == KEY_ESCAPE):
		match key.physical_keycode:
			KEY_F10, KEY_ESCAPE:
				toggle_menu()
			KEY_F5:
				save_requested.emit("quick")
			KEY_F9:
				load_requested.emit("quick")
		get_viewport().set_input_as_handled()
		return
	if _diplo_button != null and key.physical_keycode == KEY_F3:
		toggle_diplomacy()
		get_viewport().set_input_as_handled()
		return
	if is_diplomacy_open() and key.physical_keycode == KEY_ESCAPE:
		toggle_diplomacy()
		get_viewport().set_input_as_handled()
		return
	var button := _card.find_hotkey(key.physical_keycode)
	if button == null or not button.is_visible_in_tree():
		return
	if button.disabled:
		if key.physical_keycode == KEY_ESCAPE:
			return
		var lines := button.tooltip_text.split("\n")
		show_message(lines[lines.size() - 1] if lines.size() > 1 else "Сейчас недоступно")
	else:
		button.pressed.emit()
	get_viewport().set_input_as_handled()


func _build_top_bar() -> void:
	for type in SHOWN_RESOURCES:
		var box := _make_box(ICONS[type], ResourceType.DISPLAY_NAMES[type])
		_amount_labels[type] = box.get_meta(&"amount")
	var food_box := _make_box(FOOD_ICON, "Еда: занято / доступно (дома дают еду, юниты её занимают)")
	_population_label = food_box.get_meta(&"amount")
	_upkeep_label = Label.new()
	_upkeep_label.tooltip_text = "Содержание армии: чем больше занято еды, тем меньше золота за заход в шахту"
	_upkeep_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_resource_bar.add_child(_upkeep_label)
	set_upkeep(PopulationManager.Upkeep.NONE)


## A command-card button; after it acts the panel refreshes at once (not
## only on the next timer tick), so queues and "cancel" are up to date.
func _card_button(icon: Texture2D, key: String, info_panel: bool = true) -> Button:
	var button := CommandCard.make_button(icon, key)
	if info_panel:
		button.mouse_entered.connect(_on_card_hover.bind(button))
		button.mouse_exited.connect(_on_card_unhover.bind(button))
	else:
		(button as CommandCard.CardButton).uses_info_panel = false
	button.pressed.connect(_click_sound)
	button.pressed.connect(_refresh_selection, CONNECT_DEFERRED)
	return button


# --- Card info panel --------------------------------------------------------------------
## Above the command card: name, cost and description of the hovered button,
## or of the building being placed (pinned until placement ends).

var _card_info: PanelContainer
var _card_info_title: Label
var _card_info_body: Label
var _card_info_hovered: Button
var _card_info_pinned: Button
var _card_info_text := ""

const CARD_INFO_WIDTH := 320.0


func _build_card_info() -> void:
	_card_info = PanelContainer.new()
	_card_info.name = "CardInfo"
	_card_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := UiStyle.console_box()
	box.set_content_margin_all(10)
	_card_info.add_theme_stylebox_override(&"panel", box)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override(&"separation", 3)
	_card_info.add_child(col)
	_card_info_title = Label.new()
	_card_info_title.add_theme_color_override(&"font_color", UiStyle.TITLE)
	_card_info_title.add_theme_font_size_override(&"font_size", 14)
	col.add_child(_card_info_title)
	_card_info_body = Label.new()
	_card_info_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_info_body.custom_minimum_size.x = CARD_INFO_WIDTH
	_card_info_body.add_theme_color_override(&"font_color", UiStyle.TEXT)
	_card_info_body.add_theme_font_size_override(&"font_size", 12)
	col.add_child(_card_info_body)
	_card_info.visible = false
	add_child(_card_info)


func _on_card_hover(button: Button) -> void:
	_card_info_hovered = button


func _on_card_unhover(button: Button) -> void:
	if _card_info_hovered == button:
		_card_info_hovered = null


## The button whose description the panel shows (hover wins over the pin).
func get_card_info_button() -> Button:
	for b: Button in [_card_info_hovered, _card_info_pinned]:
		if is_instance_valid(b) and b.is_visible_in_tree() and b.tooltip_text != "":
			return b
	if is_instance_valid(_card_info_pinned) and _card_info_pinned.tooltip_text != "":
		return _card_info_pinned   # placing: the build list may be hidden
	return null


func get_card_info_text() -> String:
	return _card_info_text if _card_info != null and _card_info.visible else ""


func _update_card_info() -> void:
	if _card_info == null:
		return
	var b := get_card_info_button()
	if b == null:
		_card_info.visible = false
		_card_info_text = ""
		return
	var text := b.tooltip_text
	if b == _card_info_pinned and b != _card_info_hovered:
		text = "Строится: " + text + "\nЛКМ — поставить  ·  Shift — ещё одно  ·  Esc — отмена"
	if text != _card_info_text:
		_card_info_text = text
		var lines := text.split("\n", true, 1)
		_card_info_title.text = lines[0]
		_card_info_body.text = lines[1] if lines.size() > 1 else ""
		_card_info_body.visible = lines.size() > 1
		_card_info.reset_size()
	var slot := %CardSlot as Control
	var rect := slot.get_global_rect()
	_card_info.global_position = Vector2(rect.end.x - _card_info.size.x, _console.get_global_rect().position.y - _card_info.size.y - 2)
	_card_info.visible = true


func _click_sound() -> void:
	AudioManager.ui(&"ui_click")


func _build_card_buttons() -> void:
	for c in UNIT_COMMANDS:
		var button := _card_button(load(ICON_DIR % c[1]), c[2])
		button.tooltip_text = "%s  [%s]\n%s" % [c[3], c[2], c[4]]
		var id: StringName = c[0]
		if id == &"build":
			button.pressed.connect(_open_build_list)
		else:
			button.pressed.connect(func() -> void: command_requested.emit(id))
		_orders[id] = button
	_back_button = _card_button(load(ICON_DIR % "back"), "Esc")
	_back_button.tooltip_text = "Назад  [Esc]"
	_back_button.pressed.connect(close_build_list)
	_cancel_button = _card_button(load(ICON_DIR % "cancel"), "Esc")
	_cancel_button.pressed.connect(_on_cancel_pressed)
	_cancel_build_button = _card_button(load(ICON_DIR % "cancel"), "Esc")
	_cancel_build_button.tooltip_text = "Отменить стройку  [Esc]\nСнести недостроенное здание и вернуть все ресурсы."
	_cancel_build_button.pressed.connect(func() -> void:
		if _selection.size() == 1 and _selection[0] is Building:
			cancel_construction_requested.emit(_selection[0]))


func _build_centre_buttons() -> void:
	for i in Building.MAX_QUEUE:
		var slot := Button.new()
		slot.focus_mode = Control.FOCUS_NONE
		slot.custom_minimum_size = Vector2(34, 34)
		slot.expand_icon = true
		slot.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UiStyle.style_button(slot)
		var index := i
		slot.pressed.connect(func() -> void:
			if is_instance_valid(_trainer):
				cancel_training_requested.emit(_trainer, index))
		_queue_row.add_child(slot)
		_queue_buttons.append(slot)
	_queue_row.move_child(_queue_label, -1)
	for i in GROUP_ICONS:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = GROUP_ICON_SIZE
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		UiStyle.style_button(b)
		var bar := ProgressBar.new()
		bar.name = "Health"
		bar.max_value = 1.0
		bar.show_percentage = false
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		bar.offset_left = 3
		bar.offset_right = -3
		bar.offset_top = -7
		bar.offset_bottom = -3
		UiStyle.style_bar(bar, UiStyle.health_color(1.0))
		b.add_child(bar)
		var index := i
		b.gui_input.connect(func(event: InputEvent) -> void: _on_group_icon_input(index, event))
		_group_grid.add_child(b)
		_group_buttons.append(b)


## Builds the building buttons for `catalog`; `ledger` drives availability.
func bind_build_menu(catalog: BuildingCatalog, ledger: ResourceLedger) -> void:
	_catalog = catalog
	_ledger = ledger
	for i in catalog.size():
		var data := catalog.get_data(i)
		var button := _card_button(catalog.get_icon(i), data.hotkey)
		button.toggle_mode = true
		var index := i
		button.pressed.connect(func() -> void: build_requested.emit(index))
		_build_buttons.append(button)
	_refresh_build_buttons()


func set_paused(paused: bool) -> void:
	_pause_label.visible = paused


## While armed, a persistent hint explains how to finish the order.
func set_attack_armed(armed: bool) -> void:
	set_target_mode(&"attack_move" if armed else &"")


## Shows how to finish a targeted order (Q, M, G); empty mode hides it.
func set_target_mode(mode: StringName, hint: String = "") -> void:
	var texts := {
		&"attack_move": "Атака с движением: щёлкните по земле или врагу",
		&"move": "Идти: щёлкните по земле",
		&"gather": "Добывать: щёлкните по шахте или дереву",
	}
	if texts.has(mode) or hint != "":
		if _toast_tween:
			_toast_tween.kill()
		_toast.text = (hint if hint != "" else texts[mode]) + "  ·  Esc — отмена"
		_toast.modulate.a = 1.0
		_toast.visible = true
	else:
		_toast.visible = false


## Connects the minimap and the region readout to the world and camera.
func bind_world(world: WorldMap, camera: RTSCamera) -> void:
	_world = world
	_camera = camera
	minimap.setup(world, camera)


## Highlights the button of the building being placed (-1 = none). When
## placement ends the card goes back to the worker's orders. While placing,
## Esc belongs to the placer, so "back" gives up its hotkey.
func set_placing(index: int) -> void:
	_placing = index
	_card_info_pinned = _build_buttons[index] if index >= 0 and index < _build_buttons.size() else null
	for i in _build_buttons.size():
		_build_buttons[i].set_pressed_no_signal(i == index)
	CommandCard.set_hotkey(_back_button, "" if index >= 0 else "Esc")
	if index < 0:
		_build_open = false
	_refresh_card()


func get_build_button(index: int) -> Button:
	return _build_buttons[index]


func _open_build_list() -> void:
	_build_open = true
	_refresh_card()


func close_build_list() -> void:
	_build_open = false
	_learn_open = false
	_refresh_card()


func is_build_list_open() -> bool:
	return _build_open and _card.is_showing(_back_button)


static func _format_cost(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for type: int in cost:
		parts.append("%d %s" % [cost[type], ResourceType.GENITIVE_NAMES[type]])
	return ", ".join(parts) if not parts.is_empty() else "бесплатно"


static func _title(name: String, key: String) -> String:
	return name if key == "" else "%s  [%s]" % [name, key.to_upper()]


func _refresh_build_buttons() -> void:
	if _catalog == null:
		return
	for i in _build_buttons.size():
		var data := _catalog.get_data(i)
		var button := _build_buttons[i]
		var affordable := _ledger.can_afford(data.cost)
		var era_ok := _world == null or _world.get_progression(Unit.PLAYER_TEAM) == null \
			or data.required_era <= _world.get_progression(Unit.PLAYER_TEAM).era
		button.disabled = (not affordable or not era_ok) and not button.button_pressed
		button.tooltip_text = "%s\n%s  ·  %.0f с\n%s" % [_title(data.display_name, data.hotkey),
			_format_cost(data.cost), data.build_time, data.description] + ("" if affordable else
			"\nНе хватает: %s" % _ledger.describe_shortfall(data.cost)) + ("" if era_ok else
			"\nНужна эпоха: %s" % Progression.era_name(data.required_era))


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


## Displayed amount, used by tests.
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
	var had_workers := _own_workers_selected()
	_selection = selection.duplicate()
	if not had_workers or not _own_workers_selected():
		_build_open = false
	_refresh_selection()


## Soldier orders (hold, attack) are on the card.
func is_command_bar_visible() -> bool:
	return _card.is_showing(_orders[&"attack_move"])


## Construction is available: own workers are selected (orders card or the
## building list).
func is_build_menu_visible() -> bool:
	return _card.is_showing(_orders[&"build"]) or is_build_list_open()


## A building's training / research is on the card.
func is_production_visible() -> bool:
	return _trainer != null


func get_card() -> CommandCard:
	return _card


func get_order_button(id: StringName) -> Button:
	return _orders[id]


func get_back_button() -> Button:
	return _back_button


func get_cancel_button() -> Button:
	return _cancel_button


func get_train_button(index: int) -> Button:
	return _train_buttons[index]


func get_queue_button(index: int) -> Button:
	return _queue_buttons[index]


func get_research_button(index: int) -> Button:
	return _research_buttons[index]


func get_research_techs() -> Array[TechData]:
	return _research_techs


func get_group_button(index: int) -> Button:
	return _group_buttons[index]


func get_portrait() -> Texture2D:
	return _portrait.texture


func get_health_text() -> String:
	return _health_label.text if _health_row.visible else ""


func get_stats_text() -> String:
	return _stats_label.text if _stats_label.visible else ""


# --- Command card --------------------------------------------------------------------

func _own_units() -> Array[Unit]:
	var units: Array[Unit] = []
	for n in _selection:
		if n is Unit and (n as Unit).team == Unit.PLAYER_TEAM and not (n as Unit).is_dead:
			units.append(n)
	return units


func _own_workers_selected() -> bool:
	return _selection.any(func(n: Node2D) -> bool:
		return is_instance_valid(n) and n is Worker and (n as Unit).team == Unit.PLAYER_TEAM)


func _own_building() -> Building:
	if _selection.size() == 1 and _selection[0] is Building and (_selection[0] as Building).team == Unit.PLAYER_TEAM:
		return _selection[0]
	return null


## Which button stands in which slot for the current selection.
func _card_layout() -> Dictionary:
	var layout := {}
	var building := _own_building()
	if building != null:
		if not building.is_constructed:
			layout[LAST_SLOT] = _cancel_build_button
			return layout
		if building == _trainer:
			var slot := 0
			for i in _train_buttons.size():
				if not _hero_taken(_trainer.data.trains[i]):
					layout[slot] = _train_buttons[i]
					slot += 1
			if slot > 0 or not _revive_buttons.is_empty():
				slot = CommandCard.COLUMNS
			for b in _revive_buttons:
				layout[slot] = b
				slot += 1
			for i in _research_buttons.size():
				if slot >= LAST_SLOT:
					break
				if _research_shown(_research_techs[i]):
					layout[slot] = _research_buttons[i]
					slot += 1
			for i in _shop_buttons.size():
				layout[i] = _shop_buttons[i]
			if _shop_buttons.is_empty():
				layout[LAST_SLOT] = _cancel_button
		return layout
	var units := _own_units()
	if units.is_empty():
		return layout
	var workers := units.any(func(u: Unit) -> bool: return u is Worker)
	var soldiers := units.any(func(u: Unit) -> bool: return u is Soldier)
	if _build_open and workers:
		for i in _build_buttons.size():
			layout[i] = _build_buttons[i]
		layout[LAST_SLOT] = _back_button
		return layout
	if _card_hero != null and _learn_open:
		for i in _learn_buttons.size():
			layout[i] = _learn_buttons[i]
		layout[LAST_SLOT] = _back_button
		return layout
	for c in UNIT_COMMANDS:
		var id: StringName = c[0]
		var needs_soldiers := id == &"hold" or id == &"attack_move"
		var needs_workers := id == &"gather" or id == &"return" or id == &"build"
		if (needs_soldiers and not soldiers) or (needs_workers and not workers):
			continue
		layout[c[5]] = _orders[id]
	if _card_hero != null:
		layout[LEARN_SLOT] = _learn_button
		for i in _ability_buttons.size():
			layout[ABILITY_SLOTS[i]] = _ability_buttons[i]
	return layout


## A hero type the player already has (alive or fallen): its hire button
## leaves the altar card, a revive button replaces it while it is dead.
func _hero_taken(scene: PackedScene) -> bool:
	var unit := Building.unit_data_of(scene)
	if not unit is HeroData or _world == null:
		return false
	return _world.get_heroes(_trainer.team).any(func(h: Hero) -> bool: return h.data == unit)


func _refresh_card() -> void:
	if _card == null:
		return
	_refresh_trainer()
	_refresh_revive_buttons()
	_refresh_hero_card()
	_card.show_buttons(_card_layout())
	if _own_workers_selected():
		var carrying := _own_units().any(func(u: Unit) -> bool: return u is Worker and (u as Worker).carried_amount > 0)
		_orders[&"return"].disabled = not carrying
	if _trainer != null:
		_refresh_production_buttons()
	if _card_hero != null:
		_update_hero_buttons()


func _on_cancel_pressed() -> void:
	if not is_instance_valid(_trainer):
		return
	if _trainer.reviving != null:
		cancel_revive_requested.emit(_trainer)
	elif _trainer.research != null:
		cancel_research_requested.emit(_trainer)
	elif not _trainer.queue.is_empty():
		cancel_training_requested.emit(_trainer, _trainer.queue.size() - 1)


## The selected own building trains or researches: rebuild its buttons.
func _refresh_trainer() -> void:
	var trainer: Building = null
	var b := _own_building()
	if b != null and b.is_constructed and (b.can_train() or b.can_research() or b.can_sell()):
		trainer = b
	if trainer == _trainer:
		return
	_trainer = trainer
	_card.show_buttons({})   # the old buttons leave the card before they are freed
	for button in _train_buttons + _research_buttons + _shop_buttons:
		button.queue_free()
	_train_buttons.clear()
	_research_buttons.clear()
	_research_techs.clear()
	_shop_buttons.clear()
	if _trainer == null:
		return
	if _trainer.can_sell():
		for item: ItemData in _trainer.data.sells:
			var button := _card_button(item.icon, item.hotkey)
			var shop := _trainer
			button.pressed.connect(func() -> void: buy_requested.emit(shop, item))
			_shop_buttons.append(button)
	if _trainer.can_train():
		for scene: PackedScene in _trainer.data.trains:
			var unit := Building.unit_data_of(scene)
			var button := _card_button(_unit_icon(scene), unit.hotkey)
			var target := _trainer
			button.pressed.connect(func() -> void: train_requested.emit(target, scene))
			_train_buttons.append(button)
	if _trainer.can_research():
		_research_techs = _trainer.get_researches()
		for tech in _research_techs:
			var button := _card_button(tech.icon, tech.hotkey)
			var target := _trainer
			button.pressed.connect(func() -> void: research_requested.emit(target, tech))
			_research_buttons.append(button)


## Researched techs are hidden; the next era is shown (locked) to plan ahead.
func _research_shown(tech: TechData) -> bool:
	var progression := _trainer.get_progression()
	return not progression.is_researched(tech) and tech.era <= progression.era + 1 \
		and not (tech.advances_to_era > 0 and progression.era >= tech.advances_to_era)


func _refresh_production_buttons() -> void:
	for i in _train_buttons.size():
		var scene: PackedScene = _trainer.data.trains[i]
		var unit := Building.unit_data_of(scene)
		var error := _trainer.get_train_error(scene)
		_train_buttons[i].disabled = error != ""
		_train_buttons[i].tooltip_text = "Обучить: %s\n%s  ·  еда %d  ·  %.0f с" % [_title(unit.display_name, unit.hotkey),
			_format_cost(unit.cost), unit.food_cost, unit.train_time] + ("" if error == "" else "\n" + error)
	for i in _research_buttons.size():
		var tech := _research_techs[i]
		var error := _trainer.get_research_error(tech)
		_research_buttons[i].disabled = error != ""
		_research_buttons[i].tooltip_text = "%s\n%s  ·  %.0f с\n%s" % [_title(tech.display_name, tech.hotkey),
			_format_cost(tech.cost), tech.research_time, tech.description] + ("" if error == "" else "\n" + error)
	if _trainer.can_sell():
		var customer := _trainer.find_customer()
		for i in _shop_buttons.size():
			var item: ItemData = _trainer.data.sells[i]
			var error := _trainer.get_buy_error(item)
			_shop_buttons[i].disabled = error != ""
			_shop_buttons[i].tooltip_text = "%s\n%d золота%s\n%s" % [_title(item.display_name, item.hotkey), item.cost,
				"  ·  расходуется" if item.is_consumable() else "", item.description] + (
				"" if error == "" else "\n" + error) + ("\nКупит: %s" % customer.get_display_name() if customer else "")
	for i in _revive_buttons.size():
		var hero := _revive_heroes[i]
		var error := _trainer.get_revive_error(hero)
		_revive_buttons[i].disabled = error != ""
		_revive_buttons[i].tooltip_text = "Воскресить: %s  [%s]\n%s  ·  %s  ·  %.0f с" % [hero.get_display_name(),
			hero.data.hotkey.to_upper(), hero.get_title(), _format_cost(Building.get_revive_cost(hero)),
			Building.get_revive_time(hero)] + ("" if error == "" else "\n" + error)
	var can_cancel := _trainer.research != null or not _trainer.queue.is_empty() or _trainer.reviving != null
	_cancel_button.disabled = not can_cancel
	_cancel_button.tooltip_text = "Отмена  [Esc]\n" + ("Отменить воскрешение (золото вернётся)" if _trainer.reviving != null
		else "Отменить исследование (ресурсы вернутся)" if _trainer.research != null
		else "Отменить последний юнит в очереди (ресурсы вернутся)")


# --- Centre panel -----------------------------------------------------------------------

func _refresh_selection() -> void:
	_selection = _selection.filter(func(n: Node2D) -> bool:
		return is_instance_valid(n) and not n.is_queued_for_deletion() and not (n is Unit and (n as Unit).is_dead) \
			and not (n is Building and (n as Building).is_destroyed))
	if _build_open and not _own_workers_selected():
		_build_open = false
	_refresh_card()
	if _selection.is_empty():
		_portrait_slot.visible = false
		_details.visible = false
		_group_grid.visible = false
		_mana_row.visible = false
		_xp_row.visible = false
		_inventory_row.visible = false
		return
	if _selection.size() == 1:
		_show_single(_selection[0])
	else:
		_show_group()


func _show_single(node: Node2D) -> void:
	_group_grid.visible = false
	_portrait_slot.visible = true
	_details.visible = true
	_portrait.texture = portrait_of(node)
	var sprite := node.get_node_or_null(^"Sprite") as Sprite2D
	_portrait.self_modulate = sprite.self_modulate if sprite else Color.WHITE
	_unit_name.text = node.get_display_name()
	_unit_status.text = node.get_status_text()
	_health_row.visible = false
	_stats_label.visible = false
	if node is Unit:
		var unit := node as Unit
		_set_bar(unit.health, unit.get_max_health(), "%d / %d" % [unit.health, unit.get_max_health()])
		_stats_label.visible = true
		if unit is Hero:
			_show_hero_details(unit as Hero)
		elif unit is Worker:
			var w := unit as Worker
			_stats_label.text = ("Несёт: %d %s" % [w.carried_amount, ResourceType.GENITIVE_NAMES[w.carried_type]]
				if w.carried_amount > 0 else "Без груза") + "  ·  ноша %d" % w.get_carry_capacity()
		else:
			_stats_label.text = "Урон %d  ·  Броня %d" % [unit.get_attack_damage(), unit.get_armor()]
		if unit.team == Unit.PLAYER_TEAM:
			_stats_label.text += "  ·  еда %d" % unit.data.food_cost
		if unit.data.bounty > 0:
			_stats_label.text += "  ·  награда %d золота" % unit.data.bounty
	elif node is Building and not (node as Building).is_constructed:
		var b := node as Building
		_set_bar(roundi(b.get_build_ratio() * 100), 100, "Стройка %d%%" % roundi(b.get_build_ratio() * 100))
	elif node is Building:
		var b := node as Building
		_set_bar(b.health, b.get_max_health(), "%d / %d" % [b.health, b.get_max_health()])
		_stats_label.visible = true
		_stats_label.text = "Броня %d" % b.get_armor() + ("  ·  повреждено — рабочие могут починить" if b.is_damaged() and b.team == Unit.PLAYER_TEAM else "")
	if not node is Hero:
		_mana_row.visible = false
		_xp_row.visible = false
		_inventory_row.visible = false
	_refresh_production_panel()


func _set_bar(value: int, max_value: int, text: String) -> void:
	_health_row.visible = true
	var ratio := float(value) / maxf(max_value, 1)
	_health_bar.value = ratio
	(_health_bar.get_theme_stylebox(&"fill") as StyleBoxFlat).bg_color = UiStyle.health_color(ratio)
	_health_label.text = text


func _refresh_production_panel() -> void:
	_production.visible = _trainer != null
	if _trainer == null:
		return
	var trains := _trainer.can_train()
	_queue_row.visible = trains
	_train_progress.visible = trains and not _trainer.queue.is_empty()
	if trains:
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
			_queue_label.text = "Ждёт еды — постройте дом"
		else:
			_queue_label.text = "Обучение: %s" % Building.unit_data_of(_trainer.queue[0]).display_name
		_train_progress.value = _trainer.get_train_ratio()
	var researches := _trainer.can_research()
	_research_label.visible = researches
	_research_progress.visible = researches and _trainer.research != null
	if _trainer.can_sell():
		var customer := _trainer.find_customer()
		_research_label.visible = true
		_research_label.text = ("Покупатель: %s (свободных ячеек: %d)" % [customer.get_display_name(), customer.inventory.count(null)]
			if customer else "Подведите героя к лавке, чтобы купить")
		return
	if _trainer.can_revive() and (_trainer.reviving != null or not _revive_heroes.is_empty()):
		_research_label.visible = true
		_research_progress.visible = _trainer.reviving != null
		if _trainer.reviving != null:
			_research_label.text = "Воскрешение: %s" % _trainer.reviving.get_display_name()
			_research_progress.value = _trainer.get_revive_ratio()
		else:
			_research_label.text = "Павший герой ждёт воскрешения"
		return
	if researches:
		if _trainer.research:
			_research_label.text = "Исследование: %s" % _trainer.research.display_name
			_research_progress.value = _trainer.get_research_ratio()
		else:
			var any_open := false
			for t in _research_techs:
				if _research_shown(t):
					any_open = true
			_research_label.text = "Выберите исследование" if any_open else "Все исследования эпохи изучены"


func _show_group() -> void:
	_inventory_row.visible = false
	_mana_row.visible = false
	_xp_row.visible = false
	_portrait_slot.visible = false
	_production.visible = false
	_health_row.visible = false
	_stats_label.visible = false
	_details.visible = true
	_group_grid.visible = true
	_group_units = _selection.slice(0, GROUP_ICONS)
	for i in GROUP_ICONS:
		var b := _group_buttons[i]
		if i >= _group_units.size():
			b.visible = false
			continue
		var n := _group_units[i]
		b.visible = true
		b.icon = portrait_of(n)
		b.tooltip_text = "%s\n%s" % [n.get_display_name(), n.get_status_text()]
		var bar := b.get_node(^"Health") as ProgressBar
		bar.visible = n is Unit
		if n is Unit:
			var ratio := float((n as Unit).health) / maxf((n as Unit).get_max_health(), 1)
			bar.value = ratio
			(bar.get_theme_stylebox(&"fill") as StyleBoxFlat).bg_color = UiStyle.health_color(ratio)
	var extra := _selection.size() - _group_units.size()
	_unit_name.text = "Выбрано: %d%s" % [_selection.size(), "" if extra <= 0 else " (+%d не показано)" % extra]
	# Group by activity: the part of the status before " · ".
	_unit_status.text = _count_text(func(n: Node2D) -> String: return n.get_status_text().get_slice(" · ", 0))


## LMB on a unit icon selects it alone; Shift+LMB removes it from the group.
func _on_group_icon_input(index: int, event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT or index >= _group_units.size():
		return
	var unit := _group_units[index]
	var nodes: Array[Node2D] = []
	if mb.shift_pressed:
		nodes = _selection.duplicate()
		nodes.erase(unit)
	else:
		nodes.append(unit)
	select_requested.emit(nodes)
	_group_buttons[index].accept_event()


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


## Portrait / icon of a selectable object: the first frame of its sprite.
static func portrait_of(node: Node) -> Texture2D:
	var sprite := node.get_node_or_null(^"Sprite") as Sprite2D
	if sprite == null or sprite.texture == null:
		return null
	if sprite.hframes == 1 and sprite.vframes == 1:
		return sprite.texture
	var key := [sprite.texture, sprite.hframes, sprite.vframes]
	if _icon_cache.has(key):
		return _icon_cache[key]
	var atlas := AtlasTexture.new()
	atlas.atlas = sprite.texture
	atlas.region = Rect2(Vector2.ZERO, sprite.texture.get_size() / Vector2(sprite.hframes, sprite.vframes))
	_icon_cache[key] = atlas
	return atlas


## First frame of a unit scene's sprite sheet (training buttons, queue).
static func _unit_icon(scene: PackedScene) -> Texture2D:
	if _icon_cache.has(scene):
		return _icon_cache[scene]
	var node := scene.instantiate()
	var icon := portrait_of(node)
	node.free()
	_icon_cache[scene] = icon
	return icon


# --- Messages, era, info ------------------------------------------------------------------

## Updates the controls hint for the active mouse scheme.
func set_control_scheme(left_click_orders: bool) -> void:
	_left_click_orders = left_click_orders
	# The screen stays clean: all the keys live in the «Управление» window (F1).
	_hint_label.text = "F1 — управление"
	if _controls_panel != null:
		_fill_controls()


# --- Chronicle: story scenes and the chapter tracker -------------------------------------

var _chronicle: Chronicle
var _story_panel: PanelContainer
var _story_title: Label
var _story_speaker: Label
var _story_portrait: TextureRect
var _story_text: Label
var _story_next: Button
var _story_lines: Array = []
var _story_page: int = 0
var _story_queue: Array = []   # [title, lines] waiting for the open scene to close
var _tracker: PanelContainer
var _tracker_title: Label
var _tracker_goals: VBoxContainer


func bind_chronicle(chronicle: Chronicle) -> void:
	_chronicle = chronicle
	chronicle.scene_requested.connect(show_story)
	chronicle.changed.connect(_refresh_tracker)
	chronicle.notified.connect(show_message)
	_build_story_widgets()
	_refresh_tracker()


func _build_story_widgets() -> void:
	_story_panel = PanelContainer.new()
	_story_panel.name = "Story"
	_story_panel.add_theme_stylebox_override(&"panel", UiStyle.console_box())
	_story_panel.custom_minimum_size = Vector2(620, 0)
	_story_panel.visible = false
	add_child(_story_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 6)
	_story_panel.add_child(box)
	_story_title = _diplo_label("", 18, UiStyle.TITLE)
	_story_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_story_title)
	var body := HBoxContainer.new()
	body.add_theme_constant_override(&"separation", 12)
	box.add_child(body)
	_story_portrait = TextureRect.new()
	_story_portrait.custom_minimum_size = Vector2(128, 128)
	_story_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_story_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_story_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_child(_story_portrait)
	var words := VBoxContainer.new()
	words.add_theme_constant_override(&"separation", 4)
	body.add_child(words)
	_story_speaker = _diplo_label("", 15, UiStyle.HOTKEY)
	words.add_child(_story_speaker)
	_story_text = _diplo_label("", 14, UiStyle.TEXT)
	_story_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_story_text.custom_minimum_size.x = 440
	words.add_child(_story_text)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	_story_next = _diplo_action_button("Далее", &"")
	_story_next.pressed.connect(_story_advance)
	row.add_child(_story_next)
	box.add_child(row)

	_tracker = PanelContainer.new()
	_tracker.name = "ChronicleTracker"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.04, 0.03, 0.78)
	style.border_color = Color(0.36, 0.28, 0.16)
	style.set_border_width_all(1)
	style.set_content_margin_all(6)
	_tracker.add_theme_stylebox_override(&"panel", style)
	_tracker.custom_minimum_size.x = 250
	add_child(_tracker)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 2)
	_tracker.add_child(col)
	var head := HBoxContainer.new()
	_tracker_title = _diplo_label("", 13, UiStyle.TITLE)
	_tracker_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_tracker_title)
	var journal := _diplo_action_button("?", &"")
	journal.tooltip_text = "Перечитать начало главы"
	journal.pressed.connect(func() -> void: show_story(_chronicle.get_title(), _chronicle.get_intro()))
	head.add_child(journal)
	col.add_child(head)
	_tracker_goals = VBoxContainer.new()
	_tracker_goals.add_theme_constant_override(&"separation", 0)
	col.add_child(_tracker_goals)


## Shows a scene: pages of [speaker, text]. The game keeps running. A scene
## asked for while another is open waits for it to close.
func show_story(title: String, lines: Array) -> void:
	if _story_panel == null or lines.is_empty():
		return
	if _story_panel.visible:
		_story_queue.append([title, lines])
		return
	_story_lines = lines
	_story_page = 0
	_story_title.text = title
	_show_story_page()
	_story_panel.visible = true


func _show_story_page() -> void:
	var line: Array = _story_lines[_story_page]
	_story_speaker.text = line[0]
	_story_text.text = line[1]
	_story_portrait.texture = Chronicle.portrait_of(line[0])
	_story_next.text = "Далее" if _story_page < _story_lines.size() - 1 else "Закрыть"
	_story_panel.reset_size()
	var view := get_viewport().get_visible_rect().size
	_story_panel.position = Vector2(view.x / 2.0 - _story_panel.size.x / 2.0, 70)


func _story_advance() -> void:
	_story_page += 1
	if _story_page >= _story_lines.size():
		_story_panel.visible = false
		if not _story_queue.is_empty():
			var next: Array = _story_queue.pop_front()
			show_story(next[0], next[1])
		return
	_show_story_page()


func is_story_open() -> bool:
	return _story_panel != null and _story_panel.visible


func get_story_text() -> String:
	return "%s: %s" % [_story_speaker.text, _story_text.text] if is_story_open() else ""


func advance_story() -> void:
	if is_story_open():
		_story_advance()


func _refresh_tracker() -> void:
	if _tracker == null or _chronicle == null:
		return
	_tracker_title.text = _chronicle.get_title()
	for c in _tracker_goals.get_children():
		c.queue_free()
	for g: Array in _chronicle.get_goals():
		var l := _diplo_label(("✔ " if g[1] else "• ") + g[0], 12, Color(0.55, 0.85, 0.45) if g[1] else UiStyle.TEXT)
		_tracker_goals.add_child(l)
	_tracker.visible = true   # after the last chapter it reads «Хроника завершена»
	_tracker.reset_size()


func get_tracker_lines() -> PackedStringArray:
	var out := PackedStringArray()
	if _chronicle == null:
		return out
	out.append(_chronicle.get_title())
	for g: Array in _chronicle.get_goals():
		out.append(("✔ " if g[1] else "• ") + g[0])
	return out


func _place_tracker() -> void:
	if _tracker == null or _hero_bar == null:
		return
	var y := _hero_bar.position.y + (_hero_bar.size.y + 6.0 if _hero_bar.get_child_count() > 0 else 0.0)
	_tracker.position = Vector2(6, y)


# --- Tutorial tip over the console --------------------------------------------------------

var _tutorial: Tutorial
var _tip_panel: PanelContainer
var _tip_title: Label
var _tip_text: Label
var _tip_button: Button
var _tip_done_left: float = 0.0


func bind_tutorial(tutorial: Tutorial) -> void:
	_tutorial = tutorial
	tutorial.changed.connect(_refresh_tip)
	_tip_panel = PanelContainer.new()
	_tip_panel.name = "TutorialTip"
	_tip_panel.add_theme_stylebox_override(&"panel", UiStyle.console_box())
	_tip_panel.custom_minimum_size = Vector2(430, 0)
	add_child(_tip_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 4)
	_tip_panel.add_child(box)
	var head := HBoxContainer.new()
	_tip_title = _diplo_label("", 13, UiStyle.TITLE)
	_tip_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_tip_title)
	_tip_button = _diplo_action_button("Пропустить обучение", &"")
	_tip_button.pressed.connect(_on_tip_button)
	head.add_child(_tip_button)
	box.add_child(head)
	_tip_text = _diplo_label("", 13, UiStyle.TEXT)
	_tip_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_text.custom_minimum_size.x = 410
	box.add_child(_tip_text)
	_refresh_tip()


func _refresh_tip() -> void:
	if _tip_panel == null:
		return
	var text := _tutorial.get_step_text()
	_tip_panel.visible = text != ""
	if text == "":
		return
	var finished := not _tutorial.is_active()
	_tip_title.text = "Обучение — готово" if finished else "Обучение · шаг %d из %d" % [_tutorial.step + 1, Tutorial.STEPS.size()]
	_tip_text.text = text
	_tip_button.text = "Закрыть" if finished else "Пропустить обучение"
	if finished:
		_tip_done_left = 10.0
	_tip_panel.reset_size()
	_place_tip()


func _place_tip() -> void:
	if _tip_panel == null or not _tip_panel.visible:
		return
	# bottom-left, above the «F1» hint: the middle of the screen (the town
	# the camera starts on) stays free
	_tip_panel.position = Vector2(8.0, _console.get_global_rect().position.y - _tip_panel.size.y - 30.0)
	_tip_panel.size.y = 0.0   # shrink to the wrapped text next frame


func _on_tip_button() -> void:
	if _tutorial.is_active():
		_tutorial.skip()
	else:
		_tip_panel.visible = false


func get_tip_text() -> String:
	return _tip_text.text if _tip_panel != null and _tip_panel.visible else ""


func _tick_tip(delta: float) -> void:
	if _tip_done_left > 0.0 and _tip_panel and _tip_panel.visible:
		_tip_done_left -= delta
		if _tip_done_left <= 0.0:
			_tip_panel.visible = false


# --- Idle workers button (F8) ------------------------------------------------------------

var _idle_selection: SelectionController
var _idle_button: Button


func bind_idle_workers(selection: SelectionController) -> void:
	_idle_selection = selection
	_idle_button = Button.new()
	_idle_button.name = "IdleWorkers"
	_idle_button.focus_mode = Control.FOCUS_NONE
	_idle_button.icon = load(ICON_DIR % "gather")
	_idle_button.expand_icon = true
	_idle_button.add_theme_constant_override(&"icon_max_width", 20)
	_idle_button.tooltip_text = "Свободные рабочие  [F8]\nЩелчок — выбрать следующего и показать его."
	UiStyle.style_button(_idle_button, 12)
	_idle_button.pressed.connect(func() -> void: _idle_selection.select_idle_worker())
	add_child(_idle_button)
	_refresh_idle_button()


func _refresh_idle_button() -> void:
	if _idle_button == null:
		return
	var n := _idle_selection.get_idle_workers().size()
	_idle_button.visible = n > 0
	_idle_button.text = "Без дела: %d  [F8]" % n
	_idle_button.reset_size()
	_idle_button.position = Vector2(126, _console.get_global_rect().position.y - _idle_button.size.y - 2)


func get_idle_button() -> Button:
	return _idle_button


# --- Controls window (F1) --------------------------------------------------------------

var _controls_panel: PanelContainer
var _controls_grid: GridContainer


func toggle_controls() -> void:
	if _controls_panel == null:
		_build_controls()
	_controls_panel.visible = not _controls_panel.visible
	if _controls_panel.visible:
		_fill_controls()


func is_controls_open() -> bool:
	return _controls_panel != null and _controls_panel.visible


## Every control of the game as [section, key, action] rows (mouse rows
## follow the chosen mouse scheme).
func get_controls() -> Array:
	var rows: Array = []
	var lmb := _left_click_orders
	rows.append(["Мышь", "ЛКМ", "выбрать; с выбранными юнитами — приказ" if lmb else "выбрать"])
	rows.append(["Мышь", "ПКМ", "снять выбор" if lmb else "приказ: идти, атаковать, добывать, строить"])
	rows.append(["Мышь", "Рамка ЛКМ", "выбрать группу"])
	rows.append(["Мышь", "Shift + клик", "добавить к выбору или убрать"])
	rows.append(["Мышь", "Двойной клик", "все такие же юниты на экране"])
	rows.append(["Мышь", "F2", "сменить схему мыши (ПКМ-приказ ↔ ЛКМ-приказ)"])
	rows.append(["Камера", "W A S D / стрелки", "двигать камеру"])
	rows.append(["Камера", "Колесо мыши", "приблизить / отдалить"])
	rows.append(["Камера", "Мини-карта", "ЛКМ — переместить камеру, ПКМ — приказ"])
	rows.append(["Отряды", "Ctrl + 1–9", "запомнить отряд"])
	rows.append(["Отряды", "1–9", "выбрать отряд; дважды — показать его"])
	for c in UNIT_COMMANDS:
		rows.append(["Приказы", c[2], c[3].to_lower()])
	rows.append(["Приказы", "Буквы на кнопках", "у каждой кнопки свой хоткей (в углу кнопки)"])
	rows.append(["Приказы", "Shift + приказ", "добавить в очередь: идти, потом атаковать, потом рубить…"])
	rows.append(["Приказы", "Esc", "назад / отмена / снять выбор"])
	rows.append(["Игра", "Пробел", "пауза"])
	rows.append(["Игра", "F3", "дипломатия"])
	rows.append(["Игра", "F10", "меню: сохранения, выход"])
	rows.append(["Игра", "F5 / F9", "быстрое сохранение / загрузка"])
	rows.append(["Игра", "F8", "выбрать свободного рабочего"])
	rows.append(["Игра", "Home", "к месту последней атаки"])
	rows.append(["Игра", "F1", "это окно"])
	return rows


func _build_controls() -> void:
	_controls_panel = PanelContainer.new()
	_controls_panel.name = "Controls"
	_controls_panel.add_theme_stylebox_override(&"panel", UiStyle.console_box())
	_controls_panel.custom_minimum_size = Vector2(560, 0)
	_controls_panel.visible = false
	add_child(_controls_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 8)
	_controls_panel.add_child(box)
	var title := _diplo_label("Управление", 18, UiStyle.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_controls_grid = GridContainer.new()
	_controls_grid.columns = 2
	_controls_grid.add_theme_constant_override(&"h_separation", 16)
	_controls_grid.add_theme_constant_override(&"v_separation", 2)
	box.add_child(_controls_grid)
	var close := _diplo_action_button("Закрыть  [F1 / Esc]", &"")
	close.pressed.connect(toggle_controls)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(close)
	box.add_child(row)


func _fill_controls() -> void:
	for child in _controls_grid.get_children():
		child.queue_free()
	var section := ""
	for r: Array in get_controls():
		if r[0] != section:
			section = r[0]
			var head := _diplo_label(section, 13, UiStyle.TITLE)
			_controls_grid.add_child(head)
			_controls_grid.add_child(Control.new())
		var key := _diplo_label(r[1], 12, UiStyle.HOTKEY)
		key.custom_minimum_size.x = 150
		_controls_grid.add_child(key)
		_controls_grid.add_child(_diplo_label(r[2], 12, UiStyle.TEXT))
	_controls_panel.reset_size()
	var view := get_viewport().get_visible_rect().size
	_controls_panel.position = Vector2(view.x / 2.0 - _controls_panel.size.x / 2.0, 50)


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


func _process(delta: float) -> void:
	if not get_tree().paused:
		game_time += delta
	_update_card_info()
	_place_tracker()
	_place_tip()
	_tick_tip(delta)
	_refresh_timer += delta
	if _refresh_timer >= INFO_REFRESH_INTERVAL:
		_refresh_timer = 0.0
		_refresh_info()
		_refresh_selection()
		_refresh_idle_button()
		_refresh_build_buttons()
		_refresh_era()
		_refresh_hero_bar()
		_refresh_diplomacy()
		_refresh_events()


func _refresh_info() -> void:
	var region := ""
	if _world and _camera:
		var r := _world.get_region_at(_camera.global_position)
		if r >= 0:
			region = Regions.NAMES[r] + "  ·  "
	_info_label.text = "%sx%d" % [region, roundi(_zoom_value)] + \
		("  ·  FPS %d" % Engine.get_frames_per_second() if show_fps else "")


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
	# Icons are 32x32 (2x art); shown at 22 px with smooth filtering so the
	# top bar keeps its height.
	tex.custom_minimum_size = Vector2(22, 22)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tex.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(tex)
	var amount := Label.new()
	amount.text = "0"
	amount.add_theme_color_override(&"font_color", UiStyle.TEXT)
	row.add_child(amount)
	box.set_meta(&"amount", amount)
	_resource_bar.add_child(box)
	return box


# --- Heroes (stage Э4) -------------------------------------------------------------------

func _build_hero_widgets() -> void:
	_learn_button = _card_button(load(ICON_DIR % "learn"), "O")
	_learn_button.pressed.connect(_open_learn)
	var mana := _make_bar_row(MANA_COLOR)
	_mana_row = mana[0]
	_mana_bar = mana[1]
	_mana_label = mana[2]
	var xp := _make_bar_row(XP_COLOR)
	_xp_row = xp[0]
	_xp_bar = xp[1]
	_xp_label = xp[2]
	_xp_bar.custom_minimum_size.y = 6
	_inventory_row = HBoxContainer.new()
	_inventory_row.add_theme_constant_override(&"separation", 3)
	_inventory_row.visible = false
	for i in Hero.INVENTORY_SIZE:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(30, 30)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UiStyle.style_button(b)
		var slot := i
		b.pressed.connect(func() -> void:
			if is_instance_valid(_inventory_hero):
				item_use_requested.emit(_inventory_hero, slot))
		_inventory_row.add_child(b)
		_inventory_buttons.append(b)
	_details.add_child(_inventory_row)
	_details.move_child(_inventory_row, _health_row.get_index() + 3)
	_hero_bar = VBoxContainer.new()
	_hero_bar.name = "HeroBar"
	_hero_bar.position = Vector2(6, 38)
	_hero_bar.add_theme_constant_override(&"separation", 4)
	add_child(_hero_bar)


## [row, bar, label] inserted under the health row.
func _make_bar_row(color: Color) -> Array:
	var row := HBoxContainer.new()
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(180, 8)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.max_value = 1.0
	bar.show_percentage = false
	UiStyle.style_bar(bar, color)
	var label := Label.new()
	label.add_theme_color_override(&"font_color", Color(0.85, 0.8, 0.7))
	label.add_theme_font_size_override(&"font_size", 11)
	row.add_child(bar)
	row.add_child(label)
	row.visible = false
	_details.add_child(row)
	_details.move_child(row, _health_row.get_index() + 1 + (1 if _mana_row != null else 0))
	return [row, bar, label]


func _show_hero_details(hero: Hero) -> void:
	_unit_name.text = "%s — %s" % [hero.get_display_name(), hero.get_title()]
	_stats_label.text = "Урон %d  ·  Броня %d  ·  %s" % [hero.get_attack_damage(), hero.get_armor(),
		hero.hero_data().attribute]
	if hero.skill_points > 0 and hero.team == Unit.PLAYER_TEAM:
		_stats_label.text += "  ·  очков навыков: %d" % hero.skill_points
	_mana_row.visible = true
	_mana_bar.value = hero.mana / maxf(hero.get_max_mana(), 1.0)
	_mana_label.text = "%d / %d" % [floori(hero.mana), hero.get_max_mana()]
	_xp_row.visible = true
	_xp_bar.value = hero.get_xp_ratio()
	_xp_label.text = "Опыт %s" % hero.get_xp_text()
	_inventory_hero = hero
	_inventory_row.visible = true
	for i in Hero.INVENTORY_SIZE:
		var item: ItemData = hero.inventory[i]
		var b := _inventory_buttons[i]
		b.icon = item.icon if item else null
		b.disabled = item == null or hero.team != Unit.PLAYER_TEAM
		b.tooltip_text = ("%s\n%s%s" % [item.display_name, item.description, "\nЩелчок — использовать" if item.is_consumable() else ""]
			if item else "Пустая ячейка")


## The hero whose abilities are on the card: the first own living hero of
## the selection (not when workers are selected: their card wins).
func _selected_hero() -> Hero:
	if _own_workers_selected():
		return null
	for u in _own_units():
		if u is Hero:
			return u
	return null


## Rebuilds the ability and learn buttons when the shown hero changes.
func _refresh_hero_card() -> void:
	var hero := _selected_hero()
	if hero != _card_hero:
		_card_hero = hero
		_learn_open = false
		_card.show_buttons({})
		for b in _ability_buttons + _learn_buttons:
			b.queue_free()
		_ability_buttons.clear()
		_learn_buttons.clear()
		if hero != null:
			for ability in hero.get_abilities():
				var cast := _card_button(ability.icon, ability.hotkey)
				cast.pressed.connect(_on_ability_pressed.bind(ability))
				_ability_buttons.append(cast)
				var learn := _card_button(ability.icon, ability.hotkey)
				learn.pressed.connect(func() -> void:
					if is_instance_valid(_card_hero):
						learn_requested.emit(_card_hero, ability))
				_learn_buttons.append(learn)
	if _learn_open and (_card_hero == null or _card_hero.skill_points <= 0):
		_learn_open = false


func _open_learn() -> void:
	if _card_hero != null and _card_hero.skill_points > 0:
		_learn_open = true
		_refresh_card()


func _on_ability_pressed(ability: AbilityData) -> void:
	if not is_instance_valid(_card_hero):
		return
	if ability.is_passive():
		show_message("%s действует постоянно" % ability.display_name)
	else:
		cast_requested.emit(_card_hero, ability)


func _update_hero_buttons() -> void:
	var hero := _card_hero
	_learn_button.disabled = hero.skill_points <= 0
	CommandCard.set_badge(_learn_button, str(hero.skill_points) if hero.skill_points > 0 else "")
	_learn_button.tooltip_text = "Изучить способности  [O]\nОчков навыков: %d" % hero.skill_points + (""
		if hero.skill_points > 0 else "\nНет очков навыков — герой получит очко с новым уровнем")
	var abilities := hero.get_abilities()
	for i in _ability_buttons.size():
		var ability := abilities[i]
		var lvl := hero.ability_level(ability)
		var b := _ability_buttons[i]
		b.disabled = lvl == 0
		CommandCard.set_badge(b, str(lvl) if lvl > 0 else "")
		var cd := hero.get_cooldown(ability)
		CommandCard.set_cooldown(b, cd / maxf(ability.cooldown, 0.01), cd)
		var low_mana := lvl > 0 and not ability.is_passive() and hero.mana < ability.get_mana_cost(lvl)
		b.self_modulate = Color(0.55, 0.65, 1.0) if low_mana else Color.WHITE
		b.tooltip_text = "%s%s\n%s" % [_title(ability.display_name, ability.hotkey),
			"  ·  уровень %d" % lvl if lvl > 0 else "", ability.describe(lvl)] + (
			"\nНе изучена — нажмите O" if lvl == 0 else "\nНе хватает маны" if low_mana else "")
		var learn := _learn_buttons[i]
		var error := hero.get_learn_error(ability)
		learn.disabled = error != ""
		CommandCard.set_badge(learn, "%d/%d" % [lvl, ability.max_level()])
		learn.tooltip_text = "Изучить: %s  [%s]\nуровень %d из %d\n%s" % [ability.display_name,
			ability.hotkey.to_upper(), lvl + 1, ability.max_level(), ability.describe(lvl + 1)] + (
			"" if error == "" else "\n" + error)


## The altar's revive buttons follow the list of fallen heroes.
func _refresh_revive_buttons() -> void:
	var fallen: Array[Hero] = []
	if _trainer != null and _trainer.can_revive():
		fallen = _trainer.get_fallen_heroes()
	if fallen == _revive_heroes and _trainer == _revive_altar:
		return
	_revive_altar = _trainer
	_card.show_buttons({})
	for b in _revive_buttons:
		b.queue_free()
	_revive_buttons.clear()
	_revive_heroes = fallen
	for hero in fallen:
		var b := _card_button(portrait_of(hero), hero.data.hotkey, false)
		var altar := _trainer
		b.pressed.connect(func() -> void: revive_requested.emit(altar, hero))
		_revive_buttons.append(b)


## Portraits of the player's heroes in the top-left corner.
func _refresh_hero_bar() -> void:
	if _world == null:
		return
	var heroes := _world.get_heroes(Unit.PLAYER_TEAM)
	while _hero_bar_buttons.size() < heroes.size():
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = HERO_ICON_SIZE
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		UiStyle.style_button(b)
		for k in 2:
			var bar := ProgressBar.new()
			bar.name = "Health" if k == 0 else "Mana"
			bar.max_value = 1.0
			bar.show_percentage = false
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
			bar.offset_left = 3
			bar.offset_right = -3
			bar.offset_top = -10 + k * 4
			bar.offset_bottom = -7 + k * 4
			UiStyle.style_bar(bar, UiStyle.health_color(1.0) if k == 0 else MANA_COLOR)
			b.add_child(bar)
		var level := Label.new()
		level.name = "Level"
		level.mouse_filter = Control.MOUSE_FILTER_IGNORE
		level.position = Vector2(3, 0)
		level.add_theme_font_size_override(&"font_size", 11)
		level.add_theme_color_override(&"font_color", Color(1.0, 0.9, 0.55))
		level.add_theme_color_override(&"font_outline_color", Color(0.05, 0.03, 0.02))
		level.add_theme_constant_override(&"outline_size", 4)
		b.add_child(level)
		var index := _hero_bar_buttons.size()
		b.gui_input.connect(func(event: InputEvent) -> void: _on_hero_icon_input(index, event))
		_hero_bar.add_child(b)
		_hero_bar_buttons.append(b)
	_hero_bar_heroes = heroes
	for i in _hero_bar_buttons.size():
		var b := _hero_bar_buttons[i]
		b.visible = i < heroes.size()
		if not b.visible:
			continue
		var hero := heroes[i]
		b.icon = portrait_of(hero)
		b.modulate = Color(0.45, 0.45, 0.45) if hero.is_dead else Color.WHITE
		(b.get_node(^"Level") as Label).text = str(hero.level)
		var hp := b.get_node(^"Health") as ProgressBar
		hp.value = 0.0 if hero.is_dead else float(hero.health) / hero.get_max_health()
		(hp.get_theme_stylebox(&"fill") as StyleBoxFlat).bg_color = UiStyle.health_color(hp.value)
		(b.get_node(^"Mana") as ProgressBar).value = 0.0 if hero.is_dead else hero.mana / maxf(hero.get_max_mana(), 1.0)
		b.tooltip_text = "%s — %s\n%s" % [hero.get_display_name(), hero.get_title(),
			"Пал — воскресите в алтаре" if hero.is_dead else "Щелчок — выбрать, двойной — показать"]


func _on_hero_icon_input(index: int, event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT or index >= _hero_bar_heroes.size():
		return
	var hero := _hero_bar_heroes[index]
	_hero_bar_buttons[index].accept_event()
	if hero.is_dead:
		show_message("%s пал — воскресите героя в алтаре" % hero.get_display_name())
		return
	var nodes: Array[Node2D] = [hero]
	select_requested.emit(nodes)
	if mb.double_click:
		hero_focus_requested.emit(hero)


func get_ability_button(index: int) -> Button:
	return _ability_buttons[index]


func get_learn_button(index: int) -> Button:
	return _learn_buttons[index]


func get_learn_open_button() -> Button:
	return _learn_button


func is_learn_open() -> bool:
	return _learn_open and not _learn_buttons.is_empty() and _card.is_showing(_learn_buttons[0])


func get_revive_button(index: int) -> Button:
	return _revive_buttons[index]


func get_revive_buttons() -> Array[Button]:
	return _revive_buttons


func get_hero_bar_button(index: int) -> Button:
	return _hero_bar_buttons[index] if index < _hero_bar_buttons.size() else null


func get_mana_text() -> String:
	return _mana_label.text if _mana_row.visible else ""


func get_xp_text() -> String:
	return _xp_label.text if _xp_row.visible else ""


# --- Diplomacy (milestone 7.3) ------------------------------------------------------------

## One stance button per faction in the top bar, and the window.
func bind_diplomacy(diplomacy: Diplomacy, rivals: Array) -> void:
	_diplomacy = diplomacy
	_rivals = rivals
	_rival = rivals[0]
	var bar := _resource_bar.get_parent()
	for i in rivals.size():
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.flat = true
		b.add_theme_font_size_override(&"font_size", 12)
		b.tooltip_text = "Дипломатия: %s  [F3]\nПодарки, перемирие, союз, война" % (rivals[i] as AIController).profile.faction_name
		var index := i
		b.pressed.connect(func() -> void: show_diplomacy_for(index))
		bar.add_child(b)
		bar.move_child(b, _era_label.get_index() + 1 + i)
		_diplo_buttons.append(b)
	_diplo_button = _diplo_buttons[0]
	if rivals.size() > 1:
		bar.get_node(^"Title").visible = false   # room for one stance button per faction
	_build_diplomacy_panel()
	diplomacy.stance_changed.connect(func(_t: int, _s: Diplomacy.Stance) -> void: _refresh_diplomacy())
	diplomacy.offer_changed.connect(func(_t: int) -> void: _refresh_diplomacy())
	_refresh_diplomacy()


func _build_diplomacy_panel() -> void:
	_diplo_panel = PanelContainer.new()
	_diplo_panel.name = "DiplomacyPanel"
	_diplo_panel.add_theme_stylebox_override(&"panel", UiStyle.console_box())
	_diplo_panel.custom_minimum_size = Vector2(440, 0)
	_diplo_panel.position = Vector2(get_viewport().get_visible_rect().size.x / 2.0 - 220.0, 40)
	_diplo_panel.visible = false
	add_child(_diplo_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 6)
	_diplo_panel.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var title := _diplo_label("Дипломатия — %s" % _rival.profile.faction_name, 16, UiStyle.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_diplo_widgets[&"title"] = title
	var close := _diplo_action_button("Закрыть  [F3]", &"")
	close.pressed.connect(toggle_diplomacy)
	head.add_child(close)
	_diplo_widgets[&"stance"] = _diplo_label("", 15, Color.WHITE)
	box.add_child(_diplo_widgets[&"stance"])
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(410, 10)
	bar.min_value = -100.0
	bar.max_value = 100.0
	bar.show_percentage = false
	UiStyle.style_bar(bar, Color(0.8, 0.7, 0.4))
	box.add_child(bar)
	_diplo_widgets[&"bar"] = bar
	_diplo_widgets[&"relation"] = _diplo_label("", 12, UiStyle.TEXT)
	box.add_child(_diplo_widgets[&"relation"])
	var hint := _diplo_label("", 12, Color(0.8, 0.75, 0.6))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 410
	_diplo_widgets[&"hint"] = hint
	box.add_child(hint)
	_diplo_widgets[&"log"] = _diplo_label("", 11, Color(0.7, 0.66, 0.56))
	box.add_child(_diplo_widgets[&"log"])
	var offer := HBoxContainer.new()
	offer.add_child(_diplo_label("", 13, Color(1.0, 0.85, 0.45)))
	for action: StringName in [&"accept", &"decline"]:
		var b := _diplo_action_button("Принять" if action == &"accept" else "Отклонить", action)
		offer.add_child(b)
		_diplo_widgets[action] = b
	box.add_child(offer)
	_diplo_widgets[&"offer"] = offer
	var row := HBoxContainer.new()
	for action: StringName in [&"gift_gold", &"gift_wood"]:
		var b := _diplo_action_button("Подарить %d %s" % [GIFT_AMOUNT, "золота" if action == &"gift_gold" else "дерева"], action)
		row.add_child(b)
		_diplo_widgets[action] = b
	box.add_child(row)
	var treaty := HBoxContainer.new()
	var names := {&"truce": "Предложить перемирие", &"alliance": "Предложить союз", &"break": "Разорвать союз", &"war": "Объявить войну"}
	for action: StringName in [&"truce", &"alliance", &"break", &"war"]:
		var b := _diplo_action_button(names[action], action)
		treaty.add_child(b)
		_diplo_widgets[action] = b
	box.add_child(treaty)


func _diplo_label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	return l


func _diplo_action_button(text: String, action: StringName) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override(&"font_size", 12)
	UiStyle.style_button(b)
	if action != &"":
		b.pressed.connect(func() -> void:
			diplomacy_requested.emit(action, _rival.profile.team)
			_refresh_diplomacy())
	return b


## Opens the window on faction `index` (a second click on it closes).
func show_diplomacy_for(index: int) -> void:
	if is_diplomacy_open() and _rival == _rivals[index]:
		toggle_diplomacy()
		return
	_rival = _rivals[index]
	if not is_diplomacy_open():
		_diplo_panel.visible = true
	_refresh_diplomacy()


func toggle_diplomacy() -> void:
	if _diplo_panel == null:
		return
	_diplo_panel.visible = not _diplo_panel.visible
	_refresh_diplomacy()


func is_diplomacy_open() -> bool:
	return _diplo_panel != null and _diplo_panel.visible


func get_diplomacy_button() -> Button:
	return _diplo_button


func get_diplomacy_buttons() -> Array[Button]:
	return _diplo_buttons


## The faction shown in the window.
func get_diplomacy_rival() -> AIController:
	return _rival


## The window's button for `action` (tests).
func get_diplomacy_action(action: StringName) -> Button:
	return _diplo_widgets.get(action)


func get_diplomacy_text() -> String:
	if _diplo_panel == null:
		return ""
	return "%s | %s | %s" % [(_diplo_widgets[&"stance"] as Label).text, (_diplo_widgets[&"relation"] as Label).text,
		(_diplo_widgets[&"hint"] as Label).text]


func _refresh_diplomacy() -> void:
	if _diplomacy == null or not is_instance_valid(_rival):
		return
	for i in _rivals.size():
		var ai: AIController = _rivals[i]
		if not is_instance_valid(ai):
			continue
		var st := _diplomacy.get_stance(Unit.PLAYER_TEAM, ai.profile.team)
		var c: Color = Diplomacy.STANCE_COLORS[st]
		_diplo_buttons[i].text = "%s: %s" % [ai.profile.faction_name, "пал" if ai.defeated else Diplomacy.STANCE_NAMES[st]]
		_diplo_buttons[i].add_theme_color_override(&"font_color", c if not ai.defeated else Color(0.6, 0.6, 0.6))
		_diplo_buttons[i].add_theme_color_override(&"font_hover_color", c.lightened(0.3))
	var team := _rival.profile.team
	var stance := _diplomacy.get_stance(Unit.PLAYER_TEAM, team)
	var value := _diplomacy.get_relation(team)
	var color: Color = Diplomacy.STANCE_COLORS[stance]
	if not is_diplomacy_open():
		return
	(_diplo_widgets[&"title"] as Label).text = "Дипломатия — %s" % _rival.profile.faction_name
	var p := _rival.profile
	var stance_label := _diplo_widgets[&"stance"] as Label
	stance_label.text = "Состояние: %s" % Diplomacy.STANCE_NAMES[stance]
	stance_label.add_theme_color_override(&"font_color", color)
	var bar := _diplo_widgets[&"bar"] as ProgressBar
	bar.value = value
	(bar.get_theme_stylebox(&"fill") as StyleBoxFlat).bg_color = Color(0.9, 0.35, 0.3).lerp(Color(0.45, 0.8, 0.4), (value + 100.0) / 200.0)
	(_diplo_widgets[&"relation"] as Label).text = "Отношения: %+d (%s)  ·  ваша армия %d, их %d" % [roundi(value),
		Diplomacy.mood(value), roundi(_rival.army_strength(Unit.PLAYER_TEAM)), roundi(_rival.army_strength(team))]
	var hint := ""
	match stance:
		Diplomacy.Stance.WAR:
			hint = "Они нападают волнами. Перемирие примут при отношениях от %d. Отношения поднимают подарки и помощь против монстров у их города; разбитая волна тоже склоняет их к миру." % roundi(p.truce_relation)
		Diplomacy.Stance.TRUCE:
			hint = "Мир: каждую минуту отношения растут. Ниже %d — война. Союз — от %d и после %d с перемирия (прошло %d с)." % [
				roundi(p.war_relation), roundi(p.alliance_relation), roundi(p.alliance_min_truce), roundi(_diplomacy.time_in_stance(team))]
		Diplomacy.Stance.ALLIANCE:
			hint = "Союз: общий обзор, они защищают ваш город. Ниже %d союз распадётся." % roundi(p.break_alliance_relation)
	(_diplo_widgets[&"hint"] as Label).text = hint
	var lines: PackedStringArray = []
	for entry: Array in _diplomacy.get_log(team):
		lines.append("%+d  %s" % [roundi(entry[1]), entry[0]])
	(_diplo_widgets[&"log"] as Label).text = "\n".join(lines) if not lines.is_empty() else "Пока ничего не произошло"
	var offer := _diplomacy.get_offer(team)
	var offer_row := _diplo_widgets[&"offer"] as HBoxContainer
	offer_row.visible = offer != &""
	(offer_row.get_child(0) as Label).text = "Они предлагают перемирие" if offer == &"truce" else "Они предлагают союз"
	(_diplo_widgets[&"truce"] as Button).visible = stance == Diplomacy.Stance.WAR
	(_diplo_widgets[&"alliance"] as Button).visible = stance == Diplomacy.Stance.TRUCE
	(_diplo_widgets[&"break"] as Button).visible = stance == Diplomacy.Stance.ALLIANCE
	(_diplo_widgets[&"war"] as Button).visible = stance != Diplomacy.Stance.WAR


# --- World events (milestone 7.4) -----------------------------------------------------------

## Event list in the top-right corner, the question window, minimap marks.
func bind_events(events: WorldEvents) -> void:
	_events = events
	minimap.bind_events(events)
	_event_list = VBoxContainer.new()
	_event_list.name = "EventList"
	_event_list.add_theme_constant_override(&"separation", 2)
	_event_list.anchor_left = 1.0
	_event_list.anchor_right = 1.0
	_event_list.offset_left = -300.0
	_event_list.offset_right = -6.0
	_event_list.offset_top = 66.0   # below the toast line
	_event_list.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(_event_list)
	_build_choice_panel()
	events.choice_requested.connect(_show_choice)
	events.event_started.connect(func(_e: Dictionary) -> void: _refresh_events())
	events.event_ended.connect(func(e: Dictionary) -> void:
		if e == _choice_event:
			_choice_panel.visible = false
			_choice_event = {}
		_refresh_events())


func _build_choice_panel() -> void:
	_choice_panel = PanelContainer.new()
	_choice_panel.name = "EventChoice"
	_choice_panel.add_theme_stylebox_override(&"panel", UiStyle.console_box())
	_choice_panel.custom_minimum_size = Vector2(420, 0)
	_choice_panel.position = Vector2(get_viewport().get_visible_rect().size.x / 2.0 - 210.0, 150)
	_choice_panel.visible = false
	add_child(_choice_panel)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.add_theme_constant_override(&"separation", 8)
	_choice_panel.add_child(box)
	var title := _diplo_label("", 16, Color(0.6, 0.78, 1.0))
	title.name = "Title"
	box.add_child(title)
	var text := _diplo_label("", 13, UiStyle.TEXT)
	text.name = "Text"
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = 400
	box.add_child(text)
	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for accept in [true, false]:
		var b := _diplo_action_button("", &"")
		b.name = "Accept" if accept else "Decline"
		b.pressed.connect(func() -> void: _answer_choice(accept))
		row.add_child(b)
	box.add_child(row)


func _show_choice(ev: Dictionary) -> void:
	_choice_event = ev
	(_choice_panel.get_node(^"Box/Title") as Label).text = ev["title"]
	(_choice_panel.get_node(^"Box/Text") as Label).text = ev["text"]
	(_choice_panel.get_node(^"Box/Buttons/Accept") as Button).text = ev.get("accept", "Да")
	(_choice_panel.get_node(^"Box/Buttons/Decline") as Button).text = ev.get("decline", "Нет")
	_choice_panel.visible = true


func _answer_choice(accept: bool) -> void:
	if _choice_event.is_empty():
		return
	var ev := _choice_event
	_choice_event = {}
	_choice_panel.visible = false
	event_answered.emit(ev, accept)


func is_choice_open() -> bool:
	return _choice_panel != null and _choice_panel.visible


func get_choice_button(accept: bool) -> Button:
	return _choice_panel.get_node(^"Box/Buttons/Accept" if accept else ^"Box/Buttons/Decline")


## One line per running event: title, what happens, time left.
func _refresh_events() -> void:
	if _events == null:
		return
	var list := _events.active
	while _event_buttons.size() < list.size():
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		b.add_theme_font_size_override(&"font_size", 13)
		UiStyle.style_button(b)
		var index := _event_buttons.size()
		b.pressed.connect(func() -> void:
			if index < _events.active.size() and _events.active[index]["cell"] != Vector2i(-1, -1):
				event_focus_requested.emit(_events.active[index]["cell"]))
		_event_list.add_child(b)
		_event_buttons.append(b)
	for i in _event_buttons.size():
		var b := _event_buttons[i]
		b.visible = i < list.size()
		if not b.visible:
			continue
		var ev := list[i]
		var t: float = ev["time"]
		var when := "" if is_inf(t) else "  %d:%02d" % [int(t) / 60, int(t) % 60]
		var phase: String = {&"warning": "скоро", &"attack": "идёт", &"storm": "идёт", &"choice": "ждёт ответа"}.get(ev["phase"], "")
		b.text = "%s%s%s" % [ev["title"], " — " + phase if phase != "" else "", when]
		b.add_theme_color_override(&"font_color", WorldEvents.KIND_COLORS[ev["kind"]])
		b.tooltip_text = ev["text"] + "\nЩелчок — показать место"


func get_event_lines() -> PackedStringArray:
	var lines: PackedStringArray = []
	for b in _event_buttons:
		if b.visible:
			lines.append(b.text)
	return lines


# --- End of the game ------------------------------------------------------------------------

var _end_panel: PanelContainer


## Victory or defeat: title, reason, statistics and what to do next.
func show_end_screen(victory: bool, reason: String, summary: Array) -> void:
	if _end_panel != null:
		_end_panel.queue_free()
	_end_panel = PanelContainer.new()
	_end_panel.name = "EndScreen"
	_end_panel.add_theme_stylebox_override(&"panel", UiStyle.console_box())
	_end_panel.custom_minimum_size = Vector2(460, 0)
	var view := get_viewport().get_visible_rect().size
	_end_panel.position = Vector2(view.x / 2.0 - 230.0, 90)
	add_child(_end_panel)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.add_theme_constant_override(&"separation", 8)
	_end_panel.add_child(box)
	var title := _diplo_label("ПОБЕДА" if victory else "ПОРАЖЕНИЕ", 30,
		Color(1.0, 0.85, 0.4) if victory else Color(0.95, 0.4, 0.32))
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var why := _diplo_label(reason, 14, UiStyle.TEXT)
	why.name = "Reason"
	why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	why.custom_minimum_size.x = 440
	box.add_child(why)
	var grid := GridContainer.new()
	grid.name = "Stats"
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 24)
	for line: Array in summary:
		grid.add_child(_diplo_label(line[0], 13, Color(0.75, 0.7, 0.6)))
		grid.add_child(_diplo_label(line[1], 13, UiStyle.TEXT))
	box.add_child(grid)
	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var keep := _diplo_action_button("Смотреть дальше", &"")
	keep.name = "Continue"
	keep.pressed.connect(func() -> void:
		_end_panel.visible = false
		end_screen_closed.emit())
	row.add_child(keep)
	var again := _diplo_action_button("Новая игра", &"")
	again.name = "Restart"
	again.pressed.connect(func() -> void:
		get_tree().paused = false
		get_tree().reload_current_scene())
	row.add_child(again)
	var leave := _diplo_action_button("Выйти", &"")
	leave.name = "Quit"
	leave.pressed.connect(func() -> void: get_tree().quit())
	row.add_child(leave)
	box.add_child(row)


func is_end_screen_open() -> bool:
	return _end_panel != null and _end_panel.visible


func get_end_title() -> String:
	return (_end_panel.get_node(^"Box/Title") as Label).text if _end_panel else ""


func get_end_button(name: String) -> Button:
	return _end_panel.get_node("Box/Buttons/" + name) if _end_panel else null


# --- Game menu: save and load (GDD 16) ----------------------------------------------------

var _menu_panel: PanelContainer
var _menu_rows: Dictionary = {}   # slot -> [Label, save Button, load Button]


func toggle_menu() -> void:
	if _menu_panel == null:
		_build_menu()
	_menu_panel.visible = not _menu_panel.visible
	if _menu_panel.visible:
		refresh_menu()


func is_menu_open() -> bool:
	return _menu_panel != null and _menu_panel.visible


func _build_menu() -> void:
	_menu_panel = PanelContainer.new()
	_menu_panel.name = "GameMenu"
	_menu_panel.add_theme_stylebox_override(&"panel", UiStyle.console_box())
	_menu_panel.custom_minimum_size = Vector2(520, 0)
	_menu_panel.position = Vector2(get_viewport().get_visible_rect().size.x / 2.0 - 260.0, 80)
	_menu_panel.visible = false
	add_child(_menu_panel)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.add_theme_constant_override(&"separation", 8)
	_menu_panel.add_child(box)
	var title := _diplo_label("Меню", 18, UiStyle.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var names := {"slot_1": "Слот 1", "slot_2": "Слот 2", "slot_3": "Слот 3", "quick": "Быстрое (F5 / F9)"}
	for slot in SaveGame.SLOTS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 8)
		var name_label := _diplo_label(names[slot], 13, Color(0.9, 0.8, 0.55))
		name_label.custom_minimum_size.x = 130
		row.add_child(name_label)
		var info := _diplo_label("", 12, Color(0.75, 0.7, 0.6))
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var save := _diplo_action_button("Сохранить", &"")
		save.pressed.connect(func() -> void:
			save_requested.emit(slot)
			refresh_menu())
		row.add_child(save)
		var load_button := _diplo_action_button("Загрузить", &"")
		load_button.pressed.connect(func() -> void: load_requested.emit(slot))
		row.add_child(load_button)
		box.add_child(row)
		_menu_rows[slot] = [info, save, load_button]
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	var resume := _diplo_action_button("Вернуться в игру  [Esc]", &"")
	resume.pressed.connect(toggle_menu)
	bottom.add_child(resume)
	var controls := _diplo_action_button("Управление  [F1]", &"")
	controls.pressed.connect(func() -> void:
		toggle_menu()
		toggle_controls())
	bottom.add_child(controls)
	var restart := _diplo_action_button("Новая игра", &"")
	restart.pressed.connect(func() -> void:
		get_tree().paused = false
		get_tree().reload_current_scene())
	bottom.add_child(restart)
	var to_menu := _diplo_action_button("Главное меню", &"")
	to_menu.pressed.connect(func() -> void:
		get_tree().paused = false
		get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn"))
	bottom.add_child(to_menu)
	var leave := _diplo_action_button("Выйти", &"")
	leave.pressed.connect(func() -> void: get_tree().quit())
	bottom.add_child(leave)
	box.add_child(bottom)


## Slot lines: time, era and date of a save, or why it cannot be loaded.
func refresh_menu() -> void:
	for slot: String in _menu_rows:
		var r := SaveGame.read_slot(slot)
		var row: Array = _menu_rows[slot]
		(row[0] as Label).text = SaveGame.describe_slot(slot)
		(row[2] as Button).disabled = not r["ok"]


func get_menu_row(slot: String) -> Array:
	if _menu_panel == null:
		_build_menu()
	return _menu_rows.get(slot, [])


func get_shop_button(index: int) -> Button:
	return _shop_buttons[index]


func get_inventory_button(slot: int) -> Button:
	return _inventory_buttons[slot]


func is_inventory_visible() -> bool:
	return _inventory_row.visible
