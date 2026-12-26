extends Node3D
## Part of a town that stands only once the town has grown to `tier` (0 hamlet .. 4 city) and during some ages.
## world_state.gd calls refresh() when a year ends or the age changes. Hidden parts don't collide.

@export var town := ""
@export var tier := 0
@export var first_age := 0
@export var last_age := 9

var standing := true


func _ready() -> void:
	add_to_group("growth")


func refresh(town_tier: int, age: int) -> void:
	var on := town_tier >= tier and age >= first_age and age <= last_age
	if on == standing:
		return
	standing = on
	visible = on
	process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED     # static bodies leave the physics world too
