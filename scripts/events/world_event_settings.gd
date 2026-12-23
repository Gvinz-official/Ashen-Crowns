class_name WorldEventSettings
extends Resource
## Timing and balance of world events (milestone 7.4), data/events/world_events.tres.

@export_group("Schedule")
## Game seconds before the first event.
@export var first_event_time: float = 180.0
## Pause between events: a random value in [interval_min, interval_max].
@export var interval_min: float = 150.0
@export var interval_max: float = 240.0
## Relative chance per event id (only events whose conditions hold compete).
@export var weights: Dictionary[StringName, float] = {}
## Earliest game time per event id.
@export var min_times: Dictionary[StringName, float] = {}
## Seconds before the same event may happen again.
@export var cooldowns: Dictionary[StringName, float] = {}

@export_group("Bandit raid")
## Seconds of warning before the raiders appear.
@export var raid_warning: float = 45.0
## Raiders: base + one more every raid_growth_minutes, at most raid_max.
@export var raid_base: int = 3
@export var raid_growth_minutes: float = 6.0
@export var raid_max: int = 8
## The raid ends (raiders scatter) after this many seconds.
@export var raid_duration: float = 240.0
## Cells from the player's Town Hall where raiders gather.
@export var raid_distance: int = 30

@export_group("Village request")
@export var village_time: float = 240.0
@export var village_reward: Dictionary[ResourceType.Type, int] = {}

@export_group("Awakened ruins")
@export var ruins_reward: Dictionary[ResourceType.Type, int] = {}

@export_group("Gold vein")
@export var vein_gold: int = 1500

@export_group("Ash storm")
@export var storm_warning: float = 30.0
@export var storm_duration: float = 60.0
## Movement change of units in the Ashen Lands during the storm (percent).
@export var storm_speed_pct: float = -35.0

@export_group("Choices")
## Seconds a question waits for the player (then it is declined).
@export var choice_time: float = 45.0
@export var refugees: int = 3
## Stone Alliance asks for wood; relation for helping or refusing.
@export var request_wood: int = 100
@export var request_help_relation: float = 12.0
@export var request_refuse_relation: float = -4.0
