class_name AIProfile
extends Resource
## Behaviour and balance of a computer-controlled faction (data/ai/*.tres).

@export var faction_name: String = "Faction"
## Team id (0 is the player, 1 the bandits).
@export var team: int = 2

@export_group("Start")
@export var starting_resources: Dictionary[ResourceType.Type, int] = {}
@export var starting_workers: int = 3
@export var starting_soldiers: int = 2
## Radius (cells) of the clearing made around the starting Town Hall.
@export var base_clearing_radius: int = 6
## Gold in the mine placed next to the starting Town Hall.
@export var home_mine_gold: int = 9000

@export_group("Economy")
@export var target_workers: int = 8
## Relative share of gatherers per resource (gold, wood).
@export var gather_weights: Dictionary[ResourceType.Type, int] = {}
## How far (cells) from the Town Hall workers look for resources.
@export var gather_radius: int = 26
## Buildings to raise, in order (each entry is built once).
@export var build_order: Array[PackedScene] = []
@export var builders_per_site: int = 2

@export_group("Army")
@export var max_army: int = 8
@export var train_queue_size: int = 2
## Enemy units this close (cells) to the Town Hall trigger the defence.
@export var defense_radius: int = 12

@export_group("Attacks")
## Game seconds before the first attack may start.
@export var first_attack_time: float = 420.0
## Game seconds between attack waves.
@export var attack_cooldown: float = 240.0
## Soldiers sent per wave (limited attacks: never more).
@export var attack_army_size: int = 4
## The wave retreats when this share of it is left.
@export var retreat_ratio: float = 0.5

@export_group("Thinking")
## Seconds between decisions (the AI never thinks every frame).
@export var tick_interval: float = 1.0
