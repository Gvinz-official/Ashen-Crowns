class_name ControlSettings
extends Resource
## Player control preferences (data/settings/controls.tres).

## true: LMB selects AND gives orders, RMB deselects (C&C Generals style).
## false: LMB selects, RMB gives orders (Warcraft III / StarCraft style).
## Default false (Dota 2 / Warcraft III). Toggled in game with F2.
@export var left_click_orders: bool = false
## Screen pixels the mouse must move with LMB held to start a box selection.
@export var box_drag_threshold: float = 6.0
