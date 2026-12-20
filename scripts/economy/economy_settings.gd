class_name EconomySettings
extends Resource
## Settlement-wide balance values (data/balance/economy.tres).

@export_group("Start")
@export var starting_gold: int = 400
@export var starting_wood: int = 150
@export var starting_workers: int = 3
@export var starting_soldiers: int = 4

@export_group("Food (army limit)")
## Hard ceiling of food any team can provide.
@export var max_food: int = 100

@export_group("Upkeep")
## Food used above this -> low upkeep.
@export var low_upkeep_from: int = 41
## Food used above this -> high upkeep.
@export var high_upkeep_from: int = 71
## Share of mined gold that reaches storage under low / high upkeep.
@export var low_upkeep_factor: float = 0.7
@export var high_upkeep_factor: float = 0.4
