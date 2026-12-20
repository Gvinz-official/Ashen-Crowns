class_name BuildingData
extends Resource
## Balance data for a building type. Cost and build time arrive with the
## construction system in Milestone 3.

@export var display_name: String = "Building"
## Size in cells (odd sizes are centred on the placement cell; even sizes
## extend towards +x/+y from the cell up-left of centre).
@export var footprint: Vector2i = Vector2i(1, 1)
## When false the footprint is walkable (fields), except `blocked_cells`.
@export var blocks_movement: bool = true
## Cells (relative to the footprint origin) that block even when
## blocks_movement is false, e.g. the farm shed.
@export var blocked_cells: Array[Vector2i] = []

@export_group("Storage")
## Resource types workers may deliver here.
@export var accepted_resources: Array[ResourceType.Type] = []
## Storage added for every accepted resource type.
@export var storage_capacity: int = 0

@export_group("Population")
## Housing added to the population limit.
@export var population_capacity: int = 0

@export_group("Production")
## Resource produced by workers assigned here (producers only).
@export var produced_resource: ResourceType.Type = ResourceType.Type.FOOD
## Seconds of a worker's labour per produced unit; 0 = not a producer.
@export var production_interval: float = 0.0
@export var max_workers: int = 0
