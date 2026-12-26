extends Node3D
## Talking to anybody: people in the street, at home, behind a counter. They know their own town: which street this is, what is near and
## where it lies (real places, OpenStreetMap), prices and news (the simulation). Who they are is invented, from the seed that dressed them.

const Data := preload("res://scripts/data.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const Trades := preload("res://scripts/twin/trades.gd")
const LOOK := {"A hospital": ["hospital", "clinic", "doctors"], "A medicine shop": ["pharmacy", "chemist", "medical"], "A bank or ATM": ["bank", "atm"], "Something to eat": ["restaurant", "fast_food", "cafe", "bakery", "confectionery", "pastry"],
	"A temple": ["place_of_worship"], "Petrol": ["fuel"], "The railway station": ["station"], "A school": ["school", "college", "university"], "A hotel": ["hotel", "guest_house"], "The police": ["police"]}
const WAYS := ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]
const JOBS := {"m": ["auto driver", "electrician", "teacher", "farmer", "shopkeeper", "driver on the Nainital road", "mason", "clerk at the tehsil", "mechanic", "vegetable seller", "student", "army pensioner", "tailor"],
	"f": ["teacher", "nurse", "farmer", "tailor", "student", "shopkeeper", "anganwadi worker", "clerk", "homemaker", "beautician", "bank clerk"]}

var who := 0
var role := "street"                                ## street, home, keeper
var game: Node3D
var talking := false
var display_name := ""
var place: Node3D                                    ## inside.gd, when indoors
var shop := {}                                       ## behind a counter: {name, real, tab}; shops with a real name don't trade
var height := 1.7                                    ## for the camera
var _is := {}
var _job := ""
var _from := ""
var _ap: AnimationPlayer
var _was := ""


static func give(body: Node3D, who_: int, role_: String, game_: Node3D, place_: Node3D = null) -> Node3D:
	var p: Node3D = load("res://scripts/twin/passer.gd").new()
	p.who = who_
	p.role = role_
	p.game = game_
	p.place = place_
	body.add_child(p)
	return p


func _ready() -> void:
	add_to_group("interactable")
	var r := RandomNumberGenerator.new()
	r.seed = who * 613 + 29
	_is = get_parent().get_meta("is", {"woman": false, "child": false, "old": false})
	var t: Dictionary = Data.table("people")
	var last: String = place.family if place and place.family != "" else t.last[r.randi() % t.last.size()]
	var first := Data.first_names(last, _is.woman)
	display_name = "%s %s" % [first[r.randi() % first.size()], last] if not shop.get("real", false) else "The shopkeeper"      # nobody is made up for a real shop
	var j: Array = JOBS["f" if _is.woman else "m"]
	_job = "retired" if _is.old else ("in class %d" % (2 + r.randi() % 8) if _is.child else String(j[r.randi() % j.size()]))
	if role == "keeper":
		_job = "shopkeeper"
	height = 1.7 * get_parent().scale.y
	if get_parent().get_meta("sits", false):
		height -= 0.45
	var me := Vector2(global_position.x, global_position.z)
	var near := []
	for a in Streets.places:
		if a[2] == "place" and a[3] in ["village", "suburb", "hamlet", "neighbourhood"] and a[4] != "":
			var d := me.distance_to(Vector2(a[0], a[1]))
			if d < 5000.0:
				near.append(a[4])
	_from = near[r.randi() % near.size()] if not near.is_empty() else ""


func can_interact() -> bool:
	return is_visible_in_tree()


func chips() -> Array:
	var c := [[_job.capitalize() if not _is.child else "Pupil", Color(0.66, 0.68, 0.74)]]
	if _from != "" and role == "street":
		c.append(["from " + _from, Color(0.55, 0.75, 1.0)])
	return c


func talk_begin() -> Dictionary:
	talking = true
	_ap = get_parent().find_children("*", "AnimationPlayer", true, false)[0]
	_was = _ap.current_animation
	if _was != "Sitting_Idle" and _was != "Sitting_Talking":
		_clip("Idle_Talking")
	elif _ap.has_animation("Sitting_Talking"):
		_clip("Sitting_Talking")
	var h: float = game.light.hour
	var hello: String = "Namaste!" if who % 3 else ("Good morning!" if h < 11.0 else ("Good evening!" if h > 17.0 else "Namaskar!"))
	match role:
		"home":
			hello += [" Come in, come in. Sit. You'll have tea?", " Oh, a visitor! Mind the step.", " Come, come. The door is always open."][who % 3]
		"keeper":
			hello += [" Look around.", " What can I show you?", " Tell me."][who % 3]
			if shop.get("name", "") != "":
				hello += " This is %s." % shop.name
		_:
			hello += [" Yes?", " Tell me, brother.", " Are you new here?", ""][who % 4] if not _is.child else " I'm late for school!"
	return _say("\"%s\"" % hello)


func talk_end(_r: String) -> void:
	talking = false
	if _was != "":
		_clip(_was)


func _clip(n: String) -> void:
	if _ap.has_animation(n):
		_ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		_ap.play(n, 0.25)


func _say(text: String, options: Array = []) -> Dictionary:
	if options.is_empty():
		options = ["Where am I?", "What's near here?", "I'm looking for..."]
		if role == "keeper" and not shop.get("real", false):
			options = Trades.offers(self) + options.slice(0, 2)
		elif _has_errand():
			options.push_front("Can I help you?")
		if role == "home":
			options.append("May I rest here a while?")
		options.append_array(["Any news?", "What do things cost?", "Who are you?", "Leave"])
	return {"title": display_name, "text": text, "options": options, "end": ""}


func talk_choose(o: String) -> Dictionary:
	var p := Vector2(global_position.x, global_position.z)
	match o:
		"Show me what you have":
			game.trade.call_deferred(self)
			return _say("...")
		"Can I help you?":
			return _errand(p)
		"I'll take it there":
			game.set_mark(_job_to[2], _job_to[1], _pay(p), _time(p))
			game.errands[who] = true
			return _say("\"Thank you! They're waiting.\"\n%s is marked on your map." % _job_to[1])
		"Not now":
			return _say("\"Then not.\"")
		"Where am I?":
			var a: Array = Streets.where(game.world, p.x, p.y)
			var t := "This is %s%s." % [a[0], ", on " + a[1] if a[1] != "" else ""]
			var big: Array = _near(p, ["station", "bus_station", "hospital", "college", "university", "town", "suburb", "village"], 1)
			if not big.is_empty() and big[0][1] != a[0]:
				t += " %s is %s." % [big[0][1], _far(p, big[0][2])]
			return _say("\"%s\"" % t)
		"What's near here?":
			var l := _near(p, [], 4)
			return _say("\"%s\"" % "\n".join(l.map(func(q): return "%s, %s." % [q[1], _far(p, q[2])])) if not l.is_empty() else "\"Fields and houses. For anything else you go to the main road.\"")
		"I'm looking for...":
			return _say("\"What do you need?\"", LOOK.keys().slice(0, 8) + ["Something else"])
		"Any news?":
			return _say(_news(p))
		"What do things cost?":
			return _say(_prices())
		"Who are you?":
			return _say(_about())
		"Something else":
			return _say("\"Ask me.\"")
		"May I rest here a while?":
			game.rest(3.0)
			return _say("You sit, drink tea and talk about the weather in the hills. Three hours go by.")
	var done := Trades.choose(self, o)
	if not done.is_empty():
		return done
	if LOOK.has(o):
		var l := _near(p, LOOK[o], 1)
		if l.is_empty():
			return _say("\"Not around here, I think.\"")
		game.set_mark(l[0][2], l[0][1])
		return _say("\"%s, %s.\"\nIt is marked on your map." % [l[0][1], _far(p, l[0][2])])
	return _say("...")


# ------------------------------------------------------------------ errands across town

var _job_to := []                                    ## [distance, name, where]


## one grown-up in four has something that must get somewhere (once)
func _has_errand() -> bool:
	return role != "keeper" and not _is.child and who % 4 == 1 and not game.errands.has(who) and not game.mark.has("pay")


func _pay(p: Vector2) -> int:
	return 12 + int(p.distance_to(_job_to[2]) / 45.0)


func _time(p: Vector2) -> float:
	return 60.0 + p.distance_to(_job_to[2]) / 5.5


func _errand(p: Vector2) -> Dictionary:
	if _job_to.is_empty():
		var all := _near(p, ["school", "hospital", "clinic", "bank", "hotel", "station", "bus_station", "post_office", "place_of_worship", "college", "police", "village", "suburb"], 90).filter(func(q): return q[0] > 350.0 and q[0] < 3500.0)
		if all.is_empty():
			game.errands[who] = true
			return _say("\"No, no. But kind of you to ask.\"")
		_job_to = all[(who / 4) % all.size()]
	var what: String = ["my husband's lunch", "these papers", "the medicine for my aunt", "a box of sweets", "the keys", "this phone. They forgot it here"][(who / 4) % 6]
	if what == "my husband's lunch" and not _is.woman:
		what = "my wife's lunch"
	return _say("\"Could you take %s to %s? It's %s. They'll give you %d coins if you're there in %d minutes.\"" % [what, _job_to[1], _far(p, _job_to[2]), _pay(p), ceili(_time(p) / 60.0)], ["I'll take it there", "Not now"])


## nearest named real places of some kinds: [[distance, name, where], ...]
static func _near(p: Vector2, kinds: Array, n: int) -> Array:
	var out := []
	for a in Streets.places:
		var name_: String = a[4] if a[4] != "" else a[5]
		if name_ == "" or (kinds.is_empty() and a[2] == "place") or (not kinds.is_empty() and not a[3] in kinds):
			continue
		var q := Vector2(a[0], a[1])
		out.append([p.distance_to(q), name_, q])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out.slice(0, n)


static func _far(from: Vector2, to: Vector2) -> String:
	var d := from.distance_to(to)
	var v := to - from
	var w: String = WAYS[posmod(roundi(atan2(v.x, -v.y) / (PI / 4.0)), 8)]
	if d < 35.0:
		return "right here"
	return ("%d metres %s" % [int(d / 10.0) * 10, w]) if d < 950.0 else ("%.1f kilometres %s" % [d / 1000.0, w])


func _news(p: Vector2) -> String:
	var ws: Node = game.sims
	var t: String = ws.nearest_town(Vector3(p.x, 0, p.y))
	var list: Array = ws.sim.s.news
	var here: Array = list.filter(func(n): return n.town == t)
	var n: Dictionary = here[-1 - who % mini(here.size(), 4)] if not here.is_empty() else (list[-1] if not list.is_empty() else {})
	return "\"Have you heard? %s\"" % n.t if not n.is_empty() else "\"Nothing new. That's good news too.\""


func _prices() -> String:
	var ws: Node = game.sims
	var t: String = ws.nearest_town(global_position)
	var l := []
	for g in ws.open_goods(t):
		l.append([ws.sim.price(t, g) / float(ws.sim.goods[g].base), g])
	if l.size() < 2:
		return "\"The shops are empty. Ask again next month.\""
	l.sort_custom(func(a, b): return a[0] < b[0])
	var lo: String = l[0][1]
	var hi: String = l[-1][1]
	return "\"In %s? %s is cheap now, %d a piece. But %s, don't ask: %d.\"" % [ws.spot(t).name, ws.sim.goods[lo].name, ws.buy_price(t, lo), String(ws.sim.goods[hi].name).to_lower(), ws.buy_price(t, hi)]


func _about() -> String:
	if shop.get("real", false):
		return "\"Me? I look after the shop. Ask me where something is, that I know.\""
	if _is.child:
		return "\"%s. I'm %s%s.\"" % [display_name.get_slice(" ", 0), _job, " in " + _from if _from != "" else ""]
	var t := "\"%s. %s.\"" % [display_name, "I've worked all my life, now I walk" if _is.old else "I'm a " + _job if not _job[0] in "aeiou" else "I'm an " + _job]
	if _from != "":
		t = t.trim_suffix("\"") + (" We live in %s.\"" % _from if role == "street" else " My people come from %s.\"" % _from)
	return t
