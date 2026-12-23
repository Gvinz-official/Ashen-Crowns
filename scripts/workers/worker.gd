class_name Worker
extends Unit
## Worker unit: gathers from a gather source (ResourceNode: trees; GoldMine) and carries the load to the nearest storage, repeating until
## the order is cancelled or no reachable source is left nearby.
##
## Gather loop: TO_RESOURCE -> GATHERING -> TO_DROPOFF -> (deposit) -> TO_RESOURCE
## Gold: one worker inside a mine at a time (others wait), one trip per visit.
##
## Gather-source interface (duck-typed, see resource_node.gd and farm.gd):
##   get_resource_type(), is_depleted(), harvest(n) -> int,
##   get_gather_interval(default) -> float, try_reserve(w) -> bool,
##   release(w), find_work_path(nav, from) -> Array[Vector2i], get_work_focus()

enum Phase { IDLE, TO_RESOURCE, GATHERING, TO_DROPOFF, TO_BUILD, BUILDING }

## How far (cells) a worker looks for a replacement resource node.
const SEARCH_RADIUS := 10
## How far (cells) a worker looks for another gold mine.
const GOLD_SEARCH_RADIUS := 20
## How many candidate resource nodes are path-checked before giving up.
const MAX_RESOURCE_CANDIDATES := 6
## Distance (pixels) from the trunk/rock base where a worker stops to work.
## The worker walks there smoothly as the last step of its path.
const WORK_STAND_DISTANCE := 16.0
const CARRY_TEXTURES := {
	ResourceType.Type.WOOD: preload("res://assets/sprites/units/carry_logs.png"),
	ResourceType.Type.GOLD: preload("res://assets/sprites/units/carry_gold.png"),
}

## Technology effect that speeds up gathering of each resource.
const GATHER_BONUS_KEYS := {
	ResourceType.Type.WOOD: "gather_wood",
	ResourceType.Type.GOLD: "gather_gold",
}
## The sound of each gathering blow (axe on wood, pick on ore).
const GATHER_SOUNDS := {
	ResourceType.Type.WOOD: &"chop",
	ResourceType.Type.GOLD: &"mine",
	ResourceType.Type.STONE: &"mine",
	ResourceType.Type.IRON: &"mine",
}
## Seconds between hammer blows on a building site.
const HAMMER_INTERVAL := 0.9

var phase: Phase = Phase.IDLE
var carried_type: ResourceType.Type = ResourceType.Type.WOOD
var carried_amount: int = 0

var _target: Node2D          # current gather source
var _gather_type: ResourceType.Type = ResourceType.Type.WOOD
var _last_resource_cell: Vector2i
var _dropoff: Building
var _gather_timer: float = 0.0
var _gather_interval: float = 1.0
## True while a gather order is in effect (the loop should continue).
var _task_active: bool = false
## Waiting at a busy gold mine entrance.
var _waiting: bool = false
var _site: Building          # construction site being built (or repaired)
## True while _site is a finished, damaged building being repaired.
var _repairing: bool = false
## Seconds to the next hammer blow while building or repairing.
var _hammer_timer: float = 0.0

@onready var _carry_sprite: Sprite2D = $CarrySprite


func _ready() -> void:
	super._ready()
	add_to_group(&"workers")


func command_move(world_pos: Vector2) -> void:
	_cancel_task()
	super.command_move(world_pos)


## Player gather order on a gather source (tree, rock or farm).
func command_gather(source: Node2D) -> void:
	_cancel_task()
	if get_carry_capacity() <= 0:
		notify("Этот юнит не умеет добывать")
		return
	_task_active = true
	_gather_type = source.get_resource_type()
	if source is WorldProp:
		_last_resource_cell = (source as WorldProp).cell
	if carried_amount > 0 and carried_type != _gather_type:
		_target = source
		_go_to_dropoff()   # deliver the other resource first, then start
		return
	if carried_amount >= get_carry_capacity():
		_target = source
		_go_to_dropoff()
		return
	_go_to_resource(source)


## Resource units per trip, including technology bonuses.
## The resource this worker is gathering (meaningful while gathering).
func get_gather_type() -> ResourceType.Type:
	return _gather_type


func is_gathering() -> bool:
	return phase in [Phase.TO_RESOURCE, Phase.GATHERING, Phase.TO_DROPOFF]


func get_carry_capacity() -> int:
	return data.carry_capacity + roundi(world.bonus(team, "carry_capacity")) if world else data.carry_capacity


## Discards the carried load (used by the AI when its storage is full;
## the player's workers never lose cargo).
func drop_cargo() -> void:
	carried_amount = 0


## Player order to carry the current load to a specific storage building.
func command_deliver(building: Building) -> void:
	if carried_amount <= 0:
		command_move(building.global_position)
		return
	var keep_target := _target
	var keep_task := _task_active
	_cancel_task()
	_target = keep_target
	_task_active = keep_task
	_go_to_dropoff(building)


## Player order to work on a construction site until it is finished, or to
## repair a damaged building of its own (costs a share of the building's price).
func command_build(site: Building) -> void:
	_cancel_task()
	if site.team != team or site.is_destroyed or (site.is_constructed and not site.is_damaged()):
		return
	_repairing = site.is_constructed
	var path := world.nav.find_path_to_adjacent(get_cell(), site.get_footprint_cells())
	if not follow_cell_path(path):
		_finish_task("Не удаётся подойти к стройке")
		return
	_site = site
	phase = Phase.TO_BUILD


func get_status_text() -> String:
	var load_text := ""
	if carried_amount > 0:
		load_text = " · несёт %d/%d %s" % [carried_amount, get_carry_capacity(),
			ResourceType.GENITIVE_NAMES[carried_type]]
	match phase:
		Phase.TO_RESOURCE:
			return "Идёт к работе" + load_text
		Phase.GATHERING:
			if _target is GoldMine:
				return ("Ждёт у шахты" if _waiting else "Добывает золото") + load_text
			return "Рубит дерево" + load_text
		Phase.TO_DROPOFF:
			return "Несёт на склад" + load_text
		Phase.TO_BUILD:
			return ("Идёт чинить" if _repairing else "Идёт на стройку") + load_text
		Phase.BUILDING:
			if is_instance_valid(_site):
				return ("Чинит: %s" if _repairing else "Строит: %s") % _site.data.display_name
			return "Строит"
	return super.get_status_text() + load_text


func _process(delta: float) -> void:
	super._process(delta)
	if phase == Phase.GATHERING:
		_update_gathering(delta)
	elif phase == Phase.BUILDING:
		_update_building(delta)
	_carry_sprite.visible = carried_amount > 0
	if carried_amount > 0:
		_carry_sprite.texture = CARRY_TEXTURES.get(carried_type)


func _release_target() -> void:
	_leave_mine()
	if is_instance_valid(_target):
		_target.release(self)


## Comes out of a gold mine (visible again, the mine is free).
func _leave_mine() -> void:
	_waiting = false
	if hidden_inside:
		hidden_inside = false
		# Enemy miners stay hidden until the fog of war shows them again.
		visible = team == PLAYER_TEAM
	if is_instance_valid(_target) and _target is GoldMine:
		_target.release(self)


func _leave_site() -> void:
	if is_instance_valid(_site):
		_site.remove_builder(self)
	_site = null
	_repairing = false


func _cancel_task() -> void:
	_release_target()
	_leave_site()
	_task_active = false
	phase = Phase.IDLE
	_target = null
	_dropoff = null
	stop_moving()
	play(&"idle")


func _go_to_resource(source: Node2D) -> void:
	var candidates: Array[Node2D] = []
	if is_instance_valid(source) and not source.is_depleted():
		candidates.append(source)
	# A depleted source is replaced by the nearest one of the same kind.
	var nearby: Array = world.find_gold_mines_near(_last_resource_cell, GOLD_SEARCH_RADIUS) \
		if _gather_type == ResourceType.Type.GOLD \
		else world.find_resources_near(_gather_type, _last_resource_cell, SEARCH_RADIUS)
	for other in nearby:
		if other != source and candidates.size() < MAX_RESOURCE_CANDIDATES:
			candidates.append(other)

	for candidate in candidates:
		var path: Array[Vector2i] = candidate.find_work_path(world.nav, get_cell())
		if follow_cell_path(path):
			if candidate is ResourceNode:
				_append_stand_point(world.cell_to_world(path[-1]), candidate.get_work_focus())
			_target = candidate
			if candidate is WorldProp:
				_last_resource_cell = (candidate as WorldProp).cell
			phase = Phase.TO_RESOURCE
			return

	if candidates.is_empty():
		_finish_task("Поблизости нет ресурса: %s" % ResourceType.DISPLAY_NAMES[_gather_type].to_lower())
	else:
		_finish_task("Не удаётся подойти к месту работы")


func _go_to_dropoff(preferred: Building = null) -> void:
	_release_target()
	_dropoff = preferred if preferred != null else world.find_dropoff(carried_type, get_cell(), team)
	if _dropoff == null or _dropoff.team != team or not _dropoff.accepts(carried_type):
		_finish_task("Некуда сдать: %s" % ResourceType.DISPLAY_NAMES[carried_type].to_lower())
		return
	var path := world.nav.find_path_to_adjacent(get_cell(), _dropoff.get_footprint_cells())
	if not follow_cell_path(path):
		_finish_task("Не удаётся дойти до склада")
		return
	phase = Phase.TO_DROPOFF


func _on_path_finished() -> void:
	match phase:
		Phase.TO_RESOURCE:
			_start_gathering()
		Phase.TO_DROPOFF:
			_deliver()
		Phase.TO_BUILD:
			_start_building()
		_:
			play(&"idle")


## Ends the path at WORK_STAND_DISTANCE from `focus` on the side the worker
## arrives from, so it walks up to the trunk instead of stopping a cell away.
func _append_stand_point(approach: Vector2, focus: Vector2) -> void:
	var offset := approach - focus
	if offset.length() <= WORK_STAND_DISTANCE:
		return
	append_path_point(focus + offset.normalized() * WORK_STAND_DISTANCE)


## A worker at its tree/rock/field keeps its working spot.
func _can_be_pushed() -> bool:
	return phase != Phase.GATHERING


## Dying releases the farm slot and the construction site.
func _on_death() -> void:
	_cancel_task()


## A task's path got blocked with no detour: drop the task and report.
func _on_path_blocked() -> void:
	_finish_task("Путь перекрыт")


func _start_building() -> void:
	if not is_instance_valid(_site) or _site.is_destroyed or (_site.is_constructed and not _repairing):
		_leave_site()
		phase = Phase.IDLE
		play(&"idle")
		return
	phase = Phase.BUILDING
	_site.add_builder(self)
	face_towards(_site.global_position)
	play(&"work", ANIMATIONS[&"work"][2])


func _update_building(delta: float) -> void:
	if _repairing:
		_update_repair(delta)
		return
	if not is_instance_valid(_site) or _site.is_constructed or _site.is_destroyed:
		# Finished by someone else, or cancelled by the player.
		_leave_site()
		phase = Phase.IDLE
		play(&"idle")
		return
	_hammer(delta)
	if _site.add_build_progress(delta * (1.0 + world.bonus(team, "build_speed"))):
		notify("Построено: %s" % _site.data.display_name)
		_leave_site()
		phase = Phase.IDLE
		play(&"idle")


func _update_repair(delta: float) -> void:
	if not is_instance_valid(_site) or _site.is_destroyed:
		_leave_site()
		phase = Phase.IDLE
		play(&"idle")
		return
	_hammer(delta)
	if not _site.repair(delta * (1.0 + world.bonus(team, "build_speed"))):
		notify(("Отремонтировано: %s" % _site.data.display_name) if not _site.is_damaged() else "Не хватает ресурсов на ремонт")
		_leave_site()
		phase = Phase.IDLE
		play(&"idle")


## A hammer blow now and then on the building site (heard where seen).
func _hammer(delta: float) -> void:
	_hammer_timer -= delta
	if _hammer_timer <= 0.0:
		_hammer_timer = HAMMER_INTERVAL
		AudioManager.world(&"hammer", world, _site.global_position)


func _start_gathering() -> void:
	if not is_instance_valid(_target) or _target.is_depleted():
		_go_to_resource(null)
		return
	phase = Phase.GATHERING
	_gather_timer = 0.0
	if not _target.try_reserve(self):
		# A gold mine holds one worker at a time: wait at the entrance.
		_waiting = true
		face_towards(_target.get_work_focus())
		play(&"idle")
		return
	_waiting = false
	if _target is GoldMine:
		hidden_inside = true
		visible = false   # inside the mine
	_gather_interval = _target.get_gather_interval(data.gather_interval) \
		/ (1.0 + world.bonus(team, GATHER_BONUS_KEYS.get(_gather_type, "")))
	var focus: Vector2 = _target.get_work_focus()
	face_towards(focus)
	play(&"work", ANIMATIONS[&"work"][1] / _gather_interval)   # one cycle per gather


func _update_gathering(delta: float) -> void:
	if not is_instance_valid(_target) or (_waiting and _target.is_depleted()):
		_after_resource_lost()
		return
	if _waiting:
		if _target.try_reserve(self):
			_start_gathering()
		return
	_gather_timer += delta
	if _gather_timer < _gather_interval:
		return
	_gather_timer -= _gather_interval
	var taken: int = _target.harvest(1)
	if taken > 0:
		carried_type = _gather_type
		carried_amount += taken
		if GATHER_SOUNDS.has(_gather_type):
			AudioManager.world(GATHER_SOUNDS[_gather_type], world, _target.global_position)
	if _target is GoldMine:
		# One trip of gold per visit: step out and carry it home.
		_leave_mine()
		if carried_amount > 0:
			_go_to_dropoff()
		else:
			_after_resource_lost()
		return
	if carried_amount >= get_carry_capacity():
		_go_to_dropoff()
	elif taken == 0 or _target.is_depleted():
		_after_resource_lost()


## The current resource is gone: deliver what we have or find a new one.
func _after_resource_lost() -> void:
	_release_target()
	_target = null
	if carried_amount > 0:
		_go_to_dropoff()
	else:
		_go_to_resource(null)


func _deliver() -> void:
	if carried_amount > 0 and (not is_instance_valid(_dropoff) or not _dropoff.accepts(carried_type)):
		_go_to_dropoff()   # the storage was destroyed on the way: find another
		return
	if is_instance_valid(_dropoff) and carried_amount > 0:
		carried_amount -= _dropoff.deposit(carried_type, carried_amount)
	_dropoff = null
	if carried_amount > 0:
		# Storage is full: keep the load (nothing is lost) and wait for orders.
		_finish_task("Склад заполнен: %s не помещается" % ResourceType.DISPLAY_NAMES[carried_type].to_lower())
		return
	if not _task_active:
		phase = Phase.IDLE
		play(&"idle")
		return
	if is_instance_valid(_target) and not _target.is_depleted():
		_gather_type = _target.get_resource_type()
		_go_to_resource(_target)
	else:
		_go_to_resource(null)


func _finish_task(message: String) -> void:
	_release_target()
	_leave_site()
	_task_active = false
	phase = Phase.IDLE
	_target = null
	stop_moving()
	play(&"idle")
	notify(message)
