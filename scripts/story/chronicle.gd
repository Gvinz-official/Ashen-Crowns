class_name Chronicle
extends Node
## «Хроника пепельных корон» — the optional story (docs/STORY.md).
##
## Six chapters laid over a normal match: each opens with a short scene of
## lines (narrator, heroes, voices of the world), shows its goals in the HUD,
## and closes with a line and a small reward when the goals hold. Goals are
## read from systems that already exist (buildings, units, heroes, points of
## interest, rival town halls), checked once a second; the chronicle never
## spawns enemies or changes rules. Scenes do not pause the game.

signal scene_requested(title: String, lines: Array)
signal changed
signal notified(text: String)

const CHECK_INTERVAL := 1.0
## Speaker -> portrait (assets/ui/portraits, tools/art/generate_portraits_art.py).
const PORTRAITS := {
	"Летописец": "chronicler",
	"Пепельный рыцарь": "ash_knight",
	"Провидица Зари": "dawn_seer",
	"Пепельный пророк": "ashen_prophet",
	"Староста Тихого Брода": "village_elder",
}


static func portrait_of(speaker: String) -> Texture2D:
	var path := "res://assets/ui/portraits/%s.png" % PORTRAITS.get(speaker, "chronicler")
	return load(path) as Texture2D if ResourceLoader.exists(path) else null
const G := ResourceType.Type.GOLD
const W := ResourceType.Type.WOOD

## Goal kinds: workers, building (data file), soldiers (unit data file),
## hero, poi (id), rival_hall (faction name, falls back to any rival).
const CHAPTERS := [
	{
		"title": "Глава I. Новый очаг",
		"intro": [
			["Летописец", "Двадцать лет назад, в Ночь пепла, Высокая корона Астериона сгорела на алтаре столицы. Пять корон замолчали, королевство Эстерваль рассыпалось, как зола."],
			["Летописец", "Последние поселенцы ушли в Зеленолесье. Их ведёт Хранитель — тот, кто должен заново разжечь очаг королевства. Это вы."],
			["Летописец", "Сначала — люди и кров. Королевство начинается не с меча, а с дыма над крышами."],
		],
		"goals": [["workers", 8, "Рабочие"], ["building", "house", 2, "Дома"]],
		"reward": {W: 100},
		"outro": ["Летописец", "Над Зеленолесьем снова поднимается дым очагов. Но дым видно издалека — и не только друзьям."],
	},
	{
		"title": "Глава II. Мечи Эстерваля",
		"intro": [
			["Летописец", "В лесах шныряют разбойники, а с гор на новый очаг косятся кланы Каменного союза: в Ночь пепла стража короля не уберегла корону, и горцы этого не простили."],
			["Летописец", "Эстервалю нужна стража. Поставьте казармы и соберите первый отряд."],
		],
		"goals": [["building", "barracks", 1, "Казармы"], ["soldiers", "swordsman", 4, "Мечники"]],
		"reward": {G: 150},
		"outro": ["Летописец", "Бордовые накидки снова на плечах. Королевство помнит своих защитников."],
	},
	{
		"title": "Глава III. Алтарь королей",
		"intro": [
			["Летописец", "Короли Эстерваля не правили пятью землями — они хранили мир между ними на Алтаре королей. Без алтаря нет и королевства."],
			["Летописец", "Говорят, тот, кто поднимет алтарь, услышит пепел короны. Поднимите его и призовите героя."],
		],
		"goals": [["building", "altar", 1, "Алтарь королей"], ["hero", 1, "Герой"]],
		"reward": {G: 100, W: 100},
		"outro": ["Пепельный рыцарь", "Корона… Её пепел висит над алтарём, как в ту ночь. Я вынес её из огня — и не уберёг. Второй раз не подведу."],
	},
	{
		"title": "Глава IV. Голос Тихого Брода",
		"intro": [
			["Провидица Зари", "Мне снятся пять корон: четыре молчат, а пятая — пепельная — шепчет. Её шёпот слышен на равнинах."],
			["Летописец", "На Золотых равнинах стоит деревня Тихий Брод. Её жители видят всё, что идёт по торговым дорогам. Найдите её."],
		],
		"goals": [["poi", "plains_village", "Найти деревню Тихий Брод"]],
		"reward": {G: 150},
		"outro": ["Староста Тихого Брода", "Люди в серых рясах скупают по деревням обломки старого света — бирюзовые камни из руин. Платят пеплом и обещаниями. Говорят, их пророк собирает корону."],
	},
	{
		"title": "Глава V. Шёпот руин",
		"intro": [
			["Провидица Зари", "Обломки старого света — это эфир. Из него древние выковали короны. Если Пепельный орден собирает его, значит, он хочет не править пеплом, а перековать корону."],
			["Летописец", "Древние руины лежат в Пепельных землях, на краю владений ордена. Найдите их раньше, чем пророк вынесет оттуда последнее."],
		],
		"goals": [["poi", "ancient_ruins", "Найти Древние руины"]],
		"reward": {G: 200},
		"outro": ["Провидица Зари", "Здесь эфир ещё дышит. Корону нельзя переплавить — её можно только собрать. Пророк этого не знает. Или знает — и потому торопится."],
	},
	{
		"title": "Глава VI. Корона из пепла",
		"intro": [
			["Пепельный пророк", "Хранитель… Ты поднял алтарь, и пепел короны отозвался. Благодарю. Теперь он придёт ко мне — в огонь, где ему и место."],
			["Пепельный рыцарь", "В ту ночь я не успел. Сегодня успею. Их храм — сердце ордена. Разрушьте ратушу Пепельного ордена."],
		],
		"goals": [["rival_hall", "Пепельный орден", "Разрушить ратушу Пепельного ордена"]],
		"reward": {},
		"outro": ["Летописец", "Пепельный орден рассеян. Пепел Высокой короны больше не шепчет о пламени — над алтарём Эстерваля он светлеет, как утреннее небо. Пять корон ещё молчат, но Хранитель уже знает, где их искать. Хроника продолжается."],
	},
]

## Story events (story pass): chapter V — fanatics of the Order ambush the
## first party that nears the Ancient Ruins; chapter VI — the Prophet
## gathers his army: the Order declares war, gets supplies and marches soon.
const AMBUSH_CHAPTER := 4
const AMBUSH_RADIUS := 9
const AMBUSH_TEAM := 1   # hostile to everyone, like the bandits
const ACOLYTE_SCENE := preload("res://scenes/units/acolyte.tscn")
const PRIEST_SCENE := preload("res://scenes/units/fire_priest.tscn")
const FINALE_CHAPTER := 5
const FINALE_SUPPLIES := {G: 400, W: 300}
## The Order's next wave comes at most this many seconds after the finale starts.
const FINALE_ATTACK_DELAY := 90.0

var main: Node
var chapter: int = 0            # index into CHAPTERS; == size() when finished
var intro_shown: bool = false   # the current chapter's opening scene was shown
var ambush_done: bool = false
var finale_started: bool = false
var _timer: float = 0.0


func setup(p_main: Node) -> void:
	main = p_main


func is_finished() -> bool:
	return chapter >= CHAPTERS.size()


func get_title() -> String:
	return "Хроника завершена" if is_finished() else CHAPTERS[chapter]["title"]


func get_intro() -> Array:
	return [] if is_finished() else CHAPTERS[chapter]["intro"]


## [[text, done], ...] of the current chapter, with progress like «Мечники: 2 / 4».
func get_goals() -> Array:
	if is_finished():
		return []
	var out: Array = []
	for g: Array in CHAPTERS[chapter]["goals"]:
		out.append(_describe(g))
	return out


func _process(delta: float) -> void:
	if main == null or is_finished():
		return
	if not intro_shown:
		intro_shown = true
		scene_requested.emit(get_title(), get_intro())
		changed.emit()
		if chapter == FINALE_CHAPTER:
			start_finale()
	_timer += delta
	if _timer < CHECK_INTERVAL:
		return
	_timer = 0.0
	if chapter == AMBUSH_CHAPTER and not ambush_done:
		_check_ambush()
	check()


## Completes the chapter if every goal holds. Returns true when it did.
func check() -> bool:
	if is_finished():
		return false
	for g in get_goals():
		if not g[1]:
			changed.emit()
			return false
	var ch: Dictionary = CHAPTERS[chapter]
	var ledger: ResourceLedger = main.get_node("ResourceLedger")
	var reward: Dictionary = ch["reward"]
	for type: int in reward:
		ledger.add(type, reward[type])
	var title: String = ch["title"]
	notified.emit("%s — выполнено%s" % [title, "" if reward.is_empty() else ": " + _format_reward(reward)])
	scene_requested.emit(title, [ch["outro"]])
	chapter += 1
	intro_shown = false
	changed.emit()
	return true


# --- story events -------------------------------------------------------------------

func _check_ambush() -> void:
	if ambush_done:
		return
	var world: WorldMap = main.get_node("World")
	var ruins := world.get_poi(&"ancient_ruins")
	if ruins == null:
		return
	var near: Unit = null
	for node in main.get_tree().get_nodes_in_group(&"player_units"):
		var u := node as Unit
		if u and not u.is_dead and Vector2(u.get_cell() - ruins.cell).length() <= AMBUSH_RADIUS:
			near = u
			break
	if near != null:
		spawn_ambush(near)


## Fanatics of the Order rise from the ash around the ruins and attack `target`.
func spawn_ambush(target: Unit) -> Array:
	ambush_done = true
	var world: WorldMap = main.get_node("World")
	var ruins := world.get_poi(&"ancient_ruins")
	var out: Array = []
	var scenes := [ACOLYTE_SCENE, ACOLYTE_SCENE, ACOLYTE_SCENE, PRIEST_SCENE]
	var cells := world.nav.walkable_cells_around(world.nav.nearest_walkable(ruins.cell + Vector2i(3, 3), 4), scenes.size())
	for i in mini(scenes.size(), cells.size()):
		var u := world.spawn_unit(scenes[i], cells[i], AMBUSH_TEAM)
		SpellFx.dust(world.get_fx_layer(), u.global_position, 12.0)
		if u is Soldier and is_instance_valid(target):
			(u as Soldier).command_attack_move(target.global_position)
		out.append(u)
	AudioManager.ui(&"horn")
	notified.emit("Засада! Фанатики Пепельного ордена поднимаются из пепла у Древних руин")
	scene_requested.emit(CHAPTERS[AMBUSH_CHAPTER]["title"],
		[["Пепельный пророк", "Руины — мои, Хранитель. Как и всё, что в них осталось. Мои верные встретят тебя."]])
	return out


## The Prophet gathers his army: war, supplies and an early wave.
func start_finale() -> void:
	if finale_started:
		return
	finale_started = true
	var ashen: Node = null
	for r in main.rivals:
		if _is_faction(r, "Пепельный орден"):
			ashen = r
	if ashen == null:
		return
	if main.diplomacy and main.diplomacy.get_stance(Unit.PLAYER_TEAM, ashen.profile.team) != Diplomacy.Stance.WAR:
		main.diplomacy.set_stance(ashen.profile.team, Diplomacy.Stance.WAR,
			"Пепельный пророк разрывает все договоры: Пепельный орден идёт войной")
	for type: int in FINALE_SUPPLIES:
		ashen.ledger.add(type, FINALE_SUPPLIES[type])
	ashen.next_attack_time = minf(ashen.next_attack_time, ashen.elapsed + FINALE_ATTACK_DELAY)
	notified.emit("Пепельный пророк собирает армию — Пепельный орден скоро выступит")


# --- goals -----------------------------------------------------------------------

func _describe(g: Array) -> Array:
	var world: WorldMap = main.get_node("World")
	match g[0]:
		"workers":
			var n := _count_units("workers", "")
			return ["%s: %d / %d" % [g[2], mini(n, g[1]), g[1]], n >= g[1]]
		"building":
			var n := 0
			for b in world.get_buildings():
				if b.team == Unit.PLAYER_TEAM and b.is_constructed and not b.is_destroyed \
						and b.data.resource_path.get_file().get_basename() == g[1]:
					n += 1
			return ["%s: %d / %d" % [g[3], mini(n, g[2]), g[2]], n >= g[2]]
		"soldiers":
			var n := _count_units("soldiers", g[1])
			return ["%s: %d / %d" % [g[3], mini(n, g[2]), g[2]], n >= g[2]]
		"hero":
			var n := world.get_heroes(Unit.PLAYER_TEAM, true).size()
			return ["%s: %d / %d" % [g[2], mini(n, g[1]), g[1]], n >= g[1]]
		"poi":
			var poi := world.get_poi(StringName(g[1]))
			return [g[2], poi != null and poi.is_discovered]
		"rival_hall":
			var target := _rival_hall(g[1])
			var label: String = g[2] if target == null or _is_faction(target, g[1]) else "Разрушить ратушу соперника"
			return [label, target == null or target.hall == null or not is_instance_valid(target.hall) or target.hall.is_destroyed]
	return ["?", false]


## Living player units: "workers", or "soldiers" of the unit data file `data_name`.
func _count_units(kind: String, data_name: String) -> int:
	var n := 0
	for node in main.get_tree().get_nodes_in_group(&"player_units"):
		var u := node as Unit
		if u == null or u.is_dead or u.team != Unit.PLAYER_TEAM:
			continue
		if kind == "workers" and u is Worker:
			n += 1
		elif kind == "soldiers" and not (u is Hero) and u.data != null \
				and u.data.resource_path.get_file().get_basename() == data_name:
			n += 1
	return n


## The rival of `faction` (or, if it is not in the match, the first rival).
func _rival_hall(faction: String) -> Node:
	var rivals: Array = main.rivals
	for r in rivals:
		if _is_faction(r, faction):
			return r
	return rivals[0] if not rivals.is_empty() else null


static func _is_faction(rival: Node, faction: String) -> bool:
	return rival.profile != null and rival.profile.faction_name == faction


static func _format_reward(reward: Dictionary) -> String:
	var parts: PackedStringArray = []
	for type: int in reward:
		parts.append("+%d %s" % [reward[type], ResourceType.GENITIVE_NAMES[type]])
	return ", ".join(parts)


# --- save ------------------------------------------------------------------------

func capture() -> Dictionary:
	return {"chapter": chapter, "intro_shown": intro_shown, "ambush": ambush_done, "finale": finale_started}


func restore(d: Dictionary) -> void:
	chapter = clampi(int(d.get("chapter", 0)), 0, CHAPTERS.size())
	intro_shown = bool(d.get("intro_shown", true))
	ambush_done = bool(d.get("ambush", false))
	finale_started = bool(d.get("finale", false))
	changed.emit()
