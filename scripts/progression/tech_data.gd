class_name TechData
extends Resource
## A technology or an era advance (data/progression/techs/*.tres).
##
## Effects are named bonuses summed per team (see Progression.bonus):
##   gather_wood / gather_gold   +x = x*100% faster chopping / mining
##   carry_capacity      +x wood per trip
##   build_speed         +x = x*100% faster construction
##   <unit>_health / <unit>_damage / <unit>_armor   flat, <unit> = unit data
##                       file name, e.g. swordsman_damage

@export var display_name: String = "Tech"
@export_multiline var description: String = ""
## Command-card hotkey: a Latin letter, read by physical key (any layout).
@export var hotkey: String = ""
## Command-card icon (assets/ui/commands).
@export var icon: Texture2D
## Era in which the tech becomes available (1 = Settlers).
@export var era: int = 1
@export var cost: Dictionary[ResourceType.Type, int] = {}
## Seconds of research.
@export var research_time: float = 30.0
## Building type that researches it (Academy; Town Hall for era advances).
@export var research_building: BuildingData
## Technologies (TechData) needed first. Typed as Resource on purpose: a
## script whose typed array refers to its own class forms a cyclic script
## reference that GDScript cannot free at exit.
@export var prerequisites: Array[Resource] = []
## Finished buildings the team must own.
@export var required_buildings: Array[BuildingData] = []
@export var effects: Dictionary[String, float] = {}

@export_group("Era advance")
## > 0: completing this moves the team into that era.
@export var advances_to_era: int = 0
## Technologies of the current era that must be researched first.
@export var required_era_techs: int = 0
