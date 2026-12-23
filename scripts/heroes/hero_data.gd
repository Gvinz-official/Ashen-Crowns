class_name HeroData
extends UnitData
## A hero type (stage Э4): base stats come from UnitData (level 1), plus
## growth per level, mana and four abilities (the last one is the ultimate).
## Data in data/heroes/*.tres.

## One of these is picked as the hero's own name, e.g. "Эдрик Пеплорук".
@export var proper_names: Array[String] = []
## Hero's main trait for the HUD, e.g. "Сила".
@export var attribute: String = ""

@export_group("Growth per level")
@export var health_per_level: int = 0
@export var damage_per_level: float = 0.0
@export var armor_per_level: float = 0.0
@export var mana_per_level: int = 0

## Health restored per second, always (heroes heal slowly on their own).
@export var health_regen: float = 0.5

@export_group("Mana")
@export var max_mana: int = 100
## Mana restored per second.
@export var mana_regen: float = 0.5

@export_group("Abilities")
## Three basic abilities and the ultimate, in card order.
@export var abilities: Array[AbilityData] = []

@export_group("Revival")
## Revival at the altar: cost = hire gold * (base + per level * level).
@export var revive_cost_base: float = 0.4
@export var revive_cost_per_level: float = 0.1
## Seconds = base + per level * level.
@export var revive_time_base: float = 12.0
@export var revive_time_per_level: float = 3.0
