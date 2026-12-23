class_name Unit
extends Node2D
## Base for every unit: path movement on the NavGrid, team, health/damage/
## death, selection highlight, health bar, sprite-sheet animation, facing.
##
## Sprite sheet layout (see docs/ART_STYLE_GUIDE.md): 8 columns x 2 rows,
## row 0 faces the camera (SE, flipped for SW), row 1 faces away (NE/NW).

## Text for the player (e.g. "no path"); HUD shows it as a toast.
signal notified(unit: Unit, text: String)
signal health_changed(unit: Unit, health: int, max_health: int)
## Emitted exactly once, when health reaches 0.
signal died(unit: Unit)
## A non-fatal hit from `source` (may be null). Camps use it to wake up.
signal damaged(unit: Unit, source: Unit)

const PLAYER_TEAM := 0
## Neutral creeps and bandits: hostile to every faction.
const NEUTRAL_TEAM := 1
## Sprite tint per team so factions read apart (player and bandits keep
## their own palettes; the Stone Alliance is a cold slate blue).
const TEAM_TINTS := {
	2: Color(0.62, 0.72, 0.98),
}
## Rings searched for the closest reachable cell to an unreachable order.
const MAX_DETOUR_RADIUS := 8
## Soft separation: standing units closer than this drift apart so a group
## never collapses into one sprite (full local avoidance comes later).
const SEPARATION_RADIUS := 11.0
const SEPARATION_SPEED := 22.0
const ARRIVE_DISTANCE := 1.0
const ENEMY_RING := preload("res://assets/ui/enemy_ring.png")
const DEATH_FADE_SECONDS := 0.8
## Animation name -> [first column, frame count, frames per second].
const ANIMATIONS := {
	&"idle": [0, 1, 1.0],
	&"walk": [1, 4, 8.0],
	&"work": [5, 3, 3.0],
	&"attack": [5, 3, 7.0],
}

@export var data: UnitData
## 0 = player (Esterval); any other value is hostile to the player.
@export var team: int = PLAYER_TEAM

var world: WorldMap

var _path: PackedVector2Array = PackedVector2Array()
var _path_index: int = 0
var _anim: StringName = &"idle"
var _anim_time: float = 0.0
var _anim_fps_override: float = 0.0
var _facing_back: bool = false
var _cell: Vector2i = Vector2i.ZERO
## True when the last path point is a free spot (see append_path_point).
var _free_tail: bool = false
var health: int = 1
var _known_max_health: int = 1
## True while the unit is inside something (a worker in a gold mine): not drawn,
## even where the player sees.
var hidden_inside: bool = false
var is_dead: bool = false
## The last unit that hit this one (bounty goes to its team).
var last_attacker: Unit
var _selected: bool = false
var _bar: Node2D

@onready var _sprite: Sprite2D = $Sprite
@onready var _ring: Sprite2D = $SelectionRing


func _ready() -> void:
	add_to_group(&"units")
	add_to_group(team_group(team))
	_sprite.self_modulate = TEAM_TINTS.get(team, Color.WHITE)
	if team == PLAYER_TEAM:
		add_to_group(&"player_units")
	else:
		# Hostile units always show a red ring so they read as enemies.
		_ring.texture = ENEMY_RING
		_ring.visible = true
		_ring.modulate.a = 0.6
	health = get_max_health()
	_known_max_health = health
	_cell = world.world_to_cell(global_position) if world else Vector2i.ZERO
	_bar = Node2D.new()
	_bar.z_index = 20
	_bar.draw.connect(_draw_health_bar)
	add_child(_bar)
	_apply_frame()


func setup(world_map: WorldMap) -> void:
	world = world_map


func get_display_name() -> String:
	return data.display_name


## The unit's logical cell: the last path cell it reached. Visual offsets
## (e.g. a worker stepping up to a trunk) never move it into a blocked cell.
func get_cell() -> Vector2i:
	return _cell


func set_selected(selected: bool) -> void:
	_selected = selected
	if team == PLAYER_TEAM:
		_ring.visible = selected
	else:
		_ring.modulate.a = 1.0 if selected else 0.6
	_bar.queue_redraw()


func is_selected() -> bool:
	return _selected


static func team_group(t: int) -> StringName:
	return StringName("team_%d" % t)


## Living units of team `t`.
static func count_team(tree: SceneTree, t: int) -> int:
	return tree.get_nodes_in_group(team_group(t)).size()


func is_enemy_of(other: Unit) -> bool:
	return other != null and other.team != team


func can_attack() -> bool:
	return data.attack_damage > 0


## Key of this unit type for technology effects, e.g. "swordsman".
func stat_key() -> String:
	return data.resource_path.get_file().get_basename()


func _stat_bonus(stat: String) -> int:
	return roundi(world.bonus(team, "%s_%s" % [stat_key(), stat])) if world else 0


func get_max_health() -> int:
	return data.max_health + _stat_bonus("health")


func get_attack_damage() -> int:
	return data.attack_damage + _stat_bonus("damage") if data.attack_damage > 0 else 0


func get_armor() -> int:
	return data.armor + _stat_bonus("armor")


## Re-reads bonuses after research: a higher max health also heals by the
## difference, so upgrades help units already in the field.
func refresh_stats() -> void:
	var new_max := get_max_health()
	if new_max > _known_max_health and not is_dead:
		health += new_max - _known_max_health
	_known_max_health = new_max
	health = mini(health, new_max)
	_bar.queue_redraw()


## Applies a hit of `amount` (armour reduces it, minimum 1). Returns the
## damage dealt; 0 if already dead. Dying happens here, exactly once.
func take_damage(amount: int, source: Unit = null) -> int:
	if is_dead or amount <= 0:
		return 0
	var dealt := maxi(amount - get_armor(), 1)
	if is_instance_valid(source):
		last_attacker = source
	health = maxi(health - dealt, 0)
	health_changed.emit(self, health, get_max_health())
	_bar.queue_redraw()
	if health == 0:
		die()
	else:
		_on_damaged(source)
		damaged.emit(self, source)
	return dealt


## Restores up to `amount` health (never above the maximum).
func heal(amount: int) -> void:
	if is_dead or amount <= 0 or health >= get_max_health():
		return
	health = mini(health + amount, get_max_health())
	health_changed.emit(self, health, get_max_health())
	_bar.queue_redraw()


func die() -> void:
	if is_dead:
		return
	is_dead = true
	health = 0
	for group: StringName in [&"units", &"player_units", &"workers", team_group(team)]:
		if is_in_group(group):
			remove_from_group(group)
	stop_moving()
	_on_death()
	if data.bounty > 0 and world and is_instance_valid(last_attacker) and last_attacker.team != team:
		world.award_bounty(last_attacker.team, data.bounty, global_position)
	died.emit(self)
	_ring.visible = false
	_bar.queue_redraw()
	# Placeholder death: tip over and fade (a death animation comes later).
	var tween := create_tween().set_parallel()
	tween.tween_property(_sprite, "rotation", PI / 2 * (-1.0 if _sprite.flip_h else 1.0), 0.25)
	tween.tween_property(self, "modulate:a", 0.0, DEATH_FADE_SECONDS)
	tween.chain().tween_callback(queue_free)


## Hook: a hit landed (not fatal). Soldiers retaliate.
func _on_damaged(_source: Unit) -> void:
	pass


## Hook: the unit just died (release tasks, reservations...).
func _on_death() -> void:
	pass


func _draw_health_bar() -> void:
	if is_dead or (health >= get_max_health() and not _selected):
		return
	var ratio := float(health) / get_max_health()
	var w := 16.0 if _sprite.offset.y > -28 else 22.0
	var y := _sprite.offset.y - 4.0   # just above the sprite (taller creeps too)
	_bar.draw_rect(Rect2(-w / 2 - 1, y - 1, w + 2, 4), Color(0.08, 0.06, 0.04, 0.9))
	var color := Color(0.45, 0.85, 0.35) if team == PLAYER_TEAM else Color(0.9, 0.3, 0.25)
	if team == PLAYER_TEAM and ratio < 0.35:
		color = Color(0.95, 0.75, 0.25)
	_bar.draw_rect(Rect2(-w / 2, y, w * ratio, 2), color)


## Pixel-accurate hit test, plus a small radius around the feet so tiny
## sprites stay easy to click.
func hit_test(world_pos: Vector2) -> bool:
	if world_pos.distance_to(global_position + Vector2(0, -6)) <= 7.0:
		return true
	return _sprite.is_pixel_opaque(_sprite.to_local(world_pos))


func is_moving() -> bool:
	return _path_index < _path.size()


## Player move order. Subclasses cancel their tasks before calling super.
## An unreachable spot (water, inside a forest) sends the unit to the
## closest reachable cell instead, like in Dota / Warcraft III.
func command_move(world_pos: Vector2) -> void:
	var wanted := world.world_to_cell(world_pos)
	var target := world.nav.nearest_walkable(wanted, 4)
	if target != Vector2i(-1, -1) and move_to_cell(target):
		return
	target = world.nav.nearest_reachable(get_cell(), wanted, MAX_DETOUR_RADIUS)
	if target == Vector2i(-1, -1) or not move_to_cell(target):
		stop_moving()
		notify("Туда не пройти")


## Starts walking to `target`; false if there is no path.
func move_to_cell(target: Vector2i) -> bool:
	return follow_cell_path(world.nav.find_path(get_cell(), target))


## Paths start at the unit's logical cell. If the unit is not at that cell's
## centre (mid-step, nudged by separation, standing at a tree) and going
## there first would be a detour, it heads straight for the next cell
## instead of stepping back.
const BACKSTEP_TOLERANCE := 2.0


func follow_cell_path(cells: Array[Vector2i]) -> bool:
	if cells.is_empty():
		return false
	_path = PackedVector2Array()
	for c in cells:
		_path.append(world.cell_to_world(c))
	_path_index = 0
	_free_tail = false
	if _path.size() >= 2:
		var first := _path[0]
		var second := _path[1]
		var via_first := global_position.distance_to(first) + first.distance_to(second)
		if via_first > global_position.distance_to(second) + BACKSTEP_TOLERANCE:
			_path_index = 1
	return true


## Skips the path's first cell (the one the unit already stands in) so a
## frequently re-planned path never pulls the unit back to that cell centre.
func skip_first_waypoint() -> void:
	if _path.size() > 1 and _path_index == 0:
		_path_index = 1


## Adds a final free-standing point after the cell path (e.g. a spot next
## to a trunk). It may lie inside a blocked cell's diamond, so it is not
## re-validated and does not change the unit's logical cell.
func append_path_point(point: Vector2) -> void:
	_path.append(point)
	_free_tail = true


func stop_moving() -> void:
	_path = PackedVector2Array()
	_path_index = 0
	_free_tail = false


func notify(text: String) -> void:
	notified.emit(self, text)


## Short status line for the HUD selection panel.
func get_status_text() -> String:
	return ("Идёт" if is_moving() else "Ожидает") + health_text()


func health_text() -> String:
	return " · HP %d/%d" % [health, get_max_health()]


func face_towards(world_pos: Vector2) -> void:
	var dir := world_pos - global_position
	if dir.length_squared() < 0.01:
		return
	_facing_back = dir.y < -0.01
	_sprite.flip_h = dir.x < 0.0


func play(anim: StringName, fps_override: float = 0.0) -> void:
	_anim_fps_override = fps_override
	if anim == _anim:
		return
	_anim = anim
	_anim_time = 0.0
	_apply_frame()


func _process(delta: float) -> void:
	if is_dead:
		return
	if is_moving():
		_step_along_path(delta)
	elif _can_be_pushed():
		_separate(delta)
	_anim_time += delta
	_apply_frame()


## Hook: whether separation may nudge this unit (workers at a tree may not).
func _can_be_pushed() -> bool:
	return true


func _separate(delta: float) -> void:
	var push := Vector2.ZERO
	for other in world.units_near(global_position, SEPARATION_RADIUS):
		if other == self:
			continue
		var away := global_position - other.global_position
		var d := away.length()
		if d >= SEPARATION_RADIUS:
			continue
		if d < 0.01:
			# Exactly stacked: split by a stable per-unit direction.
			away = Vector2.RIGHT.rotated(float(get_instance_id() % 628) / 100.0)
			d = 0.01
		push += away / d * (SEPARATION_RADIUS - d) / SEPARATION_RADIUS
	if push == Vector2.ZERO:
		return
	var next := global_position + push.normalized() * SEPARATION_SPEED * delta
	var cell := world.world_to_cell(next)
	if world.nav.is_walkable(cell):
		global_position = next
		_cell = cell


func _step_along_path(delta: float) -> void:
	var remaining := data.move_speed * delta
	while remaining > 0.0 and _path_index < _path.size():
		var target := _path[_path_index]
		# The map changed under the path (e.g. a new building): re-plan once.
		var is_free_tail := _free_tail and _path_index == _path.size() - 1
		if not is_free_tail and not world.nav.is_walkable(world.world_to_cell(target)) and not _replan():
			return
		var to_target := target - global_position
		var dist := to_target.length()
		if dist <= ARRIVE_DISTANCE:
			global_position = target
			if not is_free_tail:
				_cell = world.world_to_cell(target)
			_path_index += 1
			continue
		face_towards(target)
		var step := minf(remaining, dist)
		global_position += to_target / dist * step
		remaining -= step
	if _path_index >= _path.size():
		stop_moving()
		_on_path_finished()
	else:
		play(&"walk")


## Re-plans from the current cell to the path's destination. On failure
## the unit stops and reports it; returns false in that case.
func _replan() -> bool:
	var tail_index := _path.size() - (2 if _free_tail and _path.size() > 1 else 1)
	var goal := world.world_to_cell(_path[tail_index])
	var path := world.nav.find_path(get_cell(), goal)
	if path.is_empty():
		stop_moving()
		play(&"idle")
		_on_path_blocked()
		return false
	follow_cell_path(path)
	return true


## Called when the path became blocked and no detour exists.
func _on_path_blocked() -> void:
	notify("Путь перекрыт")


## Called once when the current path is completed.
func _on_path_finished() -> void:
	play(&"idle")


func _apply_frame() -> void:
	var a: Array = ANIMATIONS[_anim]
	var fps: float = _anim_fps_override if _anim_fps_override > 0.0 else a[2]
	var index := int(_anim_time * fps) % int(a[1])
	_sprite.frame = (1 if _facing_back else 0) * _sprite.hframes + int(a[0]) + index
