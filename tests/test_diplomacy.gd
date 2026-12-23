extends SceneTree
## Milestone 7.3: diplomacy with the Stone Alliance — stances, relation and
## what moves it, proposals, gifts, warnings and war, alliance perks, the
## AI's offers, the diplomacy window.
##   godot --headless --path . --script res://tests/test_diplomacy.gd

const G := ResourceType.Type.GOLD
const W := ResourceType.Type.WOOD
const SWORD_SCENE := preload("res://scenes/units/swordsman.tscn")
const WOLF_SCENE := preload("res://scenes/units/ash_wolf.tscn")
const KNIGHT_SCENE := preload("res://scenes/heroes/ash_knight.tscn")

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _ledger: ResourceLedger
var _hud: HUD
var _ai: AIController
var _d: Diplomacy
var _team: int
var _messages: Array[String] = []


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
		await _wait(0.25)
		t += 0.25
	return condition.call()


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.pressed = true
	root.push_input(ev)
	var up := ev.duplicate() as InputEventKey
	up.pressed = false
	root.push_input(up)


func _press(action: StringName) -> void:
	_hud.get_diplomacy_action(action).pressed.emit()
	_messages.append(_hud._toast.text)
	await process_frame


func _stance() -> Diplomacy.Stance:
	return _d.get_stance(Unit.PLAYER_TEAM, _team)


func _rel() -> float:
	return _d.get_relation(_team)


func _set_rel(value: float) -> void:
	_d.change_relation(_team, value - _rel(), "тест")


func _spawn(scene: PackedScene, near: Vector2i, team: int) -> Unit:
	var u := _world.spawn_unit(scene, _world.nav.walkable_cells_around(near, 1)[0], team)
	if u is Soldier:
		(u as Soldier).command_hold()
	return u


func _heard(fragment: String) -> bool:
	return _messages.any(func(m: String) -> bool: return m.contains(fragment))


func _run() -> void:
	print("Diplomacy tests (milestone 7.3)")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_events = false
	_main.spawn_ashen = false   # one rival: the Ashen Order has test_factions.gd   # world events have test_events.gd
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ledger = _main.get_node("ResourceLedger")
	_hud = _main.get_node("HUD")
	_ai = _main.rival
	_d = _main.diplomacy
	_team = _ai.profile.team
	_hud._toast.draw.connect(func() -> void: _messages.append(_hud._toast.text))
	_d.notified.connect(func(t: String) -> void: _messages.append(t))
	_ai.notified.connect(func(t: String) -> void: _messages.append(t))
	_ledger.add(G, 2000)
	_ledger.add(W, 2000)
	var player_hall := _world.get_building_at(_world.get_center_cell())
	var p := _ai.profile

	# --- Start: at war --------------------------------------------------------------------------
	_check(_stance() == Diplomacy.Stance.WAR and is_equal_approx(_rel(), p.start_relation),
		"the game starts at war with the Stone Alliance, relation %d" % roundi(p.start_relation))
	_check(_hud.get_diplomacy_button().text == "Каменный союз: Война", "the top bar shows the stance (%s)" % _hud.get_diplomacy_button().text)
	var ai_sword: Soldier = _ai.get_army()[0]
	var mine := _spawn(SWORD_SCENE, _world.get_center_cell() + Vector2i(0, 6), Unit.PLAYER_TEAM) as Soldier
	_check(mine.is_enemy_of(ai_sword) and ai_sword._ring.texture == Unit.ENEMY_RING, "at war their units are enemies with a red ring")
	_check(_world.are_enemies(Unit.PLAYER_TEAM, Unit.NEUTRAL_TEAM) and _world.are_enemies(_team, Unit.NEUTRAL_TEAM),
		"creeps are everybody's enemies")

	# --- The window ---------------------------------------------------------------------------
	_key(KEY_F3)
	await process_frame
	_check(_hud.is_diplomacy_open() and _hud.get_diplomacy_action(&"truce").visible and not _hud.get_diplomacy_action(&"alliance").visible,
		"F3 opens the diplomacy window: a truce can be proposed, an alliance not yet")
	_check(_hud.get_diplomacy_text().contains("Война") and _hud.get_diplomacy_text().contains("%+d" % roundi(p.start_relation)),
		"it shows the stance and the relation (%s)" % _hud.get_diplomacy_text().get_slice(" | ", 1))

	# --- A truce is refused, gifts help -------------------------------------------------------------
	await _press(&"truce")
	_check(_stance() == Diplomacy.Stance.WAR and _heard("отказывает"), "at %d they refuse a truce, and say why" % roundi(_rel()))
	await _press(&"truce")
	_check(_heard("не торопить"), "asking again at once: they ask not to rush them")
	var gold0 := _ledger.get_amount(G)
	var ai_gold0 := _ai.ledger.get_amount(G)
	var rel0 := _rel()
	await _press(&"gift_gold")
	_check(_ledger.get_amount(G) == gold0 - 100 and _ai.ledger.get_amount(G) == ai_gold0 + 100, "a gift of 100 gold moves from you to them")
	_check(is_equal_approx(_rel(), rel0 + 10.0) and _heard("принимает подарок"), "and raises the relation by 10")
	await _press(&"gift_wood")
	_check(is_equal_approx(_rel(), rel0 + 10.0) and _heard("Следующий подарок"), "one gift at a time (a cooldown)")
	_ai._last_gift = -INF
	await _press(&"gift_wood")
	_check(is_equal_approx(_rel(), rel0 + 20.0), "a second gift later: %d" % roundi(_rel()))
	_check(_d.get_log(_team)[0][0] == "Ваши подарки" and roundi(_d.get_log(_team)[0][1]) == 20, "the window lists the reasons (gifts +20)")

	# --- A truce: the wave goes home, nobody fights ----------------------------------------------------
	for s in _ai.get_army():
		(s as Soldier).command_stop()
	for i in maxi(0, p.attack_army_size - _ai.get_army().size()):
		(_spawn(SWORD_SCENE, _world.free_cell_near(_ai.hall), _team) as Soldier).command_stop()
	_ai.state = AIController.State.PEACE
	_ai.next_attack_time = _ai.elapsed
	_ai.think()
	_check(_ai.state == AIController.State.ATTACKING, "(an attack wave is on the march)")
	_ai._refused.clear()
	await _press(&"truce")
	_check(_stance() == Diplomacy.Stance.TRUCE and _heard("принимает перемирие"), "at %d they accept the truce" % roundi(_rel()))
	_check(_ai.state == AIController.State.PEACE and _ai.wave.is_empty(), "the attack wave turns back")
	_check(not mine.is_enemy_of(ai_sword) and not _world.are_enemies(_team, Unit.PLAYER_TEAM), "in a truce nobody is an enemy")
	_check(ai_sword._ring.texture != Unit.ENEMY_RING, "their ring is no longer red")
	var guest := _spawn(SWORD_SCENE, _ai.hall.center_cell + Vector2i(-5, 4), Unit.PLAYER_TEAM)
	_check(not _ai.get_threats().has(guest), "your units near their town are no threat in a truce")
	_ai.next_attack_time = _ai.elapsed
	_ai.think()
	_check(_ai.state != AIController.State.ATTACKING, "no attacks in a truce")
	guest.take_damage(100000)
	var r1 := _rel()
	for i in 6:
		_ai._manage_diplomacy()
	_check(_rel() > r1, "each minute of peace improves the relation")
	_check(_hud.get_diplomacy_action(&"alliance").visible and _hud.get_diplomacy_action(&"war").visible
		and not _hud.get_diplomacy_action(&"truce").visible, "the window now offers an alliance or war")

	# --- Alliance --------------------------------------------------------------------------------
	await _press(&"alliance")
	_check(_stance() == Diplomacy.Stance.TRUCE and _heard("союз — при отношениях"), "an alliance needs a relation of %d" % roundi(p.alliance_relation))
	_set_rel(70.0)
	_ai._refused.clear()
	await _press(&"alliance")
	_check(_stance() == Diplomacy.Stance.TRUCE and _heard("продержаться"), "and a truce of %d s" % roundi(p.alliance_min_truce))
	_d._since[_team] = p.alliance_min_truce + 1.0
	_ai._refused.clear()
	await _press(&"alliance")
	_check(_stance() == Diplomacy.Stance.ALLIANCE and _heard("Союз с Каменный союз заключён") or _heard("Союз с"), "the alliance is signed")
	await process_frame
	_check(ai_sword.visible and _ai.hall.visible, "allies share vision: their units and town are seen")
	_check(ai_sword._ring.self_modulate.b > 0.9 and ai_sword._ring.self_modulate.r < 0.7, "allies have a blue ring")
	var wolf := _spawn(WOLF_SCENE, _world.get_center_cell() + Vector2i(3, 5), Unit.NEUTRAL_TEAM)
	_check(_ai.get_threats().has(wolf), "allies defend your town against creeps")
	wolf.take_damage(100000)
	_set_rel(20.0)
	_ai._manage_diplomacy()
	_check(_stance() == Diplomacy.Stance.TRUCE and _heard("разрывает союз"), "below %d they leave the alliance (the truce stays)" % roundi(p.break_alliance_relation))

	# --- Warning, then war --------------------------------------------------------------------------
	_set_rel(p.warn_relation - 1.0)
	_ai._manage_diplomacy()
	_check(_heard("недоволен"), "a falling relation brings a warning first")
	_set_rel(p.war_relation - 1.0)
	_ai._manage_diplomacy()
	_check(_stance() == Diplomacy.Stance.WAR and _heard("объявляет вам войну"), "below %d they declare war" % roundi(p.war_relation))
	_check(_ai.next_attack_time >= _ai.elapsed + p.war_grace - 1.0, "the first attack waits %d s (time to prepare)" % roundi(p.war_grace))
	_check(mine.is_enemy_of(ai_sword) and ai_sword._ring.texture == Unit.ENEMY_RING, "enemies again")

	# --- What the player's deeds do -------------------------------------------------------------------
	var r2 := _rel()
	var victim := _spawn(SWORD_SCENE, _ai.hall.center_cell + Vector2i(-6, 5), _team)
	victim.take_damage(100000, mine)
	_check(is_equal_approx(_rel(), r2 - p.kill_penalty), "killing their soldier: %+d" % roundi(-p.kill_penalty))
	var their_hero := _spawn(KNIGHT_SCENE, _ai.hall.center_cell + Vector2i(-6, 6), _team)
	their_hero.take_damage(100000, mine)
	_check(is_equal_approx(_rel(), r2 - p.kill_penalty - p.hero_kill_penalty), "killing their hero: %+d" % roundi(-p.hero_kill_penalty))
	var r3 := _rel()
	var creep := _spawn(WOLF_SCENE, _ai.hall.center_cell + Vector2i(-5, 3), Unit.NEUTRAL_TEAM)
	creep.take_damage(100000, mine)
	_check(is_equal_approx(_rel(), r3 + p.help_bonus), "killing creeps near their town counts as help: %+d" % roundi(p.help_bonus))
	var r4 := _rel()
	for i in 12:
		_spawn(SWORD_SCENE, _world.free_cell_near(_ai.hall), _team)
	_ai._manage_diplomacy()
	_check(_rel() < r4 and _d.get_log(_team)[0][0] == "Их армия сильнее вашей", "a much stronger neighbour grows hostile")

	# --- Their offer after a broken wave -------------------------------------------------------------
	_set_rel(-10.0)
	_ai._retreat("Каменный союз отступает")
	_ai._manage_diplomacy()
	_check(_d.get_offer(_team) == &"truce" and _heard("предлагает перемирие"), "after a broken wave they offer a truce")
	await process_frame
	_check(_hud.get_diplomacy_action(&"accept").is_visible_in_tree() and _hud.get_diplomacy_action(&"decline").is_visible_in_tree(),
		"the window shows the offer with «accept» / «decline»")
	var r5 := _rel()
	await _press(&"decline")
	_check(_d.get_offer(_team) == &"" and is_equal_approx(_rel(), r5 - 3.0) and _stance() == Diplomacy.Stance.WAR, "declining costs 3")
	_d.make_offer(_team, &"truce", "")
	await _press(&"accept")
	_check(_stance() == Diplomacy.Stance.TRUCE, "accepting brings the truce")

	# --- The player breaks the treaty ------------------------------------------------------------------
	var r6 := _rel()
	await _press(&"war")
	_check(_stance() == Diplomacy.Stance.WAR and is_equal_approx(_rel(), r6 - p.betrayal_penalty), "declaring war yourself: %+d" % roundi(-p.betrayal_penalty))
	_key(KEY_ESCAPE)
	await process_frame
	_check(not _hud.is_diplomacy_open(), "Esc closes the window")
	_check(player_hall != null, "the player's town still stands")
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
