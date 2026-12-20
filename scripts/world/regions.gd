class_name Regions
extends RefCounted
## Regions of Asterion (GDD section 4) used by the world generator, the
## HUD and later by AI and events.

enum Region { GREENWOOD, IRON_MOUNTAINS, GOLDEN_PLAINS, ASHEN_LANDS, WESTERN_COAST }

const NAMES := {
	Region.GREENWOOD: "Зеленолесье",
	Region.IRON_MOUNTAINS: "Железные горы",
	Region.GOLDEN_PLAINS: "Золотые равнины",
	Region.ASHEN_LANDS: "Пепельные земли",
	Region.WESTERN_COAST: "Западное побережье",
}
