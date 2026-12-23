class_name PointOfInterest
extends Node2D
## A notable place of the world (ruins, old mine, village). Hidden in the
## fog until a player unit sees it; the first sighting announces it, marks
## it on the minimap and grants a one-time reward.

signal discovered(poi: PointOfInterest)

@export var display_name: String = "Место"
@export_multiline var description: String = ""
## One-time reward on discovery (goes to storage, limited by capacity).
@export var reward: Dictionary[ResourceType.Type, int] = {}
## Cells (relative to `cell`) that block movement.
@export var blocked_cells: Array[Vector2i] = [Vector2i.ZERO]

var cell: Vector2i
## Map id from the generator, e.g. &"ancient_ruins" (world events use it).
var id: StringName
var is_discovered: bool = false


## Marks the POI discovered once; returns the announcement text, or "" if
## it was already known.
func discover(ledger: ResourceLedger) -> String:
	if is_discovered:
		return ""
	is_discovered = true
	var got: PackedStringArray = []
	for type: int in reward:
		var stored := ledger.add(type, reward[type]) if ledger else 0
		if stored > 0:
			got.append("%d %s" % [stored, ResourceType.GENITIVE_NAMES[type]])
	discovered.emit(self)
	var text := "Открыто: %s" % display_name
	if not got.is_empty():
		text += " — найдено: %s" % ", ".join(got)
	return text
