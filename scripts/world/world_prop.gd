class_name WorldProp
extends Node2D
## Static object standing on one map cell (tree, rock, bush).

@export var blocks_movement: bool = false

## Map cell the prop stands on; assigned by WorldMap when spawned.
var cell: Vector2i
