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

var main: Node
var chapter: int = 0            # index into CHAPTERS; == size() when finished
var intro_shown: bool = false   # the current chapter's opening scene was shown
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
	_timer += delta
	if _timer < CHECK_INTERVAL:
		return
	_timer = 0.0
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
	return {"chapter": chapter, "intro_shown": intro_shown}


func restore(d: Dictionary) -> void:
	chapter = clampi(int(d.get("chapter", 0)), 0, CHAPTERS.size())
	intro_shown = bool(d.get("intro_shown", true))
	changed.emit()
