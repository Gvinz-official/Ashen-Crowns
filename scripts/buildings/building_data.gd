class_name BuildingData
extends Resource
## Balance data for a building type. The full catalog (cost, build time)
## arrives in Milestone 3; Milestone 1 needs footprint and drop-off rules.

@export var display_name: String = "Building"
## Size in cells (odd sizes are centred on the placement cell).
@export var footprint: Vector2i = Vector2i(1, 1)
## Resource types workers may deliver here.
@export var accepted_resources: Array[ResourceType.Type] = []
