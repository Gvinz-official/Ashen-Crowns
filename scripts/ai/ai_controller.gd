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
##   heroes       (stage Э4) hire at the altar, revive the fallen, spend
##                skill points, cast abilities in a fight, walk home when
##                badly hurt, march with the attack wave
##   creeping     in peace the first hero leads a small party against the
##                nearest easy creep camp for experience and gold
##   diplomacy    (7.3) attacks only at war; accepts or refuses the player's
##                truce and alliance, takes gifts, grows tired of a weak
##                neighbour, warns and declares war, offers a truce after
##                a broken wave; allies defend each other's towns

signal notified(text: String)

enum State { PEACE, DEFENDING, ATTACKING, CREEPING }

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
## The camp being cleared and the soldiers sent there (State.CREEPING).
var creep_camp: CreepCamp
var creep_party: Array[Soldier] = []
var camps_cleared: int = 0
## Its Town Hall fell: the faction stops thinking (its units stay).
var defeated: bool = false
## Heroes walking home to heal.
var _resting: Array = []
var _last_gift: float = -INF
var _refused: Dictionary = {}     # proposal kind -> elapsed when refused
var _warned: bool = false
var _offer_truce: bool = false

var _world: WorldMap
var _target: Building           # the player's Town Hall
## The town the current wave marches on (the player's or another faction's).
var wave_target: Building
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
	hall = world.place_building(profile.hall_scene, hall_cell, ledger, true, profile.team)
	_place_home_mine()
	for type: int in profile.starting_resources:
		ledger.add(type, profile.starting_resources[type])
	for i in profile.starting_workers:
		world.spawn_unit(profile.worker_scene, world.free_cell_near(hall), profile.team)
	for i in profile.starting_soldiers:
		world.spawn_unit(profile.army_scenes[0], world.free_cell_near(hall), profile.team)
	next_attack_time = profile.first_attack_time


## Loading a save: takes over the restored town instead of founding one.
func restore_state(world: WorldMap, ai_profile: AIProfile, target: Building, ai_ledger: ResourceLedger,
		d: Dictionary, units: Dictionary, buildings: Dictionary) -> void:
	_world = world
	profile = ai_profile
	_target = target
	ledger = ai_ledger
	add_child(ledger)
	world.register_ledger(profile.team, ledger)
	SaveGame._restore_amounts(ledger, d["ledger"])
	hall = buildings.get(d["hall"])
	wave_target = buildings.get(d.get("wave_target", ""))
	if d["home_mine"] != null:
		for m in world.get_gold_mines():
			if m.center_cell == SaveGame._to_vi(d["home_mine"]):
				home_mine = m
	state = int(d["state"]) as State
	elapsed = float(d["elapsed"])
	next_attack_time = float(d["next_attack"])
	waves_sent = int(d["waves"])
	for id in d["wave"]:
		if units.has(id):
			wave.append(units[id])
	for id in d["party"]:
		if units.has(id):
			creep_party.append(units[id])
			(units[id] as Soldier).ignore_buildings = true
	var ci := int(d["creep_camp"])
	creep_camp = world.get_camps()[ci] if ci >= 0 and ci < world.get_camps().size() else null
	if state == State.CREEPING and creep_camp == null:
		state = State.PEACE
	camps_cleared = int(d["camps_cleared"])
	defeated = bool(d["defeated"])
	decisions = int(d["decisions"])
	_last_gift = SaveGame._from_f(d["last_gift"], -INF)
	for k: String in d["refused"]:
		_refused[StringName(k)] = float(d["refused"][k])
	_warned = bool(d["warned"])
	_offer_truce = bool(d["offer_truce"])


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
	if _world == null or defeated or not is_instance_valid(hall) or hall.is_destroyed:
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
	_manage_heroes()
	_manage_creeping()
	_manage_diplomacy()


# --- Queries ---------------------------------------------------------------------

func get_units(script_type: Variant) -> Array:
	var result: Array = []
	for node in get_tree().get_nodes_in_group(Unit.team_group(profile.team)):
		if is_instance_of(node, script_type) and not (node as Unit).is_dead:
			result.append(node)
	return result


## Soldiers without the heroes (the army counted for training and waves).
func get_army() -> Array:
	return get_units(Soldier).filter(func(s: Soldier) -> bool: return not s is Hero)


func get_heroes() -> Array[Hero]:
	return _world.get_heroes(profile.team)


func get_buildings() -> Array[Building]:
	var result: Array[Building] = []
	for b in _world.get_buildings():
		if b.team == profile.team:
			result.append(b)
	return result


# --- Construction ------------------------------------------------------------------

## Food headroom below which the AI builds housing before anything else
## (balance pass: without it both AIs sat at their food cap for most of the
## match while gold piled up).
const HOUSING_HEADROOM := 4
## Army limit growth: +2 every ARMY_GROWTH_TIME seconds, up to twice the base.
const ARMY_GROWTH_TIME := 480.0


## The army limit now: the profile's, growing with time so late waves use
## the gold a faction has piled up.
func get_max_army() -> int:
	return profile.max_army + mini(profile.max_army, int(elapsed / ARMY_GROWTH_TIME) * 2)


## The faction's housing building (first build-order entry that gives food
## and trains nothing), or null.
func _housing_scene() -> PackedScene:
	for scene in profile.build_order:
		var d := _data_of(scene)
		if d.population_capacity > 0 and d.trains.is_empty():
			return scene
	return null


## Next build-order scene not yet owned (counting repeats), or null. Housing
## comes first whenever food runs short.
func next_build() -> PackedScene:
	var house := _housing_scene()
	if house != null and _world.get_food_used(profile.team) + HOUSING_HEADROOM >= _world.get_population_capacity(profile.team) \
			and next_order_build() != null and _data_of(next_order_build()).population_capacity == 0:
		return house
	if house != null and next_order_build() == null \
			and _world.get_food_used(profile.team) + HOUSING_HEADROOM >= _world.get_population_capacity(profile.team) \
			and _world.get_population_capacity(profile.team) < MAX_FOOD_CAP:
		return house
	return next_order_build()


## Food cap past which the AI stops adding housing.
const MAX_FOOD_CAP := 60


func next_order_build() -> PackedScene:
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
		var score := float(counts.get(type, 0)) / _gather_weight(type)
		if score < best_score:
			best_score = score
			best = type
	return best


## Balance pass: a resource that runs short while the other piles up gets
## three times the workers (the simulation showed AIs with 7000 gold and no
## wood, unable to train anything).
const SHORT_STOCK := 200
const PILED_STOCK := 1000


func _gather_weight(type: int) -> float:
	var w := float(profile.gather_weights[type])
	var piled := false
	for other: int in profile.gather_weights:
		if other != type and ledger.get_amount(other) >= PILED_STOCK:
			piled = true
	if ledger.get_amount(type) < SHORT_STOCK and piled:
		w *= 3.0
	return w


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
	if get_units(Worker).size() + _queued(hall, profile.worker_scene) < profile.target_workers and hall.queue.is_empty():
		hall.enqueue(profile.worker_scene)
	for b in get_buildings():
		if not b.can_train():
			continue
		# A mixed army: the kind it has fewest of first (an era-locked kind,
		# such as the ram, simply fails to queue and the next one is tried).
		var kinds := profile.army_scenes.filter(func(sc: PackedScene) -> bool: return b.data.trains.has(sc))
		kinds.sort_custom(_fewer_of)
		for scene: PackedScene in kinds:
			var army := get_army().size() + _queued_army()
			if army >= get_max_army() or b.queue.size() >= profile.train_queue_size:
				break
			if b.enqueue(scene) == "":
				break


func _count_kind(scene: PackedScene) -> int:
	var data := Building.unit_data_of(scene)
	var n := get_army().filter(func(u: Unit) -> bool: return u.data == data).size()
	for b in get_buildings():
		n += _queued(b, scene)
	return n


func _fewer_of(a: PackedScene, b: PackedScene) -> bool:
	return _count_kind(a) < _count_kind(b)


## Army units waiting in every training queue of the faction.
func _queued_army() -> int:
	var total := 0
	for b in get_buildings():
		for s in b.queue:
			if profile.army_scenes.has(s):
				total += 1
	return total


func _queued(b: Building, scene: PackedScene) -> int:
	return b.queue.filter(func(s: PackedScene) -> bool: return s == scene).size()


# --- Defence -----------------------------------------------------------------------

## Enemy units (any other team) close to the Town Hall.
func get_threats() -> Array[Unit]:
	var threats: Array[Unit] = []
	var reach := profile.defense_radius * 32.0
	for node in get_tree().get_nodes_in_group(&"units"):
		var u := node as Unit
		if u.is_dead or not _world.are_enemies(profile.team, u.team):
			continue
		if u.global_position.distance_to(hall.global_position) <= reach:
			threats.append(u)
		elif _ally_hall() != null and u.global_position.distance_to(_ally_hall().global_position) <= reach:
			threats.append(u)   # allies defend each other's towns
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
		if (state == State.ATTACKING and (wave.has(s) or s is Hero)) or (state == State.CREEPING and creep_party.has(s)):
			continue   # the wave keeps marching, the party creeping; the rest defends
		if s is Hero and _resting.has(s):
			continue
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
	if state in [State.DEFENDING, State.CREEPING] or elapsed < next_attack_time:
		return
	var goal := get_attack_target()
	if goal == null:
		return
	var ready := get_army().filter(func(s: Soldier) -> bool: return s.order == Soldier.Order.IDLE)
	if ready.size() < profile.attack_army_size:
		return
	wave.clear()
	for i in profile.attack_army_size:
		wave.append(ready[i])
	wave_target = goal
	for s in wave:
		s.command_attack_move(goal.global_position)
	for h in _ready_heroes():
		h.command_attack_move(goal.global_position)   # heroes lead the wave
	state = State.ATTACKING
	waves_sent += 1
	_wave_idle = 0.0
	next_attack_time = elapsed + profile.attack_cooldown
	if goal.team == Unit.PLAYER_TEAM:
		notified.emit("%s выступил в поход на ваше поселение!" % profile.faction_name)
	else:
		notified.emit("%s идёт войной на %s" % [profile.faction_name, goal.data.display_name.to_lower()])


## The nearest standing Town Hall of a team this faction is at war with
## (the player's or another faction's), or null when at peace with all.
func get_attack_target() -> Building:
	var best: Building = null
	for b in _world.get_buildings():
		if b.is_destroyed or b.team == profile.team or b.team == Unit.NEUTRAL_TEAM or not _world.are_enemies(profile.team, b.team):
			continue
		if not (b.data.trains.size() > 0 and b.data.population_capacity > 0):
			continue   # only town halls: the heart of a faction
		if best == null or b.global_position.distance_to(hall.global_position) < best.global_position.distance_to(hall.global_position):
			best = b
	return best


func _update_wave() -> void:
	if not is_instance_valid(wave_target) or wave_target.is_destroyed or not _world.are_enemies(profile.team, wave_target.team):
		_retreat("")   # peace was made, or the town fell: the wave goes home
		return
	if wave.size() <= floori(profile.attack_army_size * profile.retreat_ratio):
		_retreat("%s отступает" % profile.faction_name)
		return
	for h in _ready_heroes():
		if h.order == Soldier.Order.IDLE and h.target == null and _wave_idle == 0.0:
			h.command_attack_move(wave_target.global_position)   # back on the march after a spell
	var idle := wave.all(func(s: Soldier) -> bool: return s.order == Soldier.Order.IDLE and s.target == null)
	_wave_idle = _wave_idle + profile.tick_interval if idle else 0.0
	if _wave_idle >= WAVE_IDLE_RETURN:
		_retreat("")


func _retreat(message: String) -> void:
	for s in wave:
		s.command_move(_guard_point())
	for h in _ready_heroes():
		h.command_move(_guard_point())
	wave.clear()
	state = State.PEACE
	if message != "":
		notified.emit(message)
		_offer_truce = true   # a broken wave makes the faction think of peace


# --- Heroes (stage Э4) ----------------------------------------------------------------

func get_altar() -> Building:
	for b in get_buildings():
		if b.is_constructed and b.data.revives_heroes:
			return b
	return null


## Living heroes that are not walking home to heal.
func _ready_heroes() -> Array[Hero]:
	var heroes: Array[Hero] = []
	for h in get_heroes():
		if not h.is_dead and not _resting.has(h):
			heroes.append(h)
	return heroes


func _manage_heroes() -> void:
	var altar := get_altar()
	if altar != null:
		_hire_or_revive(altar)
	for h in get_heroes():
		if h.is_dead:
			_resting.erase(h)
			continue
		while h.skill_points > 0 and _learn_next(h):
			pass
		var ratio := float(h.health) / h.get_max_health()
		if _resting.has(h):
			if ratio >= profile.hero_return_ratio:
				_resting.erase(h)
			continue
		if ratio < profile.hero_retreat_ratio and h.global_position.distance_to(hall.global_position) > 160.0:
			_resting.append(h)
			h.command_move(_guard_point())
			continue
		if h.get_casting() == null and not h.is_stunned():
			_try_cast(h)


func _hire_or_revive(altar: Building) -> void:
	for h in get_heroes():
		if h.is_dead and altar.reviving == null and altar.get_revive_error(h) == "":
			altar.start_revive(h)
			return
	if not altar.queue.is_empty():
		return
	var owned := get_heroes().size()
	if owned >= profile.hero_scenes.size():
		return
	var scene := profile.hero_scenes[owned]
	var wait: float = profile.hero_hire_times[owned] if owned < profile.hero_hire_times.size() else 0.0
	if elapsed >= wait and altar.get_train_error(scene) == "":
		altar.enqueue(scene)


## Ultimate first, then the least-learned ability that can grow.
func _learn_next(h: Hero) -> bool:
	var best: AbilityData = null
	for a in h.get_abilities():
		if h.get_learn_error(a) != "":
			continue
		if a.ultimate:
			best = a
			break
		if best == null or h.ability_level(a) < h.ability_level(best):
			best = a
	return best != null and h.learn(best) == ""


## Uses one ability if the fight calls for it. Returns true if cast.
func _try_cast(h: Hero) -> bool:
	var enemies: Array[Unit] = []
	var allies: Array[Unit] = []
	for u in _world.units_near(h.global_position, maxf(h.data.sight_range, 320.0)):
		if u.is_dead:
			continue
		if h.is_enemy_of(u):
			enemies.append(u)
		elif _world.are_allies(h.team, u.team):
			allies.append(u)
	for a in h.get_abilities():
		if h.get_cast_error(a) != "":
			continue
		var lvl := h.ability_level(a)
		match a.effect:
			AbilityData.Effect.STRIKE_STUN, AbilityData.Effect.BOLT:
				var target := _spell_target(h, a, enemies)
				if target != null and h.command_cast(a, target) == "":
					return true
			AbilityData.Effect.HEAL:
				for u in allies:
					if u.global_position.distance_to(h.global_position) <= a.cast_range + 60.0 \
							and u.get_max_health() - u.health >= a.get_amount(lvl) * 0.6 \
							and float(u.health) / u.get_max_health() < 0.6 and h.command_cast(a, u) == "":
						return true
			AbilityData.Effect.BATTLE_CRY:
				var near_allies := allies.filter(func(u: Unit) -> bool: return u.global_position.distance_to(h.global_position) <= a.radius)
				var close := enemies.filter(func(u: Unit) -> bool: return u.global_position.distance_to(h.global_position) <= a.radius)
				if near_allies.size() >= 3 and not close.is_empty() and h.command_cast(a) == "":
					return true
			AbilityData.Effect.LAST_STAND:
				var close := enemies.filter(func(u: Unit) -> bool: return u.global_position.distance_to(h.global_position) <= 120.0)
				if close.size() >= 2 and float(h.health) / h.get_max_health() < 0.6 and h.command_cast(a) == "":
					return true
			AbilityData.Effect.STARFALL:
				var spot := _cluster(h, a, enemies)
				if spot != Vector2.INF and h.command_cast(a, null, spot) == "":
					return true
	return false


## The enemy to hit with a targeted spell: the hero's own target if near,
## else the weakest enemy hero, else the closest enemy in range.
func _spell_target(h: Hero, a: AbilityData, enemies: Array[Unit]) -> Unit:
	var reach := maxf(a.cast_range, h.data.attack_range) + 80.0
	if is_instance_valid(h.target) and not h.target.is_dead and h.global_position.distance_to(h.target.global_position) <= reach:
		return h.target
	var best: Unit = null
	for u in enemies:
		var d := h.global_position.distance_to(u.global_position)
		if d > reach:
			continue
		var u_hero := u is Hero
		var best_hero := best is Hero
		if best == null or (u_hero and not best_hero) or (u_hero == best_hero
				and d < h.global_position.distance_to(best.global_position)):
			best = u
	return best


## Centre of at least 3 enemies within the spell's radius, or Vector2.INF.
func _cluster(h: Hero, a: AbilityData, enemies: Array[Unit]) -> Vector2:
	for u in enemies:
		if h.global_position.distance_to(u.global_position) > a.cast_range:
			continue
		var group: Array[Unit] = enemies.filter(func(o: Unit) -> bool: return o.global_position.distance_to(u.global_position) <= a.radius)
		if group.size() >= 3:
			var c := Vector2.ZERO
			for o in group:
				c += o.global_position
			return c / group.size()
	return Vector2.INF


# --- Creeping (stage Э4) -------------------------------------------------------------

## The nearest standing camp the party may take on, or null.
func find_creep_camp() -> CreepCamp:
	var best: CreepCamp = null
	var best_d := INF
	for c in _world.get_camps():
		if c.is_cleared or c.data.difficulty > profile.max_creep_difficulty:
			continue
		if is_instance_valid(_target) and Vector2(c.cell - _target.center_cell).length() < profile.creep_keep_away:
			continue
		var d := Vector2(c.cell - hall.center_cell).length()
		if d <= profile.creep_radius and d < best_d:
			best_d = d
			best = c
	return best


func _manage_creeping() -> void:
	creep_party = creep_party.filter(func(s) -> bool: return is_instance_valid(s) and not s.is_dead)
	if state == State.CREEPING:
		_update_creeping()
		return
	if state != State.PEACE or elapsed < profile.creep_start_time:
		return
	var heroes := _ready_heroes()
	if heroes.is_empty() or float(heroes[0].health) / heroes[0].get_max_health() < profile.hero_return_ratio:
		return
	var ready := get_army().filter(func(s: Soldier) -> bool: return s.order == Soldier.Order.IDLE)
	if ready.size() < profile.creep_party_size:
		return
	var camp := find_creep_camp()
	if camp == null:
		return
	creep_camp = camp
	creep_party.clear()
	creep_party.append(heroes[0])
	for i in profile.creep_party_size:
		creep_party.append(ready[i])
	for s in creep_party:
		s.ignore_buildings = true   # hunting creeps, not besieging towns on the way
		s.command_attack_move(camp.get_center())
	state = State.CREEPING


func _update_creeping() -> void:
	var hero_alive := creep_party.any(func(s: Soldier) -> bool: return s is Hero and not _resting.has(s))
	if not is_instance_valid(creep_camp) or creep_camp.is_cleared:
		if is_instance_valid(creep_camp) and creep_camp.is_cleared:
			camps_cleared += 1
		_end_creeping()
		return
	if not hero_alive or creep_party.size() <= floori((profile.creep_party_size + 1) * 0.5):
		_end_creeping()   # too costly: give up and go home
		return
	for s in creep_party:
		if s.order == Soldier.Order.IDLE and s.target == null and not _resting.has(s):
			s.command_attack_move(creep_camp.get_center())   # keep pushing after spells and kills


func _end_creeping() -> void:
	for s in creep_party:
		s.ignore_buildings = false
		if not _resting.has(s):
			s.command_move(_guard_point())
	creep_party.clear()
	creep_camp = null
	state = State.PEACE


# --- Diplomacy (milestone 7.3) ---------------------------------------------------------

func _diplomacy() -> Diplomacy:
	return _world.diplomacy


func get_stance() -> Diplomacy.Stance:
	return _diplomacy().get_stance(Unit.PLAYER_TEAM, profile.team) if _diplomacy() else Diplomacy.Stance.WAR


func get_relation() -> float:
	return _diplomacy().get_relation(profile.team) if _diplomacy() else 0.0


func _ally_hall() -> Building:
	if is_instance_valid(_target) and _world.are_allies(profile.team, _target.team) and _target.team != profile.team:
		return _target
	return null


## Military weight of a team: food of its soldiers, heroes 5 + level.
func army_strength(team: int) -> float:
	var total := 0.0
	for node in get_tree().get_nodes_in_group(Unit.team_group(team)):
		if node is Hero:
			total += 5 + (node as Hero).level
		elif node is Soldier:
			total += (node as Soldier).data.food_cost
	return total


func _manage_diplomacy() -> void:
	var d := _diplomacy()
	if d == null:
		return
	var minutes := profile.tick_interval / 60.0
	var stance := get_stance()
	if stance != Diplomacy.Stance.WAR:
		d.change_relation(profile.team, profile.peace_per_minute * minutes, "Долгий мир")
	if stance != Diplomacy.Stance.ALLIANCE and get_relation() < profile.greed_relation \
			and army_strength(profile.team) >= profile.greed_ratio * maxf(army_strength(Unit.PLAYER_TEAM), 1.0):
		d.change_relation(profile.team, -profile.greed_per_minute * minutes, "Их армия сильнее вашей")
	match stance:
		Diplomacy.Stance.TRUCE:
			if get_relation() <= profile.war_relation:
				_declare_war()
			elif get_relation() <= profile.warn_relation and not _warned:
				_warned = true
				notified.emit("%s недоволен вами: отношения %d. Ниже %d — война" % [profile.faction_name,
					roundi(get_relation()), roundi(profile.war_relation)])
			elif get_relation() > profile.warn_relation + 5.0:
				_warned = false
		Diplomacy.Stance.ALLIANCE:
			if get_relation() < profile.break_alliance_relation:
				d.set_stance(profile.team, Diplomacy.Stance.TRUCE, "%s разрывает союз, но сохраняет перемирие" % profile.faction_name)
		Diplomacy.Stance.WAR:
			if _offer_truce and get_relation() >= profile.truce_offer_relation and d.get_offer(profile.team) == &"":
				d.make_offer(profile.team, &"truce", "%s предлагает перемирие — ответьте в окне дипломатии" % profile.faction_name)
			_offer_truce = false


func _declare_war() -> void:
	AudioManager.ui(&"horn")
	_warned = false
	next_attack_time = maxf(next_attack_time, elapsed + profile.war_grace)
	_diplomacy().set_stance(profile.team, Diplomacy.Stance.WAR, "%s объявляет вам войну! Первая атака — не раньше чем через %d с"
		% [profile.faction_name, roundi(profile.war_grace)])


func _sign_truce(message: String) -> void:
	_diplomacy().set_stance(profile.team, Diplomacy.Stance.TRUCE, message)
	if state == State.ATTACKING:
		_retreat("")
	elif state == State.DEFENDING:
		state = State.PEACE


## The player sends `amount` of `type` from `from`. Returns "" or why not.
func receive_gift(type: ResourceType.Type, amount: int, from: ResourceLedger) -> String:
	if elapsed - _last_gift < profile.gift_cooldown:
		return "Следующий подарок — через %d с" % ceili(profile.gift_cooldown - (elapsed - _last_gift))
	var cost: Dictionary[ResourceType.Type, int] = {}
	cost[type] = amount
	if not from.try_spend(cost):
		return "Не хватает: %s" % from.describe_shortfall(cost)
	ledger.add(type, amount)
	_last_gift = elapsed
	_diplomacy().change_relation(profile.team, minf(amount / 10.0 * profile.gift_per_ten, profile.gift_max), "Ваши подарки")
	return ""


## The player proposes &"truce" or &"alliance". Returns "" when accepted,
## otherwise the faction's answer.
func propose(kind: StringName) -> String:
	var stance := get_stance()
	if elapsed - float(_refused.get(kind, -INF)) < profile.proposal_cooldown:
		return "%s просит не торопить их: ещё %d с" % [profile.faction_name,
			ceili(profile.proposal_cooldown - (elapsed - float(_refused[kind])))]
	match kind:
		&"truce":
			if stance != Diplomacy.Stance.WAR:
				return "Вы не воюете с ними"
			if get_relation() >= profile.truce_relation:
				_sign_truce("%s принимает перемирие" % profile.faction_name)
				return ""
			_refused[kind] = elapsed
			return "%s отказывает: перемирие — при отношениях от %d (сейчас %d)" % [profile.faction_name,
				roundi(profile.truce_relation), roundi(get_relation())]
		&"alliance":
			if stance != Diplomacy.Stance.TRUCE:
				return "Союз заключают только из перемирия"
			if get_relation() < profile.alliance_relation:
				_refused[kind] = elapsed
				return "%s отказывает: союз — при отношениях от %d (сейчас %d)" % [profile.faction_name,
					roundi(profile.alliance_relation), roundi(get_relation())]
			if _diplomacy().time_in_stance(profile.team) < profile.alliance_min_truce:
				_refused[kind] = elapsed
				return "%s отказывает: перемирию нужно продержаться ещё %d с" % [profile.faction_name,
					ceili(profile.alliance_min_truce - _diplomacy().time_in_stance(profile.team))]
			_diplomacy().set_stance(profile.team, Diplomacy.Stance.ALLIANCE, "Союз с %s заключён: общий обзор и защита городов"
				% profile.faction_name)
			return ""
	return "Неизвестное предложение"


## The player breaks the treaty: from a truce or an alliance to war.
func player_declares_war() -> void:
	var stance := get_stance()
	if stance == Diplomacy.Stance.WAR:
		return
	_diplomacy().change_relation(profile.team, -profile.betrayal_penalty * (1.5 if stance == Diplomacy.Stance.ALLIANCE else 1.0),
		"Вы нарушили договор")
	next_attack_time = maxf(next_attack_time, elapsed + profile.war_grace)
	_diplomacy().set_stance(profile.team, Diplomacy.Stance.WAR, "Вы объявили войну: %s" % profile.faction_name)


## The player leaves the alliance (a truce remains).
func player_breaks_alliance() -> void:
	if get_stance() != Diplomacy.Stance.ALLIANCE:
		return
	_diplomacy().change_relation(profile.team, -profile.betrayal_penalty * 0.5, "Вы разорвали союз")
	_diplomacy().set_stance(profile.team, Diplomacy.Stance.TRUCE, "Союз с %s разорван, перемирие остаётся" % profile.faction_name)


## The player answers the faction's offer.
func answer_offer(accept: bool) -> void:
	var kind := _diplomacy().get_offer(profile.team)
	if kind == &"":
		return
	_diplomacy().clear_offer(profile.team)
	if accept and kind == &"truce" and get_stance() == Diplomacy.Stance.WAR:
		_sign_truce("Перемирие с %s заключено" % profile.faction_name)
	elif not accept:
		_diplomacy().change_relation(profile.team, -3.0, "Вы отвергли их предложение")


static func _data_of(scene: PackedScene) -> BuildingData:
	if not _data_cache.has(scene):
		var node := scene.instantiate() as Building
		_data_cache[scene] = node.data
		node.free()
	return _data_cache[scene]
