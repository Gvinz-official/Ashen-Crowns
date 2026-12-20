class_name PopulationManager
extends Node
## Food as the army limit (GDD section 6). Food is not gathered: the Town
## Hall and houses provide it, every unit takes some (worker 1, swordsman 2).
## Training needs free food. Used food also sets the upkeep level, which
## reduces the gold that each mine trip brings in.

signal population_changed(used: int, capacity: int)
signal upkeep_changed(level: Upkeep)
signal notified(text: String)

enum Upkeep { NONE, LOW, HIGH }

const UPKEEP_NAMES := ["нет", "низкое", "высокое"]

var settings: EconomySettings

var _world: WorldMap
var _ledger: ResourceLedger
var _spawn: Callable
var _last_used: int = -1
var _last_capacity: int = -1
var _last_upkeep: int = -1


## `spawn` creates one inhabitant (used by tests and the starting settlement).
func setup(world: WorldMap, ledger: ResourceLedger, economy: EconomySettings, spawn: Callable) -> void:
	_world = world
	_ledger = ledger
	settings = economy
	_spawn = spawn


## Food used by the player's living units.
func get_population() -> int:
	return _world.get_food_used(Unit.PLAYER_TEAM)


## Food provided by the player's finished buildings (capped).
func get_capacity() -> int:
	return _world.get_population_capacity(Unit.PLAYER_TEAM)


func get_upkeep() -> Upkeep:
	return upkeep_for(get_population(), settings)


static func upkeep_for(used: int, economy: EconomySettings) -> Upkeep:
	if used >= economy.high_upkeep_from:
		return Upkeep.HIGH
	if used >= economy.low_upkeep_from:
		return Upkeep.LOW
	return Upkeep.NONE


static func upkeep_factor(level: Upkeep, economy: EconomySettings) -> float:
	match level:
		Upkeep.LOW:
			return economy.low_upkeep_factor
		Upkeep.HIGH:
			return economy.high_upkeep_factor
	return 1.0


func _process(_delta: float) -> void:
	if _world == null:
		return
	var used := get_population()
	var cap := get_capacity()
	if used != _last_used or cap != _last_capacity:
		_last_used = used
		_last_capacity = cap
		population_changed.emit(used, cap)
	var upkeep := get_upkeep()
	if upkeep != _last_upkeep:
		if _last_upkeep >= 0:
			notified.emit("Содержание армии: %s" % UPKEEP_NAMES[upkeep])
		_last_upkeep = upkeep
		upkeep_changed.emit(upkeep)
