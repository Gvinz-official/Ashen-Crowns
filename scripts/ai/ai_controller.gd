class_name AIController
extends Node
## A computer-controlled faction (GDD section 15). Plays by the player's
## rules: its own ResourceLedger, workers that walk and carry, buildings
## that cost resources and labour, units that need housing.
##
## Thinks every profile.tick_interval seconds (never every frame):
##   economy      idle workers -> build sites, then gold mine / wood by weights
##   construction next entry of the build order near the Town Hall
##   training     workers up to target, swordsmen up to max_army
##   defence      enemy units near the Town Hall -> whole army responds
##   attacks      after first_attack_time, every attack_cooldown, one
##                limited wave of attack_army_size marches on the player's
##                Town Hall and retreats when it falls below retreat_ratio

signal notified(text: String)

enum State { PEACE, DEFENDING, ATTACKING }

const WORKER_SCENE := preload("res://scenes/units/worker.tscn")
const SWORDSMAN_SCENE := preload("res://scenes/units/swordsman.tscn")
const TOWN_HALL_SCENE := preload("res://scenes/buildings/town_hall.tscn")
## A wave standing idle this long at the target goes home.
const WAVE_IDLE_RETURN := 30.0
## A resource with less free storage than this is not gathered.
const FULL_STORAGE_MARGIN := 20
## Resource nodes path-checked per gather decision.
const MAX_SOURCE_CHECKS := 8

static var _data_cache: Dictionary = {}   # PackedScene -> BuildingData

var profile: AIProfile
var ledger: ResourceLedger
var hall: Building
## The faction's own gold mine next to its Town Hall (never guarded by creeps).
var home_mine: GoldMine
var state: State = State.PEACE
## Game seconds since the AI started.
var elapsed: float = 0.0
var next_attack_time: float = 0.0
var wave: Array[Soldier] = []
var waves_sent: int = 0

var _world: WorldMap
var _target: Building           # the player's Town Hall
var _tick: float = 0.0
var _wave_idle: float = 0.0


## Founds the faction's settlement centred on `hall_cell`.
func setup(world: WorldMap, ai_profile: AIProfile, hall_cell: Vector2i, target: Building) -> void:
	_world = world
	profile = ai_profile
	_target = target
	ledger = ResourceLedger.new()
	ledger.name = "Ledger"
	add_child(ledger)
	world.register_ledger(profile.team, ledger)
	world.clear_props_around(hall_cell, profile.base_clearing_radius)
	hall = world.place_building(TOWN_HALL_SCENE, hall_cell, ledger, true, profile.team)
	_place_home_mine()
	for type: int in profile.starting_resources:
		ledger.add(type, profile.starting_resources[type])
	for i in profile.starting_workers:
		world.spawn_unit(WORKER_SCENE, world.free_cell_near(hall), profile.team)
	for i in profile.starting_soldiers:
		world.spawn_unit(SWORDSMAN_SCENE, world.free_cell_near(hall), profile.team)
	next_attack_time = profile.first_attack_time


## A gold mine a few cells from the Town Hall, like the player's.
func _place_home_mine() -> void:
	for r in range(5, 9):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := hall.center_cell + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == r and _world.can_place_gold_mine(c):
					home_mine = _world.place_gold_mine(c, profile.home_mine_gold)
					return


func _process(delta: float) -> void:
	if _world == null or not is_instance_valid(hall):
		return
	elapsed += delta
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = profile.tick_interval
	think()


## Decisions made so far (one per tick, never per frame).
var decisions: int = 0


## One decision pass (public so tests can force it).
func think() -> void:
	decisions += 1
	_manage_construction()
	_manage_workers()
	_manage_training()
	_manage_defense()
	_manage_attack()


# --- Queries ---------------------------------------------------------------------

func get_units(script_type: Variant) -> Array:
	var result: Array = []
	for node in get_tree().get_nodes_in_group(Unit.team_group(profile.team)):
		if is_instance_of(node, script_type) and not (node as Unit).is_dead:
			result.append(node)
	return result


func get_buildings() -> Array[Building]:
	var result: Array[Building] = []
	for b in _world.get_buildings():
		if b.team == profile.team:
			result.append(b)
	return result


# --- Construction ------------------------------------------------------------------

## Next build-order scene not yet owned (counting repeats), or null.
func next_build() -> PackedScene:
	var wanted := {}
	for scene in profile.build_order:
		var data := _data_of(scene)
		wanted[data] = wanted.get(data, 0) + 1
		var owned := get_buildings().filter(func(b: Building) -> bool: return b.data == data).size()
		if owned < wanted[data]:
			return scene
	return null


func _manage_construction() -> void:
	# One site at a time keeps workers on the economy.
	if get_buildings().any(func(b: Building) -> bool: return not b.is_constructed):
		return
	var scene := next_build()
	if scene == null:
		return
	var data := _data_of(scene)
	if not ledger.can_afford(data.cost):
		return
	var spot := _find_spot(data)
	if spot == Vector2i(-1, -1):
		return
	_world.start_construction(scene, data, spot, ledger, profile.team)


func _find_spot(data: BuildingData) -> Vector2i:
	var center := hall.center_cell
	for r in range(3, profile.base_clearing_radius + 6):
		var ring: Array[Vector2i] = []
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) == r:
					ring.append(center + Vector2i(dx, dy))
		for cell in ring:
			if _world.can_place(data, cell) and _keeps_gap(data, cell):
				return cell
	return Vector2i(-1, -1)


## Leaves a one-cell lane around buildings so workers are never walled in.
func _keeps_gap(data: BuildingData, center: Vector2i) -> bool:
	for cell in WorldMap.footprint_cells(data, center):
		for d in NavGrid.NEIGHBORS_8:
			if _world.get_building_at(cell + d) != null:
				return false
	return true


# --- Economy -----------------------------------------------------------------------

func _manage_workers() -> void:
	var workers := get_units(Worker)
	var idle := workers.filter(func(w: Worker) -> bool: return w.phase == Worker.Phase.IDLE and not w.is_moving())
	if idle.is_empty():
		return
	# Builders first.
	for site in get_buildings():
		if site.is_constructed:
			continue
		var on_site := site.get_builder_count() + workers.filter(
			func(w: Worker) -> bool: return w.phase == Worker.Phase.TO_BUILD and w._site == site).size()
		while on_site < profile.builders_per_site and not idle.is_empty():
			(idle.pop_back() as Worker).command_build(site)
			on_site += 1
	# Then gatherers, filling the most under-staffed resource. A load that
	# no storage can take any more is dropped instead of blocking the worker.
	for w: Worker in idle:
		if w.carried_amount > 0 and ledger.get_free_space(w.carried_type) < w.carried_amount:
			w.drop_cargo()
		var type := _most_needed_resource(workers)
		var source := _find_source(type)
		if source == null and ledger.get_free_space(ResourceType.Type.WOOD) >= FULL_STORAGE_MARGIN:
			source = _find_source(ResourceType.Type.WOOD)
		if source != null:
			w.command_gather(source)


func _most_needed_resource(workers: Array) -> ResourceType.Type:
	var counts := {}
	for w: Worker in workers:
		if w.phase in [Worker.Phase.TO_RESOURCE, Worker.Phase.GATHERING, Worker.Phase.TO_DROPOFF]:
			counts[w._gather_type] = counts.get(w._gather_type, 0) + 1
	var best := ResourceType.Type.WOOD
	var best_score := INF
	for type: int in profile.gather_weights:
		if ledger.get_free_space(type) < FULL_STORAGE_MARGIN:
			continue   # nowhere to put it: send workers elsewhere
		var score := float(counts.get(type, 0)) / float(profile.gather_weights[type])
		if score < best_score:
			best_score = score
			best = type
	return best


func _find_source(type: ResourceType.Type) -> Node2D:
	if type == ResourceType.Type.GOLD:
		var mines := _world.find_gold_mines_near(hall.center_cell, profile.gather_radius)
		return mines[0] if not mines.is_empty() else null
	# Nearest reachable node; path checks are bounded per decision.
	var from := _world.free_cell_near(hall)
	var found := _world.find_resources_near(type, hall.center_cell, profile.gather_radius)
	for i in mini(found.size(), MAX_SOURCE_CHECKS):
		if not found[i].find_work_path(_world.nav, from).is_empty():
			return found[i]
	return null


# --- Training ----------------------------------------------------------------------

func _manage_training() -> void:
	if get_units(Worker).size() + _queued(hall, WORKER_SCENE) < profile.target_workers and hall.queue.is_empty():
		hall.enqueue(WORKER_SCENE)
	for b in get_buildings():
		if not b.can_train() or not b.data.trains.has(SWORDSMAN_SCENE):
			continue
		var army := get_units(Soldier).size() + _queued(b, SWORDSMAN_SCENE)
		if army < profile.max_army and b.queue.size() < profile.train_queue_size:
			b.enqueue(SWORDSMAN_SCENE)


func _queued(b: Building, scene: PackedScene) -> int:
	return b.queue.filter(func(s: PackedScene) -> bool: return s == scene).size()


# --- Defence -----------------------------------------------------------------------

## Enemy units (any other team) close to the Town Hall.
func get_threats() -> Array[Unit]:
	var threats: Array[Unit] = []
	var reach := profile.defense_radius * 32.0
	for node in get_tree().get_nodes_in_group(&"units"):
		var u := node as Unit
		if u.team != profile.team and not u.is_dead and u.global_position.distance_to(hall.global_position) <= reach:
			threats.append(u)
	return threats


func _manage_defense() -> void:
	var threats := get_threats()
	if threats.is_empty():
		if state == State.DEFENDING:
			state = State.PEACE
			for s: Soldier in get_units(Soldier):
				s.command_move(_guard_point())
		return
	if state == State.PEACE:
		state = State.DEFENDING
	for s: Soldier in get_units(Soldier):
		if state == State.ATTACKING and wave.has(s):
			continue   # the wave keeps marching; the rest defends
		if s.target == null or not is_instance_valid(s.target) or s.target.is_dead:
			s.command_attack(_nearest(s, threats))


func _nearest(s: Unit, units: Array[Unit]) -> Unit:
	var best: Unit = null
	for u in units:
		if best == null or s.global_position.distance_to(u.global_position) < s.global_position.distance_to(best.global_position):
			best = u
	return best


func _guard_point() -> Vector2:
	return _world.cell_to_world(_world.free_cell_near(hall))


# --- Limited attacks ---------------------------------------------------------------

func _manage_attack() -> void:
	wave = wave.filter(func(s) -> bool: return is_instance_valid(s) and not s.is_dead)
	if state == State.ATTACKING:
		_update_wave()
		return
	if state == State.DEFENDING or elapsed < next_attack_time or not is_instance_valid(_target):
		return
	var ready := get_units(Soldier).filter(func(s: Soldier) -> bool: return s.order == Soldier.Order.IDLE)
	if ready.size() < profile.attack_army_size:
		return
	wave.clear()
	for i in profile.attack_army_size:
		wave.append(ready[i])
	for s in wave:
		s.command_attack_move(_target.global_position)
	state = State.ATTACKING
	waves_sent += 1
	_wave_idle = 0.0
	next_attack_time = elapsed + profile.attack_cooldown
	notified.emit("%s выступил в поход на ваше поселение!" % profile.faction_name)


func _update_wave() -> void:
	if wave.size() <= floori(profile.attack_army_size * profile.retreat_ratio):
		_retreat("%s отступает" % profile.faction_name)
		return
	var idle := wave.all(func(s: Soldier) -> bool: return s.order == Soldier.Order.IDLE and s.target == null)
	_wave_idle = _wave_idle + profile.tick_interval if idle else 0.0
	if _wave_idle >= WAVE_IDLE_RETURN:
		_retreat("")


func _retreat(message: String) -> void:
	for s in wave:
		s.command_move(_guard_point())
	wave.clear()
	state = State.PEACE
	if message != "":
		notified.emit(message)


static func _data_of(scene: PackedScene) -> BuildingData:
	if not _data_cache.has(scene):
		var node := scene.instantiate() as Building
		_data_cache[scene] = node.data
		node.free()
	return _data_cache[scene]
