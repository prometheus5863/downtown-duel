extends Node3D
## Behind the counter of a shop with an invented name: what they sell, and at what price, comes from the market of the nearest simulated town.
## (Shops with a real name only talk: passer.gd.)

var town := ""


func open_market() -> String:
	return town
