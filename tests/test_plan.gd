extends SceneTree
## The planner without its screen: plans and their files, gates and barriers, what the plan's own numbers say, positions on the earth.
const Harness := preload("res://tests/harness.gd")
const Plan := preload("res://scripts/plan/plan.gd")
const Results := preload("res://scripts/plan/results.gd")
const Earth := preload("res://scripts/plan/earth.gd")
const Look := preload("res://scripts/plan/look.gd")
const Land := preload("res://scripts/plan/land.gd")
var t: Harness


## what Plan.people() asks of the engine
class Stub extends RefCounted:
	var goals := [{"spots": PackedVector2Array(), "at": Vector2.ZERO}]
	var homes := [{"at": Vector2.ZERO, "radius": 4.0}]


func _init() -> void:
	t = Harness.new(self, 60.0)
	await process_frame
	_earth()
	_files()
	_things()
	_numbers()
	_checks()
	_ways()
	_people()
	_examples()
	t.finish()


## a ground of 50 x 40 m with a place of 40 x 25 m, one gate in the south with checks and one way out in the north
func _ground(count := 1500) -> Dictionary:
	var p := Plan.blank(Vector2(1575, -1425), "Test")
	p.people.count = count
	Plan.add(p, "area", [[1550, -1445], [1600, -1445], [1600, -1405], [1550, -1405]], {"name": "Ground"})
	Plan.add(p, "place", [[1555, -1440], [1595, -1440], [1595, -1415], [1555, -1415]])
	Plan.add(p, "gate", [[1570, -1405], [1576, -1405]], {"mode": "in", "check": "ticket", "lanes": 6})
	Plan.add(p, "gate", [[1570, -1445], [1576, -1445]], {"mode": "out"})
	Plan.add(p, "home", [[1573, -1380]], {"name": "Road"})
	return p


func _earth() -> void:
	# worked out with PROJ (EPSG:32644 to EPSG:4326)
	var off := 0.0
	for q: Array in [[0, 0, 29.21829587, 79.51299896], [1678, 432, 29.21458880, 79.53031319], [-9000, 18000, 29.05483263, 79.42291657], [10000, -10000, 29.30962933, 79.61463749]]:
		var p := Earth.position(Vector2(q[0], q[1]))
		off = maxf(off, maxf(absf(p[0] - q[2]), absf(p[1] - q[3])) * 111320.0)
		off = maxf(off, Earth.from_position(q[2], q[3]).distance_to(Vector2(q[0], q[1])))
	t.ok(off < 0.02, "positions agree with PROJ, both ways", "%.3f m off" % off)
	var want := Vector2(1678, 432)
	var good := true
	for s: String in ["29.214589, 79.530313", "29.214589 79.530313", " 29.214589;79.530313 ", "29.214589° N, 79.530313° E"]:
		var p = Earth.read(s)
		good = good and p is Vector2 and p.distance_to(want) < 0.3
	t.ok(good, "a position copied from a phone is understood")
	t.ok(Earth.read("Nainital Road") == null and Earth.read("29, 79") == null, "other words are not taken for a position")
	t.ok(Earth.read(Earth.text(want)).distance_to(want) < 1.2, "what the planner writes it can read again")


func _files() -> void:
	for q: String in ["", "[1, 2]", "{\"items\": 3}", "{\"items\": [], \"at\": \"here\"}", "{\"at\": [0, 0]"]:
		t.ok(Plan.from_text(q).is_empty(), "not a plan: %s" % (q if q != "" else "an empty file"))
	var p := Plan.from_text(JSON.stringify({"at": [1575, -1425], "title": 5, "people": {"count": "many", "from": 18}, "hours": 900, "items": [
		{"type": "home", "p": [[1600, -1450]]}, {"type": "home", "p": [[1560, -1450]], "id": 1, "r": 0, "share": "x"},
		{"type": "gate", "p": [[1550, -1400], [1555, -1400]], "mode": "sideways", "check": "nose", "lanes": -4},
		{"type": "area", "p": [[1530, -1470], [1620, -1470], [1620, -1350]]}, {"type": "area", "p": [[1, 2]]}, {"type": "dragon", "p": [[1, 2]]}, "nonsense",
		{"type": "place", "p": [[1540, -1460], [1600, -1460], [1600, -1400]], "kind": "disco"}, {"type": "service", "p": [[1580, -1420]], "kind": "bank"},
		{"type": "stage", "p": [[1590, -1440]], "w": null}, {"type": "stall", "p": [[1600, -1400], [1610, -1400]], "side": 0}, {"type": "note", "p": [[1580, "a"]]}]}))
	t.eq([p.items.size(), int(p.get("lost", 0))], [7, 5], "what can't be drawn is left out and counted")
	t.ok(p.items[0].id != p.items[1].id and p.items[0].id > 0, "every thing has a number of its own")
	t.eq([p.items[1].r, p.items[1].share, p.items[2].mode, p.items[2].check, p.items[2].lanes, p.items[4].kind, p.items[5].w, p.items[6].side], [1.0, 1.0, "in", "none", 1, "show", 12.0, 1], "wrong or missing details get the usual ones")
	t.eq([p.people.count, p.people.from, p.hours, p.title], [5000, 18.0, 24.0, "New plan"], "so do the numbers of the event")
	var g := _ground()
	t.eq(Plan.text(Plan.from_text(Plan.text(g))), Plan.text(Plan.tidy(g)), "a plan comes back from its file unchanged")
	t.eq(["Holi, 2027: Mela!", "मेला 2027", "...", "Con"].map(Plan.file_name), ["holi-2027-mela", "मेला-2027", "plan", "con-plan"], "names of files, also in Hindi")


func _things() -> void:
	var p := _ground()
	var gs := Plan.gates(p)
	t.ok(gs.size() == 2 and gs[0].n.is_equal_approx(Vector2(0, -1)) and gs[1].n.is_equal_approx(Vector2(0, 1)), "gates know which side is inside")
	var turned := _ground()
	turned.items[0].p.reverse()
	turned.items[2].p.reverse()
	t.ok(Plan.gates(turned)[0].n.is_equal_approx(Vector2(0, -1)), "whichever way round they were drawn")
	t.eq([Plan.most(gs[0]), Plan.most(gs[1])], [6 * 60.0 / 5.5, 6 * 82.0], "people a minute: lanes with checks, or the width")
	var long := 0.0
	for f: Dictionary in Plan.fences(p):
		long += Results.length(f.line)
	t.ok(absf(long - (180.0 - 12.0)) < 0.1, "the barrier leaves the gates open", "%.1f m" % long)
	Plan.add(p, "gate", [[1550, -1408], [1550, -1402]], {"mode": "alarm"})      # half of it hangs over the corner where the border begins
	t.ok(Plan.fences(p).size() >= 2, "a gate at a corner doesn't break the barrier")
	t.eq([Plan.area_at(p, Vector2(1575, -1425)), Plan.area_at(p, Vector2(1500, -1425))], [1, 0], "inside and outside")
	t.eq([Plan.fit(p), p.size], [true, 1024], "a small plan is worked out on 1 km")
	Plan.add(p, "home", [[2700, -1400]])
	t.eq([Plan.fit(p), p.size], [true, 2048], "a longer one on 2 km")
	Plan.add(p, "home", [[4000, -1400]])
	t.eq(Plan.fit(p), false, "and a larger one is too large")
	var row := {"type": "stall", "p": [[0, 0], [60, 0]], "d": 3.0, "side": 1}
	var gaps := []
	var last := -1.0
	for r: PackedVector2Array in Plan.stalls(row):
		var a := minf(r[0].x, minf(r[1].x, minf(r[2].x, r[3].x)))
		if last >= 0.0:
			gaps.append(a - last)
		last = maxf(r[0].x, maxf(r[1].x, maxf(r[2].x, r[3].x)))
	t.ok(gaps.size() > 1 and gaps.min() >= 3.0, "stalls stand in groups with 3 m and more between them (NDMA guide)", str(gaps))


func _numbers() -> void:
	var p := _ground()
	p.people.merge({"from": 17.0, "to": 19.0, "end": 20.0, "within": 10.0, "early": 0.0, "inside": 0.2}, true)
	var e := Results.expected(p)
	var sum := 0.0
	for a in e.arrive:
		sum += a
	t.ok(absf(sum - 1200.0) < 1.0 and absf(e.top - 1500.0) < 1.0 and e.present[-1] < 1.0, "everybody comes, stays and goes in the plan's own numbers", "%.0f come, %.0f at most, %.0f left" % [sum, e.top, e.present[-1]])
	t.ok(absf(e.peak_at - 18.0) < 0.1, "most come half way", str(e.peak_at))
	p.people.rush = 0.9
	t.ok(Results.expected(p).peak_at > 18.6, "or late")
	p.people.merge({"leave": "stay", "stay": [30, 60]}, true)
	e = Results.expected(p)
	t.ok(e.top < 1300.0 and e.present[-1] < 5.0, "where people come and go there are fewer at a time", "%.0f" % e.top)
	# the lowest of room, ways in within an hour and ways out within 8 minutes counts (Green Guide)
	var c := Results.capacity(_ground())
	t.ok(c.by == "Room" and absf(c.n - 2000.0) < 1.0, "1,000 m2 take 2,000 people")
	t.ok(absf(c.rows[1].n - 6 * 3600.0 / 5.5) < 1.0 and absf(c.rows[2].n - 6 * 82.0 * 8.0) < 1.0, "six lanes let 3,927 people in within an hour, 6 m let 3,936 out in 8 minutes")
	var slow := _ground()
	slow.items[2].lanes = 2
	t.eq(Results.capacity(slow).by, "Ways in", "with two lanes the ways in set the limit")
	var many := _ground(5000)
	many.people.merge({"from": 17.0, "to": 18.0, "end": 20.0, "early": 0.0}, true)
	var want := {}
	for q: Dictionary in Results.needs(many):
		want[q.name] = q.want
	t.eq(want, {"Toilets": 26, "Drinking water": 2, "First aiders": 6}, "what 5,000 people need for three hours (HSG195)")


func _states(p: Dictionary) -> Dictionary:
	var out := {}
	for c: Dictionary in Results.check(p):
		out[c.title] = c.state
	return out


func _checks() -> void:
	var s := _states(Plan.blank(Vector2.ZERO))
	t.ok(s.get("No place to be yet") == "todo" and s.get("No arrival point yet") == "todo" and s.get("No event area yet") == "todo", "an empty plan says what to draw first")
	s = _states(_ground())
	t.ok(s.get("Enough room") == "good" and s.get("Ways in are fast enough") == "good", "a sensible plan passes", str(s))
	t.ok(s.get("Only one way out") == "bad", "but one way out is not enough")
	t.ok(s.get("Services not on the plan yet") == "todo" and s.get("No emergency route yet") == "todo", "and it lacks services and a way for the ambulance")
	s = _states(_ground(6000))
	t.ok(s.get("Not enough room") == "bad" and s.get("Ways out too narrow") == "bad" and s.get("Queues at the ways in") in ["warn", "bad"], "6,000 people on it are too many in every way", str(s))
	var p := _ground()
	p.items[3].p = [[1570, -1445], [1571, -1445]]
	t.ok("Way out is too narrow" in _states(p), "a way out of 1 m is too narrow")
	p = _ground()
	p.items.remove_at(2)
	t.eq(_states(p).get("No way in yet"), "todo", "a barrier without a way in")
	p = _ground()
	for x: float in [1550.0, 1600.0]:
		Plan.add(p, "gate", [[x, -1430], [x, -1420]], {"mode": "alarm"})
	t.eq(_states(p).get("Ways out on different sides"), "good", "emergency exits count as ways out")
	var l := Results.sorted([{"state": "good", "k": 1}, {"state": "bad", "k": 2}, {"state": "todo", "k": 3}, {"state": "warn", "k": 4}, {"state": "bad", "k": 5}])
	t.eq(l.map(func(q): return q.k), [2, 5, 4, 3, 1], "serious points come first")


## gates that nobody can use: a painted ground of 200 x 200 m around the test plan, with a walled yard in its north-west corner
func _ways() -> void:
	var p := _ground()
	Plan.add(p, "gate", [[1552, -1445], [1555, -1445]], {"mode": "alarm", "name": "Yard"})      # inside it lies the yard
	Plan.add(p, "gate", [[1600, -1430], [1600, -1425]], {"mode": "alarm", "name": "House"})     # behind it stands a house
	Plan.add(p, "gate", [[1600, -1415], [1600, -1410]], {"mode": "alarm", "name": "Garden"})    # and behind this one a garden without a gate
	var img := Image.create(400, 400, false, Image.FORMAT_RGBA8)
	img.fill(Color8(32, 0, 0))
	var at := Vector2(1475, -1525)
	var wall := func(x0: float, z0: float, x1: float, z1: float) -> void: img.fill_rect(Rect2i(Vector2i((Vector2(x0, z0) - at) * 2.0), Vector2i(Vector2(x1 - x0, z1 - z0) * 2.0)), Color8(0, 0, 0))
	wall.call(1550, -1438, 1558, -1437.5)
	wall.call(1557.5, -1445, 1558, -1437.5)
	wall.call(1600.5, -1435, 1612, -1420)
	wall.call(1600, -1418, 1615, -1417.5)
	wall.call(1600, -1406, 1615, -1405.5)
	wall.call(1614.5, -1418, 1615, -1405.5)
	var places := []
	for q: Dictionary in Plan.places(p):
		places.append([1, q.zone])
	var job := {"codes": img, "at": at, "areas": Plan.areas(p), "gates": Plan.gates(p), "places": places, "homes": Plan.homes(p), "out": {}}
	Land.find_ways(job)
	var got := {}
	for g: Dictionary in Plan.gates(p):
		got[g.name] = job.out.get(g.id)
	t.eq(got, {"Way in": [true, true], "Way out": [true, true], "Yard": [false, true], "House": [true, false], "Garden": [true, false]}, "gates into walled yards, houses and gardens are found")
	var out := Results.capacity(p, job.out)
	t.ok(absf(out.rows[2].n - 6 * 82.0 * 8.0) < 1.0, "and don't count as ways out")
	Plan.add(p, "home", [[1608, -1412]], {"r": 2.0})
	job.homes = Plan.homes(p)
	Land.find_ways(job)
	t.eq(job.out[Plan.gates(p)[4].id], [true, true], "unless people go home from there")


## RiMEA 7: walking speeds and arrival times of the people who are made for a plan
func _people() -> void:
	var p := _ground(20000)
	p.people.merge({"families": 0.0, "kids": 0.0, "old": 0.0, "from": 17.0, "to": 19.0, "early": 0.0}, true)
	var speeds := _column(Plan.people(p, null, Stub.new()), 32)
	var m := _mean(speeds)
	var sd := 0.0
	for v in speeds:
		sd += (v - m) * (v - m)
	sd = sqrt(sd / speeds.size())
	t.ok(absf(m - 1.27) < 0.02 and sd > 0.12 and sd < 0.20, "RiMEA 7: grown-ups walk %.2f m/s, give or take %.2f (measured in India: 1.27, 0.16)" % [m, sd])
	p.people.merge({"families": 0.6, "kids": 0.12, "old": 0.10}, true)
	var b := Plan.people(p, null, Stub.new())
	var born := _column(b, 72)
	t.ok(_mean(_column(b, 32)) < m - 0.05, "with children and old people it is slower")
	t.ok(absf(_mean(born) - 3600.0) < 60.0, "they come between 17:00 and 19:00, most of them half way", "%.0f s" % _mean(born))
	t.ok(b == Plan.people(p, null, Stub.new()), "the same number gives the same people")
	p.seed = 8
	t.ok(b != Plan.people(p, null, Stub.new()), "another one gives others")


func _column(b: PackedByteArray, at: int) -> PackedFloat32Array:
	var f := b.to_float32_array()
	var out := PackedFloat32Array()
	for i in f.size() / 32:
		out.append(f[i * 32 + at / 4])
	return out


func _mean(l: PackedFloat32Array) -> float:
	var s := 0.0
	for v in l:
		s += v
	return s / maxi(l.size(), 1)


func _examples() -> void:
	var names := Array(DirAccess.get_files_at(Plan.EXAMPLES)).filter(func(n): return n.ends_with(".json"))
	t.eq(names.size(), 4, "four examples")
	for n: String in names:
		var p := Plan.read(Plan.EXAMPLES + n)
		var bad := Results.check(p).filter(func(c): return c.state in ["bad", "todo"])
		t.ok(not p.has("lost") and p.note.contains("invented") and bad.is_empty() and Plan.fit(p), "example %s is complete and says that it is invented" % n, str(bad))
