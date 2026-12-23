class_name AIProfile
extends Resource
## Behaviour and balance of a computer-controlled faction (data/ai/*.tres).

@export var faction_name: String = "Faction"
## Team id (0 is the player, 1 the bandits).
@export var team: int = 2

## The data file this profile was tuned from (difficulty copies have no path).
var source_path: String = ""

@export_group("Faction")
## The faction's own Town Hall, worker and army (trained in this order).
@export var hall_scene: PackedScene
@export var worker_scene: PackedScene
@export var army_scenes: Array[PackedScene] = []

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

@export_group("Diplomacy")
## Stance with the player at the start (Diplomacy.Stance: 0 war, 1 truce, 2 alliance).
@export var start_stance: int = 0
## The faction's view of the player, -100..+100.
@export var start_relation: float = -25.0
## In a truce: a warning below warn_relation, war below war_relation.
@export var warn_relation: float = -20.0
@export var war_relation: float = -30.0
## A truce is accepted from this relation (or offered by the faction
## itself after a broken wave, see truce_offer_relation).
@export var truce_relation: float = -10.0
## Alliance: needs this relation and a truce of at least alliance_min_truce s.
@export var alliance_relation: float = 60.0
@export var alliance_min_truce: float = 180.0
## Below this the faction leaves the alliance (back to a truce).
@export var break_alliance_relation: float = 30.0
## Relation per minute of truce or alliance.
@export var peace_per_minute: float = 1.0
## Ambition: with an army greed_ratio times the player's and the relation
## below greed_relation, it drops greed_per_minute.
@export var greed_ratio: float = 1.5
@export var greed_relation: float = 20.0
@export var greed_per_minute: float = 2.0
## Gifts: relation per 10 resources, at most gift_max per gift, one gift
## every gift_cooldown seconds.
@export var gift_per_ten: float = 1.0
@export var gift_max: float = 15.0
@export var gift_cooldown: float = 30.0
@export var kill_penalty: float = 2.0
@export var hero_kill_penalty: float = 10.0
## Creeps the player kills near the faction's town.
@export var help_bonus: float = 2.0
## The player breaks a truce (war) or an alliance.
@export var betrayal_penalty: float = 30.0
## After war is declared, no attack for this many seconds.
@export var war_grace: float = 90.0
## A refused proposal cannot be repeated for this long.
@export var proposal_cooldown: float = 60.0
## After its attack wave is broken the faction offers a truce from this relation.
@export var truce_offer_relation: float = -20.0

@export_group("Thinking")
## Seconds between decisions (the AI never thinks every frame).
@export var tick_interval: float = 1.0
