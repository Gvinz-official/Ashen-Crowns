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

@export_group("Heroes")
## Hero types hired at the altar, in order (stage Э4).
@export var hero_scenes: Array[PackedScene] = []
## Game seconds after which hero i may be hired (missing entries: at once).
@export var hero_hire_times: Array[float] = []
## A hero below this share of health walks home; it fights again above
## hero_return_ratio.
@export var hero_retreat_ratio: float = 0.3
@export var hero_return_ratio: float = 0.8

@export_group("Creeping")
## Game seconds before the hero first leads a party against a creep camp.
@export var creep_start_time: float = 240.0
## Soldiers that go with the hero (besides the hero).
@export var creep_party_size: int = 4
## Hardest camp the party attacks (CampData.Difficulty).
@export var max_creep_difficulty: int = 2
## Camps farther than this (cells) from the Town Hall are left alone.
@export var creep_radius: int = 46
## Camps this close (cells) to the enemy Town Hall are left alone: a party
## there would look like an attack.
@export var creep_keep_away: int = 18

@export_group("Thinking")
## Seconds between decisions (the AI never thinks every frame).
@export var tick_interval: float = 1.0
