extends Node
## The ground of a plan as maps of half-metre cells for the crowd engine, painted by the graphics card:
## codes  r = how tiring a cell is to cross * 32 (0 = no way through), g = gate number or 128 + direction of a one-way street, b = kept free for ambulances
## solid  how much of a cell is wall        marks  r = place people go to, g = way home, b = area
## The town (houses, plot walls, fences, canals, rails, streets) is painted once, the plan's own things on top of it whenever they change.

const Geo := preload("res://scripts/twin/geo.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const Tile := preload("res://scripts/twin/tile.gd")
const Plan := preload("res://scripts/plan/plan.gd")
const T := 256.0
## how tiring the ground is: YARD, GRASS, CROP, ORCHARD, FOREST, GRAVEL, WATER, PAVED, SCRUB, built or road
const COST := [2.2, 1.8, 4.5, 3.0, 4.0, 2.6, 0.0, 1.2, 3.0, 2.0]
const BUSY := 2.4                              ## the middle of a street with traffic: people keep to its edges
const NO := Color(0, 0, 0)
const WALL := Color(1, 1, 1)

var n := 2048
var at := Vector2.ZERO                         ## the north-west corner, world metres
var codes: Image
var solid: Image
var marks: Image
var built: Image                               ## the town's own walls, houses and water, without the plan
var took := {}                                 ## milliseconds, for the tests
signal ticked                                  ## every picture: whoever waits for it is simply forgotten when this node goes
var reach := {}                                ## gates of event areas: {id: [people get to it from inside, and away from it outside]}
var _task := -1
var _view := {}
var _town_c: Array = []                        ## [colour, points, indices]
var _town_s: Array = []


## collects triangles of one colour
class Fill:
	var p := PackedVector2Array()
	var i := PackedInt32Array()

	func ring(r: PackedVector2Array) -> void:
		if r.size() < 3:
			return
		var t := Geometry2D.triangulate_polygon(r)
		if t.is_empty():
			r = Geometry2D.convex_hull(r)
			t = Geometry2D.triangulate_polygon(r)
		var o := p.size()
		p.append_array(r)
		for k in t:
			i.append(o + k)

	func quad(a: Vector2, b: Vector2, half: float) -> void:
		var d := (b - a).normalized() * half
		var s := Vector2(-d.y, d.x)
		var o := p.size()
		p.append_array([a - s, b - s, b + s, a + s])
		i.append_array([o, o + 1, o + 2, o, o + 2, o + 3])

	func disc(c: Vector2, r: float) -> void:
		var o := p.size()
		for k in 10:
			p.append(c + Vector2.from_angle(TAU * k / 10.0) * r)
		for k in 8:
			i.append_array([o, o + k + 1, o + k + 2])

	func band(l: PackedVector2Array, half: float, caps := true) -> void:
		for k in l.size() - 1:
			quad(l[k], l[k + 1], half)
		for k in range(0 if caps else 1, l.size() if caps else l.size() - 1):
			disc(l[k], half)


class Brush extends Node2D:
	var layers: Array = []                     ## [colour, Fill]
	var origin := Vector2.ZERO
	var z := 2.0

	func _draw() -> void:
		draw_set_transform(-origin * z, 0.0, Vector2(z, z))
		for l: Array in layers:
			if l[1].i.size() > 0:
				RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), l[1].i, l[1].p, PackedColorArray([l[0]]))


func _init(cells := 2048) -> void:
	n = cells
	name = "Land"


func _ready() -> void:
	for k in ["town_c", "town_s", "plan_c", "plan_s", "plan_m"]:
		var v := SubViewport.new()
		v.name = k
		v.size = Vector2i(n, n)
		v.disable_3d = true
		v.transparent_bg = false
		v.gui_disable_input = true
		v.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		v.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
		if k.ends_with("_s"):
			v.msaa_2d = Viewport.MSAA_8X
		add_child(v)
		_view[k] = v
		if k in ["plan_c", "plan_s"]:                # the finished town lies underneath
			var s := Sprite2D.new()
			s.centered = false
			s.texture = _view["town_" + k[-1]].get_texture()
			v.add_child(s)


func _brush(view: String, layers: Array, blend := -1) -> void:
	var b := Brush.new()
	b.layers = layers
	b.origin = at
	b.z = 2.0
	if blend >= 0:
		var m := CanvasItemMaterial.new()
		m.blend_mode = blend as CanvasItemMaterial.BlendMode
		b.material = m
	b.set_meta("paint", true)
	b.z_index = _view[view].get_child_count() + 1      # what is ordered later lies on top. Without a number Godot sorts new nodes one picture too late.
	_view[view].add_child(b)


func _wipe(view: String) -> void:
	for c in _view[view].get_children():
		if c.has_meta("paint"):
			_view[view].remove_child(c)
			c.queue_free()


static func cost(c: float) -> Color:
	return Color8(clampi(roundi(c * 32.0), 0, 255), 0, 0)


## The town part. centre in world metres.
func town(world: Node, centre: Vector2) -> void:
	var t0 := Time.get_ticks_msec()
	at = ((centre - Vector2.ONE * n * 0.25) / 8.0).round() * 8.0
	Streets.setup()
	var size := n * 0.5
	var k0 := Vector2i((at / T).floor())
	var k1 := Vector2i(((at + Vector2.ONE * size) / T).floor())
	var water := Fill.new()
	var stream := Fill.new()
	var rail := Fill.new()
	var road := {}                                 # cost -> Fill
	var over := Fill.new()                         # everything a street crosses is open
	var kerb := Fill.new()
	var house := Fill.new()
	var wall := Fill.new()
	var trunk := Fill.new()
	for z in range(k0.y, k1.y + 1):
		for x in range(k0.x, k1.x + 1):
			var k := Vector2i(x, z)
			_lines(world, k, water, stream, rail, road, over, kerb, wall)
			for b: Dictionary in Streets.built(world, k):
				house.ring(b.ring)
			_plots(world, k, wall)
			_trees(world, k, trunk)
	took.gather = Time.get_ticks_msec() - t0
	_wipe("town_c")
	_wipe("town_s")
	var soil := {"m": n / 8, "at": at}
	_task = WorkerThreadPool.add_task(_soil.bind(soil))
	await _done()
	for q: Array in [["town_c", soil.cost], ["town_s", soil.wall]]:
		var s := Sprite2D.new()
		s.centered = false
		s.texture = ImageTexture.create_from_image(q[1])
		s.scale = Vector2(8, 8)
		s.set_meta("paint", true)
		_view[q[0]].add_child(s)
	var streets := []
	for c: float in [BUSY, 1.1, 1.0]:              # the easy ones last: where streets meet, people can cross
		if road.has(c):
			streets.append([cost(c), road[c]])
	_brush("town_c", [[cost(5.0), stream], [NO, water], [NO, rail]] + streets + [[cost(3.0), kerb], [NO, house], [NO, wall], [NO, trunk]])
	_brush("town_s", [[WALL, water], [WALL, rail], [NO, over], [WALL, house], [WALL, wall], [WALL, trunk]])
	for v in ["town_c", "town_s"]:
		_view[v].render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	built = (await _read(["town_s"])).town_s
	took.town = Time.get_ticks_msec() - t0


## what grows or lies on the ground, one point for every 4 m
static func _soil(job: Dictionary) -> void:
	var m: int = job.m
	var g := Image.create(m, m, false, Image.FORMAT_RGBA8)
	var w := Image.create(m, m, false, Image.FORMAT_RGBA8)
	for j in m:
		for i in m:
			var c: float = COST[mini(Geo.ground(job.at.x + i * 4.0 + 2.0, job.at.y + j * 4.0 + 2.0), 9)]
			g.set_pixel(i, j, cost(c))
			w.set_pixel(i, j, WALL if c == 0.0 else NO)
	job.cost = g
	job.wall = w


func _process(_d: float) -> void:
	ticked.emit()


## Brings painted maps from the graphics card without holding up the picture: one in each picture, 16 MB. Walls come as one byte a cell.
func _read(names: Array) -> Dictionary:
	var rd := RenderingServer.get_rendering_device()
	var got := {}
	for v: String in names:
		var ok := rd != null and rd.texture_get_data_async(RenderingServer.texture_get_rd_texture(_view[v].get_texture().get_rid()), 0, func(d: PackedByteArray) -> void:
			got[v] = Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, d)) == OK
		while ok and not got.has(v):
			await ticked
		if not ok:
			got[v] = _view[v].get_texture().get_image()
			got[v].convert(Image.FORMAT_RGBA8)
	_task = WorkerThreadPool.add_task(func() -> void:
		for v: String in names:
			if v.ends_with("_s"):
				got[v].convert(Image.FORMAT_R8))
	await _done()
	return got


func _lines(world: Node, k: Vector2i, water: Fill, stream: Fill, rail: Fill, road: Dictionary, over: Fill, kerb: Fill, wall: Fill) -> void:
	var s: Vector2i = world._span("lines", k)
	var d: PackedByteArray = world.data.lines
	var o := s.x
	var base := Vector2(k) * T
	while o < s.y:
		var kind := d.decode_u8(o)
		var half := d.decode_u16(o + 2) * 0.005
		var cnt := d.decode_u16(o + 6)
		o += 12
		var p := PackedVector2Array()
		for i in cnt:
			p.append(base + Vector2(d.decode_s16(o), d.decode_s16(o + 2)) * 0.0625)
			o += 4
		if p.size() < 2:
			continue
		if kind <= 8:
			var c := BUSY if kind <= 3 else (1.1 if kind == 7 else 1.0)
			half = maxf(half, 0.8)
			if not road.has(c):
				road[c] = Fill.new()
			if not road.has(1.0):
				road[1.0] = Fill.new()
			road[c].band(p, half)
			over.band(p, half)
			if c == BUSY:                              # the edges of a busy street
				for e: float in [-1.0, 1.0]:
					road[1.0].band(_beside(p, e * (half - 0.6)), 0.7)
		elif kind == 9:
			kerb.band(p, maxf(half, 0.3), false)
		elif kind == 10:
			rail.band(p, 1.9, false)
		elif kind == 12:
			stream.band(p, maxf(half, 0.6), false)
		elif kind == 13 or kind == 14:
			water.band(p, 1.3 if kind == 13 else 0.65, false)
		elif kind == 17 or kind == 18:
			wall.band(p, 0.4, false)


static func _beside(p: PackedVector2Array, off: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in p.size():
		var d := (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]).normalized()
		out.append(p[i] + Vector2(-d.y, d.x) * off)
	return out


## the walls around house plots, with the same gates as tile.gd draws
func _plots(world: Node, k: Vector2i, wall: Fill) -> void:
	var s: Vector2i = world._span("walls", k)
	if s.y <= s.x:
		return
	var d: PackedByteArray = world.data.walls
	var o := s.x
	var base := Vector2(k) * T
	while o < s.y:
		var cnt := d.decode_u8(o)
		var gate_at := d.decode_u8(o + 4)
		var sides := cnt - d.decode_u8(o + 5)
		o += 6
		var q := PackedVector2Array()
		for i in cnt:
			q.append(base + Vector2(d.decode_s16(o), d.decode_s16(o + 2)) * 0.0625)
			o += 4
		for i in sides:
			var a := q[i]
			var b := q[(i + 1) % cnt]
			var l := a.distance_to(b)
			if l < 0.3:
				continue
			if i != gate_at:
				wall.quad(a, b, 0.4)
				continue
			var e := (b - a) / l
			var gate := 2.6 if l > 5.0 else 1.3
			wall.quad(a, a + e * (l - gate) * 0.5, 0.4)
			wall.quad(a + e * (l + gate) * 0.5, b, 0.4)


func _trees(world: Node, k: Vector2i, trunk: Fill) -> void:
	var s: Vector2i = world._span("trees", k)
	var d: PackedByteArray = world.data.trees
	for o in range(s.x, s.y, 4):
		if d[o + 2] > 20:                              # taller than 4 m: a trunk to walk around
			trunk.quad(Vector2(k) * T + Vector2(d[o] + 0.1 + Tile.rnd(o / 4 * 11) * 0.8, d[o + 1] + 0.25), Vector2(k) * T + Vector2(d[o] + 0.1 + Tile.rnd(o / 4 * 11) * 0.8, d[o + 1] + 0.75), 0.25)


## The plan's own things on top. Afterwards codes, solid and marks are up to date.
func paint(plan: Dictionary) -> void:
	var t0 := Time.get_ticks_msec()
	for v in ["plan_c", "plan_s", "plan_m"]:
		_wipe(v)
	var free := Fill.new()                         # streets closed to traffic
	var wall := Fill.new()
	var slow := Fill.new()
	var gap := Fill.new()
	var gates: Array = Plan.gates(plan)
	for i: Dictionary in plan.items:
		for s: Array in Plan.shapes(i):
			match s[0]:
				"free": free.ring(s[1])
				"wall": wall.ring(s[1])
				"slow": slow.ring(s[1])
	for f: Dictionary in Plan.fences(plan):
		wall.band(f.line, 0.4)
	for g: Dictionary in gates:
		gap.quad(g.a, g.b, 0.9)
	_brush("plan_c", [[cost(1.0), free], [NO, wall]])
	_brush("plan_c", [[Color(0, 0, 1), slow]], CanvasItemMaterial.BLEND_MODE_ADD)
	_brush("plan_s", [[WALL, wall], [NO, gap]])
	for i: Dictionary in plan.items:
		if i.type == "oneway":
			var d := Plan.v(i.p[-1]) - Plan.v(i.p[0])
			var f := Fill.new()
			f.quad(Plan.v(i.p[0]), Plan.v(i.p[-1]), float(i.get("w", 6.0)) * 0.5)
			_brush("plan_c", [[Color(0, 1, 0), f]], CanvasItemMaterial.BLEND_MODE_SUB)
			_brush("plan_c", [[Color8(0, 128 + posmod(roundi(d.angle() / TAU * 128.0), 128), 0), f]], CanvasItemMaterial.BLEND_MODE_ADD)
	var l := []
	for k in gates.size():
		var f := Fill.new()
		f.quad(gates[k].a, gates[k].b, 0.9)
		l.append([Color8(32, k + 1, 0), f])
	_brush("plan_c", l)
	# areas, places and ways home: each in its own colour channel, on black
	var base := Fill.new()
	base.quad(at + Vector2(0, n * 0.25), at + Vector2(n * 0.5, n * 0.25), n * 0.25)
	_brush("plan_m", [[NO, base]])
	for q: Array in [["area", 2, Plan.areas(plan)], ["place", 0, Plan.places(plan)], ["home", 1, Plan.homes(plan) + Plan.refuges(plan)]]:
		var no := 0
		for i: Dictionary in q[2]:
			no += 1
			var f := Fill.new()
			for r: PackedVector2Array in i.zone:
				f.ring(r)
			var c := Color(0, 0, 0)
			c[q[1]] = 1.0
			_brush("plan_m", [[c, f]], CanvasItemMaterial.BLEND_MODE_SUB)
			c[q[1]] = no / 255.0
			_brush("plan_m", [[c, f]], CanvasItemMaterial.BLEND_MODE_ADD)
	var before := Fill.new()                       # who waits in front of a gate isn't in yet, even if it was drawn a little inside the border
	for g: Dictionary in gates:
		before.quad(g.a - g.n * 1.0, g.b - g.n * 1.0, 1.0)
	_brush("plan_m", [[Color(0, 0, 1), before]], CanvasItemMaterial.BLEND_MODE_SUB)
	for v in ["plan_c", "plan_s", "plan_m"]:
		_view[v].render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var got: Dictionary = await _read(["plan_c", "plan_m", "plan_s"])
	codes = got.plan_c
	marks = got.plan_m
	solid = got.plan_s
	took.plan = Time.get_ticks_msec() - t0
	await _look_for_ways(plan, gates)
	took.reach = Time.get_ticks_msec() - t0 - took.plan


func _look_for_ways(plan: Dictionary, gates: Array) -> void:
	var job := {"codes": codes, "at": at, "areas": Plan.areas(plan), "gates": gates, "places": [], "homes": Plan.homes(plan), "out": {}}
	for q: Dictionary in Plan.places(plan):
		job.places.append([Plan.area_at(plan, Plan.centre(q.zone[0])), q.zone])
	_task = WorkerThreadPool.add_task(find_ways.bind(job))
	await _done()
	reach = job.out


## until the thread is ready
func _done() -> void:
	while _task >= 0 and not WorkerThreadPool.is_task_completed(_task):
		await ticked
	_collect()


func _collect() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1


func _exit_tree() -> void:
	_collect()


## Can the gates of an event area be used? From the places in it one must get to them without leaving it, and behind them more than 40 m away
## or to an arrival point. (An exit into a walled yard looks fine on the plan.) Runs in a thread: only looks at what is in the job.
static func find_ways(job: Dictionary) -> void:
	var areas: Array = job.areas
	for k in areas.size():
		var ring: PackedVector2Array = areas[k].zone[0]
		var seeds := PackedVector2Array()
		for q: Array in job.places:
			if q[0] != k + 1:
				continue
			for r: PackedVector2Array in q[1]:
				var box := Rect2(r[0], Vector2.ZERO)
				for p in r:
					box = box.expand(p)
				var step := clampf(sqrt(box.get_area() / 80.0), 0.7, 8.0)
				for y in int(box.size.y / step) + 1:
					for x in int(box.size.x / step) + 1:
						var p := box.position + Vector2(x + 0.5, y + 0.5) * step
						if Geometry2D.is_point_in_polygon(p, r):
							seeds.append(p)
		var ground: Dictionary = {}
		for g: Dictionary in job.gates:
			var m: Vector2 = (g.a + g.b) * 0.5
			var s: Vector2 = Vector2(-(g.b - g.a).y, (g.b - g.a).x).normalized()
			if Geometry2D.is_point_in_polygon(m - s * 1.2, ring):
				s = -s                                             # s points into the area
			if not Geometry2D.is_point_in_polygon(m + s * 1.2, ring) or Geometry2D.is_point_in_polygon(m - s * 1.2, ring):
				continue                                           # not on the border of this one
			var inner := true
			if seeds.size() > 0:
				if ground.is_empty():
					ground = _ground(job, ring, true, Rect2())
					for q: Dictionary in job.gates:                # not out at one gate and in again at the next
						if q.flags & 8:
							_shut(ground, q.a, q.b)
					var many := {}
					for p in seeds:
						var no := _spread(ground, p)
						if no > 0:
							many[no] = int(many.get(no, 0)) + 1
					ground.main = many.keys().filter(func(q): return many[q] * 10 >= seeds.size())
				inner = ground.main.is_empty() or _points(g, s).any(func(p): return _label(ground, p) in ground.main)
			var away := _ground(job, ring, false, Rect2(m, Vector2.ZERO).grow(40.0))
			var outer := false
			for p: Vector2 in _points(g, -s):
				var no := _spread(away, p)
				if no > 0 and (away.edge.has(no) or job.homes.any(func(h): return _label(away, h.at) == no)):
					outer = true
					break
			job.out[g.id] = [inner, outer]


static func _shut(g: Dictionary, a: Vector2, b: Vector2) -> void:
	var seen: PackedByteArray = g.seen
	var r := Rect2(a, Vector2.ZERO).expand(b).grow(1.2)
	for y in int(r.size.y * 2.0) + 1:
		for x in int(r.size.x * 2.0) + 1:
			var c := _cell(g, r.position + Vector2(x, y) * 0.5)
			if c >= 0:
				var p: Vector2 = g.at + Vector2(c % int(g.w) + 0.5, c / int(g.w) + 0.5) * 0.5
				if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < 1.0:
					seen[c] = 1
	g.seen = seen


## points one to two metres beside a gate
static func _points(g: Dictionary, s: Vector2) -> Array:
	var out := []
	var many := maxi(int(g.a.distance_to(g.b)), 3)
	for d: float in [1.3, 1.8, 2.3]:
		for k in many:
			out.append(g.a.lerp(g.b, (k + 0.5) / many) + s * d)
	return out


## The cells in a box (or around the ring) for _spread: only those inside the ring, or only those outside it. free: 0 = no way or not looked at yet
static func _ground(job: Dictionary, ring: PackedVector2Array, inside: bool, box: Rect2) -> Dictionary:
	var codes_: Image = job.codes
	if box.size == Vector2.ZERO:
		box = Rect2(ring[0], Vector2.ZERO)
		for p in ring:
			box = box.expand(p)
	var c := Rect2i(((box.position - job.at) * 2.0).floor(), (box.size * 2.0).ceil() + Vector2.ONE).intersection(Rect2i(Vector2i.ZERO, codes_.get_size()))
	var out := {"at": job.at + Vector2(c.position) * 0.5, "w": c.size.x, "h": c.size.y, "next": 2, "edge": {}}
	if c.size.x < 3 or c.size.y < 3:
		out.merge({"w": 0, "h": 0, "cost": PackedByteArray(), "seen": PackedByteArray()}, true)
		return out
	var part := codes_.get_region(c)
	part.convert(Image.FORMAT_R8)
	out.cost = part.get_data()
	var a := PackedByteArray()                                  # 1 = not part of it
	a.resize(c.size.x)
	var b := a.duplicate()
	(a if inside else b).fill(1)
	var seen := PackedByteArray()
	for y in c.size.y:
		var l := PackedFloat32Array()                          # where the row crosses the ring
		var z: float = out.at.y + (y + 0.5) * 0.5
		for k in ring.size():
			var p := ring[k]
			var q := ring[(k + 1) % ring.size()]
			if (p.y <= z) != (q.y <= z):
				l.append((p.x + (z - p.y) / (q.y - p.y) * (q.x - p.x) - out.at.x) * 2.0 - 0.5)
		l.sort()
		var x := 0
		for k in range(0, l.size() - 1, 2):
			var from := clampi(ceili(l[k]), x, c.size.x)
			var to := clampi(floori(l[k + 1]) + 1, from, c.size.x)
			seen.append_array(a.slice(0, from - x))
			seen.append_array(b.slice(0, to - from))
			x = to
		seen.append_array(a.slice(0, c.size.x - x))
	out.seen = seen
	return out


static func _cell(g: Dictionary, p: Vector2) -> int:
	var c := Vector2i(((p - g.at) * 2.0).floor())
	return c.y * g.w + c.x if c.x >= 0 and c.y >= 0 and c.x < g.w and c.y < g.h else -1


static func _label(g: Dictionary, p: Vector2) -> int:
	var c := _cell(g, p)
	return g.seen[c] if c >= 0 else 0


## gives everything that can be reached from p a number of its own (from 2) and says which; 0 = nobody can stand there
static func _spread(g: Dictionary, p: Vector2) -> int:
	var c := _cell(g, p)
	if c < 0:
		return 0
	var seen: PackedByteArray = g.seen
	var cost_: PackedByteArray = g.cost
	if seen[c] > 1:
		return seen[c]
	if seen[c] == 1 or cost_[c] == 0 or g.next > 250:
		return 0
	var no: int = g.next
	g.next = no + 1
	var w: int = g.w
	var h: int = g.h
	var edge := false
	var todo := PackedInt32Array([c])
	while todo.size() > 0:
		c = todo[-1]
		todo.resize(todo.size() - 1)
		if seen[c] != 0:
			continue
		var y := c / w
		var a := c
		while a > y * w and seen[a - 1] == 0 and cost_[a - 1] > 0:
			a -= 1
		var b := c
		while b < y * w + w - 1 and seen[b + 1] == 0 and cost_[b + 1] > 0:
			b += 1
		for k in range(a, b + 1):
			seen[k] = no
		edge = edge or y == 0 or y == h - 1 or a == y * w or b == y * w + w - 1
		for s: int in [-w, w]:
			if (s < 0 and y == 0) or (s > 0 and y == h - 1):
				continue
			var was := false
			for k in range(a + s, b + s + 1):
				var open := seen[k] == 0 and cost_[k] > 0
				if open and not was:
					todo.append(k)
				was = open
	if edge:
		g.edge[no] = true
	g.seen = seen
	return no


## the painted places and areas (or the ways through) as a picture for the ground shader
func picture(what := "plan_m") -> Texture2D:
	return _view[what].get_texture()


## what is here? world metres -> cost (0 = no way through)
func cost_at(p: Vector2) -> float:
	var c := Vector2i(((p - at) * 2.0).floor())
	if codes == null or c.x < 0 or c.y < 0 or c.x >= n or c.y >= n:
		return 0.0
	return codes.get_pixelv(c).r8 / 32.0


## is this ground kept free for ambulances?
func kept(p: Vector2) -> bool:
	var c := Vector2i(((p - at) * 2.0).floor())
	return codes != null and c.x >= 0 and c.y >= 0 and c.x < n and c.y < n and codes.get_pixelv(c).b > 0.5


## how much of a shape lies on houses, walls or water of the town, 0..1
func in_town(r: PackedVector2Array) -> float:
	if built == null or r.size() < 3:
		return 0.0
	var box := Rect2(r[0], Vector2.ZERO)
	for p in r:
		box = box.expand(p)
	var all := 0
	var hit := 0
	var step := clampf(sqrt(box.get_area() / 400.0), 0.25, 2.0)
	var y := box.position.y + step * 0.5
	while y < box.end.y:
		var x := box.position.x + step * 0.5
		while x < box.end.x:
			var p := Vector2(x, y)
			if Geometry2D.is_point_in_polygon(p, r):
				var c := Vector2i(((p - at) * 2.0).floor())
				if c.x >= 0 and c.y >= 0 and c.x < n and c.y < n:
					all += 1
					hit += 1 if built.get_pixelv(c).r > 0.6 else 0
			x += step
		y += step
	return float(hit) / all if all > 0 else 0.0


func has(p: Vector2, margin := 0.0) -> bool:
	return Rect2(at, Vector2.ONE * n * 0.5).grow(-margin).has_point(p)
