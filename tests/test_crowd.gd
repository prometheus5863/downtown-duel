extends SceneTree
## windowed: the crowd engine against published measurements: RiMEA 3.0 test cases, Weidmann 1993, the Green Guide.
## parts: speed density counter delay corner | door gate neck | exits fence lanes bend twice
## Every report shows some of these results (TESTED in scripts/plan/report.gd): when one changes, change it there too.
## One case alone:  godot --path . -s tests/test_crowd.gd -- door
const Harness := preload("res://tests/harness.gd")
const Engine_ := preload("res://scripts/plan/engine.gd")
const S := 512
var t: Harness
var e: RefCounted
var rng := RandomNumberGenerator.new()


func _init() -> void:
	_go.call_deferred()


## an empty field of walls with rooms cut into it: rooms [Rect2 in metres], area = the first ones count as inside
func world(rooms: Array, blocks: Array, areas: Array, goals: Array, homes: Array, cells := S, gates := []) -> void:
	e = Engine_.new(cells)
	if Engine_.error != "":
		t.ok(false, "the engine starts", Engine_.error)
		return
	var c := Image.create(cells, cells, false, Image.FORMAT_RGBA8)
	for r: Rect2 in rooms:
		c.fill_rect(px(r), Color8(32, 0, 0, 255))
	for r: Rect2 in blocks:
		c.fill_rect(px(r), Color8(0, 0, 0, 255))
	for i in gates.size():
		c.fill_rect(px(gates[i].rect), Color8(32, i + 1, 0, 255))
	e.gates = gates
	var marks := Image.create(cells, cells, false, Image.FORMAT_RGBA8)
	for r: Rect2 in areas:
		marks.fill_rect(px(r), Color8(0, 0, 1, 255))
	for i in goals.size():
		marks.fill_rect(px(goals[i].rect), Color8(i + 1, 0, 0, 255))
		goals[i].at = goals[i].rect.get_center()
	for i in homes.size():
		marks.fill_rect(px(homes[i].rect), Color8(0, i + 1, 0, 255))
		homes[i].at = homes[i].rect.get_center()
	e.goals = goals
	e.homes = homes
	e.land(c, solid(c), marks)


static func px(r: Rect2) -> Rect2i:
	return Rect2i(Vector2i((r.position * 2.0).round()), Vector2i((r.size * 2.0).round()))


## where walls are
static func solid(c: Image) -> Image:
	var g := c.duplicate() as Image
	g.convert(Image.FORMAT_R8)
	var d := g.get_data()
	var from := PackedByteArray()
	from.resize(d.size())
	for i in d.size():
		from[i] = 0 if d[i] > 0 else 255
	return Image.create_from_data(c.get_width(), c.get_height(), false, Image.FORMAT_R8, from)


func fill(r: Rect2, many: int, p: Dictionary, b: PackedByteArray, first: int) -> void:
	var cols := ceili(sqrt(many * r.size.x / r.size.y))
	var rows := ceili(float(many) / cols)
	for i in many:
		var q := p.duplicate()
		q.at = r.position + Vector2((i % cols + 0.5) / cols, (i / cols + 0.5) / rows) * r.size + Vector2(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.12, 0.12))
		q.speed = clampf(rng.randfn(p.get("speed", 1.27), p.get("spread", 0.16)), 0.6, 1.9)
		q.radius = rng.randf_range(0.19, 0.21)
		Engine_.person(b, first + i, q)


func begin(b: PackedByteArray) -> void:
	e.people(b)
	e.setup()
	e.reset()
	e.ways()


func at(b: PackedByteArray, i: int) -> Vector2:
	return Vector2(b.decode_float(i * 128), b.decode_float(i * 128 + 4))


func people(n: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(n * 128)
	return b


func _go() -> void:
	t = Harness.new(self, 170.0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var want := OS.get_cmdline_user_args()
	for c: String in ["speed", "delay", "corner", "density", "door", "gate", "neck", "exits", "bend", "counter", "fence", "lanes", "twice"]:
		if want.is_empty() or c in want:
			rng.seed = 5
			await call(c)
			done()
	t.finish()


func done() -> void:
	if e:
		e.free_all()
	e = null


## seconds until many of them (all, or a share) are where they should be; sees(place) says who is
func until(many: int, share: float, sees: Callable, steps := 20, turns := 400) -> float:
	for k in turns:
		e.run(steps)
		await process_frame
		var p: PackedByteArray = e.read_people()
		var there := 0
		for i in many:
			there += int(sees.call(at(p, i)))
		if there >= many * share:
			return e.time()
	return -1.0


## RiMEA 1: 40 m of corridor, 2 m wide, at 1.33 m/s: 26 to 34 s
func speed() -> void:
	world([Rect2(4, 10, 50, 2)], [], [], [{"rect": Rect2(50, 10, 3, 2)}], [{"rect": Rect2(4, 10, 1, 2)}])
	var b := people(1)
	Engine_.person(b, 0, {"at": Vector2(6, 11), "aim": Vector2(51, 11), "state": 1, "speed": 1.33})
	begin(b)
	var s: float = await until(1, 1.0, func(p: Vector2) -> bool: return p.x >= 46.0, 10, 60)
	t.ok(s > 28.0 and s < 33.0, "RiMEA 1: 40 m along a corridor in %.1f s (26 to 34 s)" % s)


## RiMEA 4: speed in a corridor 10 m wide for 0.5 to 6 people per m2, against Weidmann's curve
func density() -> void:
	for d: float in [0.5, 1.0, 1.75, 2.5, 3.5, 4.5, 5.5]:
		world([Rect2(4, 10, 245, 10)], [], [], [{"rect": Rect2(246, 10, 2, 10)}], [{"rect": Rect2(4, 10, 1, 10)}])
		var many := int(d * 10 * 200)
		var b := people(many)
		fill(Rect2(6, 10.2, 200, 9.6), many, {"state": 1, "aim": Vector2(247, 15), "speed": 1.34, "spread": 0.05}, b, 0)
		begin(b)
		e.aware = 0.0
		e.run(100)
		await process_frame
		var p0: PackedByteArray = e.read_people()
		e.run(200)
		await process_frame
		var p1: PackedByteArray = e.read_people()
		var s := 0.0
		var k := 0
		var inside := 0
		for i in many:
			var a := at(p0, i)
			if a.x > 90 and a.x < 140:
				s += at(p1, i).x - a.x
				k += 1
			inside += int(a.x > 100 and a.x < 130)
		var v := s / k / 20.0
		var real := inside / 300.0
		var w := 1.34 * (1.0 - exp(-1.913 * (1.0 / real - 1.0 / 5.4))) if real < 5.4 else 0.0
		v = maxf(v, 0.0)
		t.ok(absf(v - w) < 0.15, "RiMEA 4: %.2f people per m2 walk %.2f m/s (Weidmann %.2f), flow %.2f per m and s (%.2f)" % [real, v, w, v * real, w * real])
		done()


## how many get through an opening, per metre of width. Green Guide: 82 per minute and metre at most on level ground
func door() -> void:
	for w: float in [1.0, 1.5, 2.0, 3.0, 5.0]:
		world([Rect2(10, 10, 24, 24), Rect2(34, 22 - w / 2, 1, w), Rect2(35, 6, 40, 32)], [], [Rect2(10, 10, 24, 24)], [{"rect": Rect2(72, 6, 2, 32)}], [{"rect": Rect2(10, 10, 1, 1)}])
		var many := 1100
		var b := people(many)
		fill(Rect2(10.5, 10.5, 23, 23), many, {"state": 1, "aim": Vector2(73, 22)}, b, 0)
		begin(b)
		var t1 := 0.0
		var t2 := 0.0
		var k1 := 0
		var k2 := 0
		for k in 400:
			e.run(20)
			await process_frame
			var p: PackedByteArray = e.read_people()
			var out := 0
			for i in many:
				out += int(at(p, i).x > 35.0)
			if t1 == 0.0 and out > 150:
				t1 = e.time(); k1 = out
			if out > 800:
				t2 = e.time(); k2 = out
				break
		var f := (k2 - k1) / maxf(t2 - t1, 0.1) / w
		t.ok(f * 60.0 > 74.0 and f * 60.0 < 84.0, "opening of %.1f m: %.0f people per metre and minute (Green Guide at most 82)" % [w, f * 60.0])
		done()


## the same through a gate of an event ground, on the way home and after an alarm: people mustn't be slower there than in any other opening
func gate() -> void:
	for state: int in [3, 5]:
		for w: float in [3.0, 5.0]:
			var y := 22.0 - w / 2
			world([Rect2(10, 10, 24, 24), Rect2(33.5, y, 2, w), Rect2(35, 6, 40, 32)], [], [Rect2(10, 10, 24, 24)], [{"rect": Rect2(60, 21, 2, 2)}], [{"rect": Rect2(72, 6, 2, 32)}], S,
				[{"rect": Rect2(33.5, y, 2, w), "a": Vector2(34.5, y), "b": Vector2(34.5, y + w), "n": Vector2(-1, 0), "service": 5.5, "lanes": 5, "flags": 3 | 4 | 8}])
			var many := 1100
			var b := people(many)
			fill(Rect2(10.5, 10.5, 23, 23), many, {"state": state}, b, 0)
			begin(b)
			var t1 := 0.0
			var t2 := 0.0
			var k1 := 0
			var k2 := 0
			for k in 400:
				e.run(20)
				await process_frame
				var p: PackedByteArray = e.read_people()
				var out := 0
				for i in many:
					out += int(at(p, i).x > 35.0)
				if t1 == 0.0 and out > 150:
					t1 = e.time(); k1 = out
				if out > 800:
					t2 = e.time(); k2 = out
					break
			var f := (k2 - k1) / maxf(t2 - t1, 0.1) / w
			t.ok(f * 60.0 > 69.0 and f * 60.0 < 84.0, "gate of %.1f m, %s: %.0f people per metre and minute (Green Guide at most 82)" % [w, "on the way home" if state == 3 else "after an alarm", f * 60.0])
			done()


## RiMEA 9: 1000 people leave a square through four exits, then through two: about twice as long
func exits() -> void:
	var times := []
	for two in [false, true]:
		var holes := [Rect2(14, 9, 1, 1), Rect2(25, 9, 1, 1)]
		if not two:
			holes.append_array([Rect2(14, 30, 1, 1), Rect2(25, 30, 1, 1)])
		world([Rect2(5, 10, 30, 20), Rect2(1, 2, 38, 7), Rect2(1, 31, 38, 7), Rect2(1, 2, 3, 36), Rect2(36, 2, 3, 36)] + holes, [], [Rect2(5, 10, 30, 20)], [{"rect": Rect2(5, 2, 1, 1)}], [{"rect": Rect2(2, 2, 36, 2)}])
		var many := 1000
		var b := people(many)
		fill(Rect2(5.5, 10.5, 29, 19), many, {"state": 5}, b, 0)
		begin(b)
		times.append(await until(many, 1.0, func(q: Vector2) -> bool: return q.y < 10.0 or q.y > 30.0))
		done()
	var r: float = times[1] / maxf(times[0], 0.1)
	t.ok(times[0] > 0.0 and r > 1.5 and r < 2.3, "RiMEA 9: 1,000 people out by four doors in %.0f s, by two in %.0f s, %.2f times as long (about 2)" % [times[0], times[1], r])


## two rooms, a lane 4 m wide and 50 m long between them, 200 people from each side to the other: they must not lock up. Three different crowds
func counter() -> void:
	var times := []
	var least := 400
	for k in 3:
		rng.seed = 100 + k
		world([Rect2(4, 4, 24, 20), Rect2(28, 12, 50, 4), Rect2(78, 4, 24, 20)], [], [], [{"rect": Rect2(90, 5, 11, 18), "stay": [1e6, 1e6]}, {"rect": Rect2(5, 5, 11, 18), "stay": [1e6, 1e6]}], [{"rect": Rect2(4, 10, 1, 4)}])
		var many := 200
		var b := people(many * 2)
		fill(Rect2(6, 5, 20, 18), many, {"state": 1, "goal": 0, "aim": Vector2(95, 14)}, b, 0)
		fill(Rect2(80, 5, 20, 18), many, {"state": 1, "goal": 1, "aim": Vector2(11, 14)}, b, many)
		begin(b)
		var over := 0
		for q in 200:
			e.run(20)
			await process_frame
			var p: PackedByteArray = e.read_people()
			over = 0
			for i in many * 2:
				over += int(at(p, i).x > 78.0 if i < many else at(p, i).x < 28.0)
			if over >= many * 2 * 0.98:
				break
		least = mini(least, over)
		times.append(e.time())
		done()
	t.ok(least >= 392 and times.max() < 230.0, "two streams of 200 in a 4 m lane pass each other: %d of 400 through after %s s" % [least, ", ".join(times.map(func(s): return "%.0f" % s))])


## a thin fence between people and where they want to go, the only opening 40 m away: nobody may stick to the fence
func fence() -> void:
	world([Rect2(4, 10, 60, 10)], [Rect2(4, 14.5, 56, 0.5)], [], [{"rect": Rect2(5, 11, 3, 3), "stay": [1e6, 1e6]}], [{"rect": Rect2(4, 10, 1, 4)}])
	var many := 60
	var b := people(many)
	fill(Rect2(8, 15.4, 24, 0.8), many, {"state": 1, "aim": Vector2(6, 12), "speed": 1.3, "spread": 0.02}, b, 0)
	begin(b)
	var s: float = await until(many, 0.95, func(p: Vector2) -> bool: return p.y < 14.4 and p.x < 20.0, 20, 120)
	t.ok(s > 0.0 and s < 110.0, "19 of 20 are round a thin fence after %.0f s (the longest way is 100 m: 77 s at 1.3 m/s)" % s)


## a way in with three checking lanes of 8 s, everybody comes from one corner: all three lanes have to work
func lanes() -> void:
	world([Rect2(4, 4, 60, 40), Rect2(4, 45, 60, 20)], [], [Rect2(4, 4, 60, 40)], [{"rect": Rect2(8, 6, 50, 12), "stay": [1e6, 1e6], "comfort": 3.0, "kind": 1, "area": 1.0}], [{"rect": Rect2(58, 58, 4, 4)}], S,
		[{"rect": Rect2(28, 44, 12, 1), "a": Vector2(28, 44.5), "b": Vector2(40, 44.5), "n": Vector2(0, -1), "service": 8.0, "lanes": 3, "flags": 3}])
	var many := 200
	var b := people(many)
	fill(Rect2(42, 47, 20, 16), many, {"state": 1, "aim": Vector2(30, 10)}, b, 0)
	begin(b)
	var t1 := 0.0
	var t2 := 0.0
	for k in 500:
		e.run(20)
		await process_frame
		var c: PackedInt32Array = e.read_counts()
		if t1 == 0.0 and c[8] >= 30:
			t1 = e.time()
		if c[8] >= 170:
			t2 = e.time()
			break
	var f := 140.0 / maxf(t2 - t1, 0.1) * 60.0
	t.ok(t2 > 0.0 and f > 20.0 and f < 23.0, "three lanes of 8 s a person: %.1f people a minute (22.5 at most)" % f)


## An evening with checks at the way in, an audience, two stalls and an alarm, worked out by two different programs: the second one has the
## values of the plan worked in. A graphics driver may do that by itself in the middle of a run, and nobody may take another step because of it.
func twice() -> void:
	var ends := []
	var there := 0
	var worst := 0.0
	for second: bool in [false, true]:
		rng.seed = 11
		world([Rect2(40, 40, 60, 44), Rect2(20, 85, 110, 30)], [Rect2(66, 64, 12, 1)], [Rect2(40, 40, 60, 44)],
			[{"rect": Rect2(45, 42, 40, 12), "stay": [300.0, 600.0], "comfort": 3.0, "kind": 1, "area": 1.0, "pull": 3.0}, {"rect": Rect2(66, 65, 12, 1.5), "stay": [20.0, 90.0], "holds": 60.0, "area": 1.0}, {"rect": Rect2(90, 88, 10, 1.5), "stay": [20.0, 60.0], "holds": 40.0}],
			[{"rect": Rect2(21, 90, 2, 20), "radius": 3.0}, {"rect": Rect2(127, 90, 2, 20), "radius": 3.0}], S,
			[{"rect": Rect2(48, 84, 12, 1), "a": Vector2(48, 84.5), "b": Vector2(60, 84.5), "n": Vector2(0, -1), "service": 1.5, "lanes": 8, "flags": 1 | 8}, {"rect": Rect2(80, 84, 5, 1), "a": Vector2(80, 84.5), "b": Vector2(85, 84.5), "n": Vector2(0, -1), "service": 0.0, "lanes": 1, "flags": 2 | 4 | 8}])
		var many := 1500
		var b := people(many)
		for i in many:
			Engine_.person(b, i, {"born": rng.randf_range(0.0, 200.0), "leave": rng.randf_range(420.0, 620.0), "home": i / 3 % 2, "lead": i / 3 * 3, "group": i / 3, "seed": i * 7 + 3, "speed": clampf(rng.randfn(1.27, 0.16), 0.6, 1.9), "radius": rng.randf_range(0.19, 0.21)})
		begin(b)
		if second:
			var fixed: Dictionary = e.values()
			fixed.erase("evac")                                       # these two change when the alarm goes
			fixed.erase("flee_layer")
			for s: String in e._pipe.keys():
				e._build(s, fixed)
			begin(b)
		for k in 50:
			e.run(100)
			await process_frame
		there = e.read_counts()[2]
		e.alarm()
		for k in 20:
			e.run(100)
			await process_frame
		var c: PackedInt32Array = e.read_counts()
		var stat: PackedFloat32Array = e.read_stat()
		for i in range(1, stat.size(), 4):
			worst = maxf(worst, stat[i])
		ends.append([e.read_people(), stat, e.read_way(0), c])
		done()
	var home := 0
	for i in 1500:
		home += int(ends[0][0].decode_u32(i * 128 + 48) == 4)
	t.ok(there > 700 and worst > 3.0 and home > 700, "an evening: %d people stay, %.1f per m2 at the worst, %d of 1500 are home 200 s after the alarm" % [there, worst, home])
	var same := range(4).map(func(k: int) -> bool: return ends[0][k] == ends[1][k])
	var off := 0
	for i in 1500:
		off += int(at(ends[0][0], i) != at(ends[1][0], i))
	t.ok(false not in same, "and it is the same to the last digit when the driver works fixed values into its programs", "people, density, ways, counters: %s, %d people elsewhere" % [same, off])


## the engine's own dice, to know beforehand when somebody will start
static func pcg(v: int) -> int:
	var s := (v * 747796405 + 2891336453) & 0xffffffff
	var w := (((s >> ((s >> 28) + 4)) ^ s) * 277803737) & 0xffffffff
	return (w >> 22) ^ w


## RiMEA 5: ten people in a room, their reaction times lie between 10 and 100 s: everybody starts at their own time
func delay() -> void:
	world([Rect2(10, 10, 8, 5), Rect2(18, 12, 1, 1), Rect2(19, 6, 20, 14)], [], [Rect2(10, 10, 8, 5)], [{"rect": Rect2(36, 6, 2, 14)}], [{"rect": Rect2(36, 6, 2, 14)}])
	var many := 10
	var b := people(many)
	for i in many:
		var p := Vector2(11 + (i % 5) * 1.5, 11.2 + (i / 5) * 2.4)
		Engine_.person(b, i, {"at": p, "aim": p, "state": 2, "t": 1e9, "speed": 1.27})
	e.par.evac_a = 10.0
	e.par.evac_b = 100.0
	begin(b)
	e.alarm()
	var from: PackedByteArray = e.read_people()
	var seen := {}
	for k in 240:
		e.run(5)
		await process_frame
		var p: PackedByteArray = e.read_people()
		for i in many:
			if not seen.has(i) and at(p, i).distance_to(at(from, i)) > 0.4:
				seen[i] = e.time()
	var off := 0.0
	for i in many:
		var want := 10.0 + 90.0 * float(pcg((i * 7 + 3) ^ pcg(3)) >> 8) / 16777216.0
		off = maxf(off, absf(seen.get(i, 1e3) - want))
	var l := seen.values()
	l.sort()
	t.ok(off < 2.5, "RiMEA 5: ten people start %.0f to %.0f s after the alarm, each at their own time (at most %.1f s off)" % [l[0] if l.size() > 0 else -1.0, l[-1] if l.size() > 0 else -1.0, off])


## RiMEA 6: twenty people go round a corner of a corridor 2 m wide, nobody through a wall
func corner() -> void:
	world([Rect2(10, 20, 12, 2), Rect2(20, 6, 2, 16)], [], [], [{"rect": Rect2(20, 6, 2, 1)}], [{"rect": Rect2(10, 20, 1, 2)}])
	var many := 20
	var b := people(many)
	fill(Rect2(10.4, 20.3, 6, 1.4), many, {"state": 1, "aim": Vector2(21, 6.5)}, b, 0)
	begin(b)
	var through := 0
	var there := 0
	for k in 80:
		e.run(5)
		await process_frame
		var p: PackedByteArray = e.read_people()
		there = 0
		for i in many:
			var q := at(p, i)
			through += int(not (Rect2(10, 20, 12, 2).has_point(q) or Rect2(20, 6, 2, 16).has_point(q)))
			there += int(q.y < 12.0)
		if there == many:
			break
	t.ok(there == many and through == 0, "RiMEA 6: twenty people are round a corner after %.0f s, none of them through a wall" % e.time(), "%d there, %d times in a wall" % [there, through])


## RiMEA 12: 150 people leave a room through a corridor 1 m wide into a second room with a door just as wide: the jam is in the first room
func neck() -> void:
	world([Rect2(10, 10, 10, 10), Rect2(20, 14.5, 5, 1), Rect2(25, 10, 10, 10), Rect2(35, 14.5, 1, 1), Rect2(36, 6, 20, 18)], [], [], [{"rect": Rect2(54, 6, 2, 18)}], [{"rect": Rect2(10, 10, 1, 1)}])
	var many := 150
	var b := people(many)
	fill(Rect2(10.4, 10.4, 9.2, 9.2), many, {"state": 1, "aim": Vector2(55, 15)}, b, 0)
	begin(b)
	e.run(200)
	var first := 0.0
	var second := 0.0
	for k in 30:                                             # half a circle of 2 m before each opening, 20 to 80 s
		e.run(20)
		await process_frame
		var p: PackedByteArray = e.read_people()
		for i in many:
			var q := at(p, i)
			first += float(q.x < 20.0 and q.distance_to(Vector2(20, 15)) < 2.0) / 30.0 / 6.28
			second += float(q.x > 25.0 and q.x < 35.0 and q.distance_to(Vector2(35, 15)) < 2.0) / 30.0 / 6.28
	t.ok(first > 2.0 and second < 1.2, "RiMEA 12: the jam is before the narrow corridor (%.1f per m2), not at the door after it (%.1f)" % [first, second])


## RiMEA 15 (with a third of the people): a corner costs no less than the way along its inner wall and no more than along its outer wall
func bend() -> void:
	var many := 170
	var times := []
	for k in 3:                                              # straight on for 40 m, round the corner, straight on for 52 m
		var l := 40.0 if k == 0 else 52.0
		if k == 1:
			world([Rect2(4, 60, 46, 6), Rect2(44, 40, 6, 26), Rect2(36, 20, 22, 20)], [], [], [{"rect": Rect2(36, 20, 22, 2)}], [{"rect": Rect2(4, 60, 1, 6)}])
		else:
			world([Rect2(4, 60, 20 + l, 6), Rect2(24 + l, 52, 20, 22)], [], [], [{"rect": Rect2(42 + l, 52, 2, 22)}], [{"rect": Rect2(4, 60, 1, 6)}])
		var b := people(many)
		rng.seed = 5
		fill(Rect2(4.4, 60.3, 19, 5.4), many, {"state": 1, "aim": Vector2(47, 21) if k == 1 else Vector2(43 + l, 63)}, b, 0)
		begin(b)
		times.append(await until(many, 1.0, (func(p: Vector2) -> bool: return p.y < 40.0) if k == 1 else (func(p: Vector2) -> bool: return p.x > 24.0 + l), 5, 600))
		done()
	t.ok(times[0] > 0.0 and times[1] > times[0] * 0.98 and times[1] < times[2] * 1.04, "RiMEA 15: %.0f s straight on, %.0f s round a corner, %.0f s along its outer side" % times)
