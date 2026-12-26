extends "res://scripts/npc.gd"
## A town's market keeper. What is for sale, and at what price, comes from the world simulation (world_state.gd).

@export var town := ""


func _ready() -> void:
	super()
	add_to_group("market")


## menus.gd opens the trade screen (trade_menu.gd) for this town.
func open_market() -> String:
	return town
