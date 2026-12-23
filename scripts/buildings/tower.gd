class_name Tower
extends Building
## Watch tower (units pass): a finished tower shoots arrows at the nearest
## enemy unit in range. Units only (no buildings), not while under
## construction; damage minus the target's armor like any hit.

@export var attack_damage: int = 11
@export var attack_range: float = 150.0
@export var attack_cooldown: float = 1.5

var _cooldown: float = 0.0
var target: Unit


func _process(delta: float) -> void:
	super._process(delta)
	if not is_constructed or is_destroyed or _world == null:
		return
	_cooldown = maxf(_cooldown - delta, 0.0)
	if target != null and (not is_instance_valid(target) or target.is_dead
			or global_position.distance_to(target.global_position) > attack_range
			or not _world.are_enemies(team, target.team)):
		target = null
	if target == null:
		target = _find_target()
	if target != null and _cooldown <= 0.0:
		_cooldown = attack_cooldown
		SpellFx.arrow(_world.get_fx_layer(), global_position + Vector2(0, -44), target.global_position + Vector2(0, -8))
		AudioManager.world(&"bolt", _world, global_position)
		target.take_damage(attack_damage)


func _find_target() -> Unit:
	var best: Unit = null
	var best_d := attack_range
	for other in _world.units_near(global_position, attack_range):
		if other.is_dead or not _world.are_enemies(team, other.team):
			continue
		var d := global_position.distance_to(other.global_position)
		if d <= best_d:
			best_d = d
			best = other
	return best


func get_status_text() -> String:
	var base := super.get_status_text()
	if is_constructed and target != null:
		return "Стреляет · " + base
	return base
