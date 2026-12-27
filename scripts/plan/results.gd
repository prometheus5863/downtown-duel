extends RefCounted
## What a plan and a run mean, in numbers and plain words.
## check() looks at a plan before anything has been run (rules of thumb); facts() and findings() at a finished run.
## Every limit that isn't ours names its source, see SOURCES.

const Plan := preload("res://scripts/plan/plan.gd")
const Engine_ := preload("res://scripts/plan/engine.gd")
const Look := preload("res://scripts/plan/look.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const FLOW := 82.0                             ## people per metre of width and minute on level ground (guide)
const STAND := 4.7                             ## people standing per m2, at most (guide)
const EASY := 2.0                              ## a usual limit for events (still)
const DANGER := 5.0                            ## above this people can no longer move by themselves (still)
const CLEAR := 8.0                             ## minutes to leave at the end, at most (guide)
const NARROW := 1.2                            ## metres: the least width of a new way out (guide)
const ROOM := 2.0                              ## people per m2 an open ground is planned for: half a square metre each (hse)
const SOURCES := {
	"guide": ["Guide to Safety at Sports Grounds (Green Guide), 5th edition 2008, Department for Culture, Media and Sport", "https://www.jesip.org.uk/uploads/media/incident_reports_and_inquiries/Guide%20to%20Safety%20at%20Sports%20Grounds.pdf"],
	"still": ["G. Keith Still, Static crowd density and Moving crowd density", "https://gkstill.com/Support/crowd-density/CrowdDensity-1.html"],
	"ndma": ["Managing Crowd at Events and Venues of Mass Gathering, National Disaster Management Authority, Government of India, 2014", "https://sdma.goa.gov.in/sites/default/files/2022-05/managingcrowdsguide.pdf"],
	"hse": ["The event safety guide (HSG195), second edition 1999, Health and Safety Executive, United Kingdom", "https://www.huntingdonshire.gov.uk/media/2746/hse-event-safety-guide.pdf"],
	"irc": ["IRC:103-2012 Guidelines for Pedestrian Facilities, Indian Roads Congress", "https://law.resource.org/pub/in/bis/irc/irc.gov.in.103.2012.pdf"],
	"weidmann": ["U. Weidmann, Transporttechnik der Fussgänger, ETH Zürich 1993 (speed and density), as given in A. Seyfried and others, The fundamental diagram of pedestrian movement revisited", "https://arxiv.org/abs/physics/0506170"],
	"india": ["U. Chattaraj, A. Seyfried, P. Chakroborty, Comparison of pedestrian fundamental diagram across cultures, 2009 (walking speed in India)", "https://arxiv.org/pdf/0903.0149"],
	"rimea": ["RiMEA guideline 3.0.0 for microscopic evacuation analysis (tests of crowd models)", "https://rimea.de/wp-content/uploads/2016/06/rimea_richtlinie_3-0-0_-_d-e.pdf"]}


# ------------------------------------------------------------------ before a run

## people a minute as the plan expects them: {t0 (hours), arrive: [per minute], present: [...], top, peak, peak_at}
static func expected(plan: Dictionary) -> Dictionary:
	var w: Dictionary = plan.people
	var from := float(w.from)
	var to := maxf(float(w.to), from + 1.0 / 60.0)
	var last := (float(w.end) + float(w.within) / 60.0) if w.leave == "end" else to + float(w.stay[1]) / 60.0
	var t0 := minf(from, float(plan.start))
	var many := clampi(int(ceil((maxf(last, to) - t0) * 60.0)) + 2, 2, 2880)
	var n := float(w.count) * (1.0 - float(w.inside))
	var arrive := PackedFloat32Array()
	arrive.resize(many)
	var gone := PackedFloat32Array()
	gone.resize(many)
	var c := clampf(float(w.rush), 0.02, 0.98)
	var share := func(u: float) -> float: return u * u / c if u < c else 1.0 - (1.0 - u) * (1.0 - u) / (1.0 - c)
	for m in many:
		var a := clampf((t0 + m / 60.0 - from) / (to - from), 0.0, 1.0)
		var b := clampf((t0 + (m + 1) / 60.0 - from) / (to - from), 0.0, 1.0)
		arrive[m] = n * (share.call(b) - share.call(a))
	if w.leave == "end":
		var end := (float(w.end) - t0) * 60.0
		for m in many:
			var early: float = float(w.count) * float(w.early) / maxf(end - 15.0, 1.0) if m > 15 and m < end else 0.0
			var u0 := clampf((m - end) / maxf(float(w.within), 1.0), 0.0, 1.0)
			var u1 := clampf((m + 1 - end) / maxf(float(w.within), 1.0), 0.0, 1.0)
			gone[m] = early + float(w.count) * (1.0 - float(w.early)) * (pow(u1, 0.714) - pow(u0, 0.714))
	else:
		var a := float(w.stay[0])
		var b := maxf(float(w.stay[1]), a + 1.0)
		var first := float(w.count) * float(w.inside)
		for m in many:
			if first > 0.0 and m >= a and m < b:
				gone[m] += first / (b - a)
			if arrive[m] > 0.0:
				var k := int(b - a)
				for j in k:
					if m + int(a) + j < many:
						gone[m + int(a) + j] += arrive[m] / k
	var present := PackedFloat32Array()
	present.resize(many)
	var here := float(w.count) * float(w.inside)
	var top := 0.0
	var peak := 0.0
	var peak_at := 0
	for m in many:
		here = maxf(here + arrive[m] - gone[m], 0.0)
		present[m] = here
		top = maxf(top, here)
		if arrive[m] > peak:
			peak = arrive[m]
			peak_at = m
	return {"t0": t0, "arrive": arrive, "present": present, "top": top, "peak": peak, "peak_at": t0 + peak_at / 60.0}


## How many people the ground can take at the same time: the lowest of the room, the ways in within an hour and the ways out within 8 minutes
## (Green Guide, chapter 2). {n, by (which row is the lowest), rows: [{name, n, text, src}]}; empty as long as there is nothing to go by
static func capacity(plan: Dictionary, reach := {}) -> Dictionary:
	var rows := []
	var m2 := 0.0
	for q: Dictionary in Plan.places(plan):
		if q.item.type == "place":
			m2 += absf(Plan.size_of(q.zone[0]))
	if m2 <= 0.0:
		return {}
	rows.append({"name": "Room", "n": m2 * ROOM, "text": "%s m² of places to be, 2 people per m²" % Look.num(m2), "src": "hse"})
	if Plan.areas(plan).any(func(a): return a.item.get("fenced", true)):
		var into := 0.0
		var out_w := 0.0
		var lanes := 0
		for g: Dictionary in Plan.gates(plan):
			if false in reach.get(g.id, []):
				continue
			if g.flags & 1:
				into += Plan.most(g)
				lanes += g.lanes if g.service > 0.0 else 0
			if g.flags & 4:
				out_w += g.w
		if into > 0.0:
			rows.append({"name": "Ways in", "n": into * 60.0, "text": "within one hour%s" % (", on %d lanes" % lanes if lanes > 0 else ""), "src": "guide"})
		rows.append({"name": "Ways out", "n": out_w * FLOW * CLEAR, "text": "within 8 minutes, %.1f m wide in all" % out_w, "src": "guide"})
	var by := 0
	for k in rows.size():
		if rows[k].n < rows[by].n:
			by = k
	return {"n": rows[by].n, "by": rows[by].name, "rows": rows}


## what this many people need, compared with what is on the plan: [{name, have, want, text, src}]. Half of them are counted as women, as the guide says
static func needs(plan: Dictionary) -> Array:
	var top: float = expected(plan).top
	var w: Dictionary = plan.people
	if top < 1.0:
		return []
	var long: bool = (float(w.end) if w.leave == "end" else float(w.to) + float(w.stay[1]) / 60.0) - float(w.from) >= 6.0
	var half := top * 0.5
	var have := {}
	var cooks := 0
	for i: Dictionary in plan.items:
		if i.type == "service":
			have[i.kind] = int(have.get(i.kind, 0)) + Plan.units(i)
		elif i.type == "stall" and i.get("sell", "") == "food":
			for r: PackedVector2Array in Plan.stalls(i):
				cooks += roundi(r[0].distance_to(r[1]) / 3.0)
	var women := ceili(half / (100.0 if long else 120.0))
	var men := ceili(half / (500.0 if long else 600.0))
	var urinals := ceili(half / (150.0 if long else 175.0))
	var aid := maxi(2, ceili(minf(top, 3000.0) / 500.0))
	return [
		{"name": "Toilets", "kind": "toilet", "have": int(have.get("toilet", 0)), "want": women + men, "text": "%d for women and %d for men, for an event of %s 6 hours; %d urinals as well, and a place to wash hands for every five toilets" % [women, men, "more than" if long else "less than", urinals], "src": "hse"},
		{"name": "Drinking water", "kind": "water", "have": int(have.get("water", 0)), "want": ceili(top / 3000.0) + ceili(cooks / 10.0), "text": "taps: one for every 3,000 people%s. That is the least; heat needs far more" % (" and one for every ten food stalls" if cooks > 0 else ""), "src": "hse"},
		{"name": "First aiders", "kind": "firstaid", "have": int(have.get("firstaid", 0)), "want": aid, "text": "two for every 1,000 people up to 3,000, never fewer than two%s" % ("; larger events need more, with ambulances and doctors: ask the hospital" if top > 3000.0 else ""), "src": "hse"}]


## why a gate is of no use (land.reach); "" = it is
static func useless(reach: Dictionary, id: int) -> String:
	var r: Array = reach.get(id, [true, true])
	if not r[0]:
		return "Walls, barriers or buildings of the real town stand between it and the places where people are. Move it to where the ground is open on both sides."
	return "" if r[1] else "Behind it stand walls or buildings on all sides: it leads nowhere. Move it to where one gets on to a street."


## rules of thumb for a plan: [{state: "good" | "warn" | "bad" | "todo", title, text, at (optional), src}]
static func check(plan: Dictionary, land: Node = null) -> Array:
	var out := []
	var add := func(state: String, title: String, text: String, src := "", at = null) -> void: out.append({"state": state, "title": title, "text": text, "src": src, "at": at})
	var areas := Plan.areas(plan)
	var places := Plan.places(plan)
	var homes := Plan.homes(plan)
	var gates := Plan.gates(plan)
	if places.is_empty():
		add.call("todo", "No place to be yet", "Draw where people want to go: an audience, a food court, a queue for darshan.")
	if homes.is_empty():
		add.call("todo", "No arrival point yet", "Set where people come from: streets, bus stands, car parks. They go home the same way.")
	if areas.is_empty():
		add.call("todo", "No event area yet", "Draw the event ground, so that the people on it are counted and an evacuation can be tested.")
	var e := expected(plan)
	var m2 := 0.0
	var first: Variant = null
	for q: Dictionary in places:
		if q.item.type == "place":
			m2 += absf(Plan.size_of(q.zone[0]))
			first = q.at if first == null else first
	if m2 > 0.0:
		var d: float = e.top / m2
		var t := "%s people at the busiest time on %s m² of drawn places: %.1f per m²." % [Look.num(e.top), Look.num(m2), d]
		if d > STAND:
			add.call("bad", "Not enough room", t + " The Green Guide sets 4.7 per m² as the most for people standing; this many need at least %s m²." % Look.num(e.top / STAND), "guide")
		elif d > EASY:
			add.call("warn", "Room for standing people only", t + " Up to 2 per m² is usual for events, 4.7 is the most for people standing.", "still")
		else:
			add.call("good", "Enough room", t, "still")
	var fenced := areas.any(func(a): return a.item.get("fenced", true))
	var into := 0.0
	var lanes := 0
	var out_w := 0.0
	var widest := 0.0
	var ways := []
	for g: Dictionary in gates:
		var why := useless(land.reach if land != null else {}, g.id)
		if why != "":
			add.call("bad", "Nobody gets through %s" % g.name, why, "", (g.a + g.b) * 0.5)
			continue
		if g.flags & 1:
			into += Plan.most(g)
			lanes += g.lanes if g.service > 0.0 else 0
		if g.flags & 4:
			out_w += g.w
			widest = maxf(widest, g.w)
			ways.append(g)
		if g.w < NARROW:
			add.call("bad", "%s is too narrow" % g.name, "%.1f m wide. A way through should be at least 1.2 m wide." % g.w, "guide", (g.a + g.b) * 0.5)
	if fenced and not areas.is_empty():
		if into <= 0.0:
			add.call("todo", "No way in yet", "The event area has a barrier all around it. Put a gate into it.")
		else:
			var q := 0.0                                          # a simple sum: who can't be checked at once waits
			var worst := 0.0
			var when: float = e.t0
			for m in e.arrive.size():
				q = maxf(q + e.arrive[m] - into, 0.0)
				if q > worst:
					worst = q
					when = e.t0 + m / 60.0
			var t := "The ways in let %s people through a minute%s; at the busiest minute (%s) %s arrive." % [Look.num(into), " on %d lanes" % lanes if lanes > 0 else "", Look.clock(e.peak_at), Look.num(e.peak)]
			var wait := worst / into
			if wait < 2.0:
				add.call("good", "Ways in are fast enough", t)
			else:
				add.call("bad" if wait > 20.0 else "warn", "Queues at the ways in", t + " About %s people would wait at %s, the last of them %d minutes." % [Look.num(worst), Look.clock(when), roundi(wait)])
		var need: float = e.top / (FLOW * CLEAR)
		if out_w <= 0.0:
			add.call("bad", "No way out", "Nothing opens to the outside. %s people need ways out of %.1f m width in all." % [Look.num(e.top), need], "guide")
		else:
			var t := "The ways out are %.1f m wide in all, enough for %s people in 8 minutes (82 per metre and minute)." % [out_w, Look.num(out_w * FLOW * CLEAR)]
			if out_w < need:
				add.call("bad", "Ways out too narrow", t + " %s people need %.1f m." % [Look.num(e.top), need], "guide")
			elif out_w - widest < need:
				add.call("warn", "One blocked way out is too many", t + " Without the widest one (%.1f m) it is not enough for %s people." % [widest, Look.num(e.top)], "guide")
			else:
				add.call("good", "Ways out are wide enough", t + " Even without the widest one it is enough.", "guide")
			var c: Vector2 = Plan.centre(areas[0].zone[0])
			var apart := 0.0
			for a: Dictionary in ways:
				for b: Dictionary in ways:
					apart = maxf(apart, absf(((a.a + a.b) * 0.5 - c).angle_to((b.a + b.b) * 0.5 - c)))
			if ways.size() < 2:
				add.call("bad", "Only one way out", "If it is blocked nobody gets out. Plan at least two, on different sides.", "ndma")
			elif apart < deg_to_rad(60.0):
				add.call("warn", "All ways out on one side", "One fire or one jam can block them all. Put one on another side.", "ndma")
			else:
				add.call("good", "Ways out on different sides", "%d ways out, up to %d° apart as seen from the middle." % [ways.size(), roundi(rad_to_deg(apart))])
	if land != null and land.built != null:
		for i: Dictionary in plan.items:
			var worst := 0.0
			for s: Array in Plan.shapes(i):
				if s[0] == "wall":
					worst = maxf(worst, land.in_town(s[1]))
			if worst > 0.12:
				add.call("bad", "No room for %s there" % Plan.title_of(i), "%d %% of it stands in a building, a wall or water of the real town. Move it." % roundi(worst * 100.0), "", Plan.centre(Plan.line(i)))
		for q: Dictionary in places:
			var full := 0.0
			var m2_ := 0.0
			for r: PackedVector2Array in q.zone:
				var a := absf(Plan.size_of(r))
				m2_ += a
				full += a * land.in_town(r)
			if m2_ > 0.0 and full / m2_ > (0.15 if q.kind != "rest" else 0.5):      # a quarter where people live may have houses in it
				add.call("bad" if full / m2_ > 0.4 else "warn", "Buildings stand in %s" % q.name, "%d %% of the ground where people should be is a building, a wall or water." % roundi(full / m2_ * 100.0), "", q.at)
	var have := {}
	for i: Dictionary in plan.items:
		if i.type == "service":
			have[i.kind] = int(have.get(i.kind, 0)) + 1
		if i.type == "route":
			have["route"] = 1
	var miss := []
	for k: Array in [["firstaid", "a first-aid post"], ["water", "drinking water"], ["toilet", "toilets"], ["control", "a control room"], ["info", "an information and lost-and-found point"], ["assembly", "an assembly point"], ["fire", "a fire engine"], ["ambulance", "an ambulance stand"]]:
		if not have.has(k[0]):
			miss.append(k[1])
	if miss.is_empty():
		add.call("good", "All services are on the plan", "First aid, ambulance, water, toilets, control room, information, fire engine, assembly point.", "ndma")
	elif not places.is_empty():
		add.call("todo", "Services not on the plan yet", "Not drawn: %s." % ", ".join(miss), "ndma")
	var few := []
	var enough := []
	for q: Dictionary in needs(plan):
		if have.has(q.kind):
			(few if q.have < q.want else enough).append(q)
	for q: Dictionary in few:
		add.call("warn", "Too few: %s" % String(q.name).to_lower(), "%d on the plan, %d needed (%s)." % [q.have, q.want, q.text], "hse")
	if few.is_empty() and enough.size() == 3:
		add.call("good", "Enough toilets, water and first aiders", "%s." % "; ".join(enough.map(func(q): return "%s: %d on the plan, %d needed" % [q.name, q.have, q.want])), "hse")
	if not have.has("route"):
		if not places.is_empty():
			add.call("todo", "No emergency route yet", "Draw the way that stays free for ambulance and fire engine, from the street to the event ground.", "ndma")
	elif land != null and land.codes != null:
		for i: Dictionary in plan.items:
			if i.type == "route" and i.p.size() > 1:
				var b := blocked(i, land)
				if b.is_empty():
					add.call("good", "%s is free" % Plan.title_of(i), "%s long, %.1f m wide, nothing stands in it." % [Look.metres(length(Plan.line(i))), float(i.w)])
				else:
					add.call("bad", "%s is blocked" % Plan.title_of(i), "Something stands in its way %s." % ("in one place" if b.size() == 1 else "in %d places" % b.size()), "ndma", b[0])
	return out


static func length(l: PackedVector2Array) -> float:
	var s := 0.0
	for k in l.size() - 1:
		s += l[k].distance_to(l[k + 1])
	return s


## where walls, barriers or stalls stand in an emergency route; gates that are open for vehicles are not in the way
static func blocked(i: Dictionary, land: Node) -> Array:
	var out := []
	var l := Plan.line(i)
	var half := float(i.w) * 0.5 - 0.4
	for k in l.size() - 1:
		var d := (l[k + 1] - l[k]).normalized()
		var s := Vector2(-d.y, d.x)
		var long := l[k].distance_to(l[k + 1])
		for a in int(long / 0.5) + 1:
			var hit_ := false
			for b in 7:
				var p := l[k] + d * a * 0.5 + s * lerpf(-half, half, b / 6.0)
				if land.has(p, 1.0) and land.cost_at(p) == 0.0:
					hit_ = true
			var p := l[k] + d * a * 0.5
			if hit_ and (out.is_empty() or out[-1].distance_to(p) > 8.0):
				out.append(p)
	return out


# ------------------------------------------------------------------ after a run

## a name for a spot: the gate or thing it lies at, else the street or quarter
static func name_of(plan: Dictionary, p: Vector2, world: Node = null) -> String:
	var best := 9.0
	var out := ""
	for g: Dictionary in Plan.gates(plan):
		var d := Geometry2D.get_closest_point_to_segment(p, g.a, g.b).distance_to(p)
		if d < best:
			best = d
			var side: float = (p - (g.a + g.b) * 0.5).dot(g.n)
			out = ("just inside %s" if side > 0.6 else "in front of %s") % g.name
	if out != "":
		return out
	for i: Dictionary in plan.items:
		if i.type == "stall" and Geometry2D.get_closest_point_to_segment(p, Plan.v(i.p[0]), Plan.v(i.p[-1])).distance_to(p) < 8.0:
			return "at %s" % Plan.title_of(i)
	for q: Dictionary in Plan.places(plan):
		if q.item.type == "place" and Geometry2D.is_point_in_polygon(p, q.zone[0]):
			return "in %s" % q.name
	var by := _beside(plan, p, 14.0, ["stall", "stage", "tent", "service", "place"])
	if by != "":
		by = ", beside " + by
	for i: Dictionary in plan.items:
		if i.type in ["street", "oneway"] and i.name != "" and _off(Plan.line(i), p) < float(i.get("w", 6.0)) * 0.5 + 0.5:
			return "on %s%s" % [i.name, by]
	for a: Dictionary in Plan.areas(plan):
		if Geometry2D.is_point_in_polygon(p, a.zone[0]):
			return "in %s%s" % [a.name, by]
	for h: Dictionary in Plan.homes(plan):
		if h.at.distance_to(p) < 25.0:
			return "near %s" % h.name
	if by == "":
		by = _beside(plan, p, 10.0, ["area"])
		by = ", beside " + by if by != "" else ""
	if by != "":
		return "outside" + by
	if world != null:
		var w: Array = Streets.where(world, p.x, p.y)
		if w[1] != "":
			return "on %s" % w[1]
		if w[0] != "":
			return "outside, %s" % w[0]
	return "outside"


## how far it is from a line
static func _off(l: PackedVector2Array, p: Vector2) -> float:
	var d := l[0].distance_to(p) if l.size() > 0 else 1e9
	for k in l.size() - 1:
		d = minf(d, Geometry2D.get_closest_point_to_segment(p, l[k], l[k + 1]).distance_to(p))
	return d


## the nearest drawn thing of these kinds within so many metres, "" = none
static func _beside(plan: Dictionary, p: Vector2, near: float, types: Array) -> String:
	var out := ""
	for i: Dictionary in plan.items:
		if i.type in types and i.p.size() > 0:
			var l := Plan.line(i)
			if i.type in ["area", "place"]:
				l.append(l[0])
			var d := _off(l, p)
			if d < near:
				near = d
				out = Plan.title_of(i)
	return out


static func _share(sorted: PackedFloat32Array, q: float) -> float:
	return sorted[clampi(int(sorted.size() * q), 0, sorted.size() - 1)] if sorted.size() > 0 else 0.0


## the numbers of a finished run
static func facts(run: RefCounted, world: Node = null) -> Dictionary:
	var plan: Dictionary = run.plan
	var start: float = plan.start
	var f := {"people": run.count, "gates": [], "places": [], "alarm": run.alarm_at >= 0.0, "start": start, "t0": run.t0}
	var b: PackedFloat32Array = run.people.to_float32_array()
	var u: PackedInt32Array = run.people.to_int32_array()
	var gates := Plan.gates(plan)
	var waits: Array[PackedFloat32Array] = []
	for g in gates:
		waits.append(PackedFloat32Array())
	var came := 0
	var lost := 0
	var left := 0
	var turned := 0
	var all_wait := PackedFloat32Array()
	for i in run.count:
		var o: int = i * 32
		if b[o + 25] >= 0.0:
			came += 1
			all_wait.append(b[o + 30])
		if u[o + 23] & 256:
			turned += 1
		if u[o + 12] in [1, 2, 3, 5]:
			left += 1
		var k: int = (u[o + 31] & 255) - 1
		if k >= 0 and k < waits.size():
			waits[k].append(b[o + 30])
	all_wait.sort()
	f.came = came
	f.turned = turned
	f.left = left
	f.wait = _share(all_wait, 0.5)
	f.wait95 = _share(all_wait, 0.95)
	var last: PackedInt32Array = run.log[-1]
	var many: int = run.log.size()
	for k in gates.size():
		var g: Dictionary = gates[k]
		var q := {"name": g.name, "id": g.id, "mode": g.item.mode, "w": g.w, "lanes": g.lanes if g.service > 0.0 else 0, "most": Plan.most(g), "in": last[Engine_.C_GATES + k * 2], "out": last[Engine_.C_GATES + k * 2 + 1], "best_in": 0.0, "best_out": 0.0, "best_in_at": 0.0, "best_out_at": 0.0,
			"queue": 0, "queue_at": 0.0}
		for t in many:
			var l: PackedInt32Array = run.log[t]
			if l[Engine_.C_QUEUES + k] > q.queue:
				q.queue = l[Engine_.C_QUEUES + k]
				q.queue_at = run.t0 + (t + 1) * 10.0
			if t >= 30:                                          # the best five minutes
				for s in 2:
					var n: int = l[Engine_.C_GATES + k * 2 + s] - run.log[t - 30][Engine_.C_GATES + k * 2 + s]
					var key := "best_out" if s else "best_in"
					if n / 5.0 > q[key]:
						q[key] = n / 5.0
						q[key + "_at"] = run.t0 + (t + 1) * 10.0
			elif t == many - 1:                                  # a short run: from its beginning until the last one was through
				for s in 2:
					var n: int = l[Engine_.C_GATES + k * 2 + s]
					var till := 0
					while run.log[till][Engine_.C_GATES + k * 2 + s] < n:
						till += 1
					q["best_out" if s else "best_in"] = n / maxf((till + 1) / 6.0, 1.0)
		waits[k].sort()
		q.wait = _share(waits[k], 0.5)
		q.wait95 = _share(waits[k], 0.95)
		q.wait_most = _share(waits[k], 1.0)
		f.gates.append(q)
	f.spare = {}                                             # a way in that had room while people waited at another one
	var full: Array = f.gates.filter(func(g): return g.lanes > 0 and g.queue > 40 and g.wait95 > 300.0)
	full.sort_custom(func(x, y): return x.wait95 > y.wait95)
	if full.size() > 0 and not f.alarm:
		var a: int = f.gates.find(full[0])
		var from_ := -1
		var to_ := -1
		for t in many:
			if run.log[t][Engine_.C_QUEUES + a] > full[0].queue * 0.3:
				from_ = t if from_ < 0 else from_
				to_ = t
		for k in gates.size():
			if k != a and gates[k].flags & 1 and to_ - from_ > 30:
				var use: float = (run.log[to_][Engine_.C_GATES + k * 2] - run.log[from_][Engine_.C_GATES + k * 2]) / ((to_ - from_) / 6.0) / Plan.most(gates[k])
				if use < 0.75 and use < f.spare.get("use", 1.0):
					f.spare = {"full": full[0].name, "name": gates[k].name, "id": gates[k].id, "use": use, "at": run.t0 + (from_ + to_) * 5.0}
	var places := Plan.places(plan)
	for k in places.size():
		var top := 0
		var at := 0.0
		for t in many:
			if run.log[t][Engine_.C_GOALS + k] > top:
				top = run.log[t][Engine_.C_GOALS + k]
				at = run.t0 + (t + 1) * 10.0
		var m2 := 0.0
		for r: PackedVector2Array in places[k].zone:
			m2 += absf(Plan.size_of(r))
		f.places.append({"name": places[k].name, "id": places[k].id, "most": top, "at": at, "m2": m2})
	f.peak = 0
	f.peak_at = 0.0
	f.queue = 0
	f.queue_at = 0.0
	f.worst = 0.0
	f.worst_at = 0.0
	for t in many:
		if run.inside[t] > f.peak:
			f.peak = run.inside[t]
			f.peak_at = run.t0 + (t + 1) * 10.0
		if run.queue[t] > f.queue:
			f.queue = run.queue[t]
			f.queue_at = run.t0 + (t + 1) * 10.0
		if run.dense[t] > f.worst:
			f.worst = run.dense[t]
			f.worst_at = run.t0 + (t + 1) * 10.0
	f.where = Vector2.ZERO
	if run.totals.size() > 0:                                # the fullest square metre of all
		var n: int = run.engine.m
		var top := 0.0
		var at := 0
		for k in n * n:
			var d: float = run.totals[k * 4 + 1]
			if d > top:
				top = d
				at = k
		f.worst = maxf(f.worst, top)
		f.where = run.corner + Vector2(at % n + 0.5, at / n + 0.5)
	f.spot = name_of(plan, f.where, world)
	f.tight = []
	for a: Dictionary in run.alerts:
		f.tight.append({"at": a.at, "from": a.from, "to": a.to, "worst": a.worst, "when": a.when, "times": 1})
	f.tight.sort_custom(func(x, y): return x.worst > y.worst)
	var spots := []                                          # the same spot again and again is one, with the time from the first to the last
	for a: Dictionary in f.tight:
		var old: Array = spots.filter(func(q): return q.at.distance_to(a.at) < 10.0)
		if old.is_empty():
			a["name"] = name_of(plan, a.at, world)
			spots.append(a)
		else:
			old[0].from = minf(old[0].from, a.from)
			old[0].to = maxf(old[0].to, a.to)
			old[0].times += 1
	f.tight = spots
	# how long until everybody is out
	f.empty = -1.0
	var from := 0
	var here := 0
	if f.alarm:
		here = run.inside[0] if many > 0 else 0
	elif plan.people.leave == "end":
		from = clampi(int((float(plan.people.end) - start) * 360.0) - 1, 0, maxi(many - 1, 0))
		here = run.inside[from] if many > 0 else 0
	f.here = here
	if here > 0:
		for t in range(from, many):
			if run.inside[t] <= here * (0.0 if f.alarm else 0.01):
				f.empty = (t - from + (1 if f.alarm else 0)) * 10.0
				break
		f.out95 = -1.0
		for t in range(from, many):
			if run.inside[t] <= here * 0.05:
				f.out95 = (t - from + (1 if f.alarm else 0)) * 10.0
				break
	return f


## serious points first, otherwise as they come
static func sorted(list: Array) -> Array:
	var out := []
	for s: String in ["bad", "warn", "todo", "good"]:
		out.append_array(list.filter(func(q): return q.state == s))
	return out


## the same in words: [{state, title, text, at (optional), when (seconds, optional), src}]
static func findings(run: RefCounted, f: Dictionary, world: Node = null) -> Array:
	var out := []
	var plan: Dictionary = run.plan
	var add := func(state: String, title: String, text: String, src := "", at = null, when := -1.0) -> void: out.append({"state": state, "title": title, "text": text, "src": src, "at": at, "when": when})
	var clock := func(s: float) -> String: return Look.clock(float(plan.start) + s / 3600.0)
	if f.alarm:
		var t := "%s people were on the ground when the alarm went at %s." % [Look.num(f.here), clock.call(run.alarm_at)]
		if f.empty < 0.0:
			var rest: int = run.inside[-1] if run.inside.size() > 0 else 0
			add.call("bad", "Not everybody gets out", t + " %s are still inside after %s." % [Look.num(rest), Look.span(run.inside.size() * 10.0)], "guide")
		else:
			var m: float = f.empty / 60.0
			add.call("good" if m <= 5.0 else ("warn" if m <= CLEAR else "bad"), "Everybody is out after %s" % minutes(f.empty), t + " 95 %% are out after %s. Depending on how fast a fire can spread, 2½ to 8 minutes are allowed." % minutes(f.out95), "guide")
		if f.worst > DANGER:
			add.call("bad", "Dangerously tight on the way out", "%.1f people per m² %s." % [f.worst, f.spot], "still", f.where, f.worst_at)
		elif f.worst > float(plan.limit):
			add.call("warn", "Tight on the way out", "%.1f people per m² %s." % [f.worst, f.spot], "still", f.where, f.worst_at)
		else:
			add.call("good", "No crush on the way out", "At most %.1f people per m², %s." % [f.worst, f.spot], "still", f.where, f.worst_at)
		for g: Dictionary in f.gates:
			if useless(run.reach, g.id) != "":
				add.call("bad", "Nobody gets through %s" % g.name, useless(run.reach, g.id), "", _gate_at(plan, g.id))
			elif g.mode in ["out", "both", "alarm"] and f.here > 0 and g.out < f.here * 0.03 and f.gates.size() > 1 and (f.empty < 0.0 or f.empty > 240.0):
				add.call("warn", "%s is hardly used" % g.name, "%s people leave through it. Signs and stewards should lead there." % Look.num(g.out))
		return out
	if f.worst > DANGER:
		add.call("bad", "Dangerously tight: %.1f people per m²" % f.worst, "The fullest spot is %s at %s. Above 5 per m² people can no longer move by themselves." % [f.spot, clock.call(f.worst_at)], "still", f.where, f.worst_at)
	elif f.worst > float(plan.limit):
		add.call("warn", "Tight: %.1f people per m²" % f.worst, "The fullest spot is %s at %s. Your limit is %.1f." % [f.spot, clock.call(f.worst_at), plan.limit], "still", f.where, f.worst_at)
	else:
		add.call("good", "Nowhere too tight", "At most %.1f people per m², %s at %s." % [f.worst, f.spot, clock.call(f.worst_at)], "still", f.where, f.worst_at)
	var waited := false
	for g: Dictionary in f.gates:
		if g.mode in ["in", "both"] and g.in > 0:
			var t := "Up to %s people wait at %s; half of all visitors wait less than %s, one in twenty more than %s." % [Look.num(g.queue), clock.call(g.queue_at), minutes(g.wait), minutes(g.wait95)]
			if g.wait95 > 1200.0:
				add.call("bad", "Long queue at %s" % g.name, t, "", _gate_at(plan, g.id), g.queue_at)
				waited = true
			elif g.wait95 > 480.0:
				add.call("warn", "Queue at %s" % g.name, t, "", _gate_at(plan, g.id), g.queue_at)
				waited = true
	if not f.spare.is_empty():
		add.call("warn", "%s has room" % f.spare.name, "While people queued at %s, %s did only %d %% of what it can. Signs or stewards could send people there." % [f.spare.full, f.spare.name, roundi(f.spare.use * 100.0)], "", _gate_at(plan, f.spare.id), f.spare.at)
	if not waited and f.came > 0 and f.gates.any(func(g): return g.lanes > 0):
		add.call("good", "Short waits at the ways in", "Nineteen of twenty people wait less than %s." % minutes(maxf(f.wait95, 10.0)))
	if plan.people.leave == "end" and f.here > 0:
		if f.empty < 0.0:
			add.call("bad", "The ground does not get empty", "Some people are still there when the calculation ends.")
		else:
			var late: float = f.empty / 60.0 - float(plan.people.within)
			add.call("good" if late < 4.0 else ("warn" if late < CLEAR else "bad"), "Empty %s after the end" % minutes(f.empty), "%s people were there at the end; you planned that they set off within %d minutes." % [Look.num(f.here), int(plan.people.within)])
	if f.turned > 0:
		add.call("bad" if f.turned > f.people * 0.01 else "warn", "%s people found no way in" % Look.num(f.turned), "They turned round and went home. Is a gate missing, or did the way to it get blocked?")
	var stay_out: int = f.people - f.came - f.turned
	if stay_out > f.people * 0.02 and not Plan.areas(plan).is_empty() and f.came > 0:
		add.call("warn", "%s people never got in" % Look.num(stay_out), "They were still waiting or on their way when it was time to go home.")
	for q: Dictionary in run.shut:
		add.call("bad", "Nobody can get to %s" % q.name, "Barriers, walls or buildings close it off on all sides.", "", q.at)
	if f.left > 0:
		add.call("warn", "%s people did not get home" % Look.num(f.left), "They were stuck somewhere at the end. Look for a dead end near a barrier.")
	var used: Array = f.gates.filter(func(g): return g.mode in ["out", "both"])
	var sum := 0
	for g: Dictionary in used:
		sum += g.out
	for g: Dictionary in f.gates:
		if useless(run.reach, g.id) != "":
			add.call("bad", "Nobody gets through %s" % g.name, useless(run.reach, g.id), "", _gate_at(plan, g.id))
	for g: Dictionary in used:
		if used.size() > 1 and sum > 200 and g.out < sum * 0.08 and useless(run.reach, g.id) == "":
			add.call("warn", "%s is hardly used" % g.name, "Only %s of %s people leave through it." % [Look.num(g.out), Look.num(sum)], "", _gate_at(plan, g.id))
	return out


static func _gate_at(plan: Dictionary, id: int) -> Variant:
	var i := Plan.find(plan, id)
	return (Plan.v(i.p[0]) + Plan.v(i.p[-1])) * 0.5 if not i.is_empty() else null


## This run and the other days of the same plan (more() in app.gd). rows for a table: what, this run, lowest, highest; names: the same in full; finds: what to worry
## about although this run went well (evac = it is about the evacuation). f and g: the facts of the run and of its evacuation test ({} = none)
static func swing(plan: Dictionary, f: Dictionary, g: Dictionary, others: Array) -> Dictionary:
	var rows := []
	var names := []
	var finds := []
	var add := func(short: String, name: String, here: float, key: String, say: Callable) -> Dictionary:
		var low := here
		var top := {"v": here}
		for q: Dictionary in others:
			var v: float = q[key] if q[key] >= 0.0 else 1e9                       # -1: not everybody got out
			low = minf(low, v)
			if v > top.v:
				top = {"v": v, "seed": q.seed, "spot": q.spot}
		rows.append([short, say.call(here), say.call(low), say.call(top.v)])
		names.append(name)
		return top
	var tight := func(v: float) -> String: return "%.1f" % v
	var long := func(v: float) -> String: return minutes(v) if v < 1e8 else "not all"
	var w: Dictionary = add.call("Fullest spot, per m²", "People per m² at the fullest spot", f.worst, "worst", tight)
	if w.v > DANGER and f.worst <= DANGER:
		finds.append({"state": "bad", "title": "On another day: dangerously tight", "text": "%.1f people per m² %s with the chance number %d. This run was a lucky one." % [w.v, w.spot, w.seed], "src": "still", "evac": false})
	elif w.v > float(plan.limit) and f.worst <= float(plan.limit):
		finds.append({"state": "warn", "title": "On another day: tight", "text": "%.1f people per m² %s with the chance number %d. Your limit is %.1f." % [w.v, w.spot, w.seed, plan.limit], "src": "still", "evac": false})
	add.call("Most at the same time", "Most people at the same time", f.peak, "peak", func(v: float) -> String: return Look.num(v))
	if f.wait95 >= 10.0 or others.any(func(q): return q.wait95 >= 10.0):
		add.call("Waiting time", "One in twenty waits longer than", f.wait95, "wait95", long)
	if not g.is_empty() and others.all(func(q): return q.at >= 0.0):
		var here: float = g.empty if g.empty >= 0.0 else 1e9
		w = add.call("Everybody out after", "After an alarm everybody is out in", here, "out", long)
		if w.v > CLEAR * 60.0 and here <= CLEAR * 60.0:
			finds.append({"state": "bad", "title": "On another day the way out takes too long", "text": ("Not everybody gets out" if w.v > 1e8 else "Everybody is out only after %s" % minutes(w.v)) + " with the chance number %d. The guide allows 8 minutes at most." % w.seed, "src": "guide", "evac": true})
		add.call("Fullest on the way out", "People per m² at the fullest spot on the way out", g.worst, "out_worst", tight)
	var seeds := [int(plan.seed)] + others.map(func(q): return int(q.seed))
	return {"rows": rows, "names": names, "finds": finds, "text": "%d days with the chance numbers %s. Plan for the highest numbers, not for the day you happened to see." % [seeds.size(), ", ".join(seeds.map(func(v): return str(v)))]}


static func minutes(s: float) -> String:
	if s < 0.0:
		return "–"
	return "%d s" % roundi(s) if s < 60.0 else ("%d:%02d min" % [int(s) / 60, int(s) % 60] if s < 600.0 else "%d min" % roundi(s / 60.0))


## the nearest real help, as the crow flies: [[kind, name, metres, place]]
static func help(p: Vector2) -> Array:
	var out := []
	for k: Array in [["hospital", "Hospital"], ["fire_station", "Fire station"], ["police", "Police"]]:
		var best := 1e9
		var a: Array = []
		for q: Array in Streets.places:
			if q[3] == k[0]:
				var d := p.distance_to(Vector2(q[0], q[1]))
				if d < best and String(q[4]) + String(q[5]) != "":
					best = d
					a = q
		if not a.is_empty():
			out.append([k[1], a[4] if a[4] != "" else a[5], best, Vector2(a[0], a[1])])
	return out
