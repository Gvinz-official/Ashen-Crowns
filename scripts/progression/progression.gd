class_name Progression
extends Node
## Era and researched technologies of one team (GDD section 12), and the
## bonuses they grant. Research itself runs in buildings (Building.research);
## this node validates, records and sums effects.

signal changed(progression: Progression)

const ERA_NAMES := ["", "Поселенцы", "Возрождение", "Железный век", "Королевства", "Пепельная эпоха"]

var team: int = Unit.PLAYER_TEAM
var era: int = 1
var tree: TechTree
var researched: Dictionary = {}    # TechData -> true
var in_progress: Dictionary = {}   # TechData -> Building

var _bonus_cache: Dictionary = {}


func setup(owner_team: int, tech_tree: TechTree) -> void:
	team = owner_team
	tree = tech_tree


static func era_name(e: int) -> String:
	return ERA_NAMES[clampi(e, 0, ERA_NAMES.size() - 1)]


func is_researched(tech: TechData) -> bool:
	return researched.has(tech)


## Sum of effect `key` over researched techs.
func bonus(key: String) -> float:
	if not _bonus_cache.has(key):
		var total := 0.0
		for tech: TechData in researched:
			total += tech.effects.get(key, 0.0)
		_bonus_cache[key] = total
	return _bonus_cache[key]


## Techs researched in buildings of type `building_data`, in tree order.
func techs_for(building_data: BuildingData) -> Array[TechData]:
	var result: Array[TechData] = []
	if tree:
		for tech in tree.techs:
			if tech.research_building == building_data:
				result.append(tech)
	return result


## Why `tech` cannot be started now, or "" (resources are checked last).
func get_research_error(tech: TechData, world: WorldMap, ledger: ResourceLedger) -> String:
	if is_researched(tech):
		return "Уже изучено"
	if in_progress.has(tech):
		return "Уже исследуется"
	if tech.advances_to_era > 0 and era >= tech.advances_to_era:
		return "Эпоха уже достигнута"
	if tech.era > era:
		return "Нужна эпоха: %s" % era_name(tech.era)
	var missing: PackedStringArray = []
	for pre: TechData in tech.prerequisites:
		if not is_researched(pre):
			missing.append(pre.display_name)
	if not missing.is_empty():
		return "Сначала изучите: %s" % ", ".join(missing)
	for need in tech.required_buildings:
		var owned := world.get_buildings().any(func(b: Building) -> bool:
			return b.team == team and b.data == need and b.is_constructed)
		if not owned:
			return "Нужно здание: %s" % need.display_name
	if tech.required_era_techs > 0:
		var done := researched.keys().filter(func(t: TechData) -> bool:
			return t.era == era and t.advances_to_era == 0).size()
		if done < tech.required_era_techs:
			return "Изучите технологии эпохи «%s»: %d из %d" % [era_name(era), done, tech.required_era_techs]
	if not ledger.can_afford(tech.cost):
		return "Не хватает: %s" % ledger.describe_shortfall(tech.cost)
	return ""


func mark_started(tech: TechData, building: Node) -> void:
	in_progress[tech] = building


func mark_cancelled(tech: TechData) -> void:
	in_progress.erase(tech)


func complete(tech: TechData) -> void:
	in_progress.erase(tech)
	researched[tech] = true
	if tech.advances_to_era > era:
		era = tech.advances_to_era
	_bonus_cache.clear()
	changed.emit(self)
