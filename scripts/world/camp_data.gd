class_name CampData
extends Resource
## A camp of neutral creatures (data/creeps/*.tres): who lives there and how
## dangerous it is. Camps guard the expansion gold mines (stage Э3).

enum Difficulty { EASY = 1, MEDIUM = 2, HARD = 3, DEADLY = 4 }

const DIFFICULTY_NAMES := {1: "лёгкий", 2: "средний", 3: "опасный", 4: "смертельный"}
## Minimap marker colours, from green (easy) to red (deadly).
const DIFFICULTY_COLORS := {
	1: Color(0.45, 0.85, 0.35),
	2: Color(0.95, 0.85, 0.3),
	3: Color(0.95, 0.55, 0.2),
	4: Color(0.95, 0.25, 0.2),
}

@export var display_name: String = "Лагерь"
@export var units: Array[PackedScene] = []
@export var difficulty: Difficulty = Difficulty.EASY
## Creatures chase intruders up to this far from the camp (world pixels).
@export var leash_radius: float = 220.0
## Health regained per second while the camp is calm, as a share of max.
@export var regen_per_second: float = 0.08


func get_difficulty_name() -> String:
	return DIFFICULTY_NAMES.get(difficulty, "")


func get_color() -> Color:
	return DIFFICULTY_COLORS.get(difficulty, Color.WHITE)


## Total gold for clearing the camp.
func get_bounty() -> int:
	var total := 0
	for scene in units:
		total += Building.unit_data_of(scene).bounty
	return total
