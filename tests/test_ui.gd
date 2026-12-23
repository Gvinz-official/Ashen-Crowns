extends SceneTree
## Stage Э2: the bottom console — minimap, portrait panel, 4x3 command card
## with hotkeys (physical keys, any layout), targeted orders, group icons.
##   godot --headless --path . --script res://tests/test_ui.gd

const TIME_SCALE := 6.0
const G := ResourceType.Type.GOLD
const W := ResourceType.Type.WOOD
const ACADEMY_SCENE := preload("res://scenes/buildings/academy.tscn")
const BANDIT_SCENE := preload("res://scenes/units/bandit.tscn")

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _ledger: ResourceLedger
var _selection: SelectionController
var _placer: BuildPlacer
var _camera: RTSCamera
var _hud: HUD
var _card: CommandCard


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("  PASS  " if condition else "  FAIL  ") + label)
	if not condition:
		_failures += 1


func _wait(seconds: float) -> void:
	await create_timer(seconds, true, false, false).timeout


func _wait_until(condition: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if condition.call():
			return true
		await _wait(0.1)
		t += 0.1
	return condition.call()


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.pressed = true
	root.push_input(ev)
	var up := ev.duplicate() as InputEventKey
	up.pressed = false
	root.push_input(up)


func _click(button: MouseButton, world_pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	ev.position = _camera.get_viewport().get_canvas_transform() * world_pos
	root.push_input(ev, true)
	var up := ev.duplicate() as InputEventMouseButton
	up.pressed = false
	root.push_input(up, true)


## Slots that hold a button, as {slot: hotkey}.
func _slots() -> Dictionary:
	var d := {}
	for i in CommandCard.SLOTS:
		var b := _card.get_button_at(i)
		if b != null:
			d[i] = CommandCard.hotkey_of(b)
	return d


func _select(nodes: Array) -> void:
	if nodes.size() == 1 and not nodes[0] is Unit:
		_selection.select(nodes[0])
	else:
		_selection.select_units(nodes)
	await process_frame
	await process_frame


func _units(type: Variant) -> Array:
	return get_nodes_in_group(&"player_units").filter(func(n: Node) -> bool: return is_instance_of(n, type))


func _run() -> void:
	print("UI tests (stage Э2)")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_events = false   # world events have test_events.gd
	_main.spawn_rival = false
	_main.spawn_creeps = false   # camps at the expansion mines have test_creeps.gd
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ledger = _main.get_node("ResourceLedger")
	_selection = _main.get_node("SelectionController")
	_placer = _main.get_node("BuildPlacer")
	_camera = _main.get_node("Camera")
	_hud = _main.get_node("HUD")
	_card = _hud.get_card()
	Engine.time_scale = TIME_SCALE
	_ledger.add(G, 3000)
	_ledger.add(W, 3000)

	# --- Layout -------------------------------------------------------------------------
	var console: Control = _hud.get_node("%Console")
	var view := root.get_visible_rect().size
	_check(is_equal_approx(console.get_global_rect().end.y, view.y) and console.get_global_rect().size.x >= view.x - 1,
		"the console spans the bottom edge")
	_check(console.is_ancestor_of(_hud.minimap) and console.is_ancestor_of(_card), "the minimap and the command card are in the console")
	_check(_hud.minimap.get_global_rect().position.x < _card.get_global_rect().position.x, "minimap left, command card right")
	_check(_slots().is_empty(), "nothing selected: the card is empty")

	# --- Worker card --------------------------------------------------------------------------
	var workers := _units(Worker)
	var worker: Worker = workers[0]
	await _select([worker])
	_check(_slots() == {0: "M", 1: "X", 4: "G", 5: "R", 8: "B"}, "worker card: move, stop, gather, return, build (%s)" % str(_slots()))
	_check(_hud.get_order_button(&"return").disabled, "«return cargo» is disabled while the worker carries nothing")
	_check(_hud.get_portrait() != null and _hud.get_health_text() == "50 / 50", "portrait and health of the selected worker (%s)" % _hud.get_health_text())
	_check(_hud.get_stats_text().contains("Без груза"), "worker stats show the load (%s)" % _hud.get_stats_text())

	# --- Controls live in their own window (F1), the screen stays clean ---------------------------
	_check((_hud.get_node("%HintLabel") as Label).text == "F1 — управление", "the bottom hint is just «F1 — управление»")
	_key(KEY_F1)
	await process_frame
	var rows := _hud.get_controls()
	var keys := rows.map(func(r: Array) -> String: return r[1])
	_check(_hud.is_controls_open() and keys.has("Ctrl + 1–9") and keys.has("F10") and keys.has("M") and keys.has("Пробел"),
		"F1 opens «Управление» with mouse, camera, groups, orders and game keys (%d rows)" % rows.size())
	_key(KEY_ESCAPE)
	await process_frame
	_check(not _hud.is_controls_open() and _selection.get_selected() == worker, "Esc closes it and keeps the selection")

	# --- Build list via hotkeys --------------------------------------------------------------------
	_key(KEY_B)
	await process_frame
	_check(_hud.is_build_list_open() and _slots().size() == 8 and _slots()[11] == "Esc", "B opens the building list (with «back» on Esc)")
	_check(_slots().values().slice(0, 7) == ["H", "L", "B", "K", "T", "Y", "G"],
		"buildings with their hotkeys: house H, warehouse L, barracks B, academy K, altar T, shop Y, watch tower G")
	var barracks_button := _hud.get_build_button(2)
	barracks_button.mouse_entered.emit()
	await process_frame
	var info := _hud.get_card_info_text()
	_check(info.begins_with("Казармы") and info.contains("золота") and info.contains(" с\n"),
		"hovering a building shows its name, cost, time and description at once (%s)" % info.get_slice("\n", 0))
	barracks_button.mouse_exited.emit()
	await process_frame
	_check(_hud.get_card_info_text() == "", "the info panel hides when the mouse leaves")
	_key(KEY_ESCAPE)
	await process_frame
	_check(not _hud.is_build_list_open() and _slots().has(8), "Esc goes back to the orders")
	_key(KEY_B)
	await process_frame
	_key(KEY_H)
	await process_frame
	_check(_placer.is_active() and _hud.get_build_button(0).button_pressed, "B, H: placing a house")
	await process_frame
	_check(_hud.get_card_info_text().begins_with("Строится: Дом"),
		"while placing, the panel names the building (%s)" % _hud.get_card_info_text().get_slice("\n", 0))
	_key(KEY_ESCAPE)
	await process_frame
	await process_frame
	_check(_hud.get_card_info_text() == "", "the panel goes away when placement is cancelled")
	_check(not _placer.is_active() and not _hud.is_build_list_open() and _selection.get_selected() == worker,
		"Esc cancels placement first, the worker stays selected and the card shows its orders")

	# --- Targeted orders: M (move), G (gather), R (return) ----------------------------------------------
	var dest := _world.cell_to_world(_world.nav.nearest_walkable(worker.get_cell() + Vector2i(4, 2), 3))
	_key(KEY_M)
	await process_frame
	_check(_selection.get_target_mode() == &"move" and _hud._toast.visible, "M arms «move» and the hint says what to click")
	_click(MOUSE_BUTTON_LEFT, dest)
	await process_frame
	_check(_selection.get_target_mode() == &"" and worker.is_moving(), "a click finishes the move order")
	var mine: GoldMine = _world.find_gold_mines_near(_world.get_center_cell(), 12)[0]
	_camera.global_position = mine.global_position
	await process_frame
	_key(KEY_G)
	await process_frame
	_click(MOUSE_BUTTON_LEFT, _world.cell_to_world(worker.get_cell() + Vector2i(1, 0)))
	await process_frame
	_check(_selection.get_target_mode() == &"gather", "G: a click on bare ground keeps waiting for a mine or a tree")
	_click(MOUSE_BUTTON_LEFT, mine.global_position + Vector2(0, -20))
	await process_frame
	_check(_selection.get_target_mode() == &"" and worker.phase == Worker.Phase.TO_RESOURCE, "G + click on the mine: the worker goes mining")
	var loaded := await _wait_until(func() -> bool: return worker.carried_amount > 0, 40.0)
	worker.command_move(worker.global_position)
	await process_frame
	await _wait(0.5)
	_check(loaded and not _hud.get_order_button(&"return").disabled, "«return cargo» is enabled while carrying")
	_key(KEY_R)
	await process_frame
	_check(worker.phase == Worker.Phase.TO_DROPOFF, "R: the worker takes the gold to the Town Hall")

	# --- Soldier and mixed cards ---------------------------------------------------------------------
	var soldiers := _units(Soldier)
	await _select([soldiers[0]])
	_check(_slots() == {0: "M", 1: "X", 2: "H", 3: "Q"}, "soldier card: move, stop, hold, attack (%s)" % str(_slots()))
	_check(_hud.get_stats_text().begins_with("Урон 12  ·  Броня 2"), "soldier stats: damage and armour (%s)" % _hud.get_stats_text())
	_key(KEY_Q)
	await process_frame
	_check(_selection.is_attack_armed(), "Q on the card arms attack-move")
	_key(KEY_ESCAPE)
	await process_frame
	_key(KEY_H)
	await process_frame
	_check((soldiers[0] as Soldier).get_status_text().contains("Держит"), "H: hold position (%s)" % soldiers[0].get_status_text())
	await _select(workers + soldiers)
	_check(_slots().keys() == [0, 1, 2, 3, 4, 5, 8], "mixed group: soldier and worker orders together")
	_check(_hud.get_portrait() == null or not _hud.get_node("%PortraitSlot").visible, "a group shows no single portrait")
	var shown := 0
	for i in HUD.GROUP_ICONS:
		if _hud.get_group_button(i).visible:
			shown += 1
	_check(shown == workers.size() + soldiers.size(), "one icon per selected unit (%d)" % shown)
	var icon := _hud.get_group_button(0)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	icon.gui_input.emit(press)
	await process_frame
	_check(_selection.get_selection().size() == 1, "a click on an icon selects that unit alone")

	# --- Town Hall: training on the card ---------------------------------------------------------------
	var hall := _world.get_building_at(_world.get_center_cell())
	await _select([hall])
	_check(_slots().get(0) == "R" and _slots().get(4) == "U" and _slots().get(11) == "Esc",
		"Town Hall card: worker R, era advance U, cancel Esc (%s)" % str(_slots()))
	var gold0 := _ledger.get_amount(G)
	_key(KEY_R)
	await process_frame
	_check(hall.queue.size() == 1 and _ledger.get_amount(G) == gold0 - 50, "R trains a worker (50 gold)")
	_check(_hud.get_queue_button(0).icon != null, "the queue is shown in the centre panel")
	_key(KEY_ESCAPE)
	await process_frame
	_check(hall.queue.is_empty() and _ledger.get_amount(G) == gold0, "Esc cancels the last unit in the queue with a refund")

	# --- Academy: research on the card ---------------------------------------------------------------
	var academy_data: BuildingData = load("res://data/buildings/academy.tres")
	var spot := Vector2i(-1, -1)
	for r in range(4, 16):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := _world.get_center_cell() + Vector2i(dx, dy)
				if spot.x < 0 and _world.can_place(academy_data, c):
					spot = c
	var academy := _world.place_building(ACADEMY_SCENE, spot, _ledger)
	await _select([academy])
	var tech_buttons := 0
	for i in CommandCard.SLOTS:
		var b := _card.get_button_at(i)
		if b != null and b.icon != null and i != 11:
			tech_buttons += 1
	_check(tech_buttons == 6, "Academy card: 6 technologies of eras 1-2 with icons (%d)" % tech_buttons)
	_key(KEY_T)
	await process_frame
	_check(academy.research != null and academy.research.display_name == "Заточенные топоры", "T starts «Заточенные топоры»")
	_key(KEY_ESCAPE)
	await process_frame
	_check(academy.research == null, "Esc cancels the research")

	# --- Construction site and enemies ---------------------------------------------------------------
	var house_data: BuildingData = load("res://data/buildings/house.tres")
	var site := _world.start_construction(load("res://scenes/buildings/house.tscn"), house_data,
		_world.free_cell_near(hall) + Vector2i(5, 5), _ledger)
	if site == null:
		for r in range(4, 16):
			if site == null:
				for dx in range(-r, r + 1):
					var c := _world.get_center_cell() + Vector2i(dx, r)
					if site == null and _world.can_place(house_data, c):
						site = _world.start_construction(load("res://scenes/buildings/house.tscn"), house_data, c, _ledger)
	await _select([site])
	_check(_slots() == {11: "Esc"} and _hud.get_health_text().begins_with("Стройка"), "a construction site: progress bar and «cancel» only")
	var bandit := _world.spawn_unit(BANDIT_SCENE, _world.nav.nearest_walkable(_world.get_center_cell() + Vector2i(0, 9), 3), 1)
	await _select([bandit])
	_check(_slots().is_empty() and _hud.get_portrait() != null, "an enemy: portrait and stats, but no orders")
	_finish()


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
