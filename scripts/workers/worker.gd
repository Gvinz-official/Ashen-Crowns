class_name Worker
extends Unit
## Worker unit: gathers from ResourceNodes and carries the load to the
## nearest drop-off building, repeating until the order is cancelled or no
## reachable resource is left nearby.
##
## Gather loop: TO_RESOURCE -> GATHERING -> TO_DROPOFF -> (deposit) -> TO_RESOURCE

enum Phase { IDLE, TO_RESOURCE, GATHERING, TO_DROPOFF }

## How far (cells) a worker looks for a replacement resource.
const SEARCH_RADIUS := 10
## How many candidate resources are path-checked before giving up.
const MAX_RESOURCE_CANDIDATES := 6
## Pixels a worker steps from its cell centre towards the resource.
const GATHER_STEP_IN := 12.0

var phase: Phase = Phase.IDLE
var carried_type: ResourceType.Type = ResourceType.Type.WOOD
var carried_amount: int = 0

var _target: ResourceNode
var _gather_type: ResourceType.Type = ResourceType.Type.WOOD
var _last_resource_cell: Vector2i
var _dropoff: Building
var _gather_timer: float = 0.0

@onready var _carry_sprite: Sprite2D = $CarrySprite


func command_move(world_pos: Vector2) -> void:
	_cancel_task()
	super.command_move(world_pos)


## Player gather order on a specific resource node.
func command_gather(node: ResourceNode) -> void:
	_cancel_task()
	if data.carry_capacity <= 0:
		notify("Этот юнит не умеет добывать")
		return
	_gather_type = node.get_resource_type()
	_last_resource_cell = node.cell
	if carried_amount > 0 and carried_type != _gather_type:
		carried_amount = 0  # a different resource: the old load is dropped
	if carried_amount >= data.carry_capacity:
		_target = node
		_go_to_dropoff()
		return
	_go_to_resource(node)


func get_status_text() -> String:
	var load_text := ""
	if carried_amount > 0:
		load_text = " · несёт %d/%d %s" % [carried_amount, data.carry_capacity,
			ResourceType.GENITIVE_NAMES[carried_type]]
	match phase:
		Phase.TO_RESOURCE:
			return "Идёт к ресурсу" + load_text
		Phase.GATHERING:
			return "Добывает" + load_text
		Phase.TO_DROPOFF:
			return "Несёт на склад" + load_text
	return super.get_status_text() + load_text


func _process(delta: float) -> void:
	super._process(delta)
	if phase == Phase.GATHERING:
		_update_gathering(delta)
	_carry_sprite.visible = carried_amount > 0


func _cancel_task() -> void:
	phase = Phase.IDLE
	_target = null
	_dropoff = null
	stop_moving()
	play(&"idle")


func _go_to_resource(node: ResourceNode) -> void:
	var candidates: Array[ResourceNode] = []
	if node != null and not node.is_depleted():
		candidates.append(node)
	for other in world.find_resources_near(_gather_type, _last_resource_cell, SEARCH_RADIUS):
		if other != node and candidates.size() < MAX_RESOURCE_CANDIDATES:
			candidates.append(other)

	for candidate in candidates:
		var path := world.nav.find_path_to_adjacent(get_cell(), [candidate.cell])
		if follow_cell_path(path):
			_target = candidate
			_last_resource_cell = candidate.cell
			phase = Phase.TO_RESOURCE
			return

	_finish_task("Нет доступных ресурсов: %s" % ResourceType.DISPLAY_NAMES[_gather_type].to_lower()
		if candidates.is_empty() else "Не удаётся подойти к ресурсу")


func _go_to_dropoff() -> void:
	_dropoff = world.find_dropoff(carried_type, get_cell())
	if _dropoff == null:
		_finish_task("Некуда сдать ресурс")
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
		_:
			play(&"idle")


func _start_gathering() -> void:
	if not is_instance_valid(_target) or _target.is_depleted():
		_go_to_resource(null)
		return
	phase = Phase.GATHERING
	_gather_timer = 0.0
	# Step a little towards the trunk so the worker visibly stands at the
	# tree; the next path starts from this cell's centre again.
	global_position = global_position.move_toward(_target.global_position, GATHER_STEP_IN)
	face_towards(_target.global_position)
	play(&"work", 3.0 / data.gather_interval)


func _update_gathering(delta: float) -> void:
	if not is_instance_valid(_target):
		_after_resource_lost()
		return
	_gather_timer += delta
	if _gather_timer < data.gather_interval:
		return
	_gather_timer -= data.gather_interval
	var taken := _target.harvest(1)
	if taken > 0:
		carried_type = _gather_type
		carried_amount += taken
	if carried_amount >= data.carry_capacity:
		_go_to_dropoff()
	elif taken == 0 or _target.is_depleted():
		_after_resource_lost()


## The current resource is gone: deliver what we have or find a new one.
func _after_resource_lost() -> void:
	_target = null
	if carried_amount > 0:
		_go_to_dropoff()
	else:
		_go_to_resource(null)


func _deliver() -> void:
	if is_instance_valid(_dropoff) and carried_amount > 0:
		var accepted := _dropoff.deposit(carried_type, carried_amount)
		carried_amount -= accepted
	_dropoff = null
	if carried_amount > 0:
		_finish_task("Склад не принимает этот ресурс")
		return
	if is_instance_valid(_target) and not _target.is_depleted():
		_go_to_resource(_target)
	else:
		_go_to_resource(null)


func _finish_task(message: String) -> void:
	phase = Phase.IDLE
	_target = null
	stop_moving()
	play(&"idle")
	notify(message)
