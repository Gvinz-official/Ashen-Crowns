class_name PopulationManager
extends Node
## Population of the settlement: counts inhabitants (player units), feeds them
## from storage. New inhabitants are trained in buildings; optional automatic
## growth (EconomySettings.auto_growth) raises them over time instead.
##
## Hunger never kills or removes progress: it stops growth and warns the
## player until food is available again.

signal population_changed(population: int, capacity: int)
signal starvation_changed(starving: bool)
signal notified(text: String)

var settings: EconomySettings
var is_starving: bool = false
## 0..1 progress towards the next inhabitant (0 while growth is blocked).
var growth_progress: float = 0.0

var _world: WorldMap
var _ledger: ResourceLedger
var _spawn: Callable
var _hunger_debt: float = 0.0
var _last_population: int = -1
var _last_capacity: int = -1


## `spawn` is called with no arguments to create one new inhabitant.
func setup(world: WorldMap, ledger: ResourceLedger, economy: EconomySettings, spawn: Callable) -> void:
	_world = world
	_ledger = ledger
	settings = economy
	_spawn = spawn


## Every living player unit (workers and soldiers) is an inhabitant.
func get_population() -> int:
	return get_tree().get_nodes_in_group(&"player_units").size()


func get_capacity() -> int:
	return _world.get_population_capacity()


## Human-readable reason why the population is not growing, or "".
func get_growth_block_reason() -> String:
	if get_population() >= get_capacity():
		return "Нет свободного жилья"
	if is_starving:
		return "Голод"
	if _ledger.get_amount(ResourceType.Type.FOOD) < settings.growth_food_cost:
		return "Нужно %d еды" % settings.growth_food_cost
	return ""


func _process(delta: float) -> void:
	if _world == null:
		return
	_consume_food(delta)
	_grow(delta)
	var pop := get_population()
	var cap := get_capacity()
	if pop != _last_population or cap != _last_capacity:
		_last_population = pop
		_last_capacity = cap
		population_changed.emit(pop, cap)


func _consume_food(delta: float) -> void:
	_hunger_debt += get_population() * settings.food_per_person_per_minute / 60.0 * delta
	if _hunger_debt < 1.0:
		return
	var needed := int(_hunger_debt)
	_hunger_debt -= needed
	var eaten := mini(needed, _ledger.get_amount(ResourceType.Type.FOOD))
	if eaten > 0:
		_ledger.try_spend({ResourceType.Type.FOOD: eaten})
	_set_starving(eaten < needed)


func _set_starving(value: bool) -> void:
	if value == is_starving:
		return
	is_starving = value
	starvation_changed.emit(value)
	notified.emit("Не хватает еды: рост населения остановлен" if value else "Еды снова хватает")


func _grow(delta: float) -> void:
	if not settings.auto_growth or get_growth_block_reason() != "":
		growth_progress = 0.0
		return
	growth_progress += delta / settings.growth_interval
	if growth_progress < 1.0:
		return
	growth_progress = 0.0
	if _ledger.try_spend({ResourceType.Type.FOOD: settings.growth_food_cost}):
		_spawn.call()
		notified.emit("Новый житель прибыл в поселение")
