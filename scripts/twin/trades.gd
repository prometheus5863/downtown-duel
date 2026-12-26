extends RefCounted
## What the shops do besides selling goods, by the board over them (tools/twin/make_signs.gd): a mechanic paints your vehicle, a barber cuts
## your hair, a tailor dresses you, a travel desk takes you across the district, a property dealer has a house for you.

const SORT := {1: "medicine", 43: "medicine", 44: "medicine", 12: "mechanic", 13: "mechanic", 27: "mechanic", 15: "barber", 16: "barber", 5: "clothes", 10: "clothes", 22: "clothes", 46: "clothes",
	45: "travel", 11: "books", 14: "books", 30: "books", 36: "books", 38: "books", 31: "houses", 2: "eat", 8: "eat", 9: "eat", 19: "eat", 28: "eat", 29: "eat", 37: "eat", 23: "jewels", 33: "jewels"}
const PAINTS := {"Red": Color(0.50, 0.05, 0.05), "Blue": Color(0.07, 0.17, 0.42), "Green": Color(0.08, 0.27, 0.14), "Black": Color(0.035, 0.035, 0.04), "White": Color(0.75, 0.75, 0.74), "Mustard": Color(0.62, 0.40, 0.06), "Orange": Color(0.70, 0.22, 0.03)}
const CLOTHES := {"A blue shirt and jeans": ["shirt", Color(0.16, 0.30, 0.42), Color(0.10, 0.12, 0.17)], "A white shirt, grey trousers": ["shirt", Color(0.80, 0.80, 0.78), Color(0.26, 0.26, 0.28)], "A white kurta pyjama": ["kurta", Color(0.82, 0.80, 0.74), Color(0.80, 0.78, 0.72)],
	"A saffron kurta": ["kurta", Color(0.70, 0.34, 0.08), Color(0.78, 0.76, 0.70)], "A maroon shirt, black trousers": ["shirt", Color(0.38, 0.07, 0.09), Color(0.05, 0.05, 0.06)], "An olive shirt, khaki trousers": ["shirt", Color(0.24, 0.28, 0.14), Color(0.42, 0.36, 0.25)]}
const CUTS := {"Short all over": ["Hair_Buzzed", false], "Parted, clean shaven": ["Hair_SimpleParted", false], "Parted, with a beard": ["Hair_SimpleParted", true], "Short, with a beard": ["Hair_Buzzed", true]}
const TRIPS := [["Kathgodam railway station", 3336, -5317], ["Haldwani railway station", 1982, 309], ["Haldwani bus station", 1647, 215], ["Naveen Mandi", 1057, 2581], ["Gaulapar", 4968, 2057], ["Motahaldu", 662, 8640], ["Graphic Era Hill University", 540, 10395], ["Lalkuan Junction", 225, 16317], ["Fatehpur", -5740, -4677]]
## things a bookseller would tell you about the town
const FACTS := ["Haldwani is named after the haldu tree. The Bhabar was once full of them.", "The town was laid out in 1834 as a winter market for people coming down from the hills.", "The first train reached Haldwani in 1884, and Kathgodam the same year. The line still ends there.",
	"Kathgodam means timber depot: logs were floated down the Gaula and collected there.", "Up here in the Bhabar the rivers sink into the gravel. They come up again further south, in the Tarai.", "The Gaula is mined for sand and stone in the dry months. Half the houses you see came out of that river bed.",
	"The canals along the roads go back to the nineteenth century. Without them nothing would grow on this gravel.", "Everything the hills eat goes through the mandi here, and everything the hills grow comes down to it."]


static func offers(p: Node3D) -> Array:
	var g: Node3D = p.game
	if p.shop.has("snack"):                                # a stall in the street (stalls.gd)
		return ([p.shop.snack[0]] if not p.shop.snack.is_empty() else []) + ["Show me what you have"]
	match SORT.get(int(p.shop.get("board", -1)), ""):
		"medicine":
			return ["Something for the pain (12 coins)"]
		"mechanic":
			return ["Paint my %s (40 coins)" % String(g.Vehicle.KIND[g.ride.kind][7]).to_lower(), "Show me what you have"]
		"barber":
			return ["Cut my hair (15 coins)"]
		"clothes":
			return ["I need new clothes (35 coins)", "Show me what you have"]
		"travel":
			return ["Take me somewhere"]
		"books":
			return ["Teach me something (20 coins)"]
		"houses":
			return ["Is there a house for sale?"] if g.house.is_empty() else ["About my house"]
		"eat":
			return ["Something to eat (6 coins)", "Show me what you have"]
	return ["Show me what you have"]


## The answer to one of these, or {} if it isn't ours.
static func choose(p: Node3D, o: String) -> Dictionary:
	var g: Node3D = p.game
	var me: Node = g.player
	var snack: Array = p.shop.get("snack", [])
	if not snack.is_empty() and o == snack[0]:
		if not me.spend(snack[1]):
			return _broke(p, snack[1])
		me.hp = minf(me.hp + snack[2], me.max_hp)
		me.hp_changed.emit(int(me.hp), me.max_hp)
		return p._say(snack[3])
	if o.begins_with("Something for the pain"):
		if me.hp >= me.max_hp and me.party.is_empty():
			return p._say("\"You look fine to me. Keep your money.\"")
		if not me.spend(12):
			return _broke(p, 12)
		me.rest()
		return p._say("\"Twice a day after food. And drink water.\"  You feel better.")
	if o.begins_with("Something to eat ("):
		if not me.spend(6):
			return _broke(p, 6)
		me.hp = minf(me.hp + 40.0, me.max_hp)
		me.hp_changed.emit(int(me.hp), me.max_hp)
		return p._say(["Hot chai and two samosas. The day looks better.", "A plate of kadhi chawal, more than you can finish.", "Bal mithai from Almora, they say. It is gone in a minute.", "Momos with red chutney. Your ears glow."][(p.who + int(g.light.hour * 4.0)) % 4])
	if o.begins_with("Teach me"):
		if not me.spend(20):
			return _broke(p, 20)
		me.reward(25, 0, "")
		g.learned += 1
		return p._say("\"%s\"\n+25 XP" % FACTS[(p.who + g.learned) % FACTS.size()])
	if o.begins_with("Paint my"):
		return p._say("\"Which colour?\"", PAINTS.keys() + ["Leave it as it is"])
	if PAINTS.has(o):
		if not me.spend(40):
			return _broke(p, 40)
		g.paint_ride(PAINTS[o])
		return p._say("\"Don't touch it for an hour.\"  It shines like new.")
	if o.begins_with("Cut my hair"):
		return p._say("\"Sit. How do you want it?\"", CUTS.keys() + ["Leave it as it is"])
	if CUTS.has(o):
		if not me.spend(15):
			return _broke(p, 15)
		g.dress_hero({"hair": CUTS[o][0], "beard": CUTS[o][1]})
		return p._say("\"There. Now your mother will recognise you.\"")
	if o.begins_with("I need new clothes"):
		return p._say("\"Try something.\"", CLOTHES.keys() + ["Leave it as it is"])
	if CLOTHES.has(o):
		if not me.spend(35):
			return _broke(p, 35)
		var c: Array = CLOTHES[o]
		g.dress_hero({"wear": c[0], "upper": c[1].to_html(false), "lower": c[2].to_html(false)})
		return p._say("\"Fits as if it was made for you.\"")
	if o == "Take me somewhere":
		var here := Vector2(p.global_position.x, p.global_position.z)
		var l := []
		for t: Array in TRIPS:
			var d := here.distance_to(Vector2(t[1], t[2]))
			if d > 700.0:
				l.append([d, "%s (%d coins)" % [t[0], _fare(d)]])
		l.sort_custom(func(a, b): return a[0] < b[0])
		return p._say("\"Where to?\"", l.slice(0, 8).map(func(q): return q[1]) + ["Leave it as it is"])
	for t: Array in TRIPS:
		if o.begins_with(t[0] + " ("):
			var fare := _fare(Vector2(p.global_position.x, p.global_position.z).distance_to(Vector2(t[1], t[2])))
			if not me.spend(fare):
				return _broke(p, fare)
			g.taxi.call_deferred(Vector2(t[1], t[2]))
			return p._say("\"Get in.\"")
	if o == "Is there a house for sale?":
		var h: Dictionary = g.house_for_sale(p.global_position, p.who)
		if h.is_empty():
			return p._say("\"Not in this street. Ask further out.\"")
		p.set_meta("house", h)
		return p._say("\"%d floor%s, %d square metres, %d metres from here. %d coins, and the key is yours.\"" % [h.floors, "s" if h.floors > 1 else "", h.area, h.far, h.price], ["Buy it (%d coins)" % h.price, "Leave it as it is"])
	if o.begins_with("Buy it ("):
		var h: Dictionary = p.get_meta("house")
		if not me.spend(h.price):
			return _broke(p, h.price)
		g.house = {"id": h.id, "x": h.x, "z": h.z}
		g.set_mark(Vector2(h.x, h.z), "Your house")
		return p._say("\"Congratulations! May it stay warm.\"\nYour house is marked on the map.")
	if o == "About my house":
		g.set_mark(Vector2(g.house.x, g.house.z), "Your house")
		return p._say("\"Still standing? Good. I put it on your map again.\"")
	if o == "Leave it as it is":
		return p._say("\"As you like.\"")
	return {}


static func _fare(d: float) -> int:
	return 5 + int(d / 400.0)


static func _broke(p: Node3D, n: int) -> Dictionary:
	return p._say("\"That's %d coins. You have %d.\"" % [n, p.game.player.coins])
