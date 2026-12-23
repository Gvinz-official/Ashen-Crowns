class_name Tutorial
extends Node
## «Обучение»: step-by-step tips for a new player (WC3-style), shown over
## the console. Each step waits for the player to do it in the real game
## (checked twice a second), so nothing is scripted or paused. The player
## can skip it at any time. On for menu games with GameSettings.tutorial.

signal changed

const CHECK_INTERVAL := 0.5
## [id, text]; {order} is replaced by the button that gives orders.
const STEPS := [
	[&"select_worker", "Выберите рабочего: щёлкните по нему ЛКМ. Рабочие в бордовых капюшонах стоят у ратуши."],
	[&"gold", "Отправьте рабочего за золотом: {order} по золотой шахте (или кнопка «Добывать», G, и клик по шахте)."],
	[&"wood", "Другого рабочего — на дерево: выберите его и {order} по дереву. Дерево и золото нужны для всего."],
	[&"build", "Постройте дом: выберите рабочего, нажмите B (строить), затем H (дом) и щёлкните по свободной земле. Дома дают еду — без неё не нанять новых жителей."],
	[&"train", "Обучите нового рабочего: выберите ратушу (щёлкните по ней) и нажмите кнопку найма на панели справа."],
	[&"box", "Выделите нескольких юнитов рамкой: зажмите ЛКМ на земле и потяните."],
	[&"group", "Запомните их как отряд: Ctrl+1. Теперь клавиша 1 выбирает отряд, а двойное нажатие показывает его."],
]
const DONE_TEXT := "Готово, Хранитель! Остальное — по ходу дела. Все клавиши — в окне «Управление» (F1)."

var main: Node
var step: int = 0          # index into STEPS; == size() when finished
var skipped: bool = false
var _timer: float = 0.0
var _start_sites: int = 0
var _start_workers: int = 0


func setup(p_main: Node) -> void:
	main = p_main
	_start_workers = _count_workers()


func is_active() -> bool:
	return not skipped and step < STEPS.size()


func get_step_text() -> String:
	if skipped:
		return ""
	if step >= STEPS.size():
		return DONE_TEXT
	var sel: SelectionController = main.get_node("SelectionController")
	return (STEPS[step][1] as String).replace("{order}", "ЛКМ" if sel.left_click_orders else "ПКМ")


func get_step_id() -> StringName:
	return STEPS[step][0] if step < STEPS.size() else &"done"


func skip() -> void:
	skipped = true
	changed.emit()


func _process(delta: float) -> void:
	if main == null or not is_active():
		return
	_timer += delta
	if _timer < CHECK_INTERVAL:
		return
	_timer = 0.0
	check()


## Advances past every step that is already done. Returns true if it moved.
func check() -> bool:
	var moved := false
	while is_active() and _is_done(get_step_id()):
		step += 1
		moved = true
	if moved:
		AudioManager.ui(&"research_done")
		changed.emit()
	return moved


func _is_done(id: StringName) -> bool:
	var sel: SelectionController = main.get_node("SelectionController")
	var world: WorldMap = main.get_node("World")
	match id:
		&"select_worker":
			return sel.get_selection().any(func(n: Node2D) -> bool: return n is Worker)
		&"gold":
			return _workers_gathering(ResourceType.Type.GOLD)
		&"wood":
			return _workers_gathering(ResourceType.Type.WOOD)
		&"build":
			for b in world.get_buildings():
				if b.team == Unit.PLAYER_TEAM and not b.is_constructed:
					return true
			return false
		&"train":
			for b in world.get_buildings():
				if b.team == Unit.PLAYER_TEAM and not b.queue.is_empty():
					return true
			return _count_workers() > _start_workers
		&"box":
			return sel.get_selected_units().size() >= 2
		&"group":
			return sel.has_group(1)
	return false


func _workers_gathering(type: ResourceType.Type) -> bool:
	for node in main.get_tree().get_nodes_in_group(&"workers"):
		var w := node as Worker
		if w and w.team == Unit.PLAYER_TEAM and w.is_gathering() and w.get_gather_type() == type:
			return true
	return false


func _count_workers() -> int:
	var n := 0
	for node in main.get_tree().get_nodes_in_group(&"workers"):
		if (node as Unit).team == Unit.PLAYER_TEAM:
			n += 1
	return n


func capture() -> Dictionary:
	return {"step": step, "skipped": skipped}


func restore(d: Dictionary) -> void:
	step = clampi(int(d.get("step", 0)), 0, STEPS.size())
	skipped = bool(d.get("skipped", false))
	changed.emit()
