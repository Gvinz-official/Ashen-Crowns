class_name ResourceType
extends RefCounted
## All resource kinds of Asterion. Early game uses WOOD, STONE and FOOD;
## the rest are declared now so data files can reference them.

enum Type { WOOD, STONE, IRON, FOOD, GOLD, AETHER }

const DISPLAY_NAMES := {
	Type.WOOD: "Дерево",
	Type.STONE: "Камень",
	Type.IRON: "Железо",
	Type.FOOD: "Еда",
	Type.GOLD: "Золото",
	Type.AETHER: "Эфир",
}

## Genitive form used in phrases like "несёт 5 дерева".
const GENITIVE_NAMES := {
	Type.WOOD: "дерева",
	Type.STONE: "камня",
	Type.IRON: "железа",
	Type.FOOD: "еды",
	Type.GOLD: "золота",
	Type.AETHER: "эфира",
}
