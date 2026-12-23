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
var _back_button: Button
var _cancel_button: Button            # cancels research or the last queued unit
var _cancel_build_button: Button
# Centre panel.
var _queue_buttons: Array[Button] = []
var _group_buttons: Array[Button] = []
var _group_units: Array[Node2D] = []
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
	_build_card_buttons()
	_build_centre_buttons()
	_refresh_info()
	_refresh_selection()


## Card buttons that are not on the card live outside the tree: free them.
func _exit_tree() -> void:
	var pool: Array[Button] = [_back_button, _cancel_button, _cancel_build_button]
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
func _card_button(icon: Texture2D, key: String) -> Button:
	var button := CommandCard.make_button(icon, key)
	button.pressed.connect(_refresh_selection, CONNECT_DEFERRED)
	return button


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
func set_target_mode(mode: StringName) -> void:
	var texts := {
		&"attack_move": "Атака с движением: щёлкните по земле или врагу",
		&"move": "Идти: щёлкните по земле",
		&"gather": "Добывать: щёлкните по шахте или дереву",
	}
	if texts.has(mode):
		if _toast_tween:
			_toast_tween.kill()
		_toast.text = texts[mode] + "  ·  Esc — отмена"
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
		button.disabled = not affordable and not button.button_pressed
		button.tooltip_text = "%s\n%s  ·  %.0f с\n%s" % [_title(data.display_name, data.hotkey),
			_format_cost(data.cost), data.build_time, data.description] + ("" if affordable else
			"\nНе хватает: %s" % _ledger.describe_shortfall(data.cost))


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
			for b in _train_buttons:
				layout[slot] = b
				slot += 1
			if slot > 0:
				slot = CommandCard.COLUMNS
			for i in _research_buttons.size():
				if slot >= LAST_SLOT:
					break
				if _research_shown(_research_techs[i]):
					layout[slot] = _research_buttons[i]
					slot += 1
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
	for c in UNIT_COMMANDS:
		var id: StringName = c[0]
		var needs_soldiers := id == &"hold" or id == &"attack_move"
		var needs_workers := id == &"gather" or id == &"return" or id == &"build"
		if (needs_soldiers and not soldiers) or (needs_workers and not workers):
			continue
		layout[c[5]] = _orders[id]
	return layout


func _refresh_card() -> void:
	if _card == null:
		return
	_refresh_trainer()
	_card.show_buttons(_card_layout())
	if _own_workers_selected():
		var carrying := _own_units().any(func(u: Unit) -> bool: return u is Worker and (u as Worker).carried_amount > 0)
		_orders[&"return"].disabled = not carrying
	if _trainer != null:
		_refresh_production_buttons()


func _on_cancel_pressed() -> void:
	if not is_instance_valid(_trainer):
		return
	if _trainer.research != null:
		cancel_research_requested.emit(_trainer)
	elif not _trainer.queue.is_empty():
		cancel_training_requested.emit(_trainer, _trainer.queue.size() - 1)


## The selected own building trains or researches: rebuild its buttons.
func _refresh_trainer() -> void:
	var trainer: Building = null
	var b := _own_building()
	if b != null and b.is_constructed and (b.can_train() or b.can_research()):
		trainer = b
	if trainer == _trainer:
		return
	_trainer = trainer
	_card.show_buttons({})   # the old buttons leave the card before they are freed
	for button in _train_buttons + _research_buttons:
		button.queue_free()
	_train_buttons.clear()
	_research_buttons.clear()
	_research_techs.clear()
	if _trainer == null:
		return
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
	var can_cancel := _trainer.research != null or not _trainer.queue.is_empty()
	_cancel_button.disabled = not can_cancel
	_cancel_button.tooltip_text = "Отмена  [Esc]\n" + ("Отменить исследование (ресурсы вернутся)" if _trainer.research != null
		else "Отменить последний юнит в очереди (ресурсы вернутся)")


# --- Centre panel -----------------------------------------------------------------------

func _refresh_selection() -> void:
	_selection = _selection.filter(func(n: Node2D) -> bool:
		return is_instance_valid(n) and not n.is_queued_for_deletion() and not (n is Unit and (n as Unit).is_dead))
	if _build_open and not _own_workers_selected():
		_build_open = false
	_refresh_card()
	if _selection.is_empty():
		_portrait_slot.visible = false
		_details.visible = false
		_group_grid.visible = false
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
		if unit is Worker:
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
	_hint_label.text = ("ЛКМ — выбрать / приказ  ·  ПКМ — снять выбор" if left_click_orders else
		"ЛКМ — выбрать  ·  ПКМ — приказ") + \
		"  ·  рамка — группа  ·  буквы на кнопках — горячие клавиши  ·  Ctrl+1–9 — отряды  ·  Пробел — пауза  ·  F2 — схема мыши"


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
	_refresh_timer += delta
	if _refresh_timer >= INFO_REFRESH_INTERVAL:
		_refresh_timer = 0.0
		_refresh_info()
		_refresh_selection()
		_refresh_build_buttons()
		_refresh_era()


func _refresh_info() -> void:
	var region := ""
	if _world and _camera:
		var r := _world.get_region_at(_camera.global_position)
		if r >= 0:
			region = Regions.NAMES[r] + "   ·   "
	_info_label.text = "%sМасштаб x%d   ·   FPS %d" % [region, roundi(_zoom_value), Engine.get_frames_per_second()]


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
	amount.add_theme_color_override(&"font_color", UiStyle.TEXT)
	row.add_child(amount)
	box.set_meta(&"amount", amount)
	_resource_bar.add_child(box)
	return box
