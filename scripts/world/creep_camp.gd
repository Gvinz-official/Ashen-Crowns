class_name CreepCamp
extends Node
## A camp of neutral creatures (stage Э3), usually guarding a gold mine.
##
## - Creatures stand around the camp cell and guard it (Soldier.leash_radius).
## - Hit one and the whole camp answers: the others attack the intruder.
## - Chased too far from the camp, a creature gives up and walks back.
## - When nobody is fighting, creatures at home regain health quickly, so a
##   half-finished fight does not stay won.
## - Every creature carries a gold bounty for the killer's team; when the last
##   one dies the camp is cleared and the mine it guarded is free.

signal cleared(camp: CreepCamp, by_team: int)

const THINK_INTERVAL := 0.5
## A creature this close to its spawn point counts as "at home".
const HOME_DISTANCE := 24.0

var data: CampData
var cell: Vector2i
## The gold mine this camp guards (null for other camps).
var mine: GoldMine
var units: Array[Soldier] = []
var is_cleared: bool = false

var _world: WorldMap
var _think: float = 0.0
var _last_killer_team: int = -1


## Spawns the creatures on free cells around `camp_cell`.
func setup(world: WorldMap, camp_data: CampData, camp_cell: Vector2i, guarded: GoldMine = null) -> void:
	_world = world
	data = camp_data
	cell = camp_cell
	mine = guarded
	name = "Camp_%d_%d" % [cell.x, cell.y]
	var cells := world.nav.walkable_cells_around(cell, data.units.size())
	for i in mini(cells.size(), data.units.size()):
		var unit := world.spawn_unit(data.units[i], cells[i], Unit.NEUTRAL_TEAM) as Soldier
		unit.leash_radius = data.leash_radius
		unit.home = world.cell_to_world(cells[i])
		unit.set_meta(&"camp", self)
		unit.damaged.connect(_on_member_damaged)
		unit.died.connect(_on_member_died)
		units.append(unit)


## Loading a save: the camp takes over creatures that already exist.
func adopt(world: WorldMap, camp_data: CampData, camp_cell: Vector2i, guarded: GoldMine,
		members: Array[Soldier], cleared_already: bool) -> void:
	_world = world
	data = camp_data
	cell = camp_cell
	mine = guarded
	is_cleared = cleared_already
	name = "Camp_%d_%d" % [cell.x, cell.y]
	for unit in members:
		unit.set_meta(&"camp", self)
		unit.damaged.connect(_on_member_damaged)
		unit.died.connect(_on_member_died)
		units.append(unit)


func get_center() -> Vector2:
	return _world.cell_to_world(cell)


func get_alive() -> Array[Soldier]:
	var alive: Array[Soldier] = []
	for u in units:
		if is_instance_valid(u) and not u.is_dead:
			alive.append(u)
	return alive


## True while any creature of the camp is fighting or chasing.
func is_fighting() -> bool:
	return get_alive().any(func(u: Soldier) -> bool: return u.target != null)


func _process(delta: float) -> void:
	if is_cleared:
		return
	_think -= delta
	if _think > 0.0:
		return
	_think = THINK_INTERVAL
	if is_fighting():
		return
	for u in get_alive():
		if u.global_position.distance_to(u.home) <= HOME_DISTANCE and not u.is_moving():
			u.heal(ceili(u.get_max_health() * data.regen_per_second * THINK_INTERVAL))
		elif not u.is_moving() and u.order != Soldier.Order.MOVE:
			u.command_move(u.home)   # drifted (pushed, chased): walk home


## One creature was hit: the whole camp turns on the attacker.
func _on_member_damaged(_unit: Unit, source: Unit) -> void:
	if not is_instance_valid(source) or source.is_dead:
		return
	if source.global_position.distance_to(get_center()) > data.leash_radius:
		return
	for u in get_alive():
		if u.target == null:
			u.command_attack(source)


func _on_member_died(unit: Unit) -> void:
	if is_instance_valid(unit.last_attacker):
		_last_killer_team = unit.last_attacker.team
	if get_alive().is_empty() and not is_cleared:
		is_cleared = true
		cleared.emit(self, _last_killer_team)
