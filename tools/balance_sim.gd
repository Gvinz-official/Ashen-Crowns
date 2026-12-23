extends SceneTree
## Balance tool: unit efficiency from the data, then AI-vs-AI matches.
##   godot --headless --path . --script res://tools/balance_sim.gd -- [runs=3] [minutes=24] [out.md]
## The player is allied with both rivals and stays at home, so the Stone
## Alliance and the Ashen Order fight each other. Each run is fast-forwarded
## and sampled every game minute: workers, army, waves, kills, losses, and
## when (if) a town hall fell. Writes a Markdown report (stdout too).

const UNITS := ["worker", "swordsman", "acolyte", "fire_priest", "bandit", "ash_wolf", "tusked_boar", "stone_warden"]
const TIME_SCALE := 8.0

var _lines: PackedStringArray = []
var _kills: Dictionary = {}    # team -> kills
var _losses: Dictionary = {}   # team -> units lost


func _initialize() -> void:
	_run.call_deferred()


func _say(s: String) -> void:
	print(s)
	_lines.append(s)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var runs := int(args[0]) if args.size() > 0 else 3
	var minutes := float(args[1]) if args.size() > 1 else 24.0
	var out: String = args[2] if args.size() > 2 else ""
	_say("# Баланс: эффективность юнитов и партии ИИ против ИИ")
	_say("")
	_unit_table()
	_say("")
	_say("## Партии: Каменный союз против Пепельного ордена (%d × %d мин)" % [runs, int(minutes)])
	_say("")
	_say("| Партия | Минута | Союз: раб. / армия / еда / з / д | Орден: раб. / армия / еда / з / д | Волны С/О | Убийства С/О | Потери С/О | Итог |")
	_say("|---|---|---|---|---|---|---|---|")
	for r in runs:
		await _match(r + 1, minutes)
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string("\n".join(_lines) + "\n")
		f.close()
		print("written ", out)
	quit()


func _unit_table() -> void:
	_say("## Юниты (из data/units/*.tres)")
	_say("")
	_say("| Юнит | Цена (з/д) | Еда | Время | Здоровье | Броня | Урон | Перезарядка | Урон/с | Дальность | Скорость | Цена за урон/с | Цена за 100 здоровья |")
	_say("|---|---|---|---|---|---|---|---|---|---|---|---|---|")
	for name: String in UNITS:
		var d: UnitData = load("res://data/units/%s.tres" % name)
		var g: int = d.cost.get(ResourceType.Type.GOLD, 0)
		var w: int = d.cost.get(ResourceType.Type.WOOD, 0)
		var dps := d.attack_damage / maxf(d.attack_cooldown, 0.01)
		var price := g + w
		_say("| %s | %d / %d | %d | %.0f с | %d | %d | %d | %.2f с | %.1f | %.0f | %.0f | %s | %s |" % [
			d.display_name, g, w, d.food_cost, d.train_time, d.max_health, d.armor, d.attack_damage, d.attack_cooldown,
			dps, d.attack_range, d.move_speed,
			("%.1f" % (price / dps)) if price > 0 and dps > 0 else "—",
			("%.1f" % (price * 100.0 / d.max_health)) if price > 0 else "—"])


func _match(index: int, minutes: float) -> void:
	_kills = {2: 0, 3: 0}
	_losses = {2: 0, 3: 0}
	paused = false
	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	main.spawn_events = false
	root.add_child(main)
	await process_frame
	await process_frame
	var world: WorldMap = main.get_node("World")
	var stone: AIController = main.rivals[0]
	var ashen: AIController = main.rivals[1]
	# no «peaceful victory» for the idle player: the match must go on
	main.match_rules.process_mode = Node.PROCESS_MODE_DISABLED
	for c in main.match_rules.game_over.get_connections():
		main.match_rules.game_over.disconnect(c["callable"])
	main.diplomacy.set_stance(stone.profile.team, Diplomacy.Stance.ALLIANCE)
	main.diplomacy.set_stance(ashen.profile.team, Diplomacy.Stance.ALLIANCE)
	world.unit_died.connect(_on_unit_died)
	Engine.time_scale = TIME_SCALE
	var result := "оба стоят"
	for m in range(1, int(minutes) + 1):
		await create_timer(60.0, true, false, false).timeout
		var fallen := ""
		if not is_instance_valid(stone.hall) or stone.hall.is_destroyed:
			fallen = "пала ратуша Каменного союза (%d мин)" % m
		elif not is_instance_valid(ashen.hall) or ashen.hall.is_destroyed:
			fallen = "пал храм Пепельного ордена (%d мин)" % m
		if paused:
			push_warning("minute %d: the tree is paused (%s)" % [m, main.get_node("HUD").get("_end_panel")])
		if m % 4 == 0 or fallen != "":
			_say("| %d | %d | %s | %s | %d / %d | %d / %d | %d / %d | %s |" % [index, m, _side(world, stone), _side(world, ashen),
				stone.waves_sent, ashen.waves_sent, _kills[2], _kills[3], _losses[2], _losses[3], fallen if fallen != "" else "—"])
		if fallen != "":
			result = fallen
			break
	Engine.time_scale = 1.0
	_say("| %d | итог | | | | | | **%s** |" % [index, result])
	paused = false
	main.free()
	await process_frame
	await process_frame


func _side(world: WorldMap, ai: AIController) -> String:
	var t := ai.profile.team
	return "%d / %d / %d из %d / %d / %d" % [ai.get_units(Worker).size(), ai.get_army().size(), world.get_food_used(t),
		world.get_population_capacity(t), ai.ledger.get_amount(ResourceType.Type.GOLD), ai.ledger.get_amount(ResourceType.Type.WOOD)]


func _on_unit_died(unit: Unit, killer: Unit) -> void:
	if _losses.has(unit.team):
		_losses[unit.team] += 1
	if killer != null and is_instance_valid(killer) and _kills.has(killer.team):
		_kills[killer.team] += 1
