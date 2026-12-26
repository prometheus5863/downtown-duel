extends RefCounted
## Households and what they own. A home = {t: town, plot: index into world.json plots (-1 = a rented room), who: [people],
## items: [[asset, month it was got, condition 1..0, whose it was, why]], since: month, fill: {need: how much}}.
## People buy from data/assets.json by the pull of each thing on who they are; things wear out, are mended or break,
## come along when people move, and go to the children in the end.

const Data := preload("res://scripts/data.gd")
const Minds := preload("res://scripts/sim/minds.gd")
const ROOM := 15                                   ## things per home
const TREES := ["tree_mango", "tree_haldu", "tree_deodar"]


static func found(sim, p: Dictionary, bring: Array = []) -> Dictionary:
	leave(sim, p)
	var id: int = sim.s.next
	sim.s.next = id + 1
	var h := {"id": id, "t": p.town, "plot": _pick_plot(sim, p), "who": [p.id], "items": bring, "since": sim.s.month, "age": sim.s.age, "fill": {}}
	sim.s.homes[id] = h
	p.home = id
	_fill(h)
	return h


static func home_of(sim, p: Dictionary) -> Dictionary:
	return sim.s.homes.get(p.get("home", 0), {})


## Quiet people like the edge of town, outgoing ones the middle, warm ones live near friends.
static func _pick_plot(sim, p: Dictionary) -> int:
	var T: Dictionary = sim.towns[p.town]
	var plots: Array = T.get("plots", [])
	var used := {}
	var pals := []
	for h in sim.s.homes.values():
		if h.t == p.town and h.plot >= 0:
			used[h.plot] = true
			for w in h.who:
				if float(p.fr.get(w, 0.0)) > 25.0:
					pals.append(h.plot)
	var free := []
	var force := []
	for i in plots.size():
		if used.has(i):
			continue
		var at := Vector2(plots[i][0], plots[i][1])
		var f: float = -p.tr[0] * (at.distance_to(Vector2(T.pos[0], T.pos[1])) / float(T.r) - 0.7)
		for q in pals:
			f += maxf(0.5 - at.distance_to(Vector2(plots[q][0], plots[q][1])) * 0.015, 0.0) * (0.6 - 0.4 * p.tr[2])
		free.append(i)
		force.append(f)
	return -1 if free.is_empty() else free[Minds.choose(sim, p, force, 300)]


static func leave(sim, p: Dictionary) -> void:
	var h := home_of(sim, p)
	p.home = 0
	if h.is_empty():
		return
	h.who.erase(p.id)
	if h.who.is_empty():
		sim.s.homes.erase(h.id)


static func join(sim, p: Dictionary, h: Dictionary, bring: Array = []) -> void:
	leave(sim, p)
	p.home = h.id
	h.who.append(p.id)
	for it in bring:
		if h.items.size() < ROOM:
			h.items.append(it)
	_fill(h)


## The few things someone can't leave behind: heirlooms first, then what suits them best. They leave the home's list.
static func pack_up(p: Dictionary, h: Dictionary, n: int) -> Array:
	var A := Data.table("assets")
	var list: Array = h.items.filter(func(it): return not it[0] in TREES)
	list.sort_custom(func(a, b): return _love(p, a, A) > _love(p, b, A))
	list = list.slice(0, n)
	for it in list:
		h.items.erase(it)
	return list


static func _love(p: Dictionary, it: Array, A: Dictionary) -> float:
	return Minds.pull(p.tr, A[it[0]].like) + (1.6 - 0.6 * p.tr[2] if it[3] != "" else 0.0)


## Someone moved to another town with `going` (their partner and children).
static func moved(sim, p: Dictionary, going: Array) -> void:
	var old := home_of(sim, p)
	var bring: Array = pack_up(p, old, 5) if old else []
	if old:
		for it in old.items:                        # what stays behind is sold, if nobody else lives there
			if old.who.size() <= going.size():
				p.wealth += 3.0
	var h := found(sim, p, bring)
	for x in going:
		if x.id != p.id:
			join(sim, x, h)


static func married(sim, a: Dictionary, b: Dictionary) -> void:
	var ha := home_of(sim, a)
	var hb := home_of(sim, b)
	var own := func(p, h): return h and h.t == p.town and not p.pa.any(func(x): return x in h.who)
	if own.call(a, ha) and a.town == b.town:
		join(sim, b, ha, pack_up(b, hb, 3) if hb and not hb == ha else [])
	elif own.call(b, hb) and a.town == b.town:
		join(sim, a, hb, pack_up(a, ha, 3) if ha else [])
	else:
		var bring := gift(sim, a, ha) + gift(sim, b, hb)
		join(sim, b, found(sim, a, bring))


## Parents give something from the house when a child sets up on their own.
static func gift(sim, p: Dictionary, h: Dictionary) -> Array:
	if h.is_empty():
		return []
	var out := pack_up(p, h, 1)
	for it in out:
		if it[3] == "":
			for x in p.pa:
				if sim.s.people.has(x) and x in h.who:
					it[3] = sim.s.people[x].name
	_fill(h)
	return out


## Death: things go to the child who was closest, orphans are taken in.
static func passed(sim, p: Dictionary) -> void:
	var h := home_of(sim, p)
	if h.is_empty():
		return
	var adults: Array = h.who.filter(func(w): return w != p.id and sim.s.people.has(w) and sim.age_of(sim.s.people[w]) >= 17)
	if adults.is_empty():
		var heir := {}
		for c in p.ch:
			if sim.s.people.has(c) and not c in h.who and (heir.is_empty() or p.fr.get(c, 0.0) > p.fr.get(heir.id, 0.0)):
				heir = sim.s.people[c]
		if heir and home_of(sim, heir):
			var hh := home_of(sim, heir)
			var kept := pack_up(p, h, 3)
			for it in kept:
				if it[3] == "":
					it[3] = p.name
				hh.items.push_front(it)
			while hh.items.size() > ROOM:
				hh.items.pop_back()
			_fill(hh)
			if kept:
				sim.diary(heir, "Kept %s's %s." % [p.name, Data.table("assets")[kept[0][0]].name.to_lower()])
		for w in h.who.duplicate():
			if w != p.id and sim.s.people.has(w):
				var kid: Dictionary = sim.s.people[w]
				var by := _guardian(sim, kid, p)
				if by:
					if by.town != kid.town:
						sim._relocate(kid, by.town)
					join(sim, kid, home_of(sim, by))
					sim._like(kid, by, 45.0)
					sim.diary(kid, "Taken in by %s." % by.name)
					sim.news("%s has taken in %s, %d." % [by.name, kid.name, sim.age_of(kid)], "love", by.town)
	leave(sim, p)


static func _guardian(sim, kid: Dictionary, dead: Dictionary) -> Dictionary:
	for x in kid.pa + dead.ch + dead.pa:
		if x != dead.id and sim.s.people.has(x) and sim.age_of(sim.s.people[x]) >= 19 and home_of(sim, sim.s.people[x]):
			return sim.s.people[x]
	var best := {}
	var top := -9.0
	for x in sim.folk(dead.town):                      # else the warmest neighbour with room
		var o: Dictionary = sim.s.people[x]
		if sim.age_of(o) >= 24 and o.id != dead.id and home_of(sim, o):
			var v: float = -o.tr[2] + o.rep + o.k * 0.5
			if v > top:
				top = v
				best = o
	return best


static func born(sim, c: Dictionary, mother: Dictionary) -> void:
	var h := home_of(sim, mother)
	if h.is_empty():
		return
	c.home = h.id
	h.who.append(c.id)
	if h.plot >= 0 and h.items.filter(func(it): return it[0] in TREES).size() < 2:
		var A := Data.table("assets")
		var i := Minds.choose(sim, mother, TREES.map(func(t): return Minds.pull(mother.tr, A[t].like)), 320)
		h.items.append([TREES[i], sim.s.month, 1.0, c.name, "planted the day %s was born" % String(c.name).get_slice(" ", 0)])
		sim.diary(c, "A %s was planted for %s." % [A[TREES[i]].name.to_lower(), String(c.name).get_slice(" ", 0)])
	_fill(h)


# ------------------------------------------------------------------ one month

static func month(sim) -> void:
	var A := Data.table("assets")
	for id in sim.s.homes.keys():
		var h: Dictionary = sim.s.homes[id]
		if (int(id) + int(sim.s.month)) % 3:                # each home once a quarter
			continue
		var changed := false
		for it in h.items.duplicate():
			it[2] = float(it[2]) - 0.25 / float(A[it[0]].years)
			if it[2] <= 0.0:
				changed = true
				var fixer := _fixer(sim, h)
				if fixer and (it[3] != "" or A[it[0]].years > 8) and sim.s.towns[h.t].stock.tools > 0.4:
					it[2] = 0.7                          # mended; heirlooms always, if somebody can
					sim.s.towns[h.t].stock.tools -= 0.15
				else:
					h.items.erase(it)
					if it[3] != "" and h.who:
						sim.diary(sim.s.people[h.who[0]], "%s's %s finally fell apart." % [it[3], A[it[0]].name.to_lower()])
		if sim.rnd(id, 330) < 0.45 and h.items.size() < ROOM:
			changed = _shop(sim, h, A) or changed
		if changed:
			_fill(h)


static func _fixer(sim, h: Dictionary) -> bool:
	for w in h.who:
		if sim.s.people.has(w):
			var p: Dictionary = sim.s.people[w]
			if sim.age_of(p) > 15 and (p.job == "artisan" or sim.rnd(w, 331) < 0.45 + 0.35 * p.tr[2] + 0.2 * p.tr[3]):
				return true
	return false


static var _offer := {}


## What can be bought in an age.
static func on_offer(age: int) -> Array:
	if not _offer.has(age):
		var A := Data.rows("assets")
		_offer[age] = A.keys().filter(func(id): return A[id].spot != "tree" and age >= A[id].ages[0] and age <= A[id].ages[1])
	return _offer[age]


static func cost(sim, a: Dictionary, t: String) -> float:
	var c := 1.0
	for g in a.made:
		c += float(a.made[g]) * float(sim.s.towns[t].price[g]) * 1.3
	return c


## One member of the family goes shopping. Every candidate gets a force; saving the money is an option too.
static func _shop(sim, h: Dictionary, A: Dictionary) -> bool:
	var p := {}
	for w in h.who:
		if sim.s.people.has(w):
			var o: Dictionary = sim.s.people[w]
			if sim.age_of(o) >= 17 and (p.is_empty() or o.wealth + sim.rnd(w, 332) * 60.0 > p.wealth):
				p = o
	if p.is_empty() or p.wealth < 14.0:
		return false
	var need: Dictionary = Minds.needs(sim, p, h)
	var keys := on_offer(int(sim.s.age))
	var stock: Dictionary = sim.s.towns[h.t].stock
	var options := []
	var forces := [0.75 + 0.25 * p.tr[3] - minf(p.wealth * 0.002, 0.5)]          # keep the money
	var why := [""]
	for k in 10:
		var id: String = keys[int(sim.rnd(p.id, 340 + k) * keys.size())]
		if id in options:
			continue
		var a: Dictionary = A[id]
		var n := 0
		for it in h.items:
			n += int(it[0] == id)
		var c := cost(sim, a, h.t)
		if n >= int(a.most) or c > p.wealth * 0.55 or a.made.keys().any(func(g): return float(stock[g]) < float(a.made[g])):
			continue
		if a.spot == "top" and not h.items.any(func(it): return it[0] in ["table", "workbench", "workbench2", "nightstand", "bench", "crate", "barrel"]):
			continue
		# the forces
		var parts := {"like": 0.9 * Minds.pull(p.tr, a.like), "need": 1.25 * need[a.need], "job": 0.75 if p.job in a.jobs else 0.0, "seen": 0.0}
		for f in p.fr:                                   # what friends have, the practical want too
			if p.fr[f] > 30.0 and sim.s.people.has(f):
				var fh := home_of(sim, sim.s.people[f])
				if fh and fh.id != h.id and fh.items.any(func(it): return it[0] == id):
					parts.seen = 0.45 - 0.35 * p.tr[1]
					break
		var f: float = parts.like + parts.need + parts.job + parts.seen - 1.6 * c / p.wealth - 0.45 * n
		options.append(id)
		forces.append(f)
		var top := "need"
		for x in parts:
			if parts[x] > parts[top]:
				top = x
		var axis := 0
		for x in 4:
			if p.tr[x] * a.like[x] > p.tr[axis] * a.like[axis]:
				axis = x
		why.append({"like": Minds.LIKES[axis][int(p.tr[axis] > 0.0)], "need": "wanted %s" % {"comfort": "some comfort", "company": "guests", "work": "it for work",
			"beauty": "something to look at", "meaning": "something of their own", "food": "to eat better"}[a.need], "job": "a %s needs one" % sim.jobs.get(p.job, {"name": "person"}).name.to_lower(), "seen": "a friend has one"}[top])
	var i := Minds.choose(sim, p, forces, 360)
	if i <= 0:
		return false
	var got: String = options[i - 1]
	var c2 := cost(sim, A[got], h.t)
	p.wealth -= c2
	sim.s.towns[h.t].coins += c2 * 0.15
	for g in A[got].made:
		stock[g] = maxf(float(stock[g]) - float(A[got].made[g]), 0.0)
	h.items.append([got, sim.s.month, 1.0, "", "%s: %s" % [String(p.name).get_slice(" ", 0), why[i]]])
	if A[got].years >= 40:
		sim.diary(p, "Bought a %s (%s)." % [A[got].name.to_lower(), why[i]])
	return true


static func _fill(h: Dictionary) -> void:
	var A := Data.table("assets")
	h.fill = {}
	for it in h.items:
		var a: Dictionary = A[it[0]]
		h.fill[a.need] = h.fill.get(a.need, 0.0) + (0.5 + 0.5 * float(it[2])) * (1.4 if it[3] != "" else 1.0)


# ------------------------------------------------------------------ where things stand in the yard

const HALF := Vector2(3.4, 2.9)                    ## half size of a plot; +y (z in the world) is the side by the path
const BACK := -1.35                                ## the house (hut.gd) stands behind this line
const HUT_Z := -3.0


## [[asset, x, y, z, yaw, scale, item index]] around the plot's centre. Things push each other apart, the owner's nature pulls:
## outgoing people drag the furniture to the path, private ones to the back, orderly ones line it up, others don't.
static func layout(sim, h: Dictionary) -> Array:
	var A := Data.table("assets")
	var tr := [0.0, 0.0, 0.0, 0.0]
	var n := 0
	for w in h.who:
		if sim.s.people.has(w) and sim.age_of(sim.s.people[w]) >= 17:
			for i in 4:
				tr[i] += sim.s.people[w].tr[i]
			n += 1
	for i in 4:
		tr[i] /= maxf(n, 1)
	var roll := func(i: int, k: int) -> float: return fposmod(sin(float(h.id) * 12.9898 + i * 78.233 + k * 37.719) * 43758.5453, 1.0)
	var pos := []
	var slot := []
	var rad := []
	var yaw := []
	var body := []                                  # indices that take part in the pushing
	var edge := 0
	var trees := 0
	for i in h.items.size():
		var a: Dictionary = A[h.items[i][0]]
		var at := Vector2.ZERO
		var y: float = 0.0
		match String(a.spot):
			"front": at = Vector2(lerpf(-2.0, 2.0, roll.call(i, 1)), 1.3)
			"back": at = Vector2(lerpf(-2.6, 2.6, roll.call(i, 1)), -0.9)
			"side": at = Vector2(2.4 if roll.call(i, 1) > 0.5 else -2.4, lerpf(-0.6, 1.2, roll.call(i, 2)))
			"tree":
				at = Vector2(-3.7 if trees == 0 else 3.7, -3.6)
				trees += 1
				y = roll.call(i, 4) * TAU
			"edge":                                       # along the sides, then the front corners; the way in stays free
				var k := edge
				edge += 1
				var fence: bool = a.size[0] > 1.6 and a.size[2] < 0.6
				if k < 6:
					at = Vector2(-HALF.x if k % 2 else HALF.x, -0.6 + 1.75 * (k / 2))
					y = PI / 2 if fence else 0.0
				else:
					at = Vector2(-2.3 if k % 2 else 2.3, HALF.y + 0.4 * ((k - 6) / 2))
				if not fence:
					at += Vector2(roll.call(i, 5) - 0.5, roll.call(i, 6) - 0.5) * (0.7 - 0.5 * tr[3])
					y = roll.call(i, 7) * TAU * (0.5 - 0.5 * tr[3])
		if not a.spot in ["edge", "tree", "top"]:
			at.y += 0.7 * tr[0] * (1.0 if a.need == "company" or a.spot != "back" else 0.3)
			at += Vector2(roll.call(i, 5) - 0.5, roll.call(i, 6) - 0.5) * 1.3 * clampf(0.5 - 0.5 * tr[3], 0.0, 1.0)
			y = (roll.call(i, 7) - 0.5) * 1.6 * clampf(0.45 - 0.55 * tr[3], 0.0, 1.0)
			if tr[3] > 0.25:
				at = at.snapped(Vector2(0.85, 0.85))
			if a.spot == "side":
				y += -PI / 2 if at.x > 0.0 else PI / 2
			body.append(i)
		pos.append(at)
		slot.append(at)
		rad.append(clampf(maxf(a.size[0], a.size[2]) * 0.5, 0.18, 1.5))
		yaw.append(y)
	# chairs and stools gather round the table
	var hub := -1
	for i in body:
		if h.items[i][0] == "table" or (hub < 0 and h.items[i][0] in ["bench", "keg", "cauldron"]):
			hub = i
	for step in 36:
		for i in body:
			var f: Vector2 = (slot[i] - pos[i]) * 0.10
			if hub >= 0 and i != hub and h.items[i][0] in ["chair", "stool"]:
				var d: Vector2 = pos[hub] - pos[i]
				f = d.normalized() * (d.length() - rad[hub] - 0.35) * 0.25
				yaw[i] = atan2(d.x, d.y)
			for j in body:
				if j != i:
					var d2: Vector2 = pos[i] - pos[j]
					var gap: float = rad[i] + rad[j] + 0.12 - d2.length()
					if gap > 0.0:
						f += (d2.normalized() if d2.length() > 0.01 else Vector2.RIGHT.rotated(i)) * gap * 0.5
			pos[i] = (pos[i] + f).clamp(Vector2(-HALF.x + 0.4, BACK + minf(rad[i], 0.6)), HALF - Vector2(0.4, 0.0))
	var out := []
	var tops := []
	for i in body:
		if h.items[i][0] in ["table", "workbench", "workbench2", "nightstand", "bench", "crate", "barrel"]:
			tops.append(i)
	var put := {}
	for i in h.items.size():
		var a: Dictionary = A[h.items[i][0]]
		var size: float = a.scale
		if a.spot == "top":
			if tops.is_empty():
				continue
			var t: int = tops[i % tops.size()]
			var ta: Dictionary = A[h.items[t][0]]
			var c: int = put.get(t, 0)
			if c > 2:
				continue
			put[t] = c + 1
			var off := Vector2((c - 1) * ta.size[0] * 0.3, 0).rotated(-yaw[t])
			out.append([h.items[i][0], pos[t].x + off.x, ta.low + ta.size[1] - a.low, pos[t].y + off.y, yaw[t] + roll.call(i, 8), size, i])
			continue
		if a.spot == "tree":                               # planted small, grown in about 25 years
			size *= clampf(0.12 + 0.88 * float(sim.s.month - h.items[i][1]) / 300.0, 0.12, 1.0)
		out.append([h.items[i][0], pos[i].x, -minf(a.low, 0.0) if not a.spot in ["edge", "tree"] else 0.0, pos[i].y, yaw[i], size, i])
	return out
