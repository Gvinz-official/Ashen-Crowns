class_name ItemData
extends Resource
## An item a hero carries (item shop). Passive items add stats while in the
## inventory; consumables are used once (a click on the slot) and vanish.
## Data in data/items/*.tres.

enum Use {
	NONE,      ## passive: the stats below count while carried
	HEAL,      ## restore `amount` health
	MANA,      ## restore `amount` mana
	TELEPORT,  ## return to the owner's Town Hall
}

@export var display_name: String = "Item"
@export_multiline var description: String = ""
## Shop button hotkey: a Latin letter, read by physical key.
@export var hotkey: String = ""
@export var icon: Texture2D
## Gold price at the shop.
@export var cost: int = 100
@export var use: Use = Use.NONE
@export var amount: float = 0.0

@export_group("Passive stats")
@export var damage: int = 0
@export var armor: int = 0
@export var health: int = 0
## Extra mana per second.
@export var mana_regen: float = 0.0


func is_consumable() -> bool:
	return use != Use.NONE
