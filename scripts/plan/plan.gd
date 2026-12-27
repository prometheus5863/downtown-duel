extends RefCounted
## A plan is plain data, saved as JSON: where, when, how many people, and a list of things drawn on the map ("items").
## This file knows what the things are and what follows from them: walls, gates, places people go to, ways home, the people.
## Points are [x, z] in metres on the real map (x east, z south, 0,0 = Haldwani's centre), times are hours of the day.

const VERSION := 1
const DIR := "user://plans/"
const EXAMPLES := "res://data/plans/"
const Engine_ := preload("res://scripts/plan/engine.gd")
const Crowd := preload("res://scripts/plan/crowd.gd")

## what can be drawn. shape: poly, line, two (two points), point
const TYPES := {
	"area": {"name": "Event area", "shape": "poly", "tip": "The ground you plan for. People inside are counted."},
	"fence": {"name": "Barrier", "shape": "line", "tip": "Nobody gets through."},
	"gate": {"name": "Gate", "shape": "two", "tip": "An opening in a barrier: way in, way out or only for an emergency."},
	"place": {"name": "Place to be", "shape": "poly", "tip": "Where people want to go: audience, food, rides, prayer."},
	"home": {"name": "Arrival point", "shape": "point", "tip": "Where people come from and go back to: a street, bus stand or car park."},
	"street": {"name": "Street closed to traffic", "shape": "line", "tip": "People may use its whole width."},
	"oneway": {"name": "One way for walkers", "shape": "two", "tip": "People walk only in this direction."},
	"route": {"name": "Emergency route", "shape": "line", "tip": "Kept free for ambulance and fire engine. The results check it."},
	"stage": {"name": "Stage", "shape": "point", "tip": "Blocks the way; people in a place to be look at the nearest stage."},
	"stall": {"name": "Row of stalls", "shape": "two", "tip": "Groups of five with a gap to walk through."},
	"tent": {"name": "Tent roof", "shape": "point", "tip": "A roof on poles; people walk under it."},
	"service": {"name": "Service", "shape": "point", "tip": "First aid, water, toilets, police, watch tower ..."},
	"note": {"name": "Note", "shape": "point", "tip": "Text on the map."},
}
## footprint in metres, how high, the letters on the map
const SERVICES := {
	"firstaid": {"name": "First aid", "w": 5.0, "d": 4.0, "mark": "+", "c": "2e9e5b"},
	"ambulance": {"name": "Ambulance stand", "w": 5.6, "d": 2.2, "mark": "A", "c": "2e9e5b"},
	"water": {"name": "Drinking water", "w": 3.0, "d": 1.6, "mark": "W", "c": "2f7fd1"},
	"toilet": {"name": "Toilets", "w": 6.0, "d": 1.5, "mark": "WC", "c": "6a5acd"},
	"police": {"name": "Police post", "w": 3.0, "d": 3.0, "mark": "P", "c": "8a6d3b"},
	"tower": {"name": "Watch tower", "w": 2.2, "d": 2.2, "mark": "T", "c": "8a6d3b"},
	"control": {"name": "Control room", "w": 6.0, "d": 4.0, "mark": "C", "c": "c0392b"},
	"info": {"name": "Information, lost and found", "w": 3.0, "d": 2.5, "mark": "i", "c": "d98c1f"},
	"fire": {"name": "Fire engine", "w": 7.5, "d": 2.5, "mark": "F", "c": "c0392b"},
	"light": {"name": "Flood light", "w": 0.8, "d": 0.8, "mark": "L", "c": "7f8c8d"},
	"power": {"name": "Generator", "w": 3.5, "d": 1.8, "mark": "G", "c": "7f8c8d"},
	"assembly": {"name": "Assembly point", "w": 0.0, "d": 0.0, "mark": "M", "c": "2e9e5b"},
}
## what is counted in a service, and how many of them a new one has. The report compares them with what the event needs
const UNITS := {"toilet": ["Cabins", 5], "water": ["Taps", 5], "firstaid": ["First aiders", 4], "ambulance": ["Ambulances", 1], "fire": ["Fire engines", 1], "police": ["Officers", 6], "assembly": ["", 0]}
## seconds one person needs in one lane. 660 an hour is the most the Green Guide allows for a turnstile
const CHECKS := {"none": 0.0, "ticket": 5.5, "bag": 8.0, "search": 12.0}
const CHECK_NAMES := {"none": "Open", "ticket": "Ticket check (660 an hour and lane)", "bag": "Metal detector and bag check (450)", "search": "Search by hand (300)"}
const PLACES := {
	"show": {"name": "Audience", "stay": [240, 240], "comfort": 2.5, "pull": 6.0},
	"food": {"name": "Food", "stay": [6, 20], "comfort": 1.6, "pull": 1.5},
	"shop": {"name": "Shopping", "stay": [3, 12], "comfort": 1.8, "pull": 1.5},
	"ride": {"name": "Rides", "stay": [8, 25], "comfort": 2.0, "pull": 1.0},
	"prayer": {"name": "Prayer or darshan", "stay": [2, 6], "comfort": 2.8, "pull": 4.0},
	"platform": {"name": "Waiting", "stay": [10, 40], "comfort": 1.8, "pull": 3.0},
	"rest": {"name": "Resting", "stay": [10, 40], "comfort": 0.8, "pull": 0.6},
}


## the least and most a file may say; the panel has the same or tighter ones
const LIMITS := {"lanes": [1, 60], "secs": [1, 120], "comfort": [0.3, 6], "pull": [0.1, 50], "share": [0, 100], "r": [1, 40], "w": [1, 200], "d": [1, 200], "n": [1, 200], "a": [-10, 10], "side": [-1, 1]}


static func v(p) -> Vector2:
	return Vector2(float(p[0]), float(p[1]))


static func line(i: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in i.p:
		out.append(v(p))
	return out


static func rect(c: Vector2, a: float, w: float, d: float) -> PackedVector2Array:
	var x := Vector2.from_angle(a) * w * 0.5
	var y := Vector2(-sin(a), cos(a)) * d * 0.5
	return PackedVector2Array([c - x - y, c + x - y, c + x + y, c - x + y])


static func disc(c: Vector2, r: float, k := 16) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in k:
		out.append(c + Vector2.from_angle(TAU * i / k) * r)
	return out


static func blank(at: Vector2, title := "New plan") -> Dictionary:
	return {"version": VERSION, "title": title, "note": "", "at": [snappedf(at.x, 0.1), snappedf(at.y, 0.1)], "size": 1024, "start": 17.0, "hours": 3.0, "date": "",
		"people": {"count": 5000, "from": 17.0, "to": 19.0, "rush": 0.5, "inside": 0.0, "leave": "end", "end": 19.5, "within": 15.0, "stay": [60, 150], "early": 0.1, "kids": 0.12, "old": 0.10, "families": 0.6},
		"limit": 4.0, "aware": 0.6, "seed": 7, "next": 1, "items": []}


## a number, a text, a list, a yes or no: the same kind of thing as this one?
static func _like(a, b) -> bool:
	if a is Array and b is Array:
		return b.is_empty() or a.size() == b.size() and a.all(func(q): return q is float or q is int)
	return typeof(a) == typeof(b) or ((a is int or a is float) and (b is int or b is float))


static func _fill(into: Dictionary, from: Dictionary) -> void:
	for k in from:
		if not into.has(k) or not _like(into[k], from[k]):
			into[k] = from[k]


## can this be drawn at all?
static func _sound(i) -> bool:
	if not (i is Dictionary) or not TYPES.has(i.get("type", "")) or not (i.get("p") is Array):
		return false
	if i.type == "service" and not SERVICES.has(i.get("kind", "firstaid")):
		return false
	return i.p.size() >= {"poly": 3, "line": 2, "two": 2, "point": 1}[TYPES[i.type].shape] and i.p.all(func(q): return q is Array and _like(q, [0.0, 0.0]))


## Adds what a newer version expects and an older file doesn't have, and puts right what a file written by hand may have wrong.
## Things nobody can draw are left out; p.lost says how many
static func tidy(p: Dictionary) -> Dictionary:
	var b := blank(v(p.get("at", [0, 0])))
	_fill(p, b)
	_fill(p.people, b.people)
	var had: int = p.items.size()
	p.items = p.items.filter(_sound)
	if p.items.size() < had:
		p.lost = int(p.get("lost", 0)) + had - p.items.size()
	var top := 0
	var seen := {}
	for i: Dictionary in p.items:
		top = maxi(top, int(i.get("id", 0)))
	for i: Dictionary in p.items:
		i.id = int(i.get("id", 0))
		if i.id < 1 or seen.has(i.id):
			top += 1
			i.id = top
		seen[i.id] = true
		i.name = str(i.get("name", ""))
		if i.type == "place" and not PLACES.has(i.get("kind", "")):
			i.kind = "show"
		_fill(i, fresh(i.type, i.get("kind", "")))
		if i.type == "gate":
			i.mode = i.mode if i.mode in ["in", "out", "both", "alarm"] else "in"
			i.check = i.check if CHECKS.has(i.check) else "none"
		for k: String in LIMITS:
			if i.has(k):
				i[k] = clampf(float(i[k]), LIMITS[k][0], LIMITS[k][1])
		for k in ["lanes", "side", "n"]:                   # JSON knows no whole numbers
			if i.has(k):
				i[k] = int(i[k]) if k != "side" or int(i[k]) != 0 else 1
	p.next = maxi(int(p.next), top + 1)
	p.version = VERSION
	p.size = 2048 if int(p.size) > 1024 else 1024
	p.seed = clampi(int(p.seed), 1, 9999)
	p.hours = clampf(p.hours, 0.25, 24.0)
	p.limit = clampf(p.limit, 1.0, 7.0)
	p.people.count = clampi(int(p.people.count), 0, 100000)
	for q: Dictionary in [p.people] + p.items:
		if q.has("stay"):
			q.stay = [float(q.stay[0]), float(q.stay[1])]
	return p


## what a thing of this type has when it is new
static func fresh(type: String, kind := "") -> Dictionary:
	match type:
		"area": return {"fenced": true}
		"gate": return {"mode": "in", "check": "none", "lanes": 1}
		"place":
			var q: Dictionary = PLACES[kind if PLACES.has(kind) else "show"]
			return {"kind": "show", "stay": q.stay.duplicate(), "comfort": q.comfort, "pull": q.pull}
		"home": return {"share": 1.0, "r": 4.0}
		"street", "oneway": return {"w": 6.0}
		"route": return {"w": 4.0}
		"stage": return {"a": 0.0, "w": 12.0, "d": 8.0}
		"tent": return {"a": 0.0, "w": 20.0, "d": 12.0}
		"stall": return {"d": 3.0, "side": 1, "sell": "food"}
		"service": return {"kind": "firstaid", "a": 0.0}
	return {}


static func add(plan: Dictionary, type: String, points: Array, more := {}) -> Dictionary:
	var i := {"id": int(plan.next), "type": type, "name": "", "p": []}
	for q in points:
		i.p.append([snappedf(q[0], 0.01), snappedf(q[1], 0.01)])
	i.merge(fresh(type, more.get("kind", "")))
	i.merge(more, true)
	plan.next = int(plan.next) + 1
	plan.items.append(i)
	return i


static func find(plan: Dictionary, id: int) -> Dictionary:
	for i: Dictionary in plan.items:
		if int(i.id) == id:
			return i
	return {}


## everything drawn, as a rectangle
static func bounds(plan: Dictionary) -> Rect2:
	var r := Rect2(v(plan.at), Vector2.ZERO)
	var first := true
	for i: Dictionary in plan.items:
		for q in i.p:
			if first:
				r = Rect2(v(q), Vector2.ZERO)
				first = false
			r = r.expand(v(q))
	return r


## keeps the square that is worked out (at = its middle, size = 1024 or 2048 m) around everything that is drawn; false = the plan is too large
static func fit(plan: Dictionary) -> bool:
	var r := bounds(plan).grow(30.0)
	var s := 1024 if maxf(r.size.x, r.size.y) < 1000.0 else 2048
	var c := v(plan.at)
	if int(plan.size) != s or not Rect2(c - Vector2.ONE * s * 0.5, Vector2.ONE * s).encloses(r):
		plan.at = [snappedf(r.get_center().x, 8.0), snappedf(r.get_center().y, 8.0)]
		plan.size = s
	return maxf(r.size.x, r.size.y) <= 2040.0


## how many cabins, taps, first aiders ... a service has; 0 = nothing to count
static func units(i: Dictionary) -> int:
	return int(i.get("n", UNITS[i.kind][1])) if i.type == "service" and UNITS.has(i.kind) else 0


## the ground a stage, tent or service takes up, width and depth in metres. Cabins and taps stand in a row; from 13 cabins on in two, back to back
static func foot(i: Dictionary) -> Vector2:
	if i.type != "service":
		return Vector2(float(i.get("w", 0.0)), float(i.get("d", 0.0)))
	var s: Dictionary = SERVICES[i.kind]
	var n := units(i)
	if i.kind == "toilet":
		return Vector2(n * 1.2, 1.5) if n <= 12 else Vector2(ceilf(n / 2.0) * 1.2, 3.1)
	if i.kind == "water":
		return Vector2(maxf(n * 0.6, 1.2), s.d)
	if i.kind in ["ambulance", "fire"]:                  # side by side
		return Vector2(s.w, float(s.d) * maxi(n, 1) + 1.0 * (maxi(n, 1) - 1))
	return Vector2(s.w, s.d)


static func title_of(i: Dictionary) -> String:
	if String(i.get("name", "")) != "":
		return i.name
	match i.type:
		"service": return SERVICES[i.kind].name
		"gate": return {"in": "Way in", "out": "Way out", "both": "Gate", "alarm": "Emergency exit"}[i.mode]
		"place": return PLACES[i.kind].name
	return TYPES[i.type].name


## ------------------------------------------------------------------ what follows from the things on the map

## the solid and open parts of a thing (barriers: see fences()): [["wall" | "free" | "slow", points]]
static func shapes(i: Dictionary) -> Array:
	var out := []
	match i.type:
		"stage":
			out.append(["wall", rect(v(i.p[0]), i.a, i.w, i.d)])
		"stall":
			for r: PackedVector2Array in stalls(i):
				out.append(["wall", r])
		"service":
			var s := foot(i)
			if s.x > 0.0:
				out.append(["wall", rect(v(i.p[0]), i.a, s.x, s.y)])
		"street", "route":
			var l := line(i)
			for k in l.size() - 1:
				var d := (l[k + 1] - l[k]).normalized() * 0.3
				var s := Vector2(-d.y, d.x) / 0.3 * float(i.w) * 0.5
				out.append(["free" if i.type == "street" else "slow", PackedVector2Array([l[k] - d - s, l[k + 1] + d - s, l[k + 1] + d + s, l[k] - d + s])])
	return out


## all barriers of a plan, open where gates stand and tied to their posts: [{line, item}]
static func fences(plan: Dictionary) -> Array:
	var out := []
	var gs := gates(plan)
	for i: Dictionary in plan.items:
		if i.p.size() < 2 or not (i.type == "fence" or (i.type == "area" and i.get("fenced", true) and not i.get("walls", false) and i.p.size() > 2)):
			continue
		var l := line(i)
		var ring: bool = i.type == "area"
		if ring:
			l.append(l[0])
		var total := 0.0
		for k in l.size() - 1:
			total += l[k].distance_to(l[k + 1])
		var cuts := []                                  # [from, to, post at from, post at to] in metres along the line
		for g: Dictionary in gs:
			var a := _along(l, g.a)
			var b := _along(l, g.b)
			if a.y > 4.0 or b.y > 4.0 or absf(a.x - b.x) < 0.3:
				continue
			var one := [a.x, b.x, g.a, g.b] if a.x < b.x else [b.x, a.x, g.b, g.a]
			if ring and one[1] - one[0] > total * 0.5:      # across the point where the ring begins
				cuts.append([-1.0, one[0], one[3], one[2]])
				cuts.append([one[1], total + 1.0, one[3], one[2]])
			else:
				cuts.append(one)
		cuts.sort_custom(func(a, b): return a[0] < b[0])
		var at := 0.0
		var first = null
		for c: Array in cuts:
			if c[0] > at + 0.05:
				var part := _part(l, at, c[0])
				if first != null:
					part.insert(0, first)
				part.append(c[2])
				out.append({"line": part, "item": i})
			at = maxf(at, c[1])
			first = c[3]
		if at < total - 0.05:
			var part := _part(l, at, total)
			if first != null:
				part.insert(0, first)
			out.append({"line": part, "item": i})
	return out


## how far along a line the point closest to p lies, and how far away that is
static func _along(l: PackedVector2Array, p: Vector2) -> Vector2:
	var best := Vector2(0, 1e9)
	var at := 0.0
	for k in l.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, l[k], l[k + 1])
		if q.distance_to(p) < best.y:
			best = Vector2(at + q.distance_to(l[k]), q.distance_to(p))
		at += l[k].distance_to(l[k + 1])
	return best


static func _part(l: PackedVector2Array, from: float, to: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var at := 0.0
	for k in l.size() - 1:
		var s := l[k].distance_to(l[k + 1])
		if s > 0.001 and at + s > from and at < to:
			if out.is_empty():
				out.append(l[k].lerp(l[k + 1], clampf((from - at) / s, 0.0, 1.0)))
			out.append(l[k].lerp(l[k + 1], clampf((to - at) / s, 0.0, 1.0)))
		at += s
	return out


## a row of stalls 3 m wide, five together, then 3.5 m to walk through (NDMA guide: 3 to 4 m between groups of 5 or 6 shops)
static func stalls(i: Dictionary) -> Array:
	var a := v(i.p[0])
	var b := v(i.p[-1])
	var l := a.distance_to(b)
	var d := (b - a) / maxf(l, 0.01)
	var s := Vector2(-d.y, d.x) * float(i.get("side", 1)) * -1.0
	var out := []
	var at := 0.0
	while at + 3.0 <= l + 0.01:
		var k := mini(int((l - at + 0.01) / 3.0), 5)
		out.append(PackedVector2Array([a + d * at, a + d * (at + k * 3.0), a + d * (at + k * 3.0) + s * float(i.d), a + d * at + s * float(i.d)]))
		at += k * 3.0 + 3.5
	return out


static func areas(plan: Dictionary) -> Array:
	var out := []
	for i: Dictionary in plan.items:
		if i.type == "area" and i.p.size() > 2 and out.size() < 30:
			out.append({"id": i.id, "item": i, "name": title_of(i), "zone": [line(i)], "m2": absf(size_of(line(i)))})
	return out


## number of the area (from 1) a point lies in, 0 = none. Later ones lie on top.
static func area_at(plan: Dictionary, p: Vector2) -> int:
	var out := 0
	var l := areas(plan)
	for k in l.size():
		if Geometry2D.is_point_in_polygon(p, l[k].zone[0]):
			out = k + 1
	return out


static func size_of(r: PackedVector2Array) -> float:
	var s := 0.0
	for k in r.size():
		var a := r[k]
		var b := r[(k + 1) % r.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


static func centre(r: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p in r:
		c += p
	return c / maxi(r.size(), 1)


## where people want to be: drawn places, and the fronts of stalls that sell something
static func places(plan: Dictionary) -> Array:
	var out := []
	var stages := []
	for i: Dictionary in plan.items:
		if i.type == "stage":
			stages.append(i)
	for i: Dictionary in plan.items:
		if out.size() >= 24:
			break
		if i.type == "place" and i.p.size() > 2:
			var r := line(i)
			var look := centre(r)
			var near := 160.0
			if i.has("look"):
				look = v(i.look)
				near = 1.0
			for s: Dictionary in stages:
				var d := look.distance_to(v(s.p[0])) if i.kind == "show" else 1e9
				if d < near:
					near = d
					look = v(s.p[0])
			out.append({"id": i.id, "item": i, "name": title_of(i), "zone": [r], "at": look, "pull": float(i.pull), "stay": i.stay, "comfort": float(i.comfort), "kind": i.kind, "stage": near < 160.0})
		elif i.type == "stall" and i.get("sell", "") in PLACES:
			var k: Dictionary = PLACES[i.sell]
			var zone := []
			var l := v(i.p[0]).distance_to(v(i.p[-1]))
			var d := (v(i.p[-1]) - v(i.p[0])) / maxf(l, 0.01)
			var s := Vector2(-d.y, d.x) * float(i.get("side", 1))
			for r: PackedVector2Array in stalls(i):
				zone.append(PackedVector2Array([r[0] + s * 0.6, r[1] + s * 0.6, r[1] + s * 2.8, r[0] + s * 2.8]))
			if zone.is_empty():
				continue
			out.append({"id": i.id, "item": i, "name": title_of(i), "zone": zone, "at": centre(line(i)) - s * 1.5, "pull": float(i.get("pull", k.pull * clampf(l / 30.0, 0.3, 3.0))), "stay": i.get("stay", k.stay), "comfort": float(i.get("comfort", k.comfort)), "kind": i.sell, "stage": false, "front": s})
	return out


static func homes(plan: Dictionary) -> Array:
	var out := []
	for i: Dictionary in plan.items:
		if i.type == "home" and out.size() < 24:
			out.append({"id": i.id, "item": i, "name": title_of(i), "zone": [disc(v(i.p[0]), float(i.r))], "at": v(i.p[0]), "radius": float(i.r) * 0.9, "share": float(i.share)})
	return out


## assembly points: where people go in an evacuation if their way home would lead back through the event
static func refuges(plan: Dictionary) -> Array:
	var out := []
	for i: Dictionary in plan.items:
		if i.type == "service" and i.kind == "assembly" and out.size() < 8:
			out.append({"id": i.id, "item": i, "name": title_of(i), "zone": [disc(v(i.p[0]), 6.0)], "at": v(i.p[0]), "radius": 5.0, "share": 0.0})
	return out


## openings: n points into the area they belong to
static func gates(plan: Dictionary) -> Array:
	var out := []
	var rings := []
	for i: Dictionary in plan.items:
		if i.type == "area" and i.p.size() > 2:
			rings.append(line(i))
	for i: Dictionary in plan.items:
		if i.type != "gate" or i.p.size() < 2 or out.size() >= 63:
			continue
		var a := v(i.p[0])
		var b := v(i.p[-1])
		if a.distance_to(b) < 0.5:
			continue
		var d := (b - a).normalized()
		var nn := Vector2(-d.y, d.x)
		var m := (a + b) * 0.5
		var border := 0                                   # 8 = it opens to the outside of an event area
		for r: PackedVector2Array in rings:
			var one := Geometry2D.is_point_in_polygon(m + nn * 1.2, r)
			var two := Geometry2D.is_point_in_polygon(m - nn * 1.2, r)
			if one != two:
				if two:
					nn = -nn
				border = 8
				break
		if i.get("flip", false):
			nn = -nn
		var secs: float = float(i.get("secs", CHECKS[i.get("check", "none")])) if i.get("check", "none") != "none" and i.mode in ["in", "both"] else 0.0
		out.append({"id": i.id, "item": i, "name": title_of(i), "a": a, "b": b, "n": nn, "w": a.distance_to(b), "service": secs, "lanes": maxi(int(i.get("lanes", 1)), 1), "flags": {"in": 1, "out": 2 | 4, "both": 3 | 4, "alarm": 4}[i.mode] | border})
	return out


## how many people per minute a gate can let through at best
static func most(g: Dictionary) -> float:
	return g.lanes * 60.0 / g.service if g.service > 0.0 else g.w * 82.0


## ------------------------------------------------------------------ for the engine

## goals, homes and gates in the engine's own frame; at = the north-west corner. land says where one can stand.
static func furnish(e: RefCounted, plan: Dictionary, land: Node) -> void:
	var at: Vector2 = land.at
	e.goals = []
	e.homes = []
	e.gates = []
	for q: Dictionary in places(plan):
		var stay: Array = [float(q.stay[0]) * 60.0, float(q.stay[1]) * 60.0]
		var m2 := 0.0
		for r: PackedVector2Array in q.zone:
			m2 += absf(size_of(r))
		e.goals.append({"at": q.at - at, "holds": maxf(m2 * q.comfort, 4.0), "pull": q.pull, "stay": stay, "comfort": q.comfort, "kind": 1 if q.kind in ["show", "prayer", "platform", "rest"] else 0, "area": float(area_at(plan, centre(q.zone[0]))), "spots": spots(q, land)})
	for q: Dictionary in homes(plan) + refuges(plan):
		e.homes.append({"at": q.at - at, "radius": q.radius})
	for q: Dictionary in gates(plan):
		var g := q.duplicate()
		g.a = q.a - at
		g.b = q.b - at
		e.gates.append(g)
	e.aware = float(plan.aware)
	e.par.limit = float(plan.limit)


## where people stand in a place; close to the stage first
static func spots(q: Dictionary, land: Node) -> PackedVector2Array:
	var out := PackedVector2Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(q.id) * 7919
	var all := 0.0
	for r: PackedVector2Array in q.zone:
		all += absf(size_of(r))
	var gap := maxf(1.0 / sqrt(q.comfort * 1.1), sqrt(all / 6000.0))
	for r: PackedVector2Array in q.zone:
		var box := Rect2(r[0], Vector2.ZERO)
		for p in r:
			box = box.expand(p)
		var row := 0
		var y := box.position.y + gap * 0.5
		while y < box.end.y:
			var x := box.position.x + gap * (0.25 + 0.5 * (row & 1))
			while x < box.end.x:
				var p := Vector2(x + rng.randf_range(-0.2, 0.2) * gap, y + rng.randf_range(-0.2, 0.2) * gap)
				if Geometry2D.is_point_in_polygon(p, r) and land.cost_at(p) > 0.0 and not land.kept(p):
					out.append(p)
				x += gap
			y += gap * 0.9
			row += 1
	if q.stage and out.size() > 10:                       # the front fills first
		var near := PackedVector2Array()
		for k in out.size():
			var p := out[rng.randi() % out.size()]
			for j in 2:
				var o := out[rng.randi() % out.size()]
				if o.distance_squared_to(q.at) < p.distance_squared_to(q.at):
					p = o
			near.append(p)
		out.append_array(near)
	for k in out.size():
		out[k] -= land.at
	return out


## everybody who comes, in the engine's format. looks = how many different figures there are per sort of person
static func people(plan: Dictionary, land: Node, e: RefCounted) -> PackedByteArray:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(plan.seed) * 104729 + 17
	var w: Dictionary = plan.people
	var many := int(w.count)
	var start: float = plan.start
	var from := (float(w.from) - start) * 3600.0
	var to := maxf((float(w.to) - start) * 3600.0, from + 60.0)
	var end := (float(w.end) - start) * 3600.0
	var out := PackedByteArray()
	var gs := places(plan)
	var hs := homes(plan)
	if hs.is_empty() or gs.is_empty():
		return out
	out.resize(many * 128)
	var shares := []
	var all := 0.0
	for h: Dictionary in hs:
		all += h.share
		shares.append(all)
	var pulls := []
	var pull := 0.0
	for g: Dictionary in gs:
		pull += g.pull
		pulls.append(pull)
	var i := 0
	var inside := int(many * clampf(float(w.inside), 0.0, 1.0))
	while i < many:
		var size := 1
		if rng.randf() < float(w.families) * 0.62:
			size = [2, 2, 2, 3, 3, 4, 4, 5][rng.randi() % 8]
		size = mini(size, many - i)
		var r := rng.randf() * all
		var home := 0
		while home < shares.size() - 1 and shares[home] < r:
			home += 1
		# most people come before the rush point: a triangle between from and to
		var u := rng.randf()
		var c := clampf(float(w.rush), 0.02, 0.98)
		var born := from + (to - from) * (sqrt(u * c) if u < c else 1.0 - sqrt((1.0 - u) * (1.0 - c)))
		var leave := 0.0
		if w.leave == "end":
			leave = end + pow(rng.randf(), 1.4) * float(w.within) * 60.0
			if rng.randf() < float(w.early):
				leave = lerpf(maxf(born, 0.0) + 900.0, maxf(end, born + 900.0), rng.randf())
			if born > end - 300.0:
				born = end - 300.0 - rng.randf() * 600.0
		else:
			leave = maxf(born, 0.0) + lerpf(float(w.stay[0]), float(w.stay[1]), rng.randf()) * 60.0
		var in_ := i < inside
		var group := rng.randi() & 0x7fffffff
		var goal := 0
		if in_:
			var q := rng.randf() * pull
			while goal < pulls.size() - 1 and pulls[goal] < q:
				goal += 1
		var spots_: PackedVector2Array = e.goals[goal].spots
		var spot: Vector2 = spots_[rng.randi() % spots_.size()] if spots_.size() > 0 else e.goals[goal].at
		var speed := 9.0
		var sorts := []
		for k in size:                                    # 0 man, 1 woman, 2 child, 3 old man, 4 old woman
			var s := rng.randi() % 2
			if size > 2 and k >= 2 and rng.randf() < 0.72:
				s = 2
			elif size == 2 and k == 1 and rng.randf() < float(w.kids):
				s = 2
			elif rng.randf() < float(w.old) * 1.15:
				s = 3 + s
			if size == 2 and k == 1 and s < 2 and rng.randf() < 0.6:
				s = 1 - int(sorts[0]) if sorts[0] < 2 else s
			sorts.append(s)
			speed = minf(speed, clampf(rng.randfn([1.30, 1.24, 1.10, 0.98, 0.92][s], [0.17, 0.16, 0.12, 0.12, 0.12][s]), 0.62, 1.75))
		for k in size:
			var s: int = sorts[k]
			var look := rng.randi() % 16
			var o := Vector2.from_angle(rng.randf() * TAU) * (0.55 + 0.25 * k) if k > 0 else Vector2.ZERO
			if in_ and k > 0:                              # the others of a family stand around the first one, but not behind a wall
				for turn in 8:
					if _free(land, spot, spot + o):
						break
					o = o.rotated(2.4) * (0.9 if turn < 7 else 0.0)
			Engine_.person(out, i + k, {"at": spot + o if in_ else e.homes[home].at, "aim": spot + o if in_ else e.homes[home].at, "state": 2 if in_ else 0, "goal": goal, "home": home,
				"speed": speed * rng.randf_range(0.98, 1.02), "radius": [0.21, 0.20, 0.155, 0.20, 0.195][s] + rng.randf_range(-0.01, 0.01), "born": born + k * 0.7, "leave": leave, "t": leave if in_ else 0.0,
				"seed": rng.randi() & 0x7fffffff, "group": group, "lead": i, "face": rng.randf() * TAU, "kind": s | look << 4 | Crowd.outfit(s, look) << 12})
			if in_:
				out.encode_float((i + k) * 128 + 100, 0.0)
				out.encode_float((i + k) * 128 + 104, 0.0)
		i += size
	return out


## can one step from a to b (in the engine's frame)?
static func _free(land: Node, a: Vector2, b: Vector2) -> bool:
	for k in 5:
		if land.cost_at(land.at + a.lerp(b, (k + 1) / 5.0)) == 0.0:
			return false
	return true


## ------------------------------------------------------------------ files

static func text(plan: Dictionary) -> String:
	return JSON.stringify(plan, "\t", false)


static func from_text(t: String) -> Dictionary:
	var j := JSON.new()                                    # parse_string() would write an error into the log
	var p = j.data if j.parse(t) == OK else null
	if not (p is Dictionary) or not (p.get("items") is Array) or not (p.get("at") is Array) or not _like(p.at, [0.0, 0.0]):
		return {}
	return tidy(p)


static func save(plan: Dictionary, path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text(plan))
	return true


static func read(path: String) -> Dictionary:
	return from_text(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {}


static func file_name(title: String) -> String:
	var out := ""
	for c in title.to_lower():
		out += c if c in "abcdefghijklmnopqrstuvwxyz0123456789" or c.unicode_at(0) > 191 else "-"      # Hindi names stay as they are
	while "--" in out:
		out = out.replace("--", "-")
	out = out.trim_prefix("-").left(60).trim_suffix("-")
	return "plan" if out == "" else (out + "-plan" if out in ["con", "prn", "aux", "nul"] else out)      # names Windows keeps for itself
