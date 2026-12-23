extends SceneTree
## The item shop: the Merchant's Stall in the build list, buying for a hero
## standing nearby, six inventory slots, passive items that change stats,
## consumables used from the panel (health, mana, the return scroll),
## errors explained, items kept through death.
##   godot --headless --path . --script res://tests/test_shop.gd

const G := ResourceType.Type.GOLD
const SHOP_SCENE := preload("res://scenes/buildings/merchant_stall.tscn")
const KNIGHT_SCENE := preload("res://scenes/heroes/ash_knight.tscn")
const SWORD := preload("res://data/items/sword_steel.tres")
const SHIELD := preload("res://data/items/shield_guard.tres")
const AMULET := preload("res://data/items/amulet_life.tres")
const RING := preload("res://data/items/ring_clarity.tres")
const HEAL := preload("res://data/items/potion_health.tres")
const MANA := preload("res://data/items/potion_mana.tres")
const SCROLL := preload("res://data/items/scroll_home.tres")

var _failures: int = 0
var _main: Node
var _world: WorldMap
var _ledger: ResourceLedger
var _hud: HUD
var _selection: SelectionController
var _card: CommandCard


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("  PASS  " if condition else "  FAIL  ") + label)
	if not condition:
		_failures += 1


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.pressed = true
	root.push_input(ev)
	var up := ev.duplicate() as InputEventKey
	up.pressed = false
	root.push_input(up)


func _select(node: Node2D) -> void:
	_selection.select(node)
	await process_frame
	await process_frame


func _spot(data: BuildingData, near: Vector2i) -> Vector2i:
	for r in range(3, 16):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := near + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == r and _world.can_place(data, c):
					return c
	return Vector2i(-1, -1)


func _move_to(hero: Hero, cell: Vector2i) -> void:
	hero.command_stop()
	hero._cell = cell
	hero.global_position = _world.cell_to_world(cell)


func _run() -> void:
	print("Item shop tests")
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_main.spawn_rival = false
	_main.spawn_creeps = false
	_main.spawn_events = false
	root.add_child(_main)
	await process_frame
	await process_frame
	_world = _main.get_node("World")
	_ledger = _main.get_node("ResourceLedger")
	_hud = _main.get_node("HUD")
	_selection = _main.get_node("SelectionController")
	_card = _hud.get_card()
	_ledger.add(G, 3000)
	var hall := _world.get_building_at(_world.get_center_cell())

	# --- The shop -------------------------------------------------------------------------------
	var catalog: BuildingCatalog = load("res://data/buildings/catalog.tres")
	var listed := false
	for i in catalog.size():
		if catalog.get_scene(i) == SHOP_SCENE and catalog.get_data(i).hotkey == "Y":
			listed = true
	_check(listed, "the Merchant's Stall is in the build list (Y)")
	var shop_data: BuildingData = SHOP_SCENE.instantiate().data
	var shop := _world.place_building(SHOP_SCENE, _spot(shop_data, hall.center_cell + Vector2i(6, 0)), _ledger)
	_check(shop.can_sell() and shop.data.sells.size() == 7, "it sells 7 items")
	await _select(shop)
	_check(CommandCard.hotkey_of(_card.get_button_at(0)) == "Z" and _card.get_button_at(6) != null and _card.get_button_at(11) == null,
		"the shop card lists the goods with hotkeys")
	_check(_hud.get_shop_button(3).disabled and _hud.get_shop_button(3).tooltip_text.contains("Подведите героя"),
		"no hero nearby: buying is locked and the reason is shown")

	# --- Buying for a hero nearby --------------------------------------------------------------------
	var hero := _world.spawn_unit(KNIGHT_SCENE, _world.free_cell_near(hall), Unit.PLAYER_TEAM) as Hero
	_move_to(hero, _world.free_cell_near(shop))
	await _select(shop)
	_check(shop.find_customer() == hero and not _hud.get_shop_button(3).disabled, "a hero next to the shop is its customer")
	var gold0 := _ledger.get_amount(G)
	var dmg0 := hero.get_attack_damage()
	_key(KEY_V)
	await process_frame
	_check(hero.inventory[0] == SWORD and _ledger.get_amount(G) == gold0 - SWORD.cost, "V buys the steel sword (%d gold) into the first slot" % SWORD.cost)
	_check(hero.get_attack_damage() == dmg0 + 6, "it adds 6 damage (%d → %d)" % [dmg0, hero.get_attack_damage()])
	var armor0 := hero.get_armor()
	var hp0 := hero.get_max_health()
	shop.buy(SHIELD)
	shop.buy(AMULET)
	_check(hero.get_armor() == armor0 + 3 and hero.get_max_health() == hp0 + 150 and hero.health == hero.get_max_health(),
		"the shield gives +3 armour, the amulet +150 health")
	shop.buy(RING)
	shop.buy(HEAL)
	shop.buy(MANA)
	_check(not hero.has_free_slot() and shop.get_buy_error(SCROLL) == "Инвентарь героя полон", "six slots: a full bag is explained")

	# --- The inventory in the panel -----------------------------------------------------------------------
	await _select(hero)
	_check(_hud.is_inventory_visible() and _hud.get_inventory_button(0).icon == SWORD.icon and not _hud.get_inventory_button(4).disabled,
		"the hero's panel shows six item slots")
	_check(hero.use_item(0).contains("действует постоянно"), "a passive item cannot be «used»")
	_check(hero.use_item(4) == "Здоровье и так полное", "a health potion waits until the hero is hurt")
	hero.take_damage(300)
	var hurt := hero.health
	_hud.get_inventory_button(4).pressed.emit()
	await process_frame
	_check(hero.health == mini(hurt + 250, hero.get_max_health()) and hero.inventory[4] == null, "a click on the potion: +250 health, the potion is gone")
	hero.mana = 0.0
	hero.use_item(5)
	_check(is_equal_approx(hero.mana, minf(150.0, hero.get_max_mana())) and hero.inventory[5] == null, "the mana potion restores 150 mana")
	var regen := hero.hero_data().mana_regen
	hero.mana = 0.0
	await create_timer(1.0).timeout
	_check(hero.mana > regen * 1.4, "the ring of clarity speeds up mana (%.2f in 1 s, base %.1f)" % [hero.mana, regen])

	# --- The return scroll ---------------------------------------------------------------------------
	shop.buy(SCROLL)
	var away := _world.nav.nearest_walkable(hall.center_cell + Vector2i(14, 10), 4)
	_move_to(hero, away)
	var slot := hero.inventory.find(SCROLL)
	_check(hero.use_item(slot) == "" and hero.global_position.distance_to(hall.global_position) < 140.0 and not hero.inventory.has(SCROLL),
		"the return scroll brings the hero home at once")

	# --- Not enough gold, items through death -----------------------------------------------------------
	_move_to(hero, _world.free_cell_near(shop))
	var poor := ResourceLedger.new()
	root.add_child(poor)
	shop._ledger = poor
	_check(shop.get_buy_error(HEAL).begins_with("Не хватает"), "not enough gold is explained")
	shop._ledger = _ledger
	hero.take_damage(100000)
	_check(hero.is_dead and hero.inventory.has(SWORD) and hero.inventory.has(AMULET), "a fallen hero keeps its items for the revival")
	_check(shop.find_customer() == null, "a fallen hero cannot shop")
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["OK" if _failures == 0 else "FAILED", _failures])
	quit(0 if _failures == 0 else 1)
