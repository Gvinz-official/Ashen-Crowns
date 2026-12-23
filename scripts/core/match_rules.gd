class_name MatchRules
extends Node
## How a game ends, and its statistics.
##
## - Defeat: the player's Town Hall is destroyed.
## - Victory: every rival faction is done with — its Town Hall destroyed
##   (that AI stops; its last units stay in the field) or an alliance with
##   it held ALLIANCE_VICTORY_TIME. All by arms: military victory; all by
##   treaties: peaceful victory; both: a mixed one.
## The player is warned when the Town Hall is under attack and when it is
## low. After the end the game can go on (no second end screen).

signal game_over(victory: bool, reason: String)
signal notified(text: String)

## Seconds an alliance must hold for a peaceful victory.
const ALLIANCE_VICTORY_TIME := 600.0
## Warnings at these shares of the Town Hall's health.
const HALL_WARNINGS: Array[float] = [0.5, 0.25]
## A new "under attack" warning only after this many quiet seconds.
const ATTACK_WARNING_GAP := 20.0

var is_over: bool = false
var victory: bool = false
var reason: String = ""
## Counters for the end screen.
var stats: Dictionary = {
	"units_trained": 0, "units_lost": 0, "enemies_killed": 0, "creeps_killed": 0,
	"buildings_built": 0, "buildings_lost": 0, "buildings_destroyed": 0, "gold_earned": 0, "wood_earned": 0,
}
var elapsed: float = 0.0

var _world: WorldMap
var _hall: Building
var _rivals: Array = []   # AIControllers (untyped: avoids a load cycle)
var _warned_levels: Array[float] = []
var _last_attack_warning: float = -INF


func setup(world: WorldMap, hall: Building, ledger: ResourceLedger, rivals: Array) -> void:
	_world = world
	_hall = hall
	_rivals = rivals
	world.building_destroyed.connect(_on_building_destroyed)
	world.unit_died.connect(_on_unit_died)
	world.building_completed.connect(func(b: Building) -> void:
		if b.team == Unit.PLAYER_TEAM:
			stats["buildings_built"] += 1)
	world.building_placed.connect(func(b: Building) -> void:
		b.unit_trained.connect(func(owner: Building, _u: Unit) -> void:
			if owner.team == Unit.PLAYER_TEAM:
				stats["units_trained"] += 1))
	hall.damaged.connect(_on_hall_damaged)
	ledger.amount_changed.connect(_on_amount_changed.bind(ledger))
	_last_amounts = {ResourceType.Type.GOLD: ledger.get_amount(ResourceType.Type.GOLD),
		ResourceType.Type.WOOD: ledger.get_amount(ResourceType.Type.WOOD)}


var _last_amounts: Dictionary = {}


func _on_amount_changed(type: ResourceType.Type, amount: int, _ledger: ResourceLedger) -> void:
	var before: int = _last_amounts.get(type, amount)
	if amount > before:
		if type == ResourceType.Type.GOLD:
			stats["gold_earned"] += amount - before
		elif type == ResourceType.Type.WOOD:
			stats["wood_earned"] += amount - before
	_last_amounts[type] = amount


func _process(delta: float) -> void:
	elapsed += delta
	if is_over or _world == null or _world.diplomacy == null:
		return
	_check_victory()


func _allied_long(ai: Node) -> bool:
	var team: int = (ai.get(&"profile") as AIProfile).team
	return _world.diplomacy.get_stance(Unit.PLAYER_TEAM, team) == Diplomacy.Stance.ALLIANCE \
		and _world.diplomacy.time_in_stance(team) >= ALLIANCE_VICTORY_TIME


## Victory once every rival is defeated or a long-standing ally.
func _check_victory() -> void:
	var standing := _rivals.filter(func(ai: Node) -> bool: return is_instance_valid(ai))
	if standing.is_empty():
		return
	var beaten := standing.filter(func(ai: Node) -> bool: return ai.get(&"defeated"))
	var allied := standing.filter(func(ai: Node) -> bool: return not ai.get(&"defeated") and _allied_long(ai))
	if beaten.size() + allied.size() < standing.size():
		return
	if allied.is_empty():
		_end(true, "Все столицы соперников пали: вы победили силой оружия")
	elif beaten.is_empty():
		_end(true, "Союзы выдержали %d минут: на землях Астериона мир" % roundi(ALLIANCE_VICTORY_TIME / 60.0))
	else:
		_end(true, "Одни соперники пали, другие стали верными союзниками: Астерион под вашей рукой")


func _on_hall_damaged(hall: Building, _source: Unit) -> void:
	if is_over:
		return
	var ratio := float(hall.health) / hall.get_max_health()
	for level in HALL_WARNINGS:
		if ratio <= level and not _warned_levels.has(level):
			_warned_levels.append(level)
			notified.emit("Ратуша в опасности: осталось %d%% прочности! Чините её рабочими" % roundi(ratio * 100.0))
			AudioManager.ui(&"horn")
			_last_attack_warning = elapsed
			return
	if elapsed - _last_attack_warning >= ATTACK_WARNING_GAP:
		_last_attack_warning = elapsed
		notified.emit("Ратуша атакована!")
		AudioManager.ui(&"horn")


func _on_building_destroyed(building: Building, by_team: int) -> void:
	if building.team == Unit.PLAYER_TEAM:
		stats["buildings_lost"] += 1
	elif by_team == Unit.PLAYER_TEAM:
		stats["buildings_destroyed"] += 1
	if is_over:
		return
	if building == _hall:
		_end(false, "Ваша ратуша разрушена")
	else:
		for ai: Node in _rivals:
			if is_instance_valid(ai) and building == ai.get(&"hall"):
				ai.set(&"defeated", true)
				notified.emit("Пала столица: %s" % (ai.get(&"profile") as AIProfile).faction_name)
				_check_victory()


func _on_unit_died(unit: Unit, killer: Unit) -> void:
	if unit.team == Unit.PLAYER_TEAM:
		stats["units_lost"] += 1
	elif killer != null and killer.team == Unit.PLAYER_TEAM:
		stats["creeps_killed" if unit.team == Unit.NEUTRAL_TEAM else "enemies_killed"] += 1


func _end(won: bool, why: String) -> void:
	is_over = true
	victory = won
	reason = why
	game_over.emit(won, why)


## Lines for the end screen: [label, value].
func get_summary(game_time: float) -> Array:
	var heroes := _world.get_heroes(Unit.PLAYER_TEAM)
	var best := 0
	for h in heroes:
		best = maxi(best, h.level)
	var t := int(game_time)
	return [
		["Время партии", "%d:%02d" % [t / 60, t % 60]],
		["Получено золота / дерева", "%d / %d" % [stats["gold_earned"], stats["wood_earned"]]],
		["Обучено юнитов", str(stats["units_trained"])],
		["Потеряно юнитов", str(stats["units_lost"])],
		["Убито врагов / монстров", "%d / %d" % [stats["enemies_killed"], stats["creeps_killed"]]],
		["Построено / потеряно зданий", "%d / %d" % [stats["buildings_built"], stats["buildings_lost"]]],
		["Разрушено вражеских зданий", str(stats["buildings_destroyed"])],
		["Лучший герой", "уровень %d" % best if best > 0 else "—"],
	]
