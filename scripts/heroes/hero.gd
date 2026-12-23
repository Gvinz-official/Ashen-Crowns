class_name Hero
extends Soldier
## A hero (stage Э4): a strong unit that grows with experience.
##
## - Levels 1..10. Experience comes from enemies killed near the hero by its
##   team (shared between the team's heroes in XP_RANGE); creeps give less
##   to higher levels.
## - Each level: more health, damage, armour and mana, and one skill point.
## - Four abilities (HeroData.abilities): three basic ones with three levels
##   (hero level 1/3/5 needed) and the ultimate at level 6.
## - Mana regenerates; abilities have cooldowns. Targeted abilities walk the
##   hero into cast range first (order CAST), like an attack order.
## - Auras touch nearby allies every AURA_INTERVAL (the same aura from two
##   heroes does not stack).
## - Death does not free the hero: it waits, keeping level and abilities,
##   until an altar revives it.

signal leveled_up(hero: Hero, level: int)
signal experience_changed(hero: Hero)
signal mana_changed(hero: Hero)
signal ability_learned(hero: Hero, ability: AbilityData)
signal ability_cast(hero: Hero, ability: AbilityData)
signal revived(hero: Hero)
## An item was added, used up or moved (item shop).
signal inventory_changed(hero: Hero)

const MAX_LEVEL := 10
const ULTIMATE_LEVEL := 6
## A team has at most this many heroes (alive, dead or in training).
const MAX_HEROES := 2
## Total experience needed for level i + 1 (index i).
const XP_TABLE: Array[int] = [0, 200, 500, 900, 1400, 2000, 2700, 3500, 4400, 5400]
## Heroes of the killer's team within this distance share the experience.
const XP_RANGE := 600.0
## Share of creep experience by hero level (high levels must fight rivals).
const CREEP_XP_FACTOR: Array[float] = [1.0, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.35, 0.3, 0.25]
const AURA_INTERVAL := 0.5
const MANA_COLOR := Color(0.35, 0.55, 1.0)
## Inventory slots, like in classic hero RTS games.
const INVENTORY_SIZE := 6

var level: int = 1
var experience: int = 0
var skill_points: int = 1
var mana: float = 0.0
## The hero's own name, e.g. "Эдрик Пеплорук" (the class is data.display_name).
var proper_name: String = ""
## AbilityData -> learned level (0 = not learned).
var ability_levels: Dictionary = {}
## Items carried: ItemData or null per slot.
var inventory: Array = [null, null, null, null, null, null]

var _cooldowns: Dictionary = {}      # AbilityData -> seconds left
var _aura_timer: float = 0.0
var _cast: AbilityData
var _cast_unit: Unit
var _cast_point: Vector2
var _cast_cell: Vector2i = Vector2i(-1, -1)
var _death_tween: Tween
var _health_carry: float = 0.0


func _ready() -> void:
	super._ready()
	add_to_group(&"heroes")
	if proper_name == "" and not hero_data().proper_names.is_empty():
		var names := hero_data().proper_names
		proper_name = names[randi() % names.size()]
	mana = get_max_mana()


func hero_data() -> HeroData:
	return data as HeroData


func get_display_name() -> String:
	return proper_name if proper_name != "" else data.display_name


## "Пепельный рыцарь, ур. 3"
func get_title() -> String:
	return "%s, ур. %d" % [data.display_name, level]


# --- Stats ---------------------------------------------------------------------------

func get_max_health() -> int:
	return super.get_max_health() + hero_data().health_per_level * (level - 1) + roundi(_item_stat(&"health"))


func _base_damage() -> float:
	return data.attack_damage + hero_data().damage_per_level * (level - 1) + _item_stat(&"damage")


func _base_armor() -> int:
	return data.armor + floori(hero_data().armor_per_level * (level - 1)) + roundi(_item_stat(&"armor"))


# --- Inventory (item shop) --------------------------------------------------------------

## Sum of a passive stat over the carried items.
func _item_stat(stat: StringName) -> float:
	var total := 0.0
	for item: ItemData in inventory:
		if item != null:
			total += float(item.get(stat))
	return total


func has_free_slot() -> bool:
	return inventory.has(null)


## Puts `item` in the first free slot. Returns false when the bag is full.
func add_item(item: ItemData) -> bool:
	var slot := inventory.find(null)
	if slot < 0:
		return false
	inventory[slot] = item
	refresh_stats()
	inventory_changed.emit(self)
	return true


## Why the item in `slot` cannot be used now, or "".
func get_use_error(slot: int) -> String:
	var item: ItemData = inventory[slot] if slot >= 0 and slot < INVENTORY_SIZE else null
	if item == null:
		return "Ячейка пуста"
	if is_dead:
		return "Герой пал"
	match item.use:
		ItemData.Use.NONE:
			return "%s действует постоянно" % item.display_name
		ItemData.Use.HEAL:
			if health >= get_max_health():
				return "Здоровье и так полное"
		ItemData.Use.MANA:
			if mana >= get_max_mana():
				return "Мана и так полная"
		ItemData.Use.TELEPORT:
			if _home_hall() == null:
				return "Некуда возвращаться"
	return ""


## Uses the consumable in `slot`. Returns "" or why not.
func use_item(slot: int) -> String:
	var error := get_use_error(slot)
	if error != "":
		return error
	var item: ItemData = inventory[slot]
	var fx := world.get_fx_layer()
	match item.use:
		ItemData.Use.HEAL:
			AudioManager.world(&"heal", world, global_position)
			heal(roundi(item.amount))
			SpellFx.pillar(fx, global_position, Color(0.55, 1.0, 0.45), 0.6)
		ItemData.Use.MANA:
			AudioManager.world(&"spell", world, global_position)
			mana = minf(mana + item.amount, get_max_mana())
			SpellFx.pillar(fx, global_position, MANA_COLOR, 0.6)
			mana_changed.emit(self)
		ItemData.Use.TELEPORT:
			AudioManager.world(&"spell", world, global_position)
			SpellFx.ring(fx, global_position, 40.0, Color(0.6, 0.8, 1.0), 0.6)
			var cell := world.free_cell_near(_home_hall())
			command_stop()
			_cell = cell
			global_position = world.cell_to_world(cell)
			SpellFx.pillar(fx, global_position, Color(0.6, 0.8, 1.0), 0.8)
	inventory[slot] = null
	refresh_stats()
	inventory_changed.emit(self)
	return ""


## The team's Town Hall (or its faction's capital), for the return scroll.
func _home_hall() -> Building:
	for b in world.get_buildings():
		if b.team == team and b.is_constructed and not b.is_destroyed and b.data.population_capacity > 0 and not b.data.trains.is_empty():
			return b
	return null


func get_max_mana() -> int:
	return hero_data().max_mana + hero_data().mana_per_level * (level - 1)


func get_xp_value() -> int:
	return 80 + 40 * level


## Progress to the next level, 0..1 (1 at the top level).
func get_xp_ratio() -> float:
	if level >= MAX_LEVEL:
		return 1.0
	var from := XP_TABLE[level - 1]
	return clampf(float(experience - from) / (XP_TABLE[level] - from), 0.0, 1.0)


## "340 / 500" or "макс." at the top level.
func get_xp_text() -> String:
	return "макс." if level >= MAX_LEVEL else "%d / %d" % [experience, XP_TABLE[level]]


# --- Experience ------------------------------------------------------------------------

func add_experience(amount: int) -> void:
	if level >= MAX_LEVEL or amount <= 0 or is_dead:
		return
	experience += amount
	while level < MAX_LEVEL and experience >= XP_TABLE[level]:
		_level_up()
	if level >= MAX_LEVEL:
		experience = XP_TABLE[MAX_LEVEL - 1]
	experience_changed.emit(self)


func _level_up() -> void:
	var old_mana_max := get_max_mana()
	level += 1
	skill_points += 1
	refresh_stats()   # the extra health is added to the current health
	mana += get_max_mana() - old_mana_max
	if world:
		SpellFx.pillar(world.get_fx_layer(), global_position, Color(1.0, 0.85, 0.35), 0.9)
		FloatingText.spawn(world.get_fx_layer(), global_position + Vector2(0, -10), "Уровень %d!" % level, Color(1.0, 0.9, 0.5))
		AudioManager.world(&"level_up", world, global_position)
	leveled_up.emit(self, level)


# --- Abilities -------------------------------------------------------------------------

func get_abilities() -> Array[AbilityData]:
	return hero_data().abilities


func ability_level(ability: AbilityData) -> int:
	return ability_levels.get(ability, 0)


## Why `ability` cannot get its next level now, or "".
func get_learn_error(ability: AbilityData) -> String:
	var next := ability_level(ability) + 1
	if next > ability.max_level():
		return "Изучена полностью"
	if skill_points <= 0:
		return "Нет очков навыков"
	if level < ability.required_hero_level(next):
		return "Нужен уровень героя %d" % ability.required_hero_level(next)
	return ""


## Spends a skill point on `ability`. Returns "" or the reason it failed.
func learn(ability: AbilityData) -> String:
	if not get_abilities().has(ability):
		return "У героя нет такой способности"
	var error := get_learn_error(ability)
	if error != "":
		return error
	ability_levels[ability] = ability_level(ability) + 1
	skill_points -= 1
	if ability.is_passive():
		_aura_timer = 0.0
	ability_learned.emit(self, ability)
	return ""


func get_cooldown(ability: AbilityData) -> float:
	return _cooldowns.get(ability, 0.0)


## Why `ability` cannot be cast now, or "".
func get_cast_error(ability: AbilityData) -> String:
	if is_dead:
		return "Герой пал"
	if ability_level(ability) == 0:
		return "Способность не изучена"
	if ability.is_passive():
		return "Действует постоянно"
	if is_stunned():
		return "Герой оглушён"
	if get_cooldown(ability) > 0.0:
		return "Перезарядка: %d с" % ceili(get_cooldown(ability))
	if mana < ability.get_mana_cost(ability_level(ability)):
		return "Не хватает маны"
	return ""


## Casts `ability`: at once (INSTANT) or after walking into range of
## `unit` (ENEMY / ALLY) or `point` (POINT). Returns "" or why not.
func command_cast(ability: AbilityData, unit: Unit = null, point: Vector2 = Vector2.ZERO) -> String:
	var error := get_cast_error(ability)
	if error != "":
		return error
	match ability.target:
		AbilityData.Target.INSTANT:
			_perform(ability, self, global_position)
			return ""
		AbilityData.Target.ENEMY:
			if unit == null or unit.is_dead or not is_enemy_of(unit):
				return "Укажите врага"
		AbilityData.Target.ALLY:
			if unit == null or unit.is_dead or unit.team != team:
				return "Укажите своего бойца"
	order = Order.CAST
	target = null
	_cast = ability
	_cast_unit = unit
	_cast_point = point
	_cast_cell = Vector2i(-1, -1)
	return ""


func get_casting() -> AbilityData:
	return _cast if order == Order.CAST else null


func _process_cast() -> void:
	var pos := _cast_point
	if _cast.target in [AbilityData.Target.ENEMY, AbilityData.Target.ALLY]:
		if not is_instance_valid(_cast_unit) or _cast_unit.is_dead:
			_end_cast()
			return
		pos = _cast_unit.global_position
	var reach := maxf(_cast.cast_range, data.attack_range)
	if global_position.distance_to(pos) <= reach:
		stop_moving()
		face_towards(pos)
		var ability := _cast
		_end_cast()
		_perform(ability, _cast_unit, pos)
		return
	var goal := world.world_to_cell(pos)
	if is_moving() and goal == _cast_cell:
		return
	_cast_cell = goal
	var path: Array[Vector2i]
	if _cast.target == AbilityData.Target.POINT:
		path = world.nav.find_path(get_cell(), world.nav.nearest_walkable(goal, 3))
	else:
		path = world.nav.find_path_to_adjacent(get_cell(), [goal])
	if path.is_empty():
		# Across water or a forest: get as close as the ground allows.
		var near := world.nav.nearest_reachable(get_cell(), goal, MAX_DETOUR_RADIUS)
		if near != Vector2i(-1, -1) and near != get_cell():
			path = world.nav.find_path(get_cell(), near)
	if follow_cell_path(path):
		skip_first_waypoint()
	else:
		_end_cast()
		notify("Цель недостижима")


func _end_cast() -> void:
	_cast = null
	if order == Order.CAST:
		order = Order.IDLE
		if not is_moving():
			play(&"idle")


func _perform(ability: AbilityData, unit: Unit, pos: Vector2) -> void:
	if get_cast_error(ability) != "":
		return
	var lvl := ability_level(ability)
	var amount := ability.get_amount(lvl)
	var secs := ability.get_duration(lvl)
	mana -= ability.get_mana_cost(lvl)
	_cooldowns[ability] = ability.cooldown
	_swing = SWING_SECONDS
	_anim_time = 0.0
	play(&"attack")
	AudioManager.world(&"heal" if ability.effect == AbilityData.Effect.HEAL else &"spell", world, global_position)
	var fx := world.get_fx_layer()
	match ability.effect:
		AbilityData.Effect.STRIKE_STUN:
			SpellFx.ring(fx, unit.global_position, 26.0, ability.color, 0.4)
			unit.take_damage(roundi(amount), self)
			unit.add_buff(&"stun", {"stun": 1.0}, secs)
		AbilityData.Effect.BOLT:
			SpellFx.bolt(fx, global_position + Vector2(0, -16), unit.global_position + Vector2(0, -8), ability.color, 0.3)
			unit.take_damage(roundi(amount), self)
		AbilityData.Effect.HEAL:
			SpellFx.pillar(fx, unit.global_position, ability.color)
			unit.heal(roundi(amount))
		AbilityData.Effect.BATTLE_CRY:
			SpellFx.ring(fx, global_position, ability.radius, ability.color, 0.7)
			for u in world.units_near(global_position, ability.radius):
				if u.team == team:
					u.add_buff(&"battle_cry", {"damage_pct": amount}, secs)
		AbilityData.Effect.LAST_STAND:
			SpellFx.pillar(fx, global_position, ability.color, 1.0)
			add_buff(&"last_stand", {"damage_taken_pct": amount, "damage_pct": amount}, secs)
		AbilityData.Effect.STARFALL:
			for w in ability.waves:
				get_tree().create_timer(w * ability.wave_interval, false).timeout.connect(
					_starfall_wave.bind(ability, pos, roundi(amount)))
	mana_changed.emit(self)
	ability_cast.emit(self, ability)


## One wave of a falling-star spell: every enemy in the radius is hit.
func _starfall_wave(ability: AbilityData, pos: Vector2, damage: int) -> void:
	if world == null:
		return
	var fx := world.get_fx_layer()
	for i in 4:
		var a := randf() * TAU
		SpellFx.star(fx, pos + Vector2(cos(a), sin(a) * 0.5) * randf() * ability.radius, ability.color)
	for u in world.units_near(pos, ability.radius):
		if is_enemy_of(u) and not u.is_dead:
			u.take_damage(damage, self)


func _apply_auras() -> void:
	for ability in get_abilities():
		var lvl := ability_level(ability)
		if not ability.is_passive() or lvl == 0:
			continue
		var stats := {}
		match ability.effect:
			AbilityData.Effect.ARMOR_AURA:
				stats = {"armor": ability.get_amount(lvl)}
			AbilityData.Effect.REGEN_AURA:
				stats = {"regen": ability.get_amount(lvl)}
		var id := StringName("aura_%d" % ability.effect)
		for u in world.units_near(global_position, ability.radius):
			if u.team == team and not u.is_dead:
				u.add_buff(id, stats, AURA_INTERVAL * 2.2)


# --- Behaviour ---------------------------------------------------------------------------

func command_move(world_pos: Vector2) -> void:
	_cast = null
	super.command_move(world_pos)


func get_status_text() -> String:
	if is_dead:
		return "Пал — воскресите в алтаре"
	if get_casting() != null:
		return "Применяет: %s" % _cast.display_name + health_text()
	return super.get_status_text()


func _process(delta: float) -> void:
	if is_dead:
		return
	super._process(delta)
	if is_dead:
		return
	if health < get_max_health():
		_health_carry += hero_data().health_regen * delta
		if _health_carry >= 1.0:
			heal(int(_health_carry))
			_health_carry -= int(_health_carry)
	var max_mana := get_max_mana()
	if mana < max_mana:
		mana = minf(mana + (hero_data().mana_regen + _item_stat(&"mana_regen")) * delta, max_mana)
	for a: AbilityData in _cooldowns.keys():
		_cooldowns[a] = maxf(_cooldowns[a] - delta, 0.0)
	_aura_timer -= delta
	if _aura_timer <= 0.0:
		_aura_timer = AURA_INTERVAL
		_apply_auras()
	if order == Order.CAST and _cast != null and not is_stunned():
		_process_cast()


func _always_show_bar() -> bool:
	return true


func _draw_bar_extras(w: float, y: float) -> void:
	var ratio := mana / maxf(get_max_mana(), 1.0)
	_bar.draw_rect(Rect2(-w / 2 - 1, y + 3, w + 2, 3), Color(0.08, 0.06, 0.04, 0.9))
	_bar.draw_rect(Rect2(-w / 2, y + 4, w * ratio, 1), MANA_COLOR)


func _on_death() -> void:
	super._on_death()
	_cast = null


## The body fades but the hero stays (hidden) until revived.
func _play_death() -> void:
	_death_tween = create_tween().set_parallel()
	_death_tween.tween_property(_sprite, "rotation", PI / 2 * (-1.0 if _sprite.flip_h else 1.0), 0.25)
	_death_tween.tween_property(self, "modulate:a", 0.0, DEATH_FADE_SECONDS)
	_death_tween.chain().tween_callback(hide)


## Loading a save: the hero is fallen (hidden, no food, waits for an altar)
## without dying again (no bounty, no messages).
func restore_fallen() -> void:
	is_dead = true
	health = 0
	for group: StringName in [&"units", &"player_units", team_group(team)]:
		if is_in_group(group):
			remove_from_group(group)
	_ring.visible = false
	hide()


## Brings the hero back at `cell` with full health and mana; level,
## experience and abilities are kept.
func revive(cell: Vector2i) -> void:
	if not is_dead:
		return
	if _death_tween and _death_tween.is_valid():
		_death_tween.kill()
	is_dead = false
	add_to_group(&"units")
	add_to_group(team_group(team))
	if team == PLAYER_TEAM:
		add_to_group(&"player_units")
	_cell = cell
	global_position = world.cell_to_world(cell)
	home = global_position
	health = get_max_health()
	mana = get_max_mana()
	_cooldowns.clear()
	order = Order.IDLE
	target = null
	_sprite.rotation = 0.0
	modulate.a = 1.0
	show()
	set_selected(false)
	refresh_ring()
	play(&"idle")
	SpellFx.pillar(world.get_fx_layer(), global_position, Color(1.0, 0.95, 0.7), 1.0)
	health_changed.emit(self, health, get_max_health())
	revived.emit(self)
