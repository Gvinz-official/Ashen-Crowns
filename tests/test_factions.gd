extends SceneTree
## The second rival faction: the Ashen Order in the Ashen Lands — its own
## temple, acolytes, fire priests and prophet; a profile-driven AI that
## builds and trains its own units; three-way diplomacy (each faction on its
## own, the two rivals at war with each other); waves aimed at the nearest
## enemy town; victory only when every rival is beaten or allied.
##   godot --headless --path . --script res://tests/test_factions.gd

const TIME_SCALE := 10.0
const G := ResourceType.Type.GOLD
const W := ResourceType.Type.WOOD
const SWORD_SCENE := preload("res://scenes/units/swordsman.tscn")
const PRIEST_SCENE := preload("res://scenes/units/fire_priest.tscn")
const FIRE_ALTAR_SCENE := preload("res://scenes/buildings/fire_altar.tscn")
const PROPHET := preload("res://data/heroes/ashen_prophet.tres")
const ACOLYTE := preload("res://data/units/acolyte.tres")
const PRIEST := preload("res://data/units/fire_priest.tres")

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _ledger: ResourceLedger
var _hud: HUD
var _d: Diplomacy
var _stone: AIController
var _ashen: AIController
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


func _heard(fragment: String) -> bool:
	return _messages.any(func(m: String) -> bool: return m.contains(fragment))


func _built(ai: AIController, name: String) -> int:
	return ai.get_buildings().filter(func(b: Building) -> bool: return b.data.display_name == name and b.is_constructed).size()


func _run() -> void:
	print("Faction tests (the Ashen Order)")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_events = false
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ledger = _main.get_node("ResourceLedger")
	_hud = _main.get_node("HUD")
	_d = _main.diplomacy
	_stone = _main.rival
	_ashen = _main.rivals[1] if _main.rivals.size() > 1 else null
	_hud._toast.draw.connect(func() -> void: _messages.append(_hud._toast.text))
	for ai in _main.rivals:
		ai.notified.connect(func(t: String) -> void: _messages.append(t))
	_main.match_rules.notified.connect(func(t: String) -> void: _messages.append(t))
	var player_hall := _world.get_building_at(_world.get_center_cell())

	# --- The Stone Alliance's own look (granite, slate, peak arms) -------------------------------
	var stone_sprite := _stone.hall.get_node(^"Sprite") as Sprite2D
	_check(stone_sprite.texture.resource_path.ends_with("town_hall_stone.png") and stone_sprite.self_modulate == Color.WHITE,
		"the Stone Alliance's town hall is its own granite sprite, not a tinted Esterval one")
	var stone_units: Array = _stone.get_units(Worker) + _stone.get_army()
	_check(not stone_units.is_empty() and stone_units.all(func(u: Unit) -> bool:
		return (u.get_node(^"Sprite") as Sprite2D).texture.resource_path.ends_with("_stone.png")),
		"its workers and soldiers wear its colours (%d units)" % stone_units.size())
	var own_sprite := player_hall.get_node(^"Sprite") as Sprite2D
	_check(own_sprite.texture.resource_path.ends_with("town_hall.png"), "your own town hall keeps Esterval's look")

	# --- The Ashen Order on the map -----------------------------------------------------------
	_check(_main.rivals.size() == 2 and _ashen != null and _ashen.profile.team == 3, "two rival factions: the Stone Alliance and the Ashen Order")
	_check(_ashen.hall.data.display_name == "Храм пепла" and _world.map_data.get_region(_ashen.hall.center_cell) == Regions.Region.ASHEN_LANDS,
		"the Ashen Order's temple stands in the Ashen Lands")
	_check(not _world.nav.find_path(_world.free_cell_near(player_hall), _world.free_cell_near(_ashen.hall)).is_empty(),
		"its town is connected with yours by land")
	_check(_ashen.get_units(Worker).all(func(u: Worker) -> bool: return u.data == ACOLYTE)
		and _ashen.get_army().all(func(u: Soldier) -> bool: return u.data == PRIEST) and _ashen.get_army().size() == 2,
		"it starts with its own acolytes and fire priests")
	_check(not _world.find_gold_mines_near(_ashen.hall.center_cell, 10).is_empty() and _world.get_camps().all(
		func(c: CreepCamp) -> bool: return c.mine == null or Vector2(c.cell - _ashen.hall.center_cell).length() >= 12.0),
		"it has a home mine and no creep camp next to its town")

	# --- Three-way diplomacy ---------------------------------------------------------------------
	_check(_d.get_stance(Unit.PLAYER_TEAM, 3) == Diplomacy.Stance.WAR and _d.get_stance(2, 3) == Diplomacy.Stance.WAR,
		"at the start everyone is at war: you with both, and the rivals with each other")
	var buttons := _hud.get_diplomacy_buttons()
	_check(buttons.size() == 2 and buttons[1].text == "Пепельный орден: Война", "the top bar has a stance button per faction (%s)" % buttons[1].text)
	buttons[1].pressed.emit()
	await process_frame
	_check(_hud.is_diplomacy_open() and _hud.get_diplomacy_rival() == _ashen and _hud.get_diplomacy_text().contains("Война"),
		"its button opens the window on the Ashen Order")
	var stone_rel := _d.get_relation(2)
	var ashen_rel := _d.get_relation(3)
	_ledger.add(G, 1000)
	_hud.get_diplomacy_action(&"gift_gold").pressed.emit()
	await process_frame
	_check(_d.get_relation(3) > ashen_rel and is_equal_approx(_d.get_relation(2), stone_rel), "a gift in that window goes to the Ashen Order only")
	_ashen._last_gift = -INF
	_hud.get_diplomacy_action(&"gift_gold").pressed.emit()
	await process_frame
	_hud.get_diplomacy_action(&"truce").pressed.emit()
	await process_frame
	_check(_d.get_stance(Unit.PLAYER_TEAM, 3) == Diplomacy.Stance.TRUCE and _d.get_stance(Unit.PLAYER_TEAM, 2) == Diplomacy.Stance.WAR,
		"a truce with the Ashen Order, still at war with the Stone Alliance")
	buttons[0].pressed.emit()
	await process_frame
	_check(_hud.get_diplomacy_rival() == _stone and _hud.get_diplomacy_action(&"truce").visible, "the other button switches the window to the Stone Alliance")
	_hud.toggle_diplomacy()

	# --- Waves go for the nearest enemy town -------------------------------------------------------
	_check(_ashen.get_attack_target() == _stone.hall, "in a truce with you, the Ashen Order marches on the Stone Alliance")
	_check(_stone.get_attack_target() == player_hall, "the Stone Alliance, at war with you, comes for your town (the nearest enemy)")
	_d.set_stance(2, Diplomacy.Stance.TRUCE)
	_check(_stone.get_attack_target() == _ashen.hall, "at peace with you, it turns on the Ashen Order")
	_d.set_stance(2, Diplomacy.Stance.WAR)

	# --- The rivals fight each other ----------------------------------------------------------------
	var priest: Soldier = _ashen.get_army()[0]
	var sword := _world.spawn_unit(SWORD_SCENE, _world.nav.nearest_walkable(priest.get_cell() + Vector2i(3, 0), 3), 2) as Soldier
	_check(priest.is_enemy_of(sword) and sword.is_enemy_of(priest), "their soldiers are enemies")
	Engine.time_scale = TIME_SCALE
	var hp := sword.health
	var shot := await _wait_until(func() -> bool: return not is_instance_valid(sword) or sword.health < hp, 15.0)
	_check(shot, "a fire priest attacks a Stone Alliance swordsman")
	_check(PRIEST.attack_range >= 120.0, "fire priests strike from afar (range %d)" % roundi(PRIEST.attack_range))
	if is_instance_valid(sword):
		sword.take_damage(100000)

	# --- The Ashen AI builds and trains its own units ----------------------------------------------------
	_ashen.ledger.add(G, 3000)
	_ashen.ledger.add(W, 2000)
	var grew := await _wait_until(func() -> bool: return _built(_ashen, "Келья") >= 1 and _built(_ashen, "Святилище огня") >= 1, 240.0)
	_check(grew, "it builds cells and a fire sanctum from its own build order")
	var trained := await _wait_until(func() -> bool:
		return _ashen.get_army().size() >= 4 and _ashen.get_army().all(func(u: Soldier) -> bool: return u.data == PRIEST), 240.0)
	_check(trained, "and trains fire priests there (%d)" % _ashen.get_army().size())
	_check(_ashen.get_units(Worker).size() > 3 and _ashen.get_units(Worker).all(func(u: Worker) -> bool: return u.data == ACOLYTE),
		"and acolytes in its temple (%d)" % _ashen.get_units(Worker).size())
	var altar := _world.place_building(FIRE_ALTAR_SCENE, _ashen._find_spot(FIRE_ALTAR_SCENE.instantiate().data), _ashen.ledger, true, 3)
	_ashen.think()
	var hired := await _wait_until(func() -> bool: return not _ashen.get_heroes().is_empty(), 60.0)
	_check(hired and _ashen.get_heroes()[0].data == PROPHET and altar.data.display_name == "Алтарь пламени",
		"its Altar of Flame calls the Ashen Prophet (%s)" % (_ashen.get_heroes()[0].get_display_name() if hired else "—"))
	Engine.time_scale = 1.0

	# --- Victory needs every rival -------------------------------------------------------------------------
	var over: Array = []
	_main.match_rules.game_over.connect(func(v: bool, why: String) -> void: over.append([v, why]))
	_stone.hall.take_damage(100000)
	await process_frame
	_check(_stone.defeated and over.is_empty() and _heard("Пала столица: Каменный союз"), "the Stone Alliance falls: not over yet, the Ashen Order stands")
	_check(_ashen.get_attack_target() == null, "with the Stone Alliance gone and a truce with you, the Ashen Order has no one to attack")
	_d.set_stance(3, Diplomacy.Stance.ALLIANCE)
	_d._since[3] = MatchRules.ALLIANCE_VICTORY_TIME + 1.0
	await process_frame
	await process_frame
	_check(not over.is_empty() and over[0][0] and over[0][1].contains("союзниками"),
		"one beaten, one a long ally: a mixed victory (%s)" % (over[0][1] if not over.is_empty() else "—"))
	paused = false
	_finish()


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
