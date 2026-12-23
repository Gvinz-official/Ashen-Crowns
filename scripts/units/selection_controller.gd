class_name SelectionController
extends Node2D
## Player selection and orders.
##
## Selection: click a unit, drag a box (LMB), Shift adds/removes, double
## click selects every unit of that type on screen, Esc clears. A building
## can be selected on its own to see its info.
##
## Two mouse schemes (ControlSettings.left_click_orders, F2 toggles):
##   LMB orders (C&C Generals): LMB on a unit selects; LMB elsewhere with
##     units selected gives a context order; RMB deselects.
##   RMB orders (Warcraft III): LMB selects, RMB gives a context order.
##
## Context orders: enemy -> soldiers attack; gold mine / tree -> workers
## gather; construction site -> build; storage while carrying -> deliver;
## anything else -> move (spread over cells).
##
## Commands: Q then click = attack-move, M then click = move (no fighting on
## the way), G then click = gather, R = return cargo, X = stop, H = hold.
## The command card in the HUD shows the same orders with these hotkeys.
## Control groups: Ctrl+1..9 assigns, 1..9 selects, pressing twice
## quickly centres the camera on the group. Only player units take orders;
## clicking an enemy just shows its info.
##
## Uses _unhandled_input so clicks on HUD panels never reach the world.

## `selection` holds the selected units, or one building, or nothing.
signal selection_changed(selection: Array[Node2D])
signal scheme_changed(left_click_orders: bool)
signal notified(text: String)
## The camera should look at `world_pos` (double-tapped control group).
signal focus_requested(world_pos: Vector2)
## A targeted order waits for its click: &"attack_move", &"move", &"gather",
## &"cast" (a hero ability, stage Э4) or &"" when none.
signal target_mode_changed(mode: StringName)

const SETTINGS := preload("res://data/settings/controls.tres")
const BOX_FILL := Color(0.9, 0.78, 0.45, 0.12)
const BOX_LINE := Color(0.95, 0.82, 0.45, 0.9)
const GROUP_DOUBLE_TAP := 0.4

var left_click_orders: bool = SETTINGS.left_click_orders

var _world: WorldMap
var _selection: Array[Node2D] = []
var _pressing: bool = false
var _dragging: bool = false
var _press_screen: Vector2
var _press_double: bool = false
var _drag_screen: Vector2
var _groups: Dictionary = {}      # int -> Array[Unit]
var _last_group: int = -1
var _last_group_time: float = -10.0
## The next click finishes this order (&"" = none); see target_mode_changed.
var _target_mode: StringName = &""
## &"cast": the hero and the ability waiting for a target.
var _cast_hero: Hero
var _cast_ability: AbilityData


func setup(world: WorldMap) -> void:
	_world = world


## Primary selected object (first unit or the building), or null.
func get_selected() -> Node2D:
	_prune()
	return _selection[0] if not _selection.is_empty() else null


func get_selection() -> Array[Node2D]:
	_prune()
	return _selection


func get_selected_units() -> Array[Unit]:
	_prune()
	var units: Array[Unit] = []
	for n in _selection:
		if n is Unit:
			units.append(n)
	return units


## Selected units that obey the player.
func get_own_units() -> Array[Unit]:
	var units: Array[Unit] = []
	for u in get_selected_units():
		if u.team == Unit.PLAYER_TEAM:
			units.append(u)
	return units


func get_own_soldiers() -> Array[Soldier]:
	var soldiers: Array[Soldier] = []
	for u in get_own_units():
		if u is Soldier:
			soldiers.append(u)
	return soldiers


func is_attack_armed() -> bool:
	return _target_mode == &"attack_move"


func get_target_mode() -> StringName:
	return _target_mode


## Q: the next click gives an attack-move order.
func arm_attack_move() -> void:
	arm_target(&"attack_move")


## Arms a targeted order: &"attack_move" (soldiers), &"move" (any own
## units) or &"gather" (workers). The next click in the world finishes it.
func arm_target(mode: StringName) -> void:
	match mode:
		&"attack_move":
			if get_own_soldiers().is_empty():
				notify_text("Выберите воинов")
				return
		&"gather":
			if _own_workers().is_empty():
				notify_text("Выберите рабочих")
				return
		_:
			if get_own_units().is_empty():
				return
	_target_mode = mode
	target_mode_changed.emit(mode)


## Hero ability: instant ones go off at once, the others wait for a click
## on an enemy, an own unit or the ground.
func arm_cast(hero: Hero, ability: AbilityData) -> void:
	var error := hero.get_cast_error(ability)
	if error != "":
		notify_text(error)
		return
	if ability.target == AbilityData.Target.INSTANT:
		error = hero.command_cast(ability)
		if error != "":
			notify_text(error)
		return
	_cast_hero = hero
	_cast_ability = ability
	_target_mode = &"cast"
	target_mode_changed.emit(_target_mode)


## Text that explains how to finish the armed order ("" = the HUD's default).
func get_target_hint() -> String:
	if _target_mode != &"cast" or _cast_ability == null:
		return ""
	var where := {
		AbilityData.Target.ENEMY: "щёлкните по врагу",
		AbilityData.Target.ALLY: "щёлкните по своему бойцу",
		AbilityData.Target.POINT: "щёлкните по земле",
	}
	return "%s: %s" % [_cast_ability.display_name, where.get(_cast_ability.target, "")]


func get_cast_ability() -> AbilityData:
	return _cast_ability if _target_mode == &"cast" else null


func disarm_attack() -> void:
	disarm_target()


func disarm_target() -> void:
	if _target_mode != &"":
		_target_mode = &""
		target_mode_changed.emit(&"")


func _own_workers() -> Array[Worker]:
	var workers: Array[Worker] = []
	for u in get_own_units():
		if u is Worker:
			workers.append(u)
	return workers


## R: every selected worker that carries something takes it to the nearest
## place that accepts it.
func command_return() -> void:
	var sent := 0
	for w in _own_workers():
		if w.carried_amount <= 0:
			continue
		var dropoff := _world.find_dropoff(w.carried_type, w.get_cell())
		if dropoff != null:
			w.command_deliver(dropoff)
			sent += 1
	if sent == 0:
		notify_text("Рабочим нечего нести")


# --- Shift order queue -------------------------------------------------------------
## Shift + order (RMB, or M / Q / G and a click) appends a waypoint instead
## of replacing the order: each unit carries out its queue one order after
## another. Kinds: context (what RMB would do there), move, attack_move.

var _queues: Dictionary = {}   # Unit -> Array of [kind, world_pos]
const QUEUE_LIMIT := 12


func queue_order(units: Array, kind: StringName, world_pos: Vector2) -> void:
	for u: Unit in units:
		if not _queues.has(u):
			_queues[u] = []
		if (_queues[u] as Array).size() < QUEUE_LIMIT:
			(_queues[u] as Array).append([kind, world_pos])
	_world.show_click_marker(world_pos, ClickIndicator.Kind.MOVE)
	_run_queues()


func clear_queues(units: Array) -> void:
	for u in units:
		_queues.erase(u)


func get_queue(unit: Unit) -> Array:
	return _queues.get(unit, [])


func _process(_delta: float) -> void:
	if not _queues.is_empty():
		_run_queues()


func _run_queues() -> void:
	for u in _queues.keys():
		if not is_instance_valid(u) or (u as Unit).is_dead:
			_queues.erase(u)
			continue
		var q: Array = _queues[u]
		if q.is_empty():
			_queues.erase(u)
			continue
		if _is_order_done(u):
			var entry: Array = q.pop_front()
			_run_entry(u, entry[0], entry[1])


## Whether `unit` has finished what it was doing (so the next waypoint may go).
static func _is_order_done(unit: Unit) -> bool:
	if unit.is_moving():
		return false
	if unit is Soldier:
		var s := unit as Soldier
		return s.target == null and s.siege == null
	if unit is Worker:
		return (unit as Worker).phase == Worker.Phase.IDLE
	return true


func _run_entry(unit: Unit, kind: StringName, pos: Vector2) -> void:
	match kind:
		&"move":
			unit.command_move(pos)
		&"attack_move":
			if unit is Soldier:
				(unit as Soldier).command_attack_move(pos)
			else:
				unit.command_move(pos)
		_:
			issue_order(pos, false, [unit])


# --- Idle workers (F8) -----------------------------------------------------------------

var _idle_index: int = 0


## Player workers with nothing to do (not inside a mine, not walking).
func get_idle_workers() -> Array[Worker]:
	var out: Array[Worker] = []
	for node in get_tree().get_nodes_in_group(&"workers"):
		var w := node as Worker
		if w and w.team == Unit.PLAYER_TEAM and not w.is_dead and w.phase == Worker.Phase.IDLE \
				and not w.is_moving() and not _queues.has(w):
			out.append(w)
	return out


## Selects the next idle worker and shows it (F8 / the «Бездельники» button).
func select_idle_worker() -> Worker:
	var idle := get_idle_workers()
	if idle.is_empty():
		notify_text("Все рабочие заняты")
		return null
	_idle_index = (_idle_index + 1) % idle.size()
	var w := idle[_idle_index]
	select(w)
	focus_requested.emit(w.global_position)
	return w


func command_stop() -> void:
	clear_queues(get_own_units())
	for s in get_own_soldiers():
		s.command_stop()
	for u in get_own_units():
		if u is Worker:
			(u as Worker).command_move(u.global_position)


func command_hold() -> void:
	clear_queues(get_own_units())
	for s in get_own_soldiers():
		s.command_hold()


## Ctrl+N: remember the current own units as group N.
func has_group(n: int) -> bool:
	return not (_groups.get(n, []) as Array).is_empty()


func assign_group(n: int) -> void:
	var units := get_own_units()
	if units.is_empty():
		return
	_groups[n] = units.duplicate()
	notify_text("Группа %d: %d юн." % [n, units.size()])


## N: select group N; pressing it twice quickly centres the camera on it.
func recall_group(n: int) -> void:
	var alive: Array = (_groups.get(n, []) as Array).filter(
		func(u: Unit) -> bool: return is_instance_valid(u) and not u.is_dead)
	_groups[n] = alive
	if alive.is_empty():
		return
	select_units(alive)
	var now := Time.get_ticks_msec() / 1000.0
	if n == _last_group and now - _last_group_time <= GROUP_DOUBLE_TAP:
		var center := Vector2.ZERO
		for u in alive:
			center += (u as Unit).global_position
		focus_requested.emit(center / alive.size())
	_last_group = n
	_last_group_time = now


func notify_text(text: String) -> void:
	notified.emit(text)


## Selects exactly `target` (a unit or a building); null clears.
func select(target: Node2D) -> void:
	var list: Array[Node2D] = []
	if target != null:
		list.append(target)
	_set_selection(list)


## Selects player units (enemies are never part of a multi-selection).
func select_units(units: Array, additive: bool = false) -> void:
	var list: Array[Node2D] = []
	if additive:
		for n in get_own_units():
			list.append(n)
	for u in units:
		if not list.has(u) and (u as Unit).team == Unit.PLAYER_TEAM:
			list.append(u)
	_set_selection(list)


func toggle_scheme() -> void:
	left_click_orders = not left_click_orders
	scheme_changed.emit(left_click_orders)
	notified.emit("Мышь: %s" % describe_scheme())


func describe_scheme() -> String:
	return "приказы на ЛКМ, ПКМ — снять выбор (F2 — сменить)" if left_click_orders \
		else "приказы на ПКМ (F2 — сменить)"


func _set_selection(list: Array[Node2D]) -> void:
	for n in _selection:
		if is_instance_valid(n):
			n.set_selected(false)
	_selection = list
	for n in _selection:
		n.set_selected(true)
	selection_changed.emit(_selection)


func _prune() -> void:
	var alive: Array[Node2D] = []
	for n in _selection:
		if is_instance_valid(n) and not n.is_queued_for_deletion() \
				and not (n is Unit and (n as Unit).is_dead) and not (n is Building and (n as Building).is_destroyed):
			alive.append(n)
	if alive.size() != _selection.size():
		_selection = alive
		selection_changed.emit(_selection)


# --- Input -------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).physical_keycode
		if key == KEY_F8:
			select_idle_worker()
			get_viewport().set_input_as_handled()
			return
		if key >= KEY_1 and key <= KEY_9:
			if (event as InputEventKey).ctrl_pressed:
				assign_group(key - KEY_0)
			else:
				recall_group(key - KEY_0)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed(&"attack_move"):
		arm_attack_move()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"command_stop"):
		command_stop()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"command_hold"):
		command_hold()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"toggle_mouse_scheme"):
		toggle_scheme()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"selection_clear"):
		if _target_mode != &"":
			disarm_target()
		else:
			select(null)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and _pressing:
		_drag_screen = event.position
		if not _dragging and _drag_screen.distance_to(_press_screen) > SETTINGS.box_drag_threshold:
			_dragging = true
		queue_redraw()
		return
	if not event is InputEventMouseButton:
		return
	var mb := event as InputEventMouseButton
	if _target_mode != &"" and (event.is_action_pressed(&"select") or event.is_action_pressed(&"command")):
		# Armed order: LMB confirms (RMB too in the RMB scheme), RMB cancels in the LMB scheme.
		if event.is_action_pressed(&"command") and left_click_orders:
			disarm_target()
		elif mb.shift_pressed and _target_mode in [&"move", &"attack_move", &"gather"]:
			var kind: StringName = &"context" if _target_mode == &"gather" else _target_mode
			queue_order(get_own_units(), kind, _screen_to_world(mb.position))
			disarm_target()
		else:
			clear_queues(get_own_units())
			_issue_targeted(_screen_to_world(mb.position))
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"select"):
		_pressing = true
		_dragging = false
		_press_screen = mb.position
		_drag_screen = mb.position
		_press_double = mb.double_click
		get_viewport().set_input_as_handled()
	elif event.is_action_released(&"select") and _pressing:
		_pressing = false
		if _dragging:
			_dragging = false
			queue_redraw()
			_box_select(_screen_to_world(_press_screen), _screen_to_world(mb.position), mb.shift_pressed)
		else:
			_left_click(_screen_to_world(mb.position), mb.shift_pressed, _press_double)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"command"):
		if left_click_orders:
			select(null)
		elif not get_own_units().is_empty():
			if mb.shift_pressed:
				queue_order(get_own_units(), &"context", _screen_to_world(mb.position))
			else:
				clear_queues(get_own_units())
				issue_order(_screen_to_world(mb.position), false)
		elif _selected_trainer() != null:
			_set_rally(_selected_trainer(), _screen_to_world(mb.position))
		get_viewport().set_input_as_handled()


func _left_click(world_pos: Vector2, shift: bool, double: bool) -> void:
	var unit := _world.pick_unit(world_pos)
	if unit != null and unit.team != Unit.PLAYER_TEAM:
		# Enemy: with LMB orders and soldiers selected it is an attack,
		# otherwise just inspect it (units of a faction in a truce too).
		if left_click_orders and not get_own_soldiers().is_empty() and _world.are_enemies(Unit.PLAYER_TEAM, unit.team):
			issue_order(world_pos, false)
		else:
			select(unit)
		return
	if unit != null:
		if double:
			select_units(_units_on_screen_like(unit), shift)
		elif shift:
			var units := get_selected_units()
			if units.has(unit):
				units.erase(unit)
				select_units(units)
			else:
				select_units([unit], true)
		else:
			select(unit)
		return
	if left_click_orders and not get_own_units().is_empty():
		issue_order(world_pos, true)
		return
	var building := _world.pick_building(world_pos)
	if building == null and _world.pick_gold_mine(world_pos) != null:
		select(_world.pick_gold_mine(world_pos))   # inspect the mine
		return
	if left_click_orders and building == null and _selected_trainer() != null:
		_set_rally(_selected_trainer(), world_pos)   # LMB scheme: ground click = rally
		return
	select(building)


## The selected building if it trains units (rally point target).
func _selected_trainer() -> Building:
	var only := get_selected()
	if _selection.size() == 1 and only is Building and (only as Building).can_train() \
			and (only as Building).team == Unit.PLAYER_TEAM:
		return only as Building
	return null


func _set_rally(building: Building, world_pos: Vector2) -> void:
	building.set_rally_point(world_pos)
	_world.show_click_marker(world_pos, ClickIndicator.Kind.ACTION)
	notify_text("Точка сбора установлена")


func _issue_targeted(world_pos: Vector2) -> void:
	match _target_mode:
		&"attack_move":
			_issue_attack_move(world_pos)
		&"move":
			disarm_target()
			order_move(world_pos)
		&"cast":
			_issue_cast(world_pos)
		&"gather":
			var source: Node2D = _world.pick_gold_mine(world_pos)
			if source == null or (source as GoldMine).is_depleted():
				source = _world.pick_resource(world_pos)
			if source == null or source.is_depleted():
				notify_text("Укажите золотую шахту или дерево")
				return
			disarm_target()
			for w in _own_workers():
				w.command_gather(source)
			_world.show_click_marker(world_pos, ClickIndicator.Kind.ACTION)
			_world.flash_target(source)


func _issue_cast(world_pos: Vector2) -> void:
	var hero := _cast_hero
	var ability := _cast_ability
	if not is_instance_valid(hero) or hero.is_dead:
		disarm_target()
		return
	var unit := _world.pick_unit(world_pos)
	match ability.target:
		AbilityData.Target.ENEMY:
			if unit == null or not hero.is_enemy_of(unit):
				notify_text("Укажите врага")
				return
		AbilityData.Target.ALLY:
			if unit == null or unit.team != hero.team:
				notify_text("Укажите своего бойца")
				return
	disarm_target()
	var error := hero.command_cast(ability, unit, world_pos)
	if error != "":
		notify_text(error)
		return
	_world.show_click_marker(world_pos, ClickIndicator.Kind.ATTACK if ability.target == AbilityData.Target.ENEMY
		else ClickIndicator.Kind.ACTION)
	if unit != null and ability.target != AbilityData.Target.POINT:
		_world.flash_target(unit)


func _issue_attack_move(world_pos: Vector2) -> void:
	disarm_target()
	var enemy := _world.pick_unit(world_pos)
	if enemy != null and not _world.are_enemies(Unit.PLAYER_TEAM, enemy.team):
		enemy = null
	var fort := _world.pick_building(world_pos) if enemy == null else null
	if fort != null and not _world.are_enemies(Unit.PLAYER_TEAM, fort.team):
		fort = null
	var soldiers := get_own_soldiers()
	for s in soldiers:
		if enemy:
			s.command_attack(enemy)
		elif fort:
			s.command_attack_building(fort)
		else:
			s.command_attack_move(world_pos)
	_world.show_click_marker(world_pos, ClickIndicator.Kind.ATTACK)
	if enemy:
		_world.flash_target(enemy)


func _box_select(a: Vector2, b: Vector2, additive: bool) -> void:
	var rect := Rect2(a, Vector2.ZERO).expand(b)
	var picked: Array = []
	for node in get_tree().get_nodes_in_group(&"player_units"):
		var unit := node as Unit
		# Feet or body inside the box.
		if rect.has_point(unit.global_position) or rect.has_point(unit.global_position + Vector2(0, -10)):
			picked.append(unit)
	if picked.is_empty() and not additive:
		select(null)
	else:
		select_units(picked, additive)


func _units_on_screen_like(unit: Unit) -> Array:
	var view := Rect2(_screen_to_world(Vector2.ZERO), Vector2.ZERO).expand(
		_screen_to_world(get_viewport().get_visible_rect().size))
	var result: Array = []
	for node in get_tree().get_nodes_in_group(&"units"):
		var other := node as Unit
		if other.data == unit.data and view.has_point(other.global_position):
			result.append(other)
	return result


# --- Orders ------------------------------------------------------------------

## Context order at `world_pos` for every selected unit. With
## `building_click_selects` (LMB scheme) a click on a building that gives no
## order selects that building instead. Returns true if an order was given.
func issue_order(world_pos: Vector2, building_click_selects: bool = false, only: Array = []) -> bool:
	var units: Array[Unit] = get_own_units()
	if not only.is_empty():
		units.assign(only)
	if units.is_empty():
		return false
	var workers: Array[Worker] = []
	var soldiers: Array[Soldier] = []
	for u in units:
		if u is Worker:
			workers.append(u)
		elif u is Soldier:
			soldiers.append(u)

	var enemy := _world.pick_unit(world_pos)
	if enemy != null and _world.are_enemies(Unit.PLAYER_TEAM, enemy.team) and not soldiers.is_empty():
		for s in soldiers:
			s.command_attack(enemy)
		_move_others(units, soldiers, enemy.global_position)
		_world.show_click_marker(world_pos, ClickIndicator.Kind.ATTACK)
		_world.flash_target(enemy)
		return true

	var mine := _world.pick_gold_mine(world_pos)
	if mine != null and not mine.is_depleted() and not workers.is_empty():
		for w in workers:
			w.command_gather(mine)
		_move_others(units, workers, mine.global_position)
		_world.show_click_marker(world_pos, ClickIndicator.Kind.ACTION)
		_world.flash_target(mine)
		return true

	var resource := _world.pick_resource(world_pos)
	if resource != null and not resource.is_depleted() and not workers.is_empty():
		for w in workers:
			w.command_gather(resource)
		_move_others(units, workers, resource.global_position)
		_world.show_click_marker(world_pos, ClickIndicator.Kind.ACTION)
		_world.flash_target(resource)
		return true

	var building := _world.pick_building(world_pos)
	if building != null and _world.are_enemies(Unit.PLAYER_TEAM, building.team) and not soldiers.is_empty():
		for s in soldiers:
			s.command_attack_building(building)   # siege
		_move_others(units, soldiers, building.global_position)
		_world.show_click_marker(world_pos, ClickIndicator.Kind.ATTACK)
		_world.flash_target(building)
		return true
	if building != null and building.team != Unit.PLAYER_TEAM:
		building = null if not building_click_selects else building
		if building != null:
			select(building)   # inspect an enemy building
			return false
	if building != null and not workers.is_empty():
		var ordered := false
		if not building.is_constructed:
			for w in workers:
				w.command_build(building)
			ordered = true
		else:
			if building.is_dropoff():
				for w in workers:
					if w.carried_amount > 0:
						w.command_deliver(building)
						ordered = true
			if building.is_damaged():
				for w in workers:
					if w.carried_amount == 0 or not building.is_dropoff():
						w.command_build(building)   # repair
						ordered = true
		if ordered:
			_world.show_click_marker(world_pos, ClickIndicator.Kind.ACTION)
			_world.flash_target(building)
			return true
	if building != null and building_click_selects:
		select(building)
		return false

	var reachable := _move_group(units, world_pos)
	_world.show_click_marker(world_pos,
		ClickIndicator.Kind.MOVE if reachable else ClickIndicator.Kind.INVALID)
	return true


## Units not covered by a specialised order (e.g. soldiers when workers
## gather) just move towards the spot.
func _move_others(units: Array[Unit], handled: Array, world_pos: Vector2) -> void:
	var others: Array[Unit] = []
	for u in units:
		if not handled.has(u):
			others.append(u)
	if not others.is_empty():
		_move_group(others, world_pos)


## Plain move order for the selected own units (e.g. RMB on the minimap).
func order_move(world_pos: Vector2) -> void:
	var units := get_own_units()
	if units.is_empty():
		return
	var reachable := _move_group(units, world_pos)
	_world.show_click_marker(world_pos, ClickIndicator.Kind.MOVE if reachable else ClickIndicator.Kind.INVALID)


## Sends `units` to distinct walkable cells around `world_pos`, nearest
## units to the nearest cells, so a group does not stack on one cell.
## Returns false if no unit could start moving.
func _move_group(units: Array[Unit], world_pos: Vector2) -> bool:
	var target := _world.world_to_cell(world_pos)
	var cells := _world.nav.walkable_cells_around(target, units.size())
	if cells.is_empty():
		for u in units:
			u.command_move(world_pos)
		return units.any(func(u: Unit) -> bool: return u.is_moving())
	var sorted := units.duplicate()
	sorted.sort_custom(func(a: Unit, b: Unit) -> bool:
		return a.global_position.distance_squared_to(world_pos) < b.global_position.distance_squared_to(world_pos))
	for i in sorted.size():
		(sorted[i] as Unit).command_move(_world.cell_to_world(cells[mini(i, cells.size() - 1)]))
	return units.any(func(u: Unit) -> bool: return u.is_moving())


# --- Drawing -------------------------------------------------------------------

func _draw() -> void:
	if not _dragging:
		return
	var rect := Rect2(_screen_to_world(_press_screen), Vector2.ZERO).expand(_screen_to_world(_drag_screen))
	draw_rect(rect, BOX_FILL, true)
	draw_rect(rect, BOX_LINE, false, 1.0 / get_canvas_transform().get_scale().x)


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	# Canvas transform includes the camera; this also works for synthetic
	# events in tests, unlike get_global_mouse_position().
	return get_canvas_transform().affine_inverse() * screen_pos
