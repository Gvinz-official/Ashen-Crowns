extends SceneTree
## Stage Э4: heroes — the altar, hiring, experience and levels, abilities
## (learning, casting, auras, the ultimate), death and revival, the HUD.
##   godot --headless --path . --script res://tests/test_heroes.gd

const TIME_SCALE := 8.0
const G := ResourceType.Type.GOLD
const W := ResourceType.Type.WOOD
const ALTAR_SCENE := preload("res://scenes/buildings/altar.tscn")
const KNIGHT_SCENE := preload("res://scenes/heroes/ash_knight.tscn")
const SEER_SCENE := preload("res://scenes/heroes/dawn_seer.tscn")
const SWORD_SCENE := preload("res://scenes/units/swordsman.tscn")
const BANDIT_SCENE := preload("res://scenes/units/bandit.tscn")
const WOLF := preload("res://data/units/ash_wolf.tres")
const WOLF_SCENE := preload("res://scenes/units/ash_wolf.tscn")
const BOAR_SCENE := preload("res://scenes/units/tusked_boar.tscn")
const KNIGHT := preload("res://data/heroes/ash_knight.tres")
const SEER := preload("res://data/heroes/dawn_seer.tres")

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _ledger: ResourceLedger
var _selection: SelectionController
var _camera: RTSCamera
var _hud: HUD
var _card: CommandCard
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


func _click(world_pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = _camera.get_viewport().get_canvas_transform() * world_pos
	root.push_input(ev, true)
	var up := ev.duplicate() as InputEventMouseButton
	up.pressed = false
	root.push_input(up, true)


func _slots() -> Dictionary:
	var d := {}
	for i in CommandCard.SLOTS:
		var b := _card.get_button_at(i)
		if b != null:
			d[i] = CommandCard.hotkey_of(b)
	return d


func _select(node: Node2D) -> void:
	_selection.select(node)
	await process_frame
	await process_frame


func _spawn(scene: PackedScene, near: Vector2i, team: int) -> Unit:
	var cell := _world.nav.walkable_cells_around(near, 1)[0]
	var u := _world.spawn_unit(scene, cell, team)
	if u is Soldier:
		(u as Soldier).command_hold()
	return u


func _show(at: Vector2) -> void:
	_camera.global_position = at
	_world.fog.update_now()
	await process_frame


func _ability(hero: Hero, index: int) -> AbilityData:
	return hero.get_abilities()[index]


func _run() -> void:
	print("Hero tests (stage Э4)")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_events = false   # world events have test_events.gd
	_main.spawn_rival = false
	_main.spawn_creeps = false
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ledger = _main.get_node("ResourceLedger")
	_selection = _main.get_node("SelectionController")
	_camera = _main.get_node("Camera")
	_hud = _main.get_node("HUD")
	_card = _hud.get_card()
	_hud._toast.draw.connect(func() -> void: _messages.append(_hud._toast.text))
	Engine.time_scale = TIME_SCALE
	_ledger.add(G, 5000)
	_ledger.add(W, 3000)
	var hall := _world.get_building_at(_world.get_center_cell())
	for i in 3:   # food for two heroes
		_world.place_building(load("res://scenes/buildings/house.tscn"), _free_spot(load("res://data/buildings/house.tres")), _ledger)

	# --- The altar -------------------------------------------------------------------------
	var catalog: BuildingCatalog = load("res://data/buildings/catalog.tres")
	var altar_index := -1
	for i in catalog.size():
		if catalog.get_scene(i) == ALTAR_SCENE:
			altar_index = i
	_check(altar_index >= 0 and catalog.get_data(altar_index).hotkey == "T", "the Altar of Crowns is in the build list (T)")
	var altar_data: BuildingData = catalog.get_data(altar_index)
	var altar := _world.place_building(ALTAR_SCENE, _free_spot(altar_data), _ledger)
	await _select(altar)
	_check(_slots().get(0) == "K" and _slots().get(1) == "F" and _slots().get(11) == "Esc",
		"altar card: hire the Ash Knight K, the Dawn Seer F, cancel Esc (%s)" % str(_slots()))
	var gold0 := _ledger.get_amount(G)
	var food0 := _world.get_food_used()
	_key(KEY_K)
	await process_frame
	_check(altar.queue.size() == 1 and _ledger.get_amount(G) == gold0 - 280, "K hires the knight: 280 gold, 60 wood")
	_check(altar.get_train_error(KNIGHT_SCENE) == "Этот герой уже призван", "each hero only once («%s»)" % altar.get_train_error(KNIGHT_SCENE))
	var hired := await _wait_until(func() -> bool: return not _world.get_heroes(Unit.PLAYER_TEAM).is_empty(), 60.0)
	var knight: Hero = _world.get_heroes(Unit.PLAYER_TEAM)[0] if hired else null
	_check(hired and knight.data == KNIGHT, "the knight steps out of the altar after training")
	_check(knight.proper_name in KNIGHT.proper_names and knight.get_display_name() == knight.proper_name,
		"the hero has a name of their own (%s)" % knight.proper_name)
	_check(knight.level == 1 and knight.skill_points == 1 and knight.mana == knight.get_max_mana(),
		"level 1, one skill point, full mana")
	_check(_world.get_food_used() == food0 + 5, "a hero takes 5 food")
	_check(_messages.any(func(m: String) -> bool: return m.begins_with("Призван герой")), "the player is told a hero joined")
	await _select(altar)
	_check(not _slots().values().has("K") and _slots().get(0) == "F", "the knight's hire button leaves the altar card")
	await _wait(0.3)
	_check(_hud.get_hero_bar_button(0) != null and _hud.get_hero_bar_button(0).visible, "the hero's portrait appears top left")

	# --- Hero card and learning ----------------------------------------------------------------
	await _show(knight.global_position)
	await _select(knight)
	var slots := _slots()
	_check(slots.get(0) == "M" and slots.get(3) == "Q" and slots.get(7) == "O"
		and slots.get(8) == "C" and slots.get(9) == "V" and slots.get(10) == "E" and slots.get(11) == "U",
		"hero card: orders, «learn» O, abilities C V E U (%s)" % str(slots))
	_check(_hud.get_ability_button(0).disabled and _hud.get_xp_text().begins_with("Опыт 0 / 200")
		and _hud.get_mana_text() == "180 / 180", "abilities not learned yet; experience and mana shown (%s, %s)" % [_hud.get_xp_text(), _hud.get_mana_text()])
	_key(KEY_O)
	await process_frame
	_check(_hud.is_learn_open() and _slots().get(0) == "C" and _slots().get(11) == "Esc", "O opens the ability list")
	_check(_hud.get_learn_button(3).disabled and _hud.get_learn_button(3).tooltip_text.contains("уровень героя 6"),
		"the ultimate needs hero level 6")
	_key(KEY_C)
	await process_frame
	await process_frame
	var blow := _ability(knight, 0)
	_check(knight.ability_level(blow) == 1 and knight.skill_points == 0 and not _hud.is_learn_open(),
		"C learns «Сокрушающий удар», the list closes when points run out")
	_check(not _hud.get_ability_button(0).disabled, "the learned ability is ready on the card")
	_check(knight.get_learn_error(blow) == "Нет очков навыков", "no points: nothing more to learn")

	# --- Experience and levels -------------------------------------------------------------------
	var wolf := _spawn(WOLF_SCENE, knight.get_cell() + Vector2i(2, 0), Unit.NEUTRAL_TEAM)
	wolf.take_damage(10000, knight)
	_check(knight.experience == WOLF.xp_reward if WOLF.xp_reward > 0 else knight.experience == roundi(WOLF.max_health * 0.4),
		"killing a wolf gives experience (%d)" % knight.experience)
	var hp_before := knight.get_max_health()
	var dmg_before := knight.get_attack_damage()
	knight.add_experience(200 - knight.experience)
	_check(knight.level == 2 and knight.skill_points == 1, "200 experience: level 2 and a new skill point")
	_check(knight.get_max_health() == hp_before + KNIGHT.health_per_level and knight.get_attack_damage() > dmg_before,
		"a level adds health and damage (%d → %d HP)" % [hp_before, knight.get_max_health()])
	_check(knight.get_learn_error(blow) == "Нужен уровень героя 3", "ability level 2 needs hero level 3")

	# --- Casting: a targeted stun ----------------------------------------------------------------
	var bandit := _spawn(BOAR_SCENE, knight.get_cell() + Vector2i(1, 1), Unit.NEUTRAL_TEAM)
	await _show(knight.global_position)
	await _select(knight)
	var mana0 := knight.mana
	var hp0 := bandit.health
	_key(KEY_C)
	await process_frame
	_check(_selection.get_target_mode() == &"cast" and _hud._toast.text.begins_with("Сокрушающий удар"),
		"C arms the ability, the hint says what to click")
	_click(bandit.global_position + Vector2(0, -8))
	var struck := await _wait_until(func() -> bool: return bandit.is_dead or bandit.health < hp0, 6.0)
	_check(struck and bandit.is_stunned(), "a click on the enemy: damage and stun (%d → %d HP)" % [hp0, bandit.health])
	_check(absf(knight.mana - (mana0 - 70)) < 3.0 and knight.get_cooldown(blow) > 0.0, "the cast costs 70 mana and starts the cooldown")
	_check(knight.get_cast_error(blow).begins_with("Перезарядка"), "a second cast waits for the cooldown")
	await _wait(0.4)
	_check(_card.get_button_at(8).get_node_or_null(^"Cooldown") != null, "the card shows the cooldown")
	_check(not bandit.is_stunned() or await _wait_until(func() -> bool: return not bandit.is_stunned(), 4.0), "the stun wears off")
	bandit.take_damage(10000)

	# --- Aura and war cry ------------------------------------------------------------------------
	var sword := _spawn(SWORD_SCENE, knight.get_cell() + Vector2i(0, 2), Unit.PLAYER_TEAM) as Soldier
	var armor0 := sword.get_armor()
	knight.learn(_ability(knight, 1))
	await _wait(0.8)
	_check(sword.get_armor() == armor0 + 1, "«Знамя стойкости»: nearby allies get +1 armour (%d → %d)" % [armor0, sword.get_armor()])
	knight.add_experience(500 - knight.experience)   # level 3
	knight.learn(_ability(knight, 2))
	var sword_dmg := sword.get_attack_damage()
	await _select(knight)
	_key(KEY_E)
	await process_frame
	_check(sword.has_buff(&"battle_cry") and sword.get_attack_damage() == roundi(sword_dmg * 1.2),
		"E «Боевой клич» goes off at once: allies hit 20%% harder (%d → %d)" % [sword_dmg, sword.get_attack_damage()])

	# --- The ultimate --------------------------------------------------------------------------
	knight.add_experience(2000 - knight.experience)   # level 6
	_check(knight.level == 6 and knight.skill_points == 3, "level 6 with 3 unspent points")
	_check(knight.learn(_ability(knight, 3)) == "", "the ultimate can be learned at level 6")
	knight.mana = knight.get_max_mana()
	_check(knight.command_cast(_ability(knight, 3)) == "" and knight.has_buff(&"last_stand"), "«Последний рубеж» goes off")
	var probe := knight.health
	knight.take_damage(100)
	var taken := probe - knight.health
	_check(taken == roundi((100 - knight.get_armor()) * 0.5), "the knight takes half damage (%d)" % taken)

	# --- The seer: heal, a ranged bolt, the starfall ----------------------------------------------
	await _select(altar)
	_key(KEY_F)
	await process_frame
	var seer_ready := await _wait_until(func() -> bool: return _world.get_heroes(Unit.PLAYER_TEAM).size() == 2, 60.0)
	var seer: Hero = _world.get_heroes(Unit.PLAYER_TEAM).filter(func(h: Hero) -> bool: return h.data == SEER)[0] if seer_ready else null
	_check(seer_ready, "the Dawn Seer joins as the second hero")
	_check(altar.get_train_error(KNIGHT_SCENE) != "", "no more heroes: both are taken")
	seer.learn(_ability(seer, 1))   # healing light
	sword.take_damage(80)
	var hurt := sword.health
	seer.global_position = sword.global_position + Vector2(60, 0)
	seer._cell = _world.world_to_cell(seer.global_position)
	await _show(seer.global_position)
	await _select(seer)
	_key(KEY_E)
	await process_frame
	_click(sword.global_position + Vector2(0, -8))
	var healed := await _wait_until(func() -> bool: return sword.health > hurt, 4.0)
	_check(healed, "E + click on an ally: «Свет исцеления» restores health (%d → %d)" % [hurt, sword.health])
	seer.add_experience(200)
	seer.learn(_ability(seer, 0))   # dawn spark
	var far: Unit = null
	for dx in range(-11, 12):
		for dy in range(-11, 12):
			var c := seer.get_cell() + Vector2i(dx, dy)
			if far == null and maxi(absi(dx), absi(dy)) >= 8 and _world.nav.is_walkable(c) and not _world.nav.find_path(seer.get_cell(), c).is_empty():
				far = _world.spawn_unit(BANDIT_SCENE, c, Unit.NEUTRAL_TEAM)
	(far as Soldier).command_hold()
	var far_hp := far.health
	_check(seer.command_cast(_ability(seer, 0), far) == "", "the bolt is ordered at a far enemy")
	var hit := await _wait_until(func() -> bool: return far.health < far_hp or far.is_dead, 12.0)
	_check(hit and seer.global_position.distance_to(far.global_position) <= _ability(seer, 0).cast_range + 4.0,
		"the seer walks into range and casts (%d → %d HP)" % [far_hp, far.health])
	far.take_damage(10000)
	seer.add_experience(2000)
	seer.learn(_ability(seer, 3))
	seer.mana = seer.get_max_mana()
	var spot := seer.global_position + Vector2(120, 40)
	var foes: Array[Unit] = []
	for i in 3:
		foes.append(_spawn(WOLF_SCENE, _world.world_to_cell(spot) + Vector2i(i - 1, 0), Unit.NEUTRAL_TEAM))
	_check(seer.command_cast(_ability(seer, 3), null, spot) == "", "«Звездопад» is cast on the ground")
	await _wait(5.5)
	_check(foes.all(func(u: Variant) -> bool: return not is_instance_valid(u) or (u as Unit).is_dead), "five waves of stars kill the wolves in the area")

	# --- Shared experience, creep penalty -------------------------------------------------------
	var k0 := knight.experience
	var s0 := seer.experience
	knight.global_position = seer.global_position + Vector2(40, 0)
	var shared := _spawn(SWORD_SCENE, seer.get_cell() + Vector2i(0, 3), 2)
	shared.take_damage(10000, seer)
	var each := roundi(shared.get_xp_value() / 2.0)
	_check(knight.experience - k0 == each and seer.experience - s0 == each,
		"two heroes nearby share the experience (%d each)" % each)
	var creep := _spawn(WOLF_SCENE, seer.get_cell() + Vector2i(0, 3), Unit.NEUTRAL_TEAM)
	var k1 := knight.experience
	knight.global_position = seer.global_position + Vector2(900, 0)
	creep.take_damage(10000, seer)
	_check(seer.experience - (s0 + each) == roundi(creep.get_xp_value() * Hero.CREEP_XP_FACTOR[seer.level - 1]) and knight.experience == k1,
		"creeps give less to a high-level hero; a far hero gets nothing")

	# --- Death and revival ---------------------------------------------------------------------
	knight.global_position = _world.cell_to_world(knight.get_cell())
	var level := knight.level
	var learned := knight.ability_levels.duplicate()
	var food1 := _world.get_food_used()
	knight.take_damage(100000)
	await _wait(1.0)
	_check(knight.is_dead and is_instance_valid(knight) and not knight.visible, "a fallen hero leaves the field but is not lost")
	_check(_world.get_food_used() == food1 - 5, "a fallen hero frees its food")
	_check(_messages.any(func(m: String) -> bool: return m.begins_with("Пал герой")), "the player is told the hero fell")
	await _wait(0.3)
	_check(_hud.get_hero_bar_button(0).modulate.r < 0.6, "its portrait greys out")
	await _select(altar)
	_check(_hud.get_revive_buttons().size() == 1 and _slots().get(4) == "K", "the altar offers to revive it (K)")
	var cost := Building.get_revive_cost(knight)
	_check(cost[G] == roundi(280 * (0.4 + 0.1 * level)), "revival costs more for a higher level (%d gold)" % cost[G])
	var gold1 := _ledger.get_amount(G)
	_key(KEY_K)
	await process_frame
	_check(altar.reviving == knight and _ledger.get_amount(G) == gold1 - cost[G], "K starts the revival")
	_key(KEY_ESCAPE)
	await process_frame
	_check(altar.reviving == null and _ledger.get_amount(G) == gold1, "Esc cancels it with a refund")
	_key(KEY_K)
	await process_frame
	var back := await _wait_until(func() -> bool: return not knight.is_dead, Building.get_revive_time(knight) + 10.0)
	_check(back and knight.visible and knight.health == knight.get_max_health(), "the hero returns at the altar with full health")
	_check(knight.level == level and knight.ability_levels == learned, "level and abilities are kept")
	_check(knight.global_position.distance_to(altar.global_position) < 200.0, "it stands next to the altar")
	_check(_messages.any(func(m: String) -> bool: return m.begins_with("Герой вернулся")), "the player is told the hero is back")
	_finish()


## A free spot for `data` near the Town Hall.
func _free_spot(data: BuildingData) -> Vector2i:
	for r in range(4, 20):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := _world.get_center_cell() + Vector2i(dx, dy)
				if _world.can_place(data, c):
					return c
	return Vector2i(-1, -1)


func _finish() -> void:
	Engine.time_scale = 1.0
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
