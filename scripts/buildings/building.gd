class_name Building
extends Node2D
## A placed building occupying a footprint of cells: storage (drop-off),
## food (army limit), training and research.
##
## A building starts either finished (starting settlement) or as a
## construction site that workers raise with labour (build_time is in
## worker-seconds). Until finished it provides nothing: no storage, no
## housing, no production.

## Emitted once when construction finishes.
signal constructed(building: Building)
## A unit finished training and stepped out.
signal unit_trained(building: Building, unit: Unit)
## The training queue changed (added, removed, started, finished).
signal queue_changed(building: Building)
## Research started, was cancelled or completed.
signal research_changed(building: Building)
## A fallen hero came back at this altar (stage Э4).
signal hero_revived(building: Building, hero: Hero)
## A hit landed (siege); `source` may be null.
signal damaged(building: Building, source: Unit)
## Health reached 0: the building is about to leave the world.
signal destroyed(building: Building, source: Unit)

const MAX_QUEUE := 5

const SCAFFOLD_COLOR := Color(0.36, 0.25, 0.15)
const BAR_BG := Color(0.1, 0.07, 0.05, 0.9)
const BAR_FILL := Color(0.85, 0.7, 0.35)

@export var data: BuildingData

## Cell the building is centred on.
var center_cell: Vector2i
var health: int = 1
## True from the killing blow until the ruin is gone (no longer targetable).
var is_destroyed: bool = false
## The last unit that hit the building (credit for its destruction).
var last_attacker: Unit
var _hp_bar: Node2D
var _repair_debt: Dictionary = {}   # resource -> fraction not yet paid
var is_constructed: bool = true
## Worker-seconds of labour invested so far.
var build_progress: float = 0.0

## Owner team (0 = player). Storage, housing and training belong to it.
var team: int = Unit.PLAYER_TEAM
## Colour applied to the sprites to tell factions apart.
var team_tint: Color = Color.WHITE

var _ledger: ResourceLedger
var _world: WorldMap
var _builders: Array[Node] = []
var _sprite_offsets: Dictionary = {}   # Sprite2D -> original offset
var _overlay: Node2D
## Construction stages (<sprite>_construction.png: 0 foundation, 1 framework).
var _stage_sprite: Sprite2D

## Training queue of unit scenes; the first entry is in progress.
var queue: Array[PackedScene] = []
var train_progress: float = 0.0
## True while a finished unit waits for free housing.
var waiting_for_housing: bool = false
var has_rally_point: bool = false
var rally_point: Vector2

static var _unit_data_cache: Dictionary = {}   # PackedScene -> UnitData

## Altar: the hero being revived (one at a time) and its progress.
var reviving: Hero
var revive_progress: float = 0.0

## Technology being researched here (one at a time), and its progress.
var research: TechData
var research_progress: float = 0.0


func setup(center: Vector2i, ledger: ResourceLedger, world: WorldMap = null,
		owner_team: int = Unit.PLAYER_TEAM) -> void:
	center_cell = center
	_ledger = ledger
	_world = world
	team = owner_team
	team_tint = Unit.TEAM_TINTS.get(team, Color.WHITE)


func _ready() -> void:
	_base_texture = (get_node_or_null(^"Sprite") as Sprite2D).texture if has_node(^"Sprite") else null
	for child in get_children():
		if child is Sprite2D:
			# the faction's own sprite if it has one (FactionSkins), else a tint
			if FactionSkins.apply(child as Sprite2D, team):
				team_tint = Color.WHITE
			(child as Sprite2D).self_modulate = team_tint
	if is_constructed:
		health = get_max_health()
	_hp_bar = Node2D.new()
	_hp_bar.z_index = 20
	_hp_bar.draw.connect(_draw_hp_bar)
	add_child(_hp_bar)
	var progression := get_progression()
	if progression != null:
		progression.changed.connect(func(_p: Progression) -> void: refresh_era_look())
	refresh_era_look()


# --- Durability (siege) -----------------------------------------------------------------

## Share of a building's cost that a full repair costs.
const REPAIR_COST_SHARE := 0.35

var _selected: bool = false


func get_max_health() -> int:
	return data.max_health


func get_armor() -> int:
	return data.armor


func is_damaged() -> bool:
	return is_constructed and not is_destroyed and health < get_max_health()


## A hit of `amount` (armour reduces it, minimum 1). Returns damage dealt.
func take_damage(amount: int, source: Unit = null) -> int:
	if is_destroyed or amount <= 0:
		return 0
	var dealt := maxi(amount - get_armor(), 1)
	if is_instance_valid(source):
		last_attacker = source
		if team == Unit.PLAYER_TEAM and source.team != team and _world:
			_world.player_attacked.emit(global_position, true)
	health = maxi(health - dealt, 0)
	_hp_bar.queue_redraw()
	if health == 0:
		is_destroyed = true
		destroyed.emit(self, source)
		if _world:
			_world.destroy_building(self, source)
	else:
		damaged.emit(self, source)
	return dealt


## A worker's `seconds` of repair: restores health at the building's
## construction pace and pays REPAIR_COST_SHARE of its cost for a full
## repair. Returns false when nothing is left to repair or the owner can
## not pay (the worker stops).
func repair(seconds: float) -> bool:
	if not is_damaged():
		return false
	var amount := float(get_max_health()) / maxf(data.build_time, 1.0) * seconds
	var share := amount / get_max_health() * REPAIR_COST_SHARE
	var bill: Dictionary[ResourceType.Type, int] = {}
	for type: int in data.cost:
		_repair_debt[type] = _repair_debt.get(type, 0.0) + data.cost[type] * share
		if _repair_debt[type] >= 1.0:
			bill[type] = int(_repair_debt[type])
	if not bill.is_empty():
		if _ledger == null or not _ledger.try_spend(bill):
			return false
		for type: int in bill:
			_repair_debt[type] -= bill[type]
	health = mini(health + maxi(roundi(amount), 1), get_max_health())
	_hp_bar.queue_redraw()
	return health < get_max_health()


## Health bar over the roof: while damaged, building or selected.
func _draw_hp_bar() -> void:
	if is_destroyed or (health >= get_max_health() and is_constructed and not _selected):
		return
	var top := 0.0
	for child in get_children():
		if child is Sprite2D and child != _stage_sprite:
			# offsets are in texture pixels; the art is 2x, shown at scale 0.5
			top = minf(top, (child as Sprite2D).offset.y * (child as Sprite2D).scale.y)
	var w := 44.0
	var y := top - 6.0
	var ratio := float(health) / get_max_health()
	_hp_bar.draw_rect(Rect2(-w / 2 - 1, y - 1, w + 2, 5), Color(0.08, 0.06, 0.04, 0.9))
	var color := Color(0.45, 0.85, 0.35) if team == Unit.PLAYER_TEAM else Color(0.9, 0.3, 0.25)
	if team == Unit.PLAYER_TEAM and ratio < 0.35:
		color = Color(0.95, 0.75, 0.25)
	_hp_bar.draw_rect(Rect2(-w / 2, y, w * ratio, 3), color)


## Nearest distance from `pos` to the building's footprint (world pixels).
func distance_from(pos: Vector2) -> float:
	var best := INF
	for cell in get_footprint_cells():
		best = minf(best, pos.distance_to(_world.cell_to_world(cell)))
	return maxf(best - 20.0, 0.0)


func get_ledger() -> ResourceLedger:
	return _ledger


func get_display_name() -> String:
	return data.display_name if is_constructed else "%s (стройка)" % data.display_name


func get_footprint_origin() -> Vector2i:
	return center_cell - data.footprint / 2


func get_footprint_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var origin := get_footprint_origin()
	for y in data.footprint.y:
		for x in data.footprint.x:
			cells.append(origin + Vector2i(x, y))
	return cells


func is_cell_blocking(cell: Vector2i) -> bool:
	return data.blocks_movement or data.blocked_cells.has(cell - get_footprint_origin())


func is_dropoff() -> bool:
	return is_constructed and not is_destroyed and not data.accepted_resources.is_empty()


func accepts(type: ResourceType.Type) -> bool:
	return is_constructed and not is_destroyed and data.accepted_resources.has(type)


## Stores up to `amount` of `type`; returns the amount actually accepted
## (less than requested when storage is full).
func deposit(type: ResourceType.Type, amount: int) -> int:
	if amount <= 0 or not accepts(type) or _ledger == null:
		return 0
	var stored := amount
	if type == ResourceType.Type.GOLD and _world:
		# Upkeep: a large army keeps part of every gold delivery.
		stored = roundi(amount * _world.get_upkeep_factor(team))
	if stored > 0:
		_ledger.add(type, stored)
	return amount


func set_selected(selected: bool) -> void:
	_selected = selected
	if _hp_bar:
		_hp_bar.queue_redraw()
	modulate = Color(1.12, 1.12, 1.05) if selected else Color.WHITE
	if not is_constructed:
		_apply_construction_look()


func get_status_text() -> String:
	if not is_constructed:
		return "Строится: %d%% · строителей: %d" % [roundi(get_build_ratio() * 100.0), get_builder_count()]
	var parts: PackedStringArray = []
	if is_damaged():
		parts.append("Повреждено: нужен ремонт")
	if not data.accepted_resources.is_empty():
		parts.append("Принимает: %s" % ", ".join(data.accepted_resources.map(func(t: int) -> String: return ResourceType.DISPLAY_NAMES[t].to_lower())))
	if data.population_capacity > 0:
		parts.append("Еда: +%d" % data.population_capacity)
	if reviving != null:
		parts.insert(0, "Воскрешение: %s %d%%" % [reviving.get_display_name(), roundi(get_revive_ratio() * 100.0)])
	if research != null:
		parts.insert(0, "Исследование: %s %d%%" % [research.display_name, roundi(get_research_ratio() * 100.0)])
	if not queue.is_empty():
		var unit := unit_data_of(queue[0])
		parts.insert(0, ("Ждёт еды (постройте дом): %s" if waiting_for_housing else "Обучение: %s %d%%")
			% ([unit.display_name] if waiting_for_housing else [unit.display_name, roundi(get_train_ratio() * 100.0)]))
	return " · ".join(parts)


# --- Research -------------------------------------------------------------------

func get_progression() -> Progression:
	return _world.get_progression(team) if _world else null


## Technologies (and era advances) researched in this type of building.
func get_researches() -> Array[TechData]:
	var p := get_progression()
	return p.techs_for(data) if p and is_constructed else ([] as Array[TechData])


func can_research() -> bool:
	return not get_researches().is_empty()


func get_research_error(tech: TechData) -> String:
	if not is_constructed:
		return "Здание ещё строится"
	if research != null:
		return "Уже идёт исследование: %s" % research.display_name
	var p := get_progression()
	return p.get_research_error(tech, _world, _ledger) if p else "Нет исследований"


## Pays and starts `tech`. Returns "" or the reason it cannot start.
func start_research(tech: TechData) -> String:
	var error := get_research_error(tech)
	if error != "" or not _ledger.try_spend(tech.cost):
		return error if error != "" else "Не хватает ресурсов"
	research = tech
	research_progress = 0.0
	get_progression().mark_started(tech, self)
	research_changed.emit(self)
	return ""


## Stops the current research and refunds its full cost.
func cancel_research() -> bool:
	if research == null:
		return false
	for type: int in research.cost:
		_ledger.refund(type, research.cost[type])
	get_progression().mark_cancelled(research)
	research = null
	research_progress = 0.0
	research_changed.emit(self)
	return true


func get_research_ratio() -> float:
	return clampf(research_progress / maxf(research.research_time, 0.01), 0.0, 1.0) if research else 0.0


func _process_research(delta: float) -> void:
	if research == null or not is_constructed:
		return
	research_progress += delta
	if research_progress < research.research_time:
		return
	var done := research
	research = null
	research_progress = 0.0
	get_progression().complete(done)
	research_changed.emit(self)


# --- Training -------------------------------------------------------------------

func can_train() -> bool:
	return is_constructed and not data.trains.is_empty()


static func unit_data_of(scene: PackedScene) -> UnitData:
	if not _unit_data_cache.has(scene):
		var node := scene.instantiate() as Unit
		_unit_data_cache[scene] = node.data
		node.free()
	return _unit_data_cache[scene]


func get_train_ratio() -> float:
	if queue.is_empty():
		return 0.0
	return clampf(train_progress / maxf(unit_data_of(queue[0]).train_time, 0.01), 0.0, 1.0)


## Why `scene` cannot be queued right now, or "" if it can (resources are
## checked last so the reason is the most useful one).
func get_train_error(scene: PackedScene) -> String:
	if not can_train() or not data.trains.has(scene):
		return "Здесь этого не обучить"
	if unit_data_of(scene) is HeroData:
		var hero_error := _world.get_hero_hire_error(team, unit_data_of(scene))
		if hero_error != "":
			return hero_error
	var p := get_progression()
	if p != null and unit_data_of(scene).required_era > p.era:
		return "Нужна эпоха: %s" % Progression.era_name(unit_data_of(scene).required_era)
	if queue.size() >= MAX_QUEUE:
		return "Очередь заполнена (%d)" % MAX_QUEUE
	var need := unit_data_of(scene).food_cost
	if _world.get_food_used(team) + _queued_food() + need > _world.get_population_capacity(team):
		return "Не хватает еды — постройте дом"
	var cost := unit_data_of(scene).cost
	if not _ledger.can_afford(cost):
		return "Не хватает: %s" % _ledger.describe_shortfall(cost)
	return ""


## Pays and queues `scene`. Returns "" on success or the reason it failed.
func enqueue(scene: PackedScene) -> String:
	var error := get_train_error(scene)
	if error != "" or not _ledger.try_spend(unit_data_of(scene).cost):
		return error if error != "" else "Не хватает ресурсов"
	queue.append(scene)
	queue_changed.emit(self)
	return ""


## Removes queue entry `index` and refunds its full cost.
func cancel_training(index: int) -> bool:
	if index < 0 or index >= queue.size():
		return false
	var cost := unit_data_of(queue[index]).cost
	for type: int in cost:
		_ledger.refund(type, cost[type])
	queue.remove_at(index)
	if index == 0:
		train_progress = 0.0
		waiting_for_housing = false
	queue_changed.emit(self)
	return true


func set_rally_point(world_pos: Vector2) -> void:
	rally_point = world_pos
	has_rally_point = true


## Food already promised to units waiting in this building's queue.
func _queued_food() -> int:
	var total := 0
	for scene in queue:
		total += unit_data_of(scene).food_cost
	return total


func _process(delta: float) -> void:
	_process_research(delta)
	_process_revive(delta)
	if queue.is_empty() or not is_constructed or _world == null:
		return
	var unit_data := unit_data_of(queue[0])
	train_progress = minf(train_progress + delta, unit_data.train_time)
	if train_progress < unit_data.train_time:
		return
	# Finished: step out only if there is housing (queued earlier, a house
	# may have been lost or units recruited elsewhere since).
	if _world.get_food_used(team) + unit_data.food_cost > _world.get_population_capacity(team):
		if not waiting_for_housing:
			waiting_for_housing = true
			queue_changed.emit(self)
		return
	waiting_for_housing = false
	var scene: PackedScene = queue.pop_front()
	train_progress = 0.0
	var unit := _world.spawn_unit(scene, _world.free_cell_near(self), team)
	if has_rally_point:
		unit.command_move(rally_point)
	queue_changed.emit(self)
	unit_trained.emit(self, unit)


# --- Item shop ---------------------------------------------------------------------------

## A hero must stand this close to the shop (world pixels) to buy.
const SHOP_RANGE := 320.0


func can_sell() -> bool:
	return is_constructed and not is_destroyed and not data.sells.is_empty()


## The living hero of this team nearest to the shop, within SHOP_RANGE.
func find_customer() -> Hero:
	var best: Hero = null
	if _world == null:
		return null
	for h in _world.get_heroes(team, false):
		var d := distance_from(h.global_position)
		if d <= SHOP_RANGE and (best == null or d < distance_from(best.global_position)):
			best = h
	return best


func get_buy_error(item: ItemData) -> String:
	if not can_sell() or not data.sells.has(item):
		return "Здесь этого не продают"
	var hero := find_customer()
	if hero == null:
		return "Подведите героя к лавке"
	if not hero.has_free_slot():
		return "Инвентарь героя полон"
	var cost: Dictionary[ResourceType.Type, int] = {ResourceType.Type.GOLD: item.cost}
	if not _ledger.can_afford(cost):
		return "Не хватает: %s" % _ledger.describe_shortfall(cost)
	return ""


## Sells `item` to the nearest hero. Returns "" or why not.
func buy(item: ItemData) -> String:
	var error := get_buy_error(item)
	if error != "":
		return error
	var cost: Dictionary[ResourceType.Type, int] = {ResourceType.Type.GOLD: item.cost}
	if not _ledger.try_spend(cost):
		return "Не хватает золота"
	find_customer().add_item(item)
	return ""


# --- Revival (altar, stage Э4) -------------------------------------------------------

func can_revive() -> bool:
	return is_constructed and data.revives_heroes


## Fallen heroes of this team that wait for revival.
func get_fallen_heroes() -> Array[Hero]:
	var fallen: Array[Hero] = []
	if _world == null or not can_revive():
		return fallen
	for h in _world.get_heroes(team):
		if h.is_dead:
			fallen.append(h)
	return fallen


## Gold to revive `hero`: part of its hire cost, growing with its level.
static func get_revive_cost(hero: Hero) -> Dictionary[ResourceType.Type, int]:
	var hd := hero.hero_data()
	var factor := hd.revive_cost_base + hd.revive_cost_per_level * hero.level
	var cost: Dictionary[ResourceType.Type, int] = {}
	cost[ResourceType.Type.GOLD] = roundi(hd.cost.get(ResourceType.Type.GOLD, 0) * factor)
	return cost


static func get_revive_time(hero: Hero) -> float:
	var hd := hero.hero_data()
	return hd.revive_time_base + hd.revive_time_per_level * hero.level


func get_revive_error(hero: Hero) -> String:
	if not can_revive():
		return "Здесь не воскрешают"
	if not hero.is_dead:
		return "Герой жив"
	if reviving != null:
		return "Уже воскрешается: %s" % reviving.get_display_name()
	for b in _world.get_buildings():
		if b.reviving == hero:
			return "Этого героя уже воскрешают"
	if _world.get_food_used(team) + _queued_food() + hero.data.food_cost > _world.get_population_capacity(team):
		return "Не хватает еды — постройте дом"
	var cost := get_revive_cost(hero)
	if not _ledger.can_afford(cost):
		return "Не хватает: %s" % _ledger.describe_shortfall(cost)
	return ""


## Pays and starts reviving `hero`. Returns "" or the reason it failed.
func start_revive(hero: Hero) -> String:
	var error := get_revive_error(hero)
	if error != "" or not _ledger.try_spend(get_revive_cost(hero)):
		return error if error != "" else "Не хватает ресурсов"
	reviving = hero
	revive_progress = 0.0
	queue_changed.emit(self)
	return ""


## Stops the revival and refunds its cost.
func cancel_revive() -> bool:
	if reviving == null:
		return false
	var cost := get_revive_cost(reviving)
	for type: int in cost:
		_ledger.refund(type, cost[type])
	reviving = null
	revive_progress = 0.0
	queue_changed.emit(self)
	return true


func get_revive_ratio() -> float:
	return clampf(revive_progress / get_revive_time(reviving), 0.0, 1.0) if reviving else 0.0


func _process_revive(delta: float) -> void:
	if reviving == null or not is_constructed or _world == null:
		return
	revive_progress = minf(revive_progress + delta, get_revive_time(reviving))
	if revive_progress < get_revive_time(reviving):
		return
	if _world.get_food_used(team) + reviving.data.food_cost > _world.get_population_capacity(team):
		return   # waits for housing, like training
	var hero := reviving
	reviving = null
	revive_progress = 0.0
	hero.revive(_world.free_cell_near(self))
	if has_rally_point:
		hero.command_move(rally_point)
	queue_changed.emit(self)
	hero_revived.emit(self, hero)


## Pixel-accurate hit test over every sprite of the building.
func hit_test(world_pos: Vector2) -> bool:
	for child in get_children():
		var sprite := child as Sprite2D
		if sprite and sprite.visible and sprite.is_pixel_opaque(sprite.to_local(world_pos)):
			return true
	return false


# --- Construction -------------------------------------------------------------

## Turns a freshly instantiated building into an unbuilt construction site.
func begin_construction() -> void:
	is_constructed = false
	build_progress = 0.0
	health = maxi(roundi(get_max_health() * 0.1), 1)
	for child in get_children():
		var sprite := child as Sprite2D
		if sprite:
			_sprite_offsets[sprite] = sprite.offset
			sprite.region_enabled = true
	_add_stage_sprite()
	_overlay = Node2D.new()
	_overlay.z_index = 1
	# Bind the node itself: a draw already queued when the overlay is freed
	# must not touch the (then null) _overlay member.
	_overlay.draw.connect(_draw_overlay.bind(_overlay))
	add_child(_overlay)
	_apply_construction_look()


func get_build_ratio() -> float:
	if is_constructed:
		return 1.0
	return clampf(build_progress / maxf(data.build_time, 0.01), 0.0, 1.0)


func get_builder_count() -> int:
	_builders = _builders.filter(func(w: Node) -> bool: return is_instance_valid(w))
	return _builders.size()


func add_builder(worker: Node) -> void:
	if not _builders.has(worker):
		_builders.append(worker)


func remove_builder(worker: Node) -> void:
	_builders.erase(worker)


## Adds `seconds` of one worker's labour. Returns true when this call
## completed the building.
func add_build_progress(seconds: float) -> bool:
	if is_constructed or seconds <= 0.0:
		return false
	# The site gains the other 90% of its health as it rises. Health follows
	# the progress (not per-frame increments, which rounded down to nothing
	# and left new buildings at ~10%); damage taken on the way still counts.
	var lost := maxi(_site_health_for(build_progress) - health, 0)
	build_progress = minf(build_progress + seconds, data.build_time)
	health = clampi(_site_health_for(build_progress) - lost, 1, get_max_health())
	if _hp_bar:
		_hp_bar.queue_redraw()
	if build_progress >= data.build_time:
		_finish_construction()
		return true
	_apply_construction_look()
	return false


## Health of an undamaged construction site at `progress` seconds of labour:
## 10% at the start, full when finished.
func _site_health_for(progress: float) -> int:
	var ratio := clampf(progress / maxf(data.build_time, 0.01), 0.0, 1.0)
	return roundi(get_max_health() * (0.1 + 0.9 * ratio))


func _finish_construction() -> void:
	is_constructed = true
	for sprite: Sprite2D in _sprite_offsets:
		sprite.region_enabled = false
		sprite.offset = _sprite_offsets[sprite]
		sprite.self_modulate = team_tint
		sprite.visible = true
	_sprite_offsets.clear()
	if _stage_sprite:
		_stage_sprite.queue_free()
		_stage_sprite = null
	if _overlay:
		_overlay.queue_free()
		_overlay = null
	_builders.clear()
	constructed.emit(self)


## Town Hall tiers (units pass): the hall's look follows the team's era —
## a keep tower in era 2 («Возрождение»), a castle from era 3. Same canvas
## and pivot as the plain hall; the faction's skin applies on top.
const ERA_LOOKS := {2: "_keep", 3: "_castle"}
var _base_texture: Texture2D
var _era_look: int = 1


func refresh_era_look() -> void:
	if data == null or not data.resource_path.ends_with("town_hall.tres") or _base_texture == null:
		return
	var p := get_progression()
	var era := clampi(p.era, 1, 3) if p != null else 1
	if era == _era_look:
		return
	_era_look = era
	var sprite := get_node(^"Sprite") as Sprite2D
	var path := _base_texture.resource_path
	if ERA_LOOKS.has(era):
		path = path.get_basename() + String(ERA_LOOKS[era]) + ".png"
	var tex := load(path) as Texture2D if ResourceLoader.exists(path) else _base_texture
	sprite.texture = FactionSkins.texture_for(tex, team) if FactionSkins.texture_for(tex, team) else tex


func get_era_look() -> int:
	return _era_look


## The sprite's offset when finished (construction shifts it while revealing).
func get_sprite_base_offset(sprite: Sprite2D) -> Vector2:
	return _sprite_offsets.get(sprite, sprite.offset)


## Stage sprite behind the main sprite, from <texture>_construction.png
## (two frames: staked foundation, timber framework with scaffolding).
func _add_stage_sprite() -> void:
	var main := get_node_or_null(^"Sprite") as Sprite2D
	if main == null or main.texture == null or main.texture.resource_path.is_empty():
		return
	var path := main.texture.resource_path.get_basename() + "_construction.png"
	if not ResourceLoader.exists(path):
		return
	_stage_sprite = Sprite2D.new()
	_stage_sprite.name = "ConstructionStage"
	_stage_sprite.texture = load(path)
	_stage_sprite.hframes = 2
	_stage_sprite.centered = false
	_stage_sprite.offset = main.offset
	_stage_sprite.scale = main.scale
	_stage_sprite.position = main.position
	_stage_sprite.self_modulate = team_tint
	add_child(_stage_sprite)
	move_child(_stage_sprite, main.get_index())


## Progress thresholds of the construction stages.
const STAGE_FRAMEWORK := 0.25
const STAGE_WALLS := 0.55


## With stage art: foundation, then framework, then the finished sprite rises
## bottom-up over the framework. Without it: the sprite is revealed bottom-up
## from 15% and tinted like raw timber.
func _apply_construction_look() -> void:
	var build := get_build_ratio()
	var ratio := 0.15 + 0.85 * build
	if _stage_sprite:
		_stage_sprite.frame = 0 if build < STAGE_FRAMEWORK else 1
		ratio = 0.3 + 0.7 * clampf((build - STAGE_WALLS) / (1.0 - STAGE_WALLS), 0.0, 1.0)
	for sprite: Sprite2D in _sprite_offsets:
		sprite.visible = _stage_sprite == null or build >= STAGE_WALLS
		var size := sprite.texture.get_size()
		var visible_h := floorf(size.y * ratio)
		sprite.region_rect = Rect2(0, size.y - visible_h, size.x, visible_h)
		sprite.offset = _sprite_offsets[sprite] + Vector2(0, size.y - visible_h)
		sprite.self_modulate = Color(0.95, 0.85, 0.7, 0.85) * team_tint
	if _overlay:
		_overlay.queue_redraw()


## Scaffold posts at the footprint corners and a progress bar.
func _draw_overlay(canvas: Node2D) -> void:
	if _world == null or is_constructed or not is_instance_valid(canvas):
		return
	var origin := get_footprint_origin()
	var last := origin + data.footprint - Vector2i.ONE
	var corners := [
		_world.cell_to_world(origin) + Vector2(0, -16),
		_world.cell_to_world(Vector2i(last.x, origin.y)) + Vector2(32, 0),
		_world.cell_to_world(last) + Vector2(0, 16),
		_world.cell_to_world(Vector2i(origin.x, last.y)) + Vector2(-32, 0),
	]
	var outline := PackedVector2Array()
	for c: Vector2 in corners:
		outline.append(c - global_position)
	outline.append(outline[0])
	canvas.draw_polyline(outline, Color(SCAFFOLD_COLOR, 0.8), 1.0)
	var post_h := 14.0 + 20.0 * get_build_ratio()
	if _stage_sprite == null:   # the stage art has its own scaffolding
		for p in outline.slice(0, 4):
			canvas.draw_rect(Rect2(p + Vector2(-1, -post_h), Vector2(2, post_h)), SCAFFOLD_COLOR)
	var top := outline[0].y - post_h - 10.0
	canvas.draw_rect(Rect2(-22, top, 44, 5), BAR_BG)
	canvas.draw_rect(Rect2(-21, top + 1, 42 * get_build_ratio(), 3), BAR_FILL)
