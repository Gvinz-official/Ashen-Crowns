class_name Diplomacy
extends Node
## Relations between factions (GDD 13 / milestone 7.3).
##
## Every pair of teams has a stance: war, truce or alliance. Neutral creeps
## (Unit.NEUTRAL_TEAM) are at war with everyone, always. Each computer
## faction also keeps a relation to the player, -100..+100, moved by what
## the player does (gifts, kills, help against creeps, long peace, broken
## treaties). The faction's AIController reads the relation to accept or
## refuse proposals, to grow tired of peace and to declare war.
##
## Diplomacy only stores the state and applies the rules of the world's
## events; decisions live in the AI.

signal stance_changed(team: int, stance: Stance)
signal relation_changed(team: int, value: float)
## The AI proposes something to the player (&"truce" or &"alliance").
signal offer_changed(team: int)
signal notified(text: String)

enum Stance { WAR, TRUCE, ALLIANCE }

const STANCE_NAMES := ["Война", "Перемирие", "Союз"]
const STANCE_COLORS := [Color(0.95, 0.42, 0.32), Color(0.95, 0.82, 0.4), Color(0.5, 0.82, 1.0)]
## Relation words by upper bound.
const MOODS := [[-50.0, "ненависть"], [-20.0, "вражда"], [10.0, "холодные"], [40.0, "ровные"], [70.0, "дружеские"],
	[101.0, "братские"]]
const LOG_SIZE := 6
## Seconds an AI offer waits for the player's answer.
const OFFER_SECONDS := 60.0

var _stances: Dictionary = {}    # Vector2i(low team, high team) -> Stance
var _relations: Dictionary = {}  # AI team -> float (its view of the player)
var _since: Dictionary = {}      # AI team -> game seconds in the current stance
var _logs: Dictionary = {}       # AI team -> Array of [text, delta]
var _offers: Dictionary = {}     # AI team -> {"kind": StringName, "time": seconds left}
## AI team -> its AIController (untyped: the AI preloads building scenes,
## typing it here would make a load cycle through WorldMap).
var _factions: Dictionary = {}


## A computer faction joins the diplomacy with its starting stance and relation.
func register_faction(ai: Node) -> void:
	var profile: AIProfile = ai.get(&"profile")
	var team := profile.team
	_factions[team] = ai
	_relations[team] = profile.start_relation
	_stances[_key(Unit.PLAYER_TEAM, team)] = profile.start_stance
	_since[team] = 0.0
	_logs[team] = []


func get_factions() -> Array:
	return _factions.keys()


func get_faction(team: int) -> Node:
	return _factions.get(team)


static func _key(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))


func get_stance(a: int, b: int) -> Stance:
	return _stances.get(_key(a, b), Stance.WAR)


## Different teams that fight: creeps always, factions only at war.
func are_enemies(a: int, b: int) -> bool:
	if a == b:
		return false
	if a == Unit.NEUTRAL_TEAM or b == Unit.NEUTRAL_TEAM:
		return true
	return get_stance(a, b) == Stance.WAR


func are_allies(a: int, b: int) -> bool:
	return a == b or (a != Unit.NEUTRAL_TEAM and b != Unit.NEUTRAL_TEAM and get_stance(a, b) == Stance.ALLIANCE)


## Changes the stance between the player and `team`; units stop fighting
## or start at once (Soldier drops targets that are no longer enemies).
func set_stance(team: int, stance: Stance, message: String = "") -> void:
	if get_stance(Unit.PLAYER_TEAM, team) == stance:
		return
	_stances[_key(Unit.PLAYER_TEAM, team)] = stance
	_since[team] = 0.0
	_offers.erase(team)
	offer_changed.emit(team)
	if message != "":
		notified.emit(message)
	stance_changed.emit(team, stance)


func time_in_stance(team: int) -> float:
	return _since.get(team, 0.0)


func get_relation(team: int) -> float:
	return _relations.get(team, 0.0)


## Moves the relation of `team` by `delta`; the reason goes to the log
## (repeats of the same reason add up in one line).
func change_relation(team: int, delta: float, reason: String) -> void:
	if not _relations.has(team) or is_zero_approx(delta):
		return
	_relations[team] = clampf(_relations[team] + delta, -100.0, 100.0)
	var log: Array = _logs[team]
	if not log.is_empty() and log[0][0] == reason:
		log[0][1] += delta
	else:
		log.push_front([reason, delta])
		if log.size() > LOG_SIZE:
			log.pop_back()
	relation_changed.emit(team, _relations[team])


## Recent reasons, newest first: [[text, delta], ...].
func get_log(team: int) -> Array:
	return _logs.get(team, [])


static func mood(value: float) -> String:
	for m: Array in MOODS:
		if value < m[0]:
			return m[1]
	return MOODS[-1][1]


# --- Offers from the AI ----------------------------------------------------------------

func make_offer(team: int, kind: StringName, message: String) -> void:
	_offers[team] = {"kind": kind, "time": OFFER_SECONDS}
	notified.emit(message)
	offer_changed.emit(team)


func get_offer(team: int) -> StringName:
	return (_offers[team] as Dictionary)["kind"] if _offers.has(team) else &""


func clear_offer(team: int) -> void:
	if _offers.erase(team):
		offer_changed.emit(team)


# --- Events of the world -----------------------------------------------------------------

## `victim` was killed by a unit of `killer_team`.
func on_unit_killed(victim: Unit, killer_team: int) -> void:
	if killer_team != Unit.PLAYER_TEAM:
		return
	if _factions.has(victim.team):
		var p: AIProfile = (_factions[victim.team] as Node).get(&"profile")
		if victim is Hero:
			change_relation(victim.team, -p.hero_kill_penalty, "Вы убили их героя")
		else:
			change_relation(victim.team, -p.kill_penalty, "Вы убиваете их бойцов")
	elif victim.team == Unit.NEUTRAL_TEAM:
		# Creeps killed near a faction's town count as help.
		for team: int in _factions:
			var ai: Node = _factions[team]
			var hall: Node2D = ai.get(&"hall")
			var profile: AIProfile = ai.get(&"profile")
			if is_instance_valid(hall) and victim.global_position.distance_to(hall.global_position) \
					<= profile.defense_radius * 32.0 * 1.5:
				change_relation(team, profile.help_bonus, "Помощь против монстров у их города")


func _process(delta: float) -> void:
	for team: int in _since:
		_since[team] += delta
	for team: int in _offers.keys():
		_offers[team]["time"] -= delta
		if _offers[team]["time"] <= 0.0:
			_offers.erase(team)
			offer_changed.emit(team)
