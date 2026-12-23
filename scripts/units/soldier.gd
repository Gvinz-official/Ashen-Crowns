class_name Soldier
extends Unit
## Military unit (melee). Orders: Move, Attack, Attack-Move, Hold, Stop.
##
## - Attacks only within data.attack_range, once per data.attack_cooldown.
## - Idle and attack-moving soldiers acquire the nearest enemy within
##   sight_range; holding soldiers only engage enemies already in reach.
## - Chases with the NavGrid; the last ~2 cells are walked directly.
## - A hit while idle makes the soldier retaliate.
## - leash_radius > 0 (camp guards): give up the chase and walk home when
##   the target leaves that radius around the spawn point.
## - Siege: an enemy building can be attacked (`siege`); idle and
##   attack-moving soldiers pick the nearest enemy building in sight when no
##   enemy unit is there (units always come first). Camp guards never do.
## Enemy scans run on a timer, not every frame.

## CAST: a hero walks into range to use an ability (stage Э4).
enum Order { IDLE, MOVE, ATTACK, ATTACK_MOVE, HOLD, CAST }

const SCAN_INTERVAL := 0.25
const REPATH_INTERVAL := 0.4
## Within this distance the soldier walks straight at the target.
const CLOSE_CHASE := 80.0
## How long the attack animation plays after a hit.
const SWING_SECONDS := 0.42
## Attack ranges above this are ranged: a bolt flies to the target.
const RANGED_REACH := 70.0

## > 0: guard behaviour around the spawn point (world pixels).
@export var leash_radius: float = 0.0
## true: never picks buildings on its own (an AI party out hunting creeps
## must not stop to besiege the town it passes).
var ignore_buildings: bool = false

var order: Order = Order.IDLE
var target: Unit
## Enemy building under attack (siege).
var siege: Building
var home: Vector2

var _move_goal: Vector2
var _cooldown: float = 0.0
var _scan: float = 0.0
var _repath: float = 0.0
var _swing: float = 0.0
## Target cell the current chase path leads to.
var _chase_cell: Vector2i = Vector2i(-1, -1)


func _ready() -> void:
	super._ready()
	home = global_position


# --- Orders ----------------------------------------------------------------

func command_move(world_pos: Vector2) -> void:
	order = Order.MOVE
	target = null
	siege = null
	super.command_move(world_pos)


func command_attack(enemy: Unit) -> void:
	if enemy == null or enemy.is_dead or not is_enemy_of(enemy) or not can_attack():
		return
	if data.buildings_only:
		notify("Таран бьёт только здания")
		return
	order = Order.ATTACK
	target = enemy
	siege = null
	_repath = 0.0


## Attack an enemy building until it falls.
func command_attack_building(building: Building) -> void:
	if not _is_enemy_building(building) or not can_attack():
		return
	order = Order.ATTACK
	target = null
	siege = building
	_chase_cell = Vector2i(-1, -1)


func _is_enemy_building(b: Building) -> bool:
	return is_instance_valid(b) and not b.is_destroyed and world.are_enemies(team, b.team)


func command_attack_move(world_pos: Vector2) -> void:
	order = Order.ATTACK_MOVE
	target = null
	siege = null
	_move_goal = world_pos
	super.command_move(world_pos)


func command_stop() -> void:
	order = Order.IDLE
	target = null
	siege = null
	stop_moving()
	play(&"idle")


func command_hold() -> void:
	order = Order.HOLD
	target = null
	siege = null
	stop_moving()
	play(&"idle")


func get_status_text() -> String:
	var text := ""
	if is_instance_valid(target) and not target.is_dead:
		text = "Атакует: %s" % target.get_display_name()
	elif _is_enemy_building(siege):
		text = "Штурмует: %s" % siege.data.display_name
	else:
		match order:
			Order.MOVE:
				text = "Возвращается в лагерь" if leash_radius > 0.0 else "Идёт"
			Order.ATTACK_MOVE:
				text = "Атака с движением"
			Order.HOLD:
				text = "Держит позицию"
			_:
				text = "Охраняет лагерь" if leash_radius > 0.0 else "Ожидает"
	return text + health_text()


# --- Behaviour ---------------------------------------------------------------

func _process(delta: float) -> void:
	if is_dead:
		return
	super._process(delta)
	if is_stunned():
		return
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _swing > 0.0:
		_swing -= delta
		if _swing <= 0.0 and not is_moving():
			play(&"idle")

	if target != null and (not is_instance_valid(target) or target.is_dead or not is_enemy_of(target)):
		_on_target_lost()   # dead, or a truce was signed
	if target == null and order in [Order.IDLE, Order.ATTACK_MOVE, Order.HOLD]:
		_scan -= delta
		if _scan <= 0.0:
			_scan = SCAN_INTERVAL
			var reach := data.attack_range if order == Order.HOLD else data.sight_range
			target = _find_enemy(reach)
			if target == null and siege == null and leash_radius <= 0.0 and not ignore_buildings:
				siege = world.find_enemy_building(team, global_position, reach)
	if siege != null and not _is_enemy_building(siege):
		_on_siege_lost()
	if target != null:
		if leash_radius > 0.0 and target.global_position.distance_to(home) > leash_radius:
			target = null
			order = Order.MOVE
			super.command_move(home)
			return
		_engage(delta)
	elif siege != null:
		_engage_building(delta)


func _engage(delta: float) -> void:
	var dist := global_position.distance_to(target.global_position)
	if dist <= data.attack_range:
		if is_moving():
			stop_moving()
		face_towards(target.global_position)
		if _cooldown <= 0.0:
			_strike()
		elif _swing <= 0.0:
			play(&"idle")
		return
	if order == Order.HOLD:
		target = null
		return
	if dist <= CLOSE_CHASE and _step_towards(target.global_position, delta):
		return
	_repath -= delta
	# Re-plan only when needed: no path, or the target moved to another cell.
	if not is_moving() or (_repath <= 0.0 and target.get_cell() != _chase_cell):
		_repath = REPATH_INTERVAL
		_chase_cell = target.get_cell()
		var path := world.nav.find_path_to_adjacent(get_cell(), [_chase_cell])
		if follow_cell_path(path):
			skip_first_waypoint()
		elif dist > CLOSE_CHASE:
			target = null   # unreachable: drop it, keep the order
			if order == Order.ATTACK:
				order = Order.IDLE
				notify("Цель недостижима")


func _engage_building(delta: float) -> void:
	if siege.distance_from(global_position) <= data.attack_range:
		if is_moving():
			stop_moving()
		face_towards(siege.global_position)
		if _cooldown <= 0.0:
			_cooldown = data.attack_cooldown
			_swing = SWING_SECONDS
			_anim_time = 0.0
			play(&"attack")
			if data.attack_range > RANGED_REACH:
				_shoot(siege.global_position + Vector2(0, -20))
			else:
				AudioManager.world(&"hammer", world, siege.global_position)
			siege.take_damage(get_attack_damage(), self)
		elif _swing <= 0.0:
			play(&"idle")
		return
	if order == Order.HOLD:
		siege = null
		return
	_repath -= delta
	if not is_moving() or _repath <= 0.0 and _chase_cell == Vector2i(-1, -1):
		_repath = REPATH_INTERVAL * 3.0
		_chase_cell = siege.center_cell
		if follow_cell_path(world.nav.find_path_to_adjacent(get_cell(), siege.get_footprint_cells())):
			skip_first_waypoint()
		else:
			siege = null
			if order == Order.ATTACK:
				order = Order.IDLE
				notify("К зданию не подойти")


func _on_siege_lost() -> void:
	siege = null
	_chase_cell = Vector2i(-1, -1)
	match order:
		Order.ATTACK:
			order = Order.IDLE
			play(&"idle")
		Order.ATTACK_MOVE:
			super.command_move(_move_goal)


func _strike() -> void:
	_cooldown = data.attack_cooldown
	_swing = SWING_SECONDS
	_anim_time = 0.0
	play(&"attack")
	if data.attack_range > RANGED_REACH and world:
		_shoot(target.global_position + Vector2(0, -8))
	elif world:
		# Claws and fangs of the wild sound different from steel on steel.
		AudioManager.world(&"creature_hit" if team == Unit.NEUTRAL_TEAM else &"sword_hit", world, target.global_position)
		var toward := (global_position - target.global_position).normalized() * 4.0
		SpellFx.sparks(world.get_fx_layer(), target.global_position + Vector2(0, -10) + toward,
			Color(0.85, 0.25, 0.2) if team == Unit.NEUTRAL_TEAM else Color(1.0, 0.92, 0.65))
	target.take_damage(get_attack_damage(), self)
	if target != null and target.is_dead:
		_on_target_lost()


## Walks straight towards `point` for the last stretch of a chase. Returns
## false if the next step would enter a blocked cell (use pathing instead).
## A ranged shot: an arrow (archers) or an ember bolt (fire priests).
func _shoot(to: Vector2) -> void:
	var from := global_position + Vector2(0, -14)
	if data.projectile == "arrow":
		SpellFx.arrow(world.get_fx_layer(), from, to)
	else:
		SpellFx.bolt(world.get_fx_layer(), from, to, Color(1.0, 0.75, 0.4), 0.18)
	AudioManager.world(&"bolt", world, global_position)


func _step_towards(point: Vector2, delta: float) -> bool:
	var dir := (point - global_position).normalized()
	var next := global_position + dir * get_move_speed() * delta
	var cell := world.world_to_cell(next)
	if not world.nav.is_walkable(cell):
		return false
	stop_moving()
	global_position = next
	_cell = cell
	face_towards(point)
	play(&"walk")
	return true


func _find_enemy(reach: float) -> Unit:
	if data.buildings_only:
		return null   # a ram ignores units and goes for buildings
	var best: Unit = null
	var best_d := reach
	for other in world.units_near(global_position, reach):
		if not is_enemy_of(other):
			continue
		var d := global_position.distance_to(other.global_position)
		if d <= best_d:
			best_d = d
			best = other
	return best


func _on_target_lost() -> void:
	target = null
	match order:
		Order.ATTACK:
			order = Order.IDLE
			play(&"idle")
		Order.ATTACK_MOVE:
			super.command_move(_move_goal)


func _on_damaged(source: Unit) -> void:
	if data.buildings_only:
		return
	if target == null and is_instance_valid(source) and not source.is_dead \
			and is_enemy_of(source) and order in [Order.IDLE, Order.ATTACK_MOVE]:
		target = source


func _on_path_finished() -> void:
	if order in [Order.MOVE, Order.ATTACK_MOVE] and target == null:
		order = Order.IDLE
	if _swing <= 0.0:
		play(&"idle")


func _on_death() -> void:
	target = null
	siege = null
	order = Order.IDLE
