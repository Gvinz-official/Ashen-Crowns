class_name ResourceNodeData
extends Resource
## Balance data for a gatherable world object (tree, later rock, ore...).

@export var display_name: String = "Resource"
@export var resource_type: ResourceType.Type = ResourceType.Type.WOOD
## Total resource units the node holds before it is depleted.
@export var amount: int = 50
