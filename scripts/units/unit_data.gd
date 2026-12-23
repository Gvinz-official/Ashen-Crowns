class_name UnitData
extends Resource
## Balance data for a unit type. Values live in data/units/*.tres.

@export var display_name: String = "Unit"
## Command-card hotkey: a Latin letter, read by physical key (any layout).
@export var hotkey: String = ""

@export_group("Training")
## Resources spent when queued in a building (refunded on cancel).
@export var cost: Dictionary[ResourceType.Type, int] = {}
## Seconds to train in a building.
@export var train_time: float = 12.0
## Food (army limit) the unit occupies while alive.
@export var food_cost: int = 1

@export_group("Movement and work")
## Movement speed in world pixels per second.
@export var move_speed: float = 50.0
## How many resource units a worker carries per trip (0 = cannot gather).
@export var carry_capacity: int = 0
## Seconds of work per gathered resource unit.
@export var gather_interval: float = 1.0

@export_group("Combat")
@export var max_health: int = 50
## Damage per hit before the target's armour (0 = cannot attack).
@export var attack_damage: int = 0
## Reach in world pixels between unit positions (melee ~40).
@export var attack_range: float = 40.0
## Seconds between hits.
@export var attack_cooldown: float = 1.2
## Distance (world pixels) at which idle units notice enemies.
@export var sight_range: float = 140.0
## Flat reduction of each incoming hit (a hit always deals at least 1).
@export var armor: int = 0
## Gold for the team whose unit lands the killing blow (neutral creeps).
@export var bounty: int = 0
## Experience for heroes of the killer's team; 0 = 40% of max health.
@export var xp_reward: int = 0
## Short role for the HUD, e.g. "Пехота".
@export var role: String = ""
## Era the trainer's team must reach to train it (1 = from the start).
@export var required_era: int = 1
## Siege engines (the ram): never fight units, only batter buildings.
@export var buildings_only: bool = false
## Look of a ranged attack: "" (an ember bolt) or "arrow".
@export var projectile: String = ""
