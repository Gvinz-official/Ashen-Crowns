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

var order: Order = Order.IDLE
var target: Unit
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
	super.command_move(world_pos)


func command_attack(enemy: Unit) -> void:
	if enemy == null or enemy.is_dead or not is_enemy_of(enemy) or not can_attack():
		return
	order = Order.ATTACK
	target = enemy
	_repath = 0.0


func command_attack_move(world_pos: Vector2) -> void:
	order = Order.ATTACK_MOVE
	target = null
	_move_goal = world_pos
	super.command_move(world_pos)


func command_stop() -> void:
	order = Order.IDLE
	target = null
	stop_moving()
	play(&"idle")


func command_hold() -> void:
	order = Order.HOLD
	target = null
	stop_moving()
	play(&"idle")


func get_status_text() -> String:
	var text := ""
	if is_instance_valid(target) and not target.is_dead:
		text = "Атакует: %s" % target.get_display_name()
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
	if target != null:
		if leash_radius > 0.0 and target.global_position.distance_to(home) > leash_radius:
			target = null
			order = Order.MOVE
			super.command_move(home)
			return
		_engage(delta)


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


func _strike() -> void:
	_cooldown = data.attack_cooldown
	_swing = SWING_SECONDS
	_anim_time = 0.0
	play(&"attack")
	if data.attack_range > RANGED_REACH and world:
		SpellFx.bolt(world.get_fx_layer(), global_position + Vector2(0, -14), target.global_position + Vector2(0, -8),
			Color(1.0, 0.75, 0.4), 0.18)
	target.take_damage(get_attack_damage(), self)
	if target != null and target.is_dead:
		_on_target_lost()


## Walks straight towards `point` for the last stretch of a chase. Returns
## false if the next step would enter a blocked cell (use pathing instead).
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
	order = Order.IDLE
