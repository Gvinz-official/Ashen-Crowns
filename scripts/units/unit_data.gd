class_name UnitData
extends Resource
## Balance data for a unit type. Values live in data/units/*.tres.

@export var display_name: String = "Unit"
## Movement speed in world pixels per second.
@export var move_speed: float = 50.0
## How many resource units a worker carries per trip (0 = cannot gather).
@export var carry_capacity: int = 0
## Seconds of work per gathered resource unit.
@export var gather_interval: float = 1.0
