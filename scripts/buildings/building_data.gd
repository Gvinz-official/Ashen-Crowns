class_name BuildingData
extends Resource
## Balance data for a building type (data/buildings/*.tres).

@export var display_name: String = "Building"
## One line for tooltips in the build menu.
@export_multiline var description: String = ""
## Command-card hotkey: a Latin letter, read by physical key (any layout).
@export var hotkey: String = ""

@export_group("Construction")
## Whether the player can build it from the build menu.
@export var buildable: bool = false
## Resources spent when the construction site is placed.
@export var cost: Dictionary[ResourceType.Type, int] = {}
## Worker-seconds of labour: two builders finish twice as fast.
@export var build_time: float = 20.0

@export_group("Durability")
## Health when finished; a construction site grows from 10% with progress.
@export var max_health: int = 500
## Flat reduction of each hit (fortified walls; a hit always deals 1).
@export var armor: int = 2

## Era the team must reach to build it (1 = from the start).
@export var required_era: int = 1

@export_group("Footprint")
## Size in cells (odd sizes are centred on the placement cell; even sizes
## extend towards +x/+y from the cell up-left of centre).
@export var footprint: Vector2i = Vector2i(1, 1)
## When false the footprint is walkable (fields), except `blocked_cells`.
@export var blocks_movement: bool = true
## Cells (relative to the footprint origin) that block even when
## blocks_movement is false, e.g. the farm shed.
@export var blocked_cells: Array[Vector2i] = []

@export_group("Drop-off")
## Resource types workers may deliver here.
@export var accepted_resources: Array[ResourceType.Type] = []

@export_group("Population")
## Housing added to the population limit.
@export var population_capacity: int = 0

@export_group("Training")
## Unit scenes this building can train (e.g. the Town Hall trains workers).
@export var trains: Array[PackedScene] = []
## The altar: revives fallen heroes of its team (stage Э4).
@export var revives_heroes: bool = false
## The item shop: items a hero standing nearby can buy.
@export var sells: Array[ItemData] = []

@export_group("Production")
## Resource produced by workers assigned here (producers only).
@export var produced_resource: ResourceType.Type = ResourceType.Type.FOOD
## Seconds of a worker's labour per produced unit; 0 = not a producer.
@export var production_interval: float = 0.0
@export var max_workers: int = 0
