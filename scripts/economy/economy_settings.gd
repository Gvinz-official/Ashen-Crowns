class_name EconomySettings
extends Resource
## Settlement-wide balance values (data/balance/economy.tres).

@export_group("Start")
@export var starting_wood: int = 0
@export var starting_stone: int = 0
@export var starting_food: int = 50
@export var starting_workers: int = 3
@export var starting_soldiers: int = 4

@export_group("Food")
## Food eaten per inhabitant per minute of game time.
@export var food_per_person_per_minute: float = 3.0

@export_group("Growth")
## false (default): new inhabitants are trained in the Town Hall.
## true: the Town Hall also raises inhabitants by itself over time.
@export var auto_growth: bool = false
## Seconds the Town Hall needs to raise a new inhabitant.
@export var growth_interval: float = 25.0
## Food spent when a new inhabitant appears.
@export var growth_food_cost: int = 20
