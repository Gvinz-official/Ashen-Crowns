class_name WorldMap
extends Node2D
## Owns the terrain TileMapLayers, the y-sorted object layer and the
## NavGrid. Builds the test map on ready and is the single place that knows
## map geometry (cell <-> world), occupancy and what stands where, so other
## systems never re-implement isometric formulas or scan the scene tree.

signal map_built(size: Vector2i)
## Emitted after a building is placed (storage/housing totals may change).
signal building_placed(building: Building)
## Emitted when a construction site is finished.
signal building_completed(building: Building)
## Emitted when a construction site is cancelled and removed.
signal building_removed(building: Building)
## A creature's bounty went to `team` (stage Э3).
signal bounty_awarded(team: int, amount: int, world_pos: Vector2)
signal camp_cleared(camp: CreepCamp, by_team: int)
## A building was destroyed in a siege; `by_team` is the attacker's (-1 unknown).
signal building_destroyed(building: Building, by_team: int)
## Any unit died; `killer` may be null.
signal unit_died(unit: Unit, killer: Unit)
## A player unit or building was hit by another team (the «Нас атакуют!» alert).
signal player_attacked(world_pos: Vector2, is_building: bool)

## Prop id -> scene. Scenes hold the sprite, its ground pivot and flags.
const PROP_SCENES := {
	&"tree_broadleaf_a": preload("res://scenes/world/props/tree_broadleaf_a.tscn"),
	&"tree_broadleaf_b": preload("res://scenes/world/props/tree_broadleaf_b.tscn"),
	&"tree_pine_a": preload("res://scenes/world/props/tree_pine_a.tscn"),
	&"bush_a": preload("res://scenes/world/props/bush_a.tscn"),
	&"rock_large": preload("res://scenes/world/props/rock_large.tscn"),
	&"rock_small": preload("res://scenes/world/props/rock_small.tscn"),
	&"dead_tree_a": preload("res://scenes/world/props/dead_tree_a.tscn"),
	&"dead_tree_b": preload("res://scenes/world/props/dead_tree_b.tscn"),
}
const GOLD_MINE_SCENE := preload("res://scenes/world/gold_mine.tscn")
const POI_SCENES := {
	&"ancient_ruins": preload("res://scenes/world/poi/ancient_ruins.tscn"),
	&"abandoned_mine": preload("res://scenes/world/poi/abandoned_mine.tscn"),
	&"plains_village": preload("res://scenes/world/poi/plains_village.tscn"),
}

@export var map_size: Vector2i = Vector2i(96, 96)
@export var map_seed: int = 1337

var map_data: MapData
var nav: NavGrid
## Stances and relations between factions (milestone 7.3); null in bare tests.
var diplomacy: Diplomacy

var _props_by_cell: Dictionary = {}      # Vector2i -> WorldProp
var _resources_by_cell: Dictionary = {}  # Vector2i -> ResourceNode (not depleted)
var _buildings: Array[Building] = []
var _pois: Array[PointOfInterest] = []
var _gold_mines: Array[GoldMine] = []
var _camps: Array[CreepCamp] = []
var _ledgers: Dictionary = {}          # team -> ResourceLedger
var _mine_cells: Dictionary = {}         # Vector2i -> GoldMine
## Single source of truth for which building stands on each cell.
var _occupancy: Dictionary = {}          # Vector2i -> Building
## Reason of the last failed start_construction(), for the UI.
var last_error: String = ""

@onready var _terrain_root: Node2D = $Terrain
@onready var _ground_fx: Node2D = $GroundFX
@onready var _objects: Node2D = $Objects
@onready var fog: FogOfWar = $FogOfWar
## Reference layer for coordinate conversion; all layers share one TileSet.
@onready var _grid: TileMapLayer = $Terrain/GrassLayer


func _ready() -> void:
	build(WorldGenerator.new(map_size, map_seed).generate())


func build(data: MapData) -> void:
	map_data = data
	nav = NavGrid.new(data.size)
	_props_by_cell.clear()
	_resources_by_cell.clear()
	_buildings.clear()
	_pois.clear()
	_gold_mines.clear()
	_mine_cells.clear()
	_occupancy.clear()
	for layer_name: String in TerrainTypes.LAYER_NAMES.values():
		(_terrain_root.get_node(layer_name) as TileMapLayer).clear()
	for child in _objects.get_children():
		child.queue_free()

	for y in data.size.y:
		for x in data.size.x:
			var cell := Vector2i(x, y)
			var type: TerrainTypes.Type = data.get_terrain(cell) as TerrainTypes.Type
			var layer := _terrain_root.get_node(TerrainTypes.LAYER_NAMES[type]) as TileMapLayer
			layer.set_cell(cell, TerrainTypes.ATLAS_SOURCE_ID, TerrainTypes.atlas_coords_for(type, cell))
			if type == TerrainTypes.Type.WATER:
				nav.set_blocked(cell, true)

	for prop: Dictionary in data.props:
		_spawn_prop(prop)
	for poi: Dictionary in data.pois:
		_spawn_poi(poi)
	for mine: Dictionary in data.gold_mines:
		place_gold_mine(mine.cell, mine.amount)

	fog.setup(self)
	map_built.emit(data.size)


func _spawn_poi(entry: Dictionary) -> void:
	var scene: PackedScene = POI_SCENES.get(entry.id)
	if scene == null:
		push_warning("Unknown POI id: %s" % entry.id)
		return
	var poi := scene.instantiate() as PointOfInterest
	poi.cell = entry.cell
	poi.id = entry.id
	poi.position = cell_to_world(poi.cell)
	_objects.add_child(poi)
	_pois.append(poi)
	for offset in poi.blocked_cells:
		var c: Vector2i = poi.cell + offset
		_remove_prop_at(c)
		nav.set_blocked(c, true)


func get_poi(id: StringName) -> PointOfInterest:
	for poi in _pois:
		if poi.id == id:
			return poi
	return null


func get_pois() -> Array[PointOfInterest]:
	return _pois


func _spawn_prop(prop: Dictionary) -> void:
	var scene: PackedScene = PROP_SCENES.get(prop.id)
	if scene == null:
		push_warning("Unknown prop id: %s" % prop.id)
		return
	var node := scene.instantiate() as WorldProp
	node.cell = prop.cell
	node.position = cell_to_world(prop.cell) + prop.offset
	_objects.add_child(node)
	_props_by_cell[node.cell] = node
	if node.blocks_movement:
		nav.set_blocked(node.cell, true)
	if node is ResourceNode:
		_resources_by_cell[node.cell] = node
		(node as ResourceNode).depleted.connect(_on_resource_depleted)


func _on_resource_depleted(node: ResourceNode) -> void:
	_resources_by_cell.erase(node.cell)
	nav.set_blocked(node.cell, false)  # the stump is walkable


# --- Geometry ---------------------------------------------------------------

func cell_to_world(cell: Vector2i) -> Vector2:
	return _grid.to_global(_grid.map_to_local(cell))


func world_to_cell(world_pos: Vector2) -> Vector2i:
	return _grid.local_to_map(_grid.to_local(world_pos))


## Fractional cell coordinates of `world_pos` (cell centres at integers),
## derived from the TileMapLayer's own map_to_local (no hand-written iso
## formula), e.g. for the minimap's camera frame.
func world_to_cell_f(world_pos: Vector2) -> Vector2:
	var o := cell_to_world(Vector2i.ZERO)
	var basis := Transform2D(cell_to_world(Vector2i(1, 0)) - o, cell_to_world(Vector2i(0, 1)) - o, o)
	return basis.affine_inverse() * world_pos


func get_region_at(world_pos: Vector2) -> int:
	var cell := world_to_cell(world_pos)
	return map_data.get_region(cell) if map_data.is_inside(cell) else -1


## Diamond through the centres of the four corner cells, in world space.
## The camera keeps its centre inside this polygon.
func get_bounds_polygon() -> PackedVector2Array:
	var last := map_data.size - Vector2i.ONE
	return PackedVector2Array([
		cell_to_world(Vector2i(0, 0)),
		cell_to_world(Vector2i(last.x, 0)),
		cell_to_world(last),
		cell_to_world(Vector2i(0, last.y)),
	])


func get_center_cell() -> Vector2i:
	return map_data.size / 2


func get_center_world() -> Vector2:
	return cell_to_world(get_center_cell())


# --- Placement ---------------------------------------------------------------

## Footprint cells of a building of type `data` centred on `center`.
static func footprint_cells(data: BuildingData, center: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var origin := center - data.footprint / 2
	for y in data.footprint.y:
		for x in data.footprint.x:
			cells.append(origin + Vector2i(x, y))
	return cells


## Why a building of type `data` cannot stand at `center`, or "" if it can.
## Resources are checked separately (see start_construction).
func get_placement_error(data: BuildingData, center: Vector2i) -> String:
	var cells := footprint_cells(data, center)
	var unit_cells := {}
	for node in get_tree().get_nodes_in_group(&"units"):
		unit_cells[(node as Unit).get_cell()] = true
	for cell in cells:
		if not map_data.is_inside(cell):
			return "За пределами карты"
		if map_data.get_terrain(cell) == TerrainTypes.Type.WATER:
			return "Нельзя строить на воде"
		if _occupancy.has(cell):
			return "Место занято зданием"
		if _mine_cells.has(cell):
			return "Мешает золотая шахта"
		var prop: WorldProp = _props_by_cell.get(cell)
		if prop != null and prop.blocks_movement:
			return "Мешают деревья или камни"
		if unit_cells.has(cell):
			return "Мешают юниты"
	return ""


func can_place(data: BuildingData, center: Vector2i) -> bool:
	return get_placement_error(data, center) == ""


## Places a construction site if the spot is valid and `ledger` can pay.
## Resources are spent immediately. Returns the site, or null with the
## reason left in `last_error`.
func start_construction(scene: PackedScene, data: BuildingData, center: Vector2i,
		ledger: ResourceLedger, team: int = Unit.PLAYER_TEAM) -> Building:
	last_error = get_placement_error(data, center)
	var progression := get_progression(team)
	if last_error == "" and progression != null and data.required_era > progression.era:
		last_error = "Нужна эпоха: %s" % Progression.era_name(data.required_era)
	if last_error == "" and not ledger.can_afford(data.cost):
		last_error = "Не хватает: %s" % ledger.describe_shortfall(data.cost)
	if last_error != "" or not ledger.try_spend(data.cost):
		return null
	return place_building(scene, center, ledger, false, team)


## Places a building centred on `center`, finished or as a construction
## site. Non-blocking props under the footprint (bushes, stumps) are removed.
func place_building(scene: PackedScene, center: Vector2i, ledger: ResourceLedger,
		constructed: bool = true, team: int = Unit.PLAYER_TEAM) -> Building:
	var building := scene.instantiate() as Building
	building.setup(center, ledger, self, team)
	for cell in building.get_footprint_cells():
		_remove_prop_at(cell)
		_occupancy[cell] = building
		nav.set_blocked(cell, building.is_cell_blocking(cell))
	building.position = _footprint_center_world(building)
	_objects.add_child(building)
	if not constructed:
		building.begin_construction()
	building.constructed.connect(_on_building_constructed)
	_buildings.append(building)
	building_placed.emit(building)
	return building


## Cancels an unfinished building: refunds its full cost, frees the cells.
func cancel_construction(building: Building) -> bool:
	if building == null or building.is_constructed or not _buildings.has(building):
		return false
	for type: int in building.data.cost:
		building.get_ledger().refund(type, building.data.cost[type])
	for cell in building.get_footprint_cells():
		_occupancy.erase(cell)
		nav.set_blocked(cell, false)
	_buildings.erase(building)
	building.queue_free()
	building_removed.emit(building)
	return true


## A building at 0 health: its cells free up at once, its work stops (no
## refunds), the ruin sinks and fades, then the node is freed.
func _on_building_constructed(building: Building) -> void:
	AudioManager.world(&"building_complete", self, building.global_position)
	building_completed.emit(building)


func destroy_building(building: Building, source: Unit = null) -> void:
	if not _buildings.has(building):
		return
	for cell in building.get_footprint_cells():
		_occupancy.erase(cell)
		nav.set_blocked(cell, false)
	_buildings.erase(building)
	building.queue.clear()
	building.research = null
	building.reviving = null
	var by_team := source.team if is_instance_valid(source) else -1
	if diplomacy != null and by_team == Unit.PLAYER_TEAM and diplomacy.get_faction(building.team) != null:
		diplomacy.change_relation(building.team, -5.0, "Вы разрушаете их здания")
	SpellFx.ring(_objects, building.global_position, 60.0, Color(0.85, 0.6, 0.35), 0.8)
	SpellFx.dust(_objects, building.global_position, 40.0)
	AudioManager.world(&"building_collapse", self, building.global_position)
	var tween := building.create_tween().set_parallel()
	tween.tween_property(building, "modulate", Color(0.35, 0.3, 0.28, 0.0), 0.9)
	tween.tween_property(building, "position:y", building.position.y + 10.0, 0.9)
	tween.chain().tween_callback(building.queue_free)
	building_removed.emit(building)
	building_destroyed.emit(building, by_team)


func on_unit_died(unit: Unit, killer: Unit) -> void:
	unit_died.emit(unit, killer if is_instance_valid(killer) else null)


## Front-most enemy building (of `team`'s enemies) within `radius` of `pos`.
func find_enemy_building(team: int, pos: Vector2, radius: float) -> Building:
	var best: Building = null
	var best_d := radius
	for b in _buildings:
		if b.is_destroyed or not are_enemies(team, b.team):
			continue
		var d := b.distance_from(pos)
		if d <= best_d:
			best_d = d
			best = b
	return best


## Removes props (trees, rocks, bushes) within `radius` cells of `center`,
## e.g. to make a clearing for a camp.
func clear_props_around(center: Vector2i, radius: int) -> void:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			_remove_prop_at(center + Vector2i(dx, dy))


# --- Gold mines ------------------------------------------------------------------

## Whether a 3x3 gold mine fits centred on `center` (map, water, buildings,
## other mines; props underneath are cleared when placed).
func can_place_gold_mine(center: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c := center + Vector2i(dx, dy)
			if not map_data.is_inside(c) or map_data.get_terrain(c) == TerrainTypes.Type.WATER \
					or _occupancy.has(c) or _mine_cells.has(c):
				return false
	return true


func place_gold_mine(center: Vector2i, amount: int) -> GoldMine:
	var mine := GOLD_MINE_SCENE.instantiate() as GoldMine
	mine.center_cell = center
	mine.amount = amount
	for cell in mine.get_footprint_cells():
		_remove_prop_at(cell)
		_mine_cells[cell] = mine
		nav.set_blocked(cell, true)
	mine.position = cell_to_world(center)
	_objects.add_child(mine)
	_gold_mines.append(mine)
	return mine


func get_gold_mines() -> Array[GoldMine]:
	return _gold_mines


## Gold mines with gold left within `radius` cells of `cell`, nearest first.
func find_gold_mines_near(cell: Vector2i, radius: int) -> Array[GoldMine]:
	var found: Array[GoldMine] = []
	for m in _gold_mines:
		if not m.is_depleted() and Vector2(m.center_cell - cell).length() <= radius:
			found.append(m)
	found.sort_custom(func(a: GoldMine, b: GoldMine) -> bool:
		return Vector2(a.center_cell - cell).length_squared() < Vector2(b.center_cell - cell).length_squared())
	return found


## Gold mine under `world_pos` (sprite pixels), or null.
func pick_gold_mine(world_pos: Vector2) -> GoldMine:
	for m in _gold_mines:
		if m.visible and m.hit_test(world_pos):
			return m
	return null


func get_building_at(cell: Vector2i) -> Building:
	return _occupancy.get(cell)


## World position of the footprint centre (between cells for even sizes).
func _footprint_center_world(building: Building) -> Vector2:
	var origin := building.get_footprint_origin()
	var last := origin + building.data.footprint - Vector2i.ONE
	return (cell_to_world(origin) + cell_to_world(last)) * 0.5


## World position where a building of `data` centred on `center` stands.
func footprint_center_world(data: BuildingData, center: Vector2i) -> Vector2:
	var origin := center - data.footprint / 2
	return (cell_to_world(origin) + cell_to_world(origin + data.footprint - Vector2i.ONE)) * 0.5


func get_buildings() -> Array[Building]:
	return _buildings


const ECONOMY := preload("res://data/balance/economy.tres")


## Food provided by the finished buildings of `team`, capped at max_food.
func get_population_capacity(team: int = Unit.PLAYER_TEAM) -> int:
	var total := 0
	for b in _buildings:
		if b.is_constructed and b.team == team:
			total += b.data.population_capacity
	return mini(total, ECONOMY.max_food)


## Food occupied by the living units of `team`.
func get_food_used(team: int = Unit.PLAYER_TEAM) -> int:
	var total := 0
	for node in get_tree().get_nodes_in_group(Unit.team_group(team)):
		total += (node as Unit).data.food_cost
	return total


## Share of mined gold `team` keeps under its current upkeep.
func get_upkeep_factor(team: int) -> float:
	return PopulationManager.upkeep_factor(PopulationManager.upkeep_for(get_food_used(team), ECONOMY), ECONOMY)


# --- Progression (eras and technologies per team) ------------------------------

var _progressions: Dictionary = {}   # team -> Progression


## Each faction registers its storage so bounties reach the right team.
func register_ledger(team: int, ledger: ResourceLedger) -> void:
	_ledgers[team] = ledger


func get_ledger(team: int) -> ResourceLedger:
	return _ledgers.get(team)


## Gold for killing a creature: into the killer's storage, and a rising
## "+N" over the spot if the player can see it.
func award_bounty(team: int, amount: int, world_pos: Vector2) -> void:
	var ledger := get_ledger(team)
	if ledger == null or amount <= 0:
		return
	ledger.add(ResourceType.Type.GOLD, amount)
	bounty_awarded.emit(team, amount, world_pos)
	if team == Unit.PLAYER_TEAM:
		AudioManager.ui(&"coin")
	if team == Unit.PLAYER_TEAM or (fog and fog.is_visible_cell(world_to_cell(world_pos))):
		FloatingText.spawn(_objects, world_pos, "+%d" % amount, Color(1.0, 0.86, 0.35))


## Teams that fight each other: different teams at war (creeps fight all).
func are_enemies(a: int, b: int) -> bool:
	if diplomacy != null:
		return diplomacy.are_enemies(a, b)
	return a != b


func are_allies(a: int, b: int) -> bool:
	return a == b or (diplomacy != null and diplomacy.are_allies(a, b))


## The player sees what `team` sees (its own team and allies).
func shares_vision(team: int) -> bool:
	return team == Unit.PLAYER_TEAM or (diplomacy != null and diplomacy.are_allies(Unit.PLAYER_TEAM, team))


func on_unit_killed(victim: Unit, killer: Unit) -> void:
	if diplomacy != null and is_instance_valid(killer):
		diplomacy.on_unit_killed(victim, killer.team)


## Layer for spell effects and floating text (y-sorted objects).
func get_fx_layer() -> Node2D:
	return _objects


# --- Heroes (stage Э4) ------------------------------------------------------------------

## Heroes of `team`; fallen ones too when `include_dead`.
func get_heroes(team: int, include_dead: bool = true) -> Array[Hero]:
	var heroes: Array[Hero] = []
	for node in get_tree().get_nodes_in_group(&"heroes"):
		var h := node as Hero
		if h.team == team and not h.is_queued_for_deletion() and (include_dead or not h.is_dead):
			heroes.append(h)
	return heroes


## Why `team` cannot hire a hero of type `data` now, or "": each hero once,
## at most Hero.MAX_HEROES (alive, fallen or in training).
func get_hero_hire_error(team: int, data: HeroData) -> String:
	var types: Array[UnitData] = []
	for h in get_heroes(team):
		types.append(h.data)
	for b in _buildings:
		if b.team == team:
			for scene in b.queue:
				var d := Building.unit_data_of(scene)
				if d is HeroData:
					types.append(d)
	if types.has(data):
		return "Этот герой уже призван"
	if types.size() >= Hero.MAX_HEROES:
		return "Не больше %d героев" % Hero.MAX_HEROES
	return ""


## Experience for killing `victim`: shared by the living heroes of `team`
## near it; heroes get less from creeps as they grow.
func award_experience(team: int, victim: Unit) -> void:
	var heroes: Array[Hero] = []
	for h in get_heroes(team, false):
		if h != victim and h.global_position.distance_to(victim.global_position) <= Hero.XP_RANGE:
			heroes.append(h)
	if heroes.is_empty():
		return
	var share := float(victim.get_xp_value()) / heroes.size()
	for h in heroes:
		var gain := share
		if victim.team == Unit.NEUTRAL_TEAM:
			gain *= Hero.CREEP_XP_FACTOR[h.level - 1]
		h.add_experience(roundi(gain))


## Creates a creep camp at `cell` (optionally guarding `mine`).
func add_camp(data: CampData, cell: Vector2i, mine: GoldMine = null) -> CreepCamp:
	var camp := CreepCamp.new()
	add_child(camp)
	camp.setup(self, data, cell, mine)
	camp.cleared.connect(func(c: CreepCamp, by_team: int) -> void: camp_cleared.emit(c, by_team))
	_camps.append(camp)
	return camp


## Loading a save: a camp around creatures that were restored already.
func adopt_camp(data: CampData, cell: Vector2i, mine: GoldMine, members: Array[Soldier], cleared: bool) -> CreepCamp:
	var camp := CreepCamp.new()
	add_child(camp)
	camp.adopt(self, data, cell, mine, members, cleared)
	camp.cleared.connect(func(c: CreepCamp, by_team: int) -> void: camp_cleared.emit(c, by_team))
	_camps.append(camp)
	return camp


func get_camps() -> Array[CreepCamp]:
	return _camps


## The camp guarding `mine`, if it still stands.
func get_camp_of(mine: GoldMine) -> CreepCamp:
	for c in _camps:
		if c.mine == mine and not c.is_cleared:
			return c
	return null


func register_progression(progression: Progression) -> void:
	_progressions[progression.team] = progression


func get_progression(team: int) -> Progression:
	return _progressions.get(team)


## Technology bonus `key` of `team` (0 if the team researches nothing).
func bonus(team: int, key: String) -> float:
	var p: Progression = _progressions.get(team)
	return p.bonus(key) if p else 0.0


## Spawns a unit; `team` overrides the scene's team when given (>= 0).
func spawn_unit(scene: PackedScene, cell: Vector2i, team: int = -1) -> Unit:
	var unit := scene.instantiate() as Unit
	unit.setup(self)
	if team >= 0:
		unit.team = team
	unit.position = cell_to_world(cell)
	_objects.add_child(unit)
	return unit


func _remove_prop_at(cell: Vector2i) -> void:
	var prop: WorldProp = _props_by_cell.get(cell)
	if prop == null:
		return
	_props_by_cell.erase(cell)
	_resources_by_cell.erase(cell)
	nav.set_blocked(cell, false)
	prop.queue_free()


## A walkable cell next to `building` (front side first) where no unit
## stands, for units that step out of it.
func free_cell_near(building: Building) -> Vector2i:
	var cells := get_cells_around(building, building.center_cell + Vector2i(3, 3))
	var occupied := {}
	for node in get_tree().get_nodes_in_group(&"units"):
		occupied[(node as Unit).get_cell()] = true
	for c in cells:
		if not occupied.has(c):
			return c
	return cells[0] if not cells.is_empty() else building.center_cell


## Walkable cells around a building footprint, closest to `toward` first.
func get_cells_around(building: Building, toward: Vector2i) -> Array[Vector2i]:
	var footprint := building.get_footprint_cells()
	var result: Array[Vector2i] = []
	for c in footprint:
		for d in NavGrid.NEIGHBORS_8:
			var n := c + d
			if nav.is_walkable(n) and not footprint.has(n) and not result.has(n):
				result.append(n)
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a - toward).length_squared() < Vector2(b - toward).length_squared())
	return result


# --- Queries -----------------------------------------------------------------

func get_resource_at(cell: Vector2i) -> ResourceNode:
	return _resources_by_cell.get(cell)


## Non-depleted resources of `type` within `radius` cells, nearest first.
func find_resources_near(type: ResourceType.Type, cell: Vector2i, radius: int) -> Array[ResourceNode]:
	var found: Array[ResourceNode] = []
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var node: ResourceNode = _resources_by_cell.get(cell + Vector2i(dx, dy))
			if node != null and node.get_resource_type() == type and not node.is_depleted():
				found.append(node)
	found.sort_custom(func(a: ResourceNode, b: ResourceNode) -> bool:
		return Vector2(a.cell - cell).length_squared() < Vector2(b.cell - cell).length_squared())
	return found


func find_dropoff(type: ResourceType.Type, from_cell: Vector2i,
		team: int = Unit.PLAYER_TEAM) -> Building:
	var best: Building = null
	var best_d := INF
	for b in _buildings:
		if b.team != team or not b.accepts(type):
			continue
		var d := Vector2(b.center_cell - from_cell).length_squared()
		if d < best_d:
			best_d = d
			best = b
	return best


# --- Spatial grid of units (rebuilt at most once per frame) -----------------

## Bucket size in world pixels for neighbour queries.
const UNIT_BUCKET := 64.0
var _unit_grid: Dictionary = {}   # Vector2i -> Array[Unit]
var _unit_grid_frame: int = -1


## Living units within `radius` of `pos` (cheap: only nearby buckets are
## scanned). Used by separation and enemy search instead of whole-map loops.
func units_near(pos: Vector2, radius: float) -> Array[Unit]:
	_ensure_unit_grid()
	var result: Array[Unit] = []
	var lo := Vector2i(floori((pos.x - radius) / UNIT_BUCKET), floori((pos.y - radius) / UNIT_BUCKET))
	var hi := Vector2i(floori((pos.x + radius) / UNIT_BUCKET), floori((pos.y + radius) / UNIT_BUCKET))
	var r2 := radius * radius
	for by in range(lo.y, hi.y + 1):
		for bx in range(lo.x, hi.x + 1):
			for u: Unit in _unit_grid.get(Vector2i(bx, by), []):
				if not u.is_dead and u.global_position.distance_squared_to(pos) <= r2:
					result.append(u)
	return result


func _ensure_unit_grid() -> void:
	var frame := Engine.get_process_frames()
	if frame == _unit_grid_frame:
		return
	_unit_grid_frame = frame
	_unit_grid.clear()
	for node in get_tree().get_nodes_in_group(&"units"):
		var u := node as Unit
		var key := Vector2i(floori(u.global_position.x / UNIT_BUCKET), floori(u.global_position.y / UNIT_BUCKET))
		if not _unit_grid.has(key):
			_unit_grid[key] = []
		(_unit_grid[key] as Array).append(u)


## Front-most unit under `world_pos`, or null.
func pick_unit(world_pos: Vector2) -> Unit:
	var best: Unit = null
	for node in get_tree().get_nodes_in_group(&"units"):
		var unit := node as Unit
		if not unit.visible:
			continue   # hidden in the fog of war
		if unit.hit_test(world_pos) and (best == null or unit.global_position.y > best.global_position.y):
			best = unit
	return best


## Front-most building under `world_pos`, or null.
func pick_building(world_pos: Vector2) -> Building:
	var best: Building = null
	for b in _buildings:
		if not b.visible:
			continue   # unexplored enemy building
		if b.hit_test(world_pos) and (best == null or b.global_position.y > best.global_position.y):
			best = b
	return best


## Front-most resource under `world_pos` (sprite pixels first, then the
## cell under the cursor), or null.
func pick_resource(world_pos: Vector2) -> ResourceNode:
	var best: ResourceNode = null
	var near := world_to_cell(world_pos)
	# Sprites reach at most ~2 cells above their cell; scan a small window.
	for dy in range(-1, 4):
		for dx in range(-1, 4):
			var node: ResourceNode = _resources_by_cell.get(near + Vector2i(dx, dy))
			if node != null and node.hit_test(world_pos):
				if best == null or node.global_position.y > best.global_position.y:
					best = node
	return best if best != null else get_resource_at(near)


## Dota-style click feedback at `world_pos` (see ClickIndicator.Kind).
func show_click_marker(world_pos: Vector2, kind: ClickIndicator.Kind = ClickIndicator.Kind.MOVE) -> void:
	var marker := ClickIndicator.new()
	marker.kind = kind
	marker.position = world_pos
	_ground_fx.add_child(marker)


## Brief highlight pulse on the object an order targets (tree, building).
func flash_target(target: CanvasItem) -> void:
	if target == null:
		return
	# modulate (not self_modulate) so child sprites light up too; restore the
	# previous value (selected buildings are tinted).
	var base := target.modulate
	var tween := target.create_tween()
	tween.tween_property(target, "modulate", base * Color(1.5, 1.45, 1.1), 0.08)
	tween.tween_property(target, "modulate", base, 0.25)
