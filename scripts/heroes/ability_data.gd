class_name AbilityData
extends Resource
## A hero ability (stage Э4). Values per level live in arrays: index 0 is
## level 1. Data in data/heroes/abilities/*.tres.

## How the ability is aimed.
enum Target {
	ENEMY,     ## click an enemy unit
	ALLY,      ## click an own unit (the hero included)
	POINT,     ## click the ground
	INSTANT,   ## no target: cast at once around the hero
	AURA,      ## passive, always on
}
## What it does (the code in Hero.cast_* reads the values below).
enum Effect {
	STRIKE_STUN,   ## damage `amount` and stun for `duration`
	BOLT,          ## damage `amount` at range
	HEAL,          ## restore `amount` health
	BATTLE_CRY,    ## allies in `radius`: +`amount`% damage for `duration`
	LAST_STAND,    ## the hero: -`amount`% damage taken, +`amount`% damage for `duration`
	STARFALL,      ## `waves` waves of `amount` damage in `radius` at a point
	ARMOR_AURA,    ## allies in `radius`: +`amount` armour
	REGEN_AURA,    ## allies in `radius`: +`amount` health per second
}

@export var display_name: String = "Ability"
## {amount}, {duration}, {mana} are replaced by "60/110/160"-style lists.
@export_multiline var description: String = ""
## Command-card hotkey: a Latin letter, read by physical key (any layout).
@export var hotkey: String = ""
@export var icon: Texture2D
@export var target: Target = Target.ENEMY
@export var effect: Effect = Effect.BOLT
## Learned at hero level 6, one level only.
@export var ultimate: bool = false

@export_group("Per level")
@export var amount: Array[float] = [0.0]
@export var duration: Array[float] = [0.0]
@export var mana_cost: Array[int] = [0]

@export_group("Shared")
@export var cooldown: float = 10.0
## World pixels from the hero to the target (0 = melee reach).
@export var cast_range: float = 0.0
@export var radius: float = 0.0
## STARFALL: number of waves, one every `wave_interval` seconds.
@export var waves: int = 1
@export var wave_interval: float = 1.0
@export var color: Color = Color(1.0, 0.8, 0.4)


func max_level() -> int:
	return amount.size()


func is_passive() -> bool:
	return target == Target.AURA


## Hero level needed to learn ability level `level` (1-based): 1/3/5 for
## basic abilities, 6 for the ultimate.
func required_hero_level(level: int) -> int:
	return Hero.ULTIMATE_LEVEL if ultimate else 2 * level - 1


func get_amount(level: int) -> float:
	return amount[clampi(level, 1, amount.size()) - 1]


func get_duration(level: int) -> float:
	return duration[clampi(level, 1, duration.size()) - 1] if not duration.is_empty() else 0.0


func get_mana_cost(level: int) -> int:
	return mana_cost[clampi(level, 1, mana_cost.size()) - 1] if not mana_cost.is_empty() else 0


## Description with per-level numbers; `level` (> 0) is highlighted with [ ].
func describe(level: int = 0) -> String:
	return description.format({
		"amount": _list(amount, level), "duration": _list(duration, level),
		"mana": _list(mana_cost, level), "radius": str(roundi(radius)),
		"waves": str(waves), "cooldown": str(roundi(cooldown)),
	})


static func _list(values: Array, level: int) -> String:
	var parts: PackedStringArray = []
	for i in values.size():
		var v: float = values[i]
		var s := str(roundi(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v
		parts.append("[%s]" % s if i == level - 1 and values.size() > 1 else s)
	return "/".join(parts)
