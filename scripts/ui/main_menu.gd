class_name MainMenu
extends Control
## The title screen: new game (difficulty, number of rivals), continue (the
## newest save), load (slots), settings (fullscreen, master / music / effects
## volume, mouse scheme), quit. Settings are read from and written to user://settings.cfg.
## Esc goes back from a page to the main list.

const GAME_SCENE := "res://scenes/main/main.tscn"
const BACKGROUND := preload("res://assets/ui/menu_background.png")
const VERSION_TEXT := "Ashen Crowns · прототип · Godot 4.7"

var _pages: Dictionary = {}          # name -> Control
var _buttons: Dictionary = {}        # name -> Button
var _difficulty_buttons: Dictionary = {}   # StringName -> Button
var _story_buttons: Dictionary = {}   # bool -> Button
var _tutorial_buttons: Dictionary = {}   # bool -> Button
var _rival_buttons: Dictionary = {}        # int -> Button
var _load_rows: Dictionary = {}            # slot -> [Label, Button]
var _volume_slider: HSlider
var _volume_label: Label
var _music_slider: HSlider
var _music_label: Label
var _sfx_slider: HSlider
var _sfx_label: Label
var _fullscreen_box: CheckBox
var _mouse_buttons: Array[Button] = []
var _message: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if not GameSettings.loaded:
		GameSettings.load_file()
	GameSettings.apply_system()
	AudioManager.music(&"menu")
	var bg := TextureRect.new()
	bg.texture = BACKGROUND
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(bg)
	var title := _label("ASHEN CROWNS", 52, Color(1.0, 0.86, 0.45))
	title.add_theme_color_override(&"font_outline_color", Color(0.12, 0.05, 0.03))
	title.add_theme_constant_override(&"outline_size", 10)
	title.position = Vector2(get_viewport_rect().size.x - 560, 70)
	title.size = Vector2(500, 70)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)
	var subtitle := _label("Пепельные короны Астериона", 18, Color(0.92, 0.78, 0.6))
	subtitle.add_theme_color_override(&"font_outline_color", Color(0.1, 0.05, 0.03))
	subtitle.add_theme_constant_override(&"outline_size", 6)
	subtitle.position = Vector2(get_viewport_rect().size.x - 560, 138)
	subtitle.size = Vector2(500, 30)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(subtitle)
	var holder := PanelContainer.new()
	holder.name = "Panel"
	holder.add_theme_stylebox_override(&"panel", UiStyle.console_box())
	holder.custom_minimum_size = Vector2(380, 0)
	holder.position = Vector2(get_viewport_rect().size.x - 500, 200)
	add_child(holder)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", 8)
	holder.add_child(stack)
	_build_main(stack)
	_build_new_game(stack)
	_build_load(stack)
	_build_settings(stack)
	_message = _label("", 13, Color(1.0, 0.6, 0.45))
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size.x = 360
	stack.add_child(_message)
	var version := _label(VERSION_TEXT, 11, Color(0.7, 0.62, 0.55))
	version.position = Vector2(12, get_viewport_rect().size.y - 24)
	add_child(version)
	show_page(&"main")


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	return l


func _button(text: String, page: VBoxContainer, id: StringName) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(340, 40)
	b.add_theme_font_size_override(&"font_size", 17)
	UiStyle.style_button(b)
	b.pressed.connect(_click_sound)
	page.add_child(b)
	_buttons[id] = b
	return b


func _click_sound() -> void:
	AudioManager.ui(&"ui_click")


func _page(stack: VBoxContainer, name: StringName, heading: String) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = String(name)
	page.add_theme_constant_override(&"separation", 8)
	if heading != "":
		var h := _label(heading, 20, UiStyle.TEXT)
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		page.add_child(h)
	stack.add_child(page)
	_pages[name] = page
	return page


func _build_main(stack: VBoxContainer) -> void:
	var page := _page(stack, &"main", "")
	_button("Новая игра", page, &"new").pressed.connect(func() -> void: show_page(&"new_game"))
	_button("Продолжить", page, &"continue").pressed.connect(continue_game)
	_button("Загрузить", page, &"load").pressed.connect(func() -> void: show_page(&"load"))
	_button("Настройки", page, &"settings").pressed.connect(func() -> void: show_page(&"settings"))
	_button("Выход", page, &"quit").pressed.connect(func() -> void: get_tree().quit())


func _build_new_game(stack: VBoxContainer) -> void:
	var page := _page(stack, &"new_game", "Новая игра")
	page.add_child(_label("Сложность", 14, Color(0.9, 0.8, 0.55)))
	var row := HBoxContainer.new()
	for id: StringName in GameSettings.DIFFICULTIES:
		var b := _toggle(GameSettings.DIFFICULTIES[id]["name"], row)
		b.pressed.connect(func() -> void:
			GameSettings.difficulty = id
			_refresh_new_game())
		_difficulty_buttons[id] = b
	page.add_child(row)
	var hint := _label("", 12, Color(0.75, 0.7, 0.6))
	hint.name = "DifficultyHint"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 340
	page.add_child(hint)
	page.add_child(_label("Соперники", 14, Color(0.9, 0.8, 0.55)))
	var rrow := HBoxContainer.new()
	for n in [1, 2]:
		var b := _toggle("Каменный союз" if n == 1 else "+ Пепельный орден", rrow)
		b.pressed.connect(func() -> void:
			GameSettings.rivals = n
			_refresh_new_game())
		_rival_buttons[n] = b
	page.add_child(rrow)
	page.add_child(_label("Сюжет", 14, Color(0.9, 0.8, 0.55)))
	var srow := HBoxContainer.new()
	for on in [true, false]:
		var b := _toggle("Хроника пепельных корон" if on else "Свободная игра", srow)
		b.pressed.connect(_set_story.bind(on))
		_story_buttons[on] = b
	page.add_child(srow)
	var trow := HBoxContainer.new()
	for on in [true, false]:
		var b := _toggle("С обучением" if on else "Без обучения", trow)
		b.pressed.connect(_set_tutorial.bind(on))
		_tutorial_buttons[on] = b
	page.add_child(trow)
	_button("Начать", page, &"start").pressed.connect(start_game)
	_button("Назад  [Esc]", page, &"back_new").pressed.connect(func() -> void: show_page(&"main"))


func _toggle(text: String, row: HBoxContainer) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(110, 32)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override(&"font_size", 13)
	UiStyle.style_button(b)
	b.pressed.connect(_click_sound)
	row.add_child(b)
	return b


func _build_load(stack: VBoxContainer) -> void:
	var page := _page(stack, &"load", "Загрузить игру")
	var names := {"slot_1": "Слот 1", "slot_2": "Слот 2", "slot_3": "Слот 3", "quick": "Быстрое"}
	for slot in SaveGame.SLOTS:
		var row := HBoxContainer.new()
		var name_label := _label(names[slot], 13, Color(0.9, 0.8, 0.55))
		name_label.custom_minimum_size.x = 80
		row.add_child(name_label)
		var info := _label("", 12, Color(0.75, 0.7, 0.6))
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var b := Button.new()
		b.text = "Загрузить"
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override(&"font_size", 12)
		UiStyle.style_button(b)
		b.pressed.connect(_click_sound)
		b.pressed.connect(func() -> void: load_game(slot))
		row.add_child(b)
		page.add_child(row)
		_load_rows[slot] = [info, b]
	_button("Назад  [Esc]", page, &"back_load").pressed.connect(func() -> void: show_page(&"main"))


func _build_settings(stack: VBoxContainer) -> void:
	var page := _page(stack, &"settings", "Настройки")
	_fullscreen_box = CheckBox.new()
	_fullscreen_box.text = "Полноэкранный режим"
	_fullscreen_box.focus_mode = Control.FOCUS_NONE
	_fullscreen_box.add_theme_color_override(&"font_color", UiStyle.TEXT)
	_fullscreen_box.toggled.connect(func(on: bool) -> void:
		GameSettings.fullscreen = on
		_settings_changed())
	page.add_child(_fullscreen_box)
	_volume_slider = _slider_row(page, "Громкость")
	_volume_label = _volume_slider.get_parent().get_child(2)
	_volume_slider.value_changed.connect(_on_volume_changed)
	_music_slider = _slider_row(page, "Музыка")
	_music_label = _music_slider.get_parent().get_child(2)
	_music_slider.value_changed.connect(_on_music_changed)
	_sfx_slider = _slider_row(page, "Эффекты")
	_sfx_label = _sfx_slider.get_parent().get_child(2)
	_sfx_slider.value_changed.connect(_on_sfx_changed)
	page.add_child(_label("Мышь", 14, Color(0.9, 0.8, 0.55)))
	var mrow := HBoxContainer.new()
	for left in [false, true]:
		var b := _toggle("ПКМ — приказ (WC3)" if not left else "ЛКМ — приказ (C&C)", mrow)
		b.pressed.connect(func() -> void:
			GameSettings.left_click_orders = left
			_settings_changed())
		_mouse_buttons.append(b)
	page.add_child(mrow)
	_button("Назад  [Esc]", page, &"back_settings").pressed.connect(func() -> void: show_page(&"main"))


## A row: caption, slider 0..1, percent label (the slider's next sibling).
func _slider_row(page: VBoxContainer, caption: String) -> HSlider:
	var row := HBoxContainer.new()
	var cap := _label(caption, 14, UiStyle.TEXT)
	cap.custom_minimum_size.x = 90
	row.add_child(cap)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.custom_minimum_size = Vector2(170, 20)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	var value := _label("", 13, UiStyle.TEXT)
	value.custom_minimum_size.x = 44
	row.add_child(value)
	page.add_child(row)
	return slider


func _on_volume_changed(v: float) -> void:
	GameSettings.volume = v
	_settings_changed()


func _on_music_changed(v: float) -> void:
	GameSettings.music_volume = v
	_settings_changed()


func _on_sfx_changed(v: float) -> void:
	GameSettings.sfx_volume = v
	_settings_changed()
	AudioManager.ui(&"coin")   # a sample of the new loudness


func _settings_changed() -> void:
	GameSettings.apply_system()
	GameSettings.save_file()
	_refresh_settings()


func show_page(name: StringName) -> void:
	for n: StringName in _pages:
		(_pages[n] as Control).visible = n == name
	_message.text = ""
	match name:
		&"main":
			_buttons[&"continue"].disabled = latest_slot() == ""
			_buttons[&"load"].disabled = SaveGame.SLOTS.all(func(s: String) -> bool: return not SaveGame.read_slot(s)["ok"])
		&"new_game":
			_refresh_new_game()
		&"load":
			for slot: String in _load_rows:
				var r := SaveGame.read_slot(slot)
				(_load_rows[slot][0] as Label).text = SaveGame.describe_slot(slot)
				(_load_rows[slot][1] as Button).disabled = not r["ok"]
		&"settings":
			_refresh_settings()


func current_page() -> StringName:
	for n: StringName in _pages:
		if (_pages[n] as Control).visible:
			return n
	return &""


func _refresh_new_game() -> void:
	for id: StringName in _difficulty_buttons:
		(_difficulty_buttons[id] as Button).set_pressed_no_signal(id == GameSettings.difficulty)
	for on: bool in _story_buttons:
		(_story_buttons[on] as Button).set_pressed_no_signal(on == GameSettings.story)
	for on: bool in _tutorial_buttons:
		(_tutorial_buttons[on] as Button).set_pressed_no_signal(on == GameSettings.tutorial)
	for n: int in _rival_buttons:
		(_rival_buttons[n] as Button).set_pressed_no_signal(n == GameSettings.rivals)
	var d: Dictionary = GameSettings.DIFFICULTIES[GameSettings.difficulty]
	(_pages[&"new_game"].get_node(^"DifficultyHint") as Label).text = \
		"Первая атака соперника ×%.2f, волна — %d бойца, армия до %d, у соперника на старте %d золота." % [
			d["first_attack"], d["wave"], d["army"], d["gold"]]


func _refresh_settings() -> void:
	_fullscreen_box.set_pressed_no_signal(GameSettings.fullscreen)
	_volume_slider.set_value_no_signal(GameSettings.volume)
	_volume_label.text = "%d%%" % roundi(GameSettings.volume * 100.0)
	_music_slider.set_value_no_signal(GameSettings.music_volume)
	_music_label.text = "%d%%" % roundi(GameSettings.music_volume * 100.0)
	_sfx_slider.set_value_no_signal(GameSettings.sfx_volume)
	_sfx_label.text = "%d%%" % roundi(GameSettings.sfx_volume * 100.0)
	_mouse_buttons[0].set_pressed_no_signal(not GameSettings.left_click_orders)
	_mouse_buttons[1].set_pressed_no_signal(GameSettings.left_click_orders)


## The newest readable save, or "".
func latest_slot() -> String:
	var best := ""
	var best_time := -1
	for slot in SaveGame.SLOTS:
		if not SaveGame.read_slot(slot)["ok"]:
			continue
		var t := FileAccess.get_modified_time(SaveGame.path_of(slot))
		if t > best_time:
			best_time = t
			best = slot
	return best


func _set_story(on: bool) -> void:
	GameSettings.story = on
	_refresh_new_game()


func _set_tutorial(on: bool) -> void:
	GameSettings.tutorial = on
	_refresh_new_game()


func get_tutorial_button(on: bool) -> Button:
	return _tutorial_buttons[on]


func get_story_button(on: bool) -> Button:
	return _story_buttons[on]


func start_game() -> void:
	GameSettings.save_file()
	GameSettings.story_pending = true
	SaveGame.pending = {}
	get_tree().change_scene_to_file(GAME_SCENE)


func continue_game() -> void:
	var slot := latest_slot()
	if slot != "":
		load_game(slot)


func load_game(slot: String) -> void:
	var error := SaveGame.load_slot(get_tree(), slot)
	if error != "":
		_message.text = "Не удалось загрузить: %s" % error


func get_button(id: StringName) -> Button:
	return _buttons.get(id)


func get_difficulty_button(id: StringName) -> Button:
	return _difficulty_buttons[id]


func get_rival_button(n: int) -> Button:
	return _rival_buttons[n]


func get_load_button(slot: String) -> Button:
	return _load_rows[slot][1]


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and key.physical_keycode == KEY_ESCAPE and current_page() != &"main":
		show_page(&"main")
		get_viewport().set_input_as_handled()
