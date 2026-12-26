extends RefCounted
## What the land gives, by the real ground under your feet: crops in the fields, fruit in the orchards, firewood and herbs in the forest,
## stone from the bed of the Gaula. What you gather can be sold at the shops, for more where it's short.

const Geo := preload("res://scripts/twin/geo.gd")
const CELL := 3.0
static var taken := {}                                ## cells you've been to


static func cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


## {good, n, tool, label} or {}
static func at(p: Vector2) -> Dictionary:
	var c := cell(p)
	if taken.has(c):
		return {}
	var h := Geo.mixh(c.x, c.y, 77)
	var r := h % 100
	var n := 1 + (h >> 8) % 3
	match Geo.ground(p.x, p.y):
		Geo.CLASS.CROP:
			var f := Geo.parcel(p.x, p.y)
			if f[0] < 0.9:
				return {}
			match int(f[1]):
				1:
					return {"good": "rice", "n": n + 1, "tool": "hand", "label": "Help cut the rice"}
				2:
					return {"good": "wheat" if int(f[2]) % 2 else "vegetables", "n": n, "tool": "hand", "label": "Pick wheat" if int(f[2]) % 2 else "Pick vegetables"}
				3:
					return {"good": "sugarcane", "n": n + 1, "tool": "axe", "label": "Cut sugar cane"}
		Geo.CLASS.ORCHARD:
			if r < 60:
				return {"good": "mango" if r % 2 else "litchi", "n": n, "tool": "hand", "label": "Pick mangoes" if r % 2 else "Pick litchis"}
		Geo.CLASS.FOREST, Geo.CLASS.SCRUB:
			if r < 32:
				return {"good": "wood", "n": n, "tool": "axe", "label": "Gather firewood"}
			elif r < 44:
				return {"good": "herbs", "n": n, "tool": "hand", "label": "Pick herbs"}
			elif r < 54:
				return {"good": "mushroom", "n": n, "tool": "hand", "label": "Pick mushrooms"}
			elif r < 62:
				return {"good": "berries", "n": n, "tool": "hand", "label": "Pick berries"}
		Geo.CLASS.GRAVEL:
			if r < 55:
				return {"good": "stone", "n": n + 1, "tool": "pick", "label": "Gather river stones"}
			elif r < 66:
				return {"good": "limestone", "n": n, "tool": "pick", "label": "Break limestone"}
			elif r < 69:
				return {"good": "copper_ore", "n": 1, "tool": "pick", "label": "Break a greenish stone"}
		Geo.CLASS.WATER:
			if r < 50:
				return {"good": "fish", "n": 1, "tool": "hand", "label": "Catch a fish"}
	return {}
