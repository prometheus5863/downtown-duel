extends Node3D
## The inside of one real building, made when you open its door: rooms cut to its outline, windows and doors exactly where the facade has
## them, stairs to every floor, furniture by what the room is for, and the people who live or work there. The outline and the number of
## walls are real, what stands in the rooms is imagined. Local frame: x along the street front, y up, z into the house.

const Geo := preload("res://scripts/twin/geo.gd")
const Facade := preload("res://scripts/twin/facade.gd")
const Kit := preload("res://scripts/twin/kit.gd")
const Person := preload("res://scripts/twin/person.gd")
const Citizen := preload("res://scripts/citizen.gd")
const Yard := preload("res://scripts/yard.gd")
const STEP := 3.1
const RUN := 3.45                                    ## length of a flight of stairs
const LAYER := 32                                     ## collision layer of rooms (the shell outside is on 1)
const ROOMS := [["living", "kitchen", "bed", "store", "bed", "study"], ["bed", "study", "bed", "living", "store"], ["bed", "store", "bed"]]
const PIECES := {"living": ["sofa", "tv", "tea_table", "chair", "cooler", "puja", "shelf", "chair"], "kitchen": ["kitchen", "fridge", "matka", "shelf", "tea_table"], "bed": ["bed", "almirah", "trunk", "chair", "sewing", "books"],
	"works": ["sacks", "rack", "sacks", "desk", "rack", "cot", "sacks", "trunk", "matka", "rack"], "store": ["sacks", "trunk", "cot", "wash", "shelf"], "study": ["desk", "books", "cot", "chair", "almirah"], "class": ["bench", "bench", "bench", "bench", "bench", "bench"], "raw": ["cot", "sacks", "matka", "chair"], "back": ["cot", "sacks", "trunk", "matka"]}
## things a family of the simulation owns (data/assets.json) -> what stands for them in the rooms
const OWN := {"living": {"chair": "chair", "stool": "chair", "bench": "bench", "table": "tea_table", "terminal": "tv", "ac": "cooler", "fan": "cooler", "banner": "puja", "candlestand": "puja"},
	"kitchen": {"cauldron": "kitchen", "pot": "matka", "vase": "matka", "vase2": "matka", "barrel": "matka", "keg": "matka", "sack": "sacks", "nightstand": "shelf", "bottleshelf": "shelf"},
	"bed": {"bed": "cot", "bed2": "bed", "cabinet": "almirah", "locker": "almirah", "chest": "trunk", "crate_metal": "trunk", "workbench2": "sewing", "bookcase": "books", "books": "books", "books2": "books", "bookstand": "books"}}
const HUES := [Color(0.82, 0.77, 0.64), Color(0.66, 0.78, 0.70), Color(0.64, 0.74, 0.80), Color(0.82, 0.68, 0.64), Color(0.80, 0.80, 0.76), Color(0.84, 0.76, 0.52)]

var rec: Dictionary
var side := 0
var base := 0.0
var half := Vector2.ZERO                              ## player.gd asks how big the place is (camera distance)
var poly := PackedVector2Array()
var inner := PackedVector2Array()
var box := Rect2()
var ways: Array = []                                  ## where you can walk in: [x0, x1, y0, y1, type] on the street side
var raised := -1                                      ## the bay whose shutter you opened
var plane := Vector4.ZERO                             ## the street side for the wall shader: normal x, z, distance, house door open
var bay_at := Vector4.ZERO                            ## the raised shutter for the wall shader
var seats: Array = []                                 ## [place, yaw] where somebody can sit
var leaf: Node3D
var high := 3.0
var rooms: Array = []                                 ## {r: Rect2, role, floor, bay}
var fans: Array = []
var lamps: Array = []
var probe: ReflectionProbe
var _lit := -1.0
var folk: Array = []
var family := ""                                       ## last name of the people who live here
var kit := Kit.new()
var rng := RandomNumberGenerator.new()
var _k := 0
var _floors := 1
var _strip := Rect2()
var _taken: Array = []
var _ways_in: Array = []                              # doorways inside, on this floor
var _hue := Color.WHITE
var _shop := false
var _shed := false
var _leaf := []


## rec = a record of Streets.built(). from = the side you stand in front of, bay = a closed shutter to raise. false = nothing to open.
## Runs on a worker thread: nothing in here may need the scene tree.
func build(r: Dictionary, from: int, bay := -1) -> bool:
	rec = r
	side = from
	raised = bay
	_shed = rec.kind == 3
	high = 3.0 if not _shed else clampf(rec.floors * STEP + 0.7, 3.2, 5.0)
	_k = Facade.seed_of(rec.id)
	rng.seed = int(rec.id) * 31 + 7
	_shop = rec.kind == 1
	_floors = mini(rec.floors, 4) if not _shed else 1
	base = rec.base
	var a: Vector2 = rec.ring[side]
	var b: Vector2 = rec.ring[(side + 1) % rec.ring.size()]
	var x := (a - b).normalized()
	var z := Vector2(-x.y, x.x)
	transform = Transform3D(Basis(Vector3(x.x, 0, x.y), Vector3.UP, Vector3(z.x, 0, z.y)), Vector3(b.x, base, b.y))
	plane = Vector4(-z.x, -z.y, -z.dot(b), 0.0)
	for p: Vector2 in rec.ring:
		poly.append(Vector2((p - b).dot(x), (p - b).dot(z)))
	var m := poly.size()
	for i in m:
		var d0 := (poly[i] - poly[i - 1]).normalized()
		var d1 := (poly[(i + 1) % m] - poly[i]).normalized()
		var n1 := Vector2(d1.y, -d1.x)
		var bi := (Vector2(d0.y, -d0.x) + n1).normalized()
		inner.append(poly[i] + bi * 0.18 / maxf(bi.dot(n1), 0.35))
	box = Rect2(inner[0], Vector2.ZERO)
	for p in inner:
		box = box.expand(p)
	half = box.size * 0.5
	if box.size.x < 2.0 or box.size.y < 2.0 or Geometry2D.triangulate_polygon(inner).is_empty():
		return false
	_hue = HUES[int(Facade.hk(_k, 40) * 5.99)] if rec.kind != 2 else Color(0.62, 0.52, 0.44)
	var l: float = _side(side).l
	for o: Array in _openings(side, 0):
		if o[4] in [Facade.OPEN, Facade.DOOR]:
			ways.append([l - float(o[1]), l - float(o[0]), o[2], o[3], o[4]])
			if o[5] == raised and o[4] == Facade.OPEN:
				var mid := transform * Vector3(l - (float(o[0]) + float(o[1])) * 0.5, 0, 0)
				bay_at = Vector4(mid.x, mid.z, (float(o[1]) - float(o[0])) * 0.5, 0)
	if ways.is_empty():
		return false
	_plan()
	for f in _floors:
		_ways_in = []
		_taken = [Rect2(_strip.position - Vector2(0.1, 0.9), _strip.size + Vector2(0.2, 1.8))] if _strip.size.x > 0.0 else []
		_floor(f)
	_finish()
	return true


## the openings of a side as they are now, with the raised shutter
func _openings(i: int, f: int) -> Array:
	var out := Facade.side(_side(i).l, rec.floors * STEP + (0.9 if not _shed else 1.2), _k, _is_front(i), i == 0, f, _shed, int(rec.get("slot", 26)))
	for o: Array in out:
		if o[4] == Facade.SHUT and f == 0 and i == side and o[5] == raised:
			o[4] = Facade.OPEN
		elif i != side and o[4] in [Facade.OPEN, Facade.DOOR]:
			o[4] = Facade.SHUT if o[4] == Facade.OPEN else Facade.DOOR
	return out


func _ready() -> void:
	add_to_group("interior")


func contains(p: Vector3) -> bool:
	var q := to_local(p)
	return q.y > -0.6 and q.y < _floors * STEP + 1.0 and Geometry2D.is_point_in_polygon(Vector2(q.x, q.z), poly)


## in the doorway or just outside it
func at_door(p: Vector3) -> bool:
	var q := to_local(p)
	if q.z < -1.4 or q.z > 0.6 or q.y < -1.6 or q.y > 3.0:
		return false
	for w: Array in ways:
		if q.x > float(w[0]) - 0.35 and q.x < float(w[1]) + 0.35:
			return true
	return false


func _is_front(i: int) -> bool:
	return _shop and (i == 0 or (i < 16 and int(rec.fronts) >> i & 1 == 1))


func _side(i: int) -> Dictionary:
	var a := poly[i]
	var b := poly[(i + 1) % poly.size()]
	var l := a.distance_to(b)
	var d := (b - a) / maxf(l, 0.01)
	return {"a": a, "b": b, "l": l, "d": d, "n": Vector2(d.y, -d.x)}


func _room_in(r: Rect2) -> bool:
	for p: Vector2 in [r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), r.get_center()]:
		if not Geometry2D.is_point_in_polygon(p, inner):
			return false
	return true


func _free(r: Rect2) -> bool:
	if not _room_in(r):
		return false
	for t: Rect2 in _taken:
		if t.intersects(r):
			return false
	return true


# ------------------------------------------------------------------ rooms

func _plan() -> void:
	# stairs along a side wall, clear of the door
	if _floors > 1:
		var spots := []
		for i in int(box.size.x - 0.96) + 1:                 # beside a wall if possible: from both ends towards the middle
			spots.append(box.position.x + i * 0.5)
			spots.append(box.end.x - 1.0 - i * 0.5)
		if rng.randf() < 0.5 and spots.size() > 1:
			spots[0] = box.end.x - 1.0
			spots[1] = box.position.x
		for x: float in spots:
			var z := box.end.y - RUN - 0.95
			while _strip.size.x == 0.0 and z >= box.position.y + (4.9 if _shop else 1.2):
				var r := Rect2(x + 0.02, z, 0.96, RUN)
				if _room_in(r.grow_individual(0, 0.9, 0, 0.9)):
					_strip = r
				z -= 0.7
		if _strip.size.x == 0.0:
			_floors = 1
	for f in _floors:
		var x0 := box.position.x
		var x1 := box.end.x
		if _strip.size.x > 0.0:
			if _strip.end.x > box.end.x - 0.6:
				x1 = _strip.position.x - 0.06
			elif _strip.position.x < box.position.x + 0.6:
				x0 = _strip.end.x + 0.06
		var z0 := box.position.y
		if _shop and f == 0:
			z0 = minf(box.position.y + 4.0, box.end.y)
			var l: float = _side(side).l
			for w: Array in _openings(side, 0):
				var bay := l / floorf(l / 3.0)
				rooms.append({"r": Rect2(l - (int(w[5]) + 1) * bay, box.position.y, bay, z0 - box.position.y), "role": "shop" if w[4] == Facade.OPEN else ("entry" if w[4] == Facade.DOOR else "shut"), "floor": 0, "bay": w[5]})
			if box.end.y - z0 < 2.2:
				continue
		var rows := clampi(roundi((box.end.y - z0) / 4.3), 1, 4) if not _shed else 1
		var n := 0
		for j in rows:
			var cols := clampi(roundi((x1 - x0) / (5.0 if j == 0 else 4.2)), 1, 7) if not _shed else 1
			var xs := _cuts(x0, x1, cols, f if j == 0 else -1)
			for i in cols:
				var r := Rect2(xs[i], lerpf(z0, box.end.y, float(j) / rows), xs[i + 1] - xs[i], (box.end.y - z0) / rows)
				var role: String = ROOMS[mini(f, 2)][n % ROOMS[mini(f, 2)].size()]
				if rec.kind == 4:
					role = "class"
				elif rec.kind == 2:
					role = "raw"
				elif _shed:
					role = "works"
				elif _shop and f == 0:
					role = "back"
				rooms.append({"r": r, "role": role, "floor": f, "bay": -1, "row": j, "col": i, "cols": cols, "rows": rows})
				n += 1


## where the walls between the rooms of a row meet the street wall: never in the middle of its door or a window
func _cuts(x0: float, x1: float, cols: int, f: int) -> Array:
	var out := [x0]
	var l: float = _side(side).l
	for i in range(1, cols):
		var x := lerpf(x0, x1, float(i) / cols)
		if f >= 0:
			for o: Array in _openings(side, f):
				var pad := 0.55 if o[4] == Facade.DOOR else 0.12
				var a := l - float(o[1]) - pad
				var b := l - float(o[0]) + pad
				if x > a and x < b:
					x = a if x - a < b - x else b
		out.append(clampf(x, out[-1] + 1.2, maxf(x1 - 1.2 * (cols - i), out[-1] + 1.2)))
	out.append(x1)
	return out


func _floor(f: int) -> void:
	var y := f * STEP
	kit.at = Transform3D()
	# floor and ceiling, open where the stairs come through
	var cut := PackedVector2Array()
	if _strip.size.x > 0.0:
		var s := _strip.grow_individual(0.0, -0.25, 0.0, 0.0)
		cut = PackedVector2Array([s.position, Vector2(s.end.x, s.position.y), s.end, Vector2(s.position.x, s.end.y)])
	var tile: bool = Facade.hk(_k, 50 + f) < 0.5 and rec.kind < 2
	var fc := Kit.paint(([Color(0.78, 0.74, 0.66), Color(0.66, 0.68, 0.68), Color(0.80, 0.70, 0.60)] if tile else [Color(0.43, 0.27, 0.22), Color(0.50, 0.49, 0.46), Color(0.33, 0.38, 0.35)])[int(Facade.hk(_k, 60) * 2.99)], Kit.TILES if tile else Kit.CEMENT)
	_slab(y + 0.02, fc, cut if f > 0 else PackedVector2Array(), true)
	_slab(y + high, Kit.paint(Color(0.80, 0.79, 0.75), Kit.PLASTER) if rec.kind < 2 or rec.kind == 4 else Kit.paint(Color(0.55, 0.54, 0.51), Kit.METAL if _shed else Kit.PLASTER), cut if f < _floors - 1 else PackedVector2Array(), false)
	if _shed:                                            # steel trusses under the sheets
		for i in int(box.size.x / 3.5):
			var x := box.position.x + (i + 0.5) * 3.5
			for part: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([Vector2(x, box.position.y), Vector2(x, box.end.y)]), inner):
				kit.box(Vector3(x, high - 0.42, (part[0].y + part[-1].y) * 0.5), Vector3(0.07, 0.10, absf(part[-1].y - part[0].y)), Kit.paint(Color(0.24, 0.20, 0.18), Kit.METAL))
				kit.box(Vector3(x, high - 0.10, (part[0].y + part[-1].y) * 0.5), Vector3(0.07, 0.08, absf(part[-1].y - part[0].y)), Kit.paint(Color(0.24, 0.20, 0.18), Kit.METAL))
				for t in int(absf(part[-1].y - part[0].y) / 0.8):
					kit.box(Vector3(x, high - 0.34, minf(part[0].y, part[-1].y) + 0.4 + t * 0.8), Vector3(0.04, 0.26, 0.05), Kit.paint(Color(0.24, 0.20, 0.18), Kit.METAL))
	for i in poly.size():
		_outer(i, f)
	if f == 0:                                           # a ramp under the door step, so nobody trips
		for w: Array in ways:
			var g := 9.0
			for x: float in [w[0], w[1]]:
				var p := transform * Vector3(x, 0, -1.5)
				g = minf(g, Geo.height(p.x, p.z) - base - 0.02)
			var prof := [Vector2(-1.5, minf(g, float(w[2]))), Vector2(-0.05, w[2]), Vector2(0.2, w[2]), Vector2(0.55, 0.02)]
			for i in 3:
				var a: Vector2 = prof[i]
				var b: Vector2 = prof[i + 1]
				kit.solid.append_array([Vector3(w[0], a.y, a.x), Vector3(w[1], a.y, a.x), Vector3(w[1], b.y, b.x), Vector3(w[0], a.y, a.x), Vector3(w[1], b.y, b.x), Vector3(w[0], b.y, b.x)])
			_taken.append(Rect2(float(w[0]) - 0.2, 0.0, float(w[1]) - float(w[0]) + 0.4, 1.5))
	if _strip.size.x > 0.0:
		if f < _floors - 1:
			_flight(y)
		if f > 0:
			_rail(y, cut)
	var mine := rooms.filter(func(q): return q.floor == f)
	_split(mine, y)
	var done := 0
	for q: Dictionary in mine:
		if q.role == "shop":
			_shop_unit(q)
		elif q.role in PIECES and done < 12 and _room_in(Rect2(q.r.get_center() - Vector2(0.6, 0.6), Vector2(1.2, 1.2))):
			_furnish(q, y)
			done += 1


func _slab(y: float, col: Color, cut: PackedVector2Array, up: bool) -> void:
	var parts: Array = [inner]
	if not cut.is_empty():                              # the four pieces round the hole (a polygon with a hole can't be triangulated)
		parts = []
		var b := box.grow(1.0)
		for r: Rect2 in [Rect2(b.position, Vector2(cut[0].x - b.position.x, b.size.y)), Rect2(cut[1].x, b.position.y, b.end.x - cut[1].x, b.size.y),
				Rect2(cut[0].x, b.position.y, cut[1].x - cut[0].x, cut[0].y - b.position.y), Rect2(cut[0].x, cut[2].y, cut[1].x - cut[0].x, b.end.y - cut[2].y)]:
			parts.append_array(Geometry2D.intersect_polygons(inner, PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])))
	for part: PackedVector2Array in parts:
		var tri := Geometry2D.triangulate_polygon(part)
		for i in range(0, tri.size(), 3):
			var p := []
			var u := []
			for j in 3:
				p.append(Vector3(part[tri[i + j]].x, y, part[tri[i + j]].y))
				u.append(part[tri[i + j]])
			p.append(p[2])
			u.append(u[2])
			kit.quad(p, Vector3.UP if up else Vector3.DOWN, col, u, true)
	if up and not cut.is_empty():                       # the edge of the slab round the stairs
		for i in 4:
			var a := cut[i]
			var b := cut[(i + 1) % 4]
			var c := (cut[0] + cut[2]) * 0.5
			var n := (c - (a + b) * 0.5)
			n = Vector2(n.x, 0).normalized() if absf((b - a).x) < 0.01 else Vector2(0, n.y).normalized()
			kit.quad([Vector3(a.x, y - 0.12, a.y), Vector3(b.x, y - 0.12, b.y), Vector3(b.x, y, b.y), Vector3(a.x, y, a.y)], Vector3(n.x, 0, n.y), Kit.paint(Color(0.6, 0.59, 0.56), Kit.CEMENT), [Vector2(0, 0), Vector2(1, 0), Vector2(1, 0.12), Vector2(0, 0.12)])


## An outside wall seen from inside, with its windows.
func _outer(i: int, f: int) -> void:
	var s := _side(i)
	if s.l < 0.1:
		return
	var y := f * STEP
	var m := poly.size()
	var ta: float = (inner[i] - s.a).dot(s.d)
	var tb: float = (inner[(i + 1) % m] - s.a).dot(s.d)
	var nn := Vector3(s.n.x, 0, s.n.y)
	var wall := Kit.paint(_hue, Kit.WALL if rec.kind != 2 else Kit.PLASTER) if not _shed else Kit.paint(Color(0.50, 0.53, 0.55), Kit.METAL)
	var frame := Kit.paint(Facade.wood(_k), Kit.WOOD)
	var panel := func(t0: float, t1: float, y0: float, y1: float, deep: float, col: Color, hard: bool) -> void:
		if t1 - t0 < 0.01 or y1 - y0 < 0.01:
			return
		var p: Vector2 = s.a + s.d * t0 + s.n * deep
		var q: Vector2 = s.a + s.d * t1 + s.n * deep
		kit.quad([Vector3(p.x, y + y0, p.y), Vector3(q.x, y + y0, q.y), Vector3(q.x, y + y1, q.y), Vector3(p.x, y + y1, p.y)], nn, col, [Vector2(t0, y0), Vector2(t1, y0), Vector2(t1, y1), Vector2(t0, y1)], hard)
	var t := ta
	var face := i == side and f == 0                      # here the outside of the wall stops you too (doors.gd takes the shell away at the door)
	var to := 0.0
	for o: Array in _openings(i, f):
		var x0 := maxf(o[0], ta + 0.02)
		var x1 := minf(o[1], tb - 0.02)
		if x1 - x0 < 0.3:
			continue
		var y0: float = o[2]
		var y1: float = o[3]
		var type: int = o[4]
		var way := i == side and type in [Facade.DOOR, Facade.OPEN]
		panel.call(t, x0, 0.0, high, 0.18, wall, true)
		panel.call(x0, x1, 0.0, y0, 0.18, wall, not way)
		panel.call(x0, x1, y1, high, 0.18, wall, true)
		t = x1
		if face:
			_stop(s, to, x0, 0.0, high)
			if not way:
				_stop(s, x0, x1, 0.0, high)
			to = x1
		for q: Array in [[x0, s.d], [x1, -s.d]]:            # the thickness of the wall
			var p: Vector2 = s.a + s.d * float(q[0])
			var p2: Vector2 = p + s.n * 0.18
			kit.quad([Vector3(p.x, y + y0, p.y), Vector3(p2.x, y + y0, p2.y), Vector3(p2.x, y + y1, p2.y), Vector3(p.x, y + y1, p.y)], Vector3(q[1].x, 0, q[1].y), wall, [Vector2(0, y0 + 1.1), Vector2(0.18, y0 + 1.1), Vector2(0.18, y1 + 1.1), Vector2(0, y1 + 1.1)], true)
		for q: Array in [[y0, Vector3.UP], [y1, Vector3.DOWN]]:
			var p: Vector2 = s.a + s.d * x0
			var p2: Vector2 = s.a + s.d * x1
			var h: float = y + float(q[0])
			kit.quad([Vector3(p.x, h, p.y), Vector3(p2.x, h, p2.y), Vector3(p2.x + nn.x * 0.18, h, p2.y + nn.z * 0.18), Vector3(p.x + nn.x * 0.18, h, p.y + nn.z * 0.18)], q[1], Kit.paint(Color(0.6, 0.59, 0.56), Kit.CEMENT), [Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, 0.18), Vector2(x0, 0.18)], not way)
		if type != Facade.WINDOW and not way:
			panel.call(x0, x1, y0, y1, 0.05, Kit.paint(Color(0.45, 0.48, 0.50), Kit.METAL) if type == Facade.SHUT or _shed else frame, true)
			continue
		kit.at = Transform3D(Basis(Vector3(s.d.x, 0, s.d.y), Vector3.UP, Vector3(s.d.x, 0, s.d.y).cross(Vector3.UP)), Vector3(s.a.x, y, s.a.y))
		var z := -0.05 if kit.at.basis.z.dot(nn) < 0.0 else 0.05
		var w := x1 - x0
		var xm := (x0 + x1) * 0.5
		if type == Facade.WINDOW:
			var iron := Kit.paint(Color(0.12, 0.12, 0.13), Kit.METAL)
			for q: Array in [[x0 + 0.03, 0.06, y0, y1 - y0], [x1 - 0.03, 0.06, y0, y1 - y0], [xm, 0.05, y0, y1 - y0]]:
				kit.box(Vector3(q[0], q[2], z), Vector3(q[1], q[3], 0.05), frame)
			for h: float in [y0, y1 - 0.06]:
				kit.box(Vector3(xm, h, z), Vector3(w, 0.06, 0.05), frame)
			for b in int(w / 0.13):
				kit.box(Vector3(x0 + (b + 0.5) * 0.13, y0, z * 0.4), Vector3(0.012, y1 - y0, 0.012), iron)
			for h: float in [y0 + 0.32, y0 + 0.75]:
				kit.box(Vector3(xm, h, z * 0.4), Vector3(w, 0.02, 0.012), iron)
			panel.call(x0, x1, y0, y1, 0.02, Color.WHITE, false)
			kit.v.resize(kit.v.size() - 6)                       # only its collision is wanted
			kit.n.resize(kit.v.size())
			kit.c.resize(kit.v.size())
			kit.uv.resize(kit.v.size())
			var p := [Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]
			for q: int in [0, 1, 2, 0, 2, 3]:
				var c2: Vector2 = p[q]
				kit.solid.append(kit.at * Vector3(c2.x, c2.y, 0.0))
			if rec.kind != 2 and Facade.hk(_k, 70 + i) < 0.7:        # curtains pushed to the sides
				var cloth := Kit.paint(Kit.FAB[int(Facade.hk(_k, 42 + f) * 6.99)], Kit.PRINT)
				kit.box(Vector3(xm, y1 + 0.10, z * 5.2), Vector3(w + 0.3, 0.025, 0.025), Kit.paint(Color(0.6, 0.6, 0.6), Kit.STEEL))
				for e: float in [-1.0, 1.0]:
					for j in 4:
						kit.box(Vector3(xm + e * (w * 0.5 + 0.10 - j * 0.075), y0 - 0.2, z * (5.0 + 0.5 * (j % 2))), Vector3(0.07, y1 - y0 + 0.3, 0.03), cloth)
		elif type == Facade.DOOR and not _shed:
			for q: Array in [[x0 + 0.03, 0.07], [x1 - 0.03, 0.07]]:
				kit.box(Vector3(q[0], y0, z * 1.8), Vector3(q[1], y1 - y0, 0.12), frame)
			kit.box(Vector3(xm, y1 - 0.06, z * 1.8), Vector3(w, 0.07, 0.12), frame)
			_leaf = [kit.at * Vector3(x1 - 0.07, y0 + 0.01, z * 0.8), w - 0.14, y1 - y0 - 0.08]
		kit.at = Transform3D()
	panel.call(t, tb, 0.0, high, 0.18, wall, true)
	if face:
		_stop(s, to, s.l, 0.0, high)


## an invisible piece of the outside of a wall
func _stop(s: Dictionary, t0: float, t1: float, y0: float, y1: float) -> void:
	if t1 - t0 < 0.02:
		return
	var p: Vector2 = s.a + s.d * t0
	var q: Vector2 = s.a + s.d * t1
	kit.solid.append_array([Vector3(p.x, y0 - 3.0, p.y), Vector3(q.x, y0 - 3.0, q.y), Vector3(q.x, y1, q.y), Vector3(p.x, y0 - 3.0, p.y), Vector3(q.x, y1, q.y), Vector3(p.x, y1, p.y)])


func _flight(y: float) -> void:
	var n := 17
	var col := Kit.paint(Color(0.55, 0.53, 0.49), Kit.CEMENT)
	var x := _strip.get_center().x
	for i in n:
		kit.box(Vector3(x, y + STEP / n * i - 0.10 * int(i > 0), _strip.position.y + RUN / n * (i + 0.5)), Vector3(_strip.size.x, STEP / n + 0.10 * int(i > 0), RUN / n + 0.02), col)
	var a := _strip.position
	var b := _strip.end
	kit.solid.append_array([Vector3(a.x, y, a.y - 0.05), Vector3(b.x, y, a.y - 0.05), Vector3(b.x, y + STEP + 0.02, b.y), Vector3(a.x, y, a.y - 0.05), Vector3(b.x, y + STEP + 0.02, b.y), Vector3(a.x, y + STEP + 0.02, b.y)])


func _rail(y: float, cut: PackedVector2Array) -> void:
	var iron := Kit.paint(Color(0.14, 0.14, 0.15), Kit.METAL)
	var right := _strip.position.x > box.get_center().x
	var x := _strip.position.x - 0.03 if right else _strip.end.x + 0.03
	var z0 := cut[0].y
	var z1 := _strip.end.y
	for i in int((z1 - z0) / 0.14):
		kit.box(Vector3(x, y, z0 + i * 0.14), Vector3(0.016, 0.9, 0.016), iron)
	kit.box(Vector3(x, y + 0.9, (z0 + z1) * 0.5), Vector3(0.06, 0.04, z1 - z0), Kit.paint(Color(0.36, 0.22, 0.12), Kit.WOOD))
	kit.block(Vector3(x, y, (z0 + z1) * 0.5), Vector3(0.06, 1.0, z1 - z0))
	kit.box(Vector3(_strip.get_center().x, y + 0.9, z0 - 0.03), Vector3(_strip.size.x, 0.04, 0.06), Kit.paint(Color(0.36, 0.22, 0.12), Kit.WOOD))
	for i in 7:
		kit.box(Vector3(_strip.position.x + 0.07 + i * 0.137, y, z0 - 0.03), Vector3(0.016, 0.9, 0.016), iron)
	kit.block(Vector3(_strip.get_center().x, y, z0 - 0.03), Vector3(_strip.size.x, 1.0, 0.06))


## Walls between the rooms, with doorways so that every room can be reached.
func _split(mine: Array, y: float) -> void:
	for q: Dictionary in mine:
		var r: Rect2 = q.r
		if q.role in ["shop", "shut", "entry"]:
			if r.position.x > box.position.x + 0.5:
				_wall(r.position, Vector2(r.position.x, r.end.y), [], y)
			var back := mine.any(func(o): return o.role == "back")
			_wall(Vector2(r.position.x, r.end.y), r.end, [[r.size.x * 0.5 - 0.45, r.size.x * 0.5 + 0.45]] if back and q.role != "shut" else [], y)
			continue
		if int(q.row) > 0:
			var c := r.size.x * (0.30 + 0.4 * rng.randf()) - 0.47
			_wall(r.position, Vector2(r.end.x, r.position.y), [[c, c + 0.94]], y)
		if int(q.col) > 0:
			var first: bool = int(q.row) == 0
			var c := r.size.y - 1.35 if not first else r.size.y * 0.62
			_wall(r.position, Vector2(r.position.x, r.end.y), [[c, c + 0.94]] if first or rng.randf() < 0.4 else [], y)


func _wall(p: Vector2, q: Vector2, gaps: Array, y: float) -> void:
	var l := p.distance_to(q)
	if l < 0.3:
		return
	var d := (q - p) / l
	var wall := Kit.paint(_hue, Kit.WALL if rec.kind != 2 else Kit.PLASTER)
	var wood := Kit.paint(Facade.wood(_k), Kit.WOOD)
	var ways_ := gaps.filter(func(g): return Geometry2D.is_point_in_polygon(p + d * float(g[0]), inner) and Geometry2D.is_point_in_polygon(p + d * float(g[1]), inner))
	var parts := Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([p, q]), inner)
	if _strip.size.x > 0.0:                                  # never across the stairs
		var s := _strip.grow_individual(0.1, 0.95, 0.1, 0.95)
		var hole := PackedVector2Array([s.position, Vector2(s.end.x, s.position.y), s.end, Vector2(s.position.x, s.end.y)])
		var left: Array[PackedVector2Array] = []
		for part in parts:
			left.append_array(Geometry2D.clip_polyline_with_polygon(part, hole))
		parts = left
	for part: PackedVector2Array in parts:
		var t0 := minf((part[0] - p).dot(d), (part[-1] - p).dot(d))
		var t1 := maxf((part[0] - p).dot(d), (part[-1] - p).dot(d))
		kit.at = Transform3D(Basis(Vector3(d.x, 0, d.y), Vector3.UP, Vector3(d.x, 0, d.y).cross(Vector3.UP)), Vector3(p.x, y, p.y))
		var t := t0
		for g: Array in ways_:
			var g0 := float(g[0])
			var g1 := float(g[1])
			if g0 < t0 + 0.03 or g1 > t1 - 0.03:          # beside the stairs the wall is open anyway
				continue
			kit.box(Vector3((t + g0) * 0.5, 0.0, 0), Vector3(maxf(g0 - t, 0.01), high, 0.11), wall, true)
			kit.box(Vector3((g0 + g1) * 0.5, 2.06, 0), Vector3(g1 - g0, high - 2.06, 0.11), Kit.paint(_hue, Kit.PLASTER), true)
			for x: float in [g0 + 0.025, g1 - 0.025]:
				kit.box(Vector3(x, 0, 0), Vector3(0.05, 2.06, 0.14), wood)
			kit.box(Vector3((g0 + g1) * 0.5, 2.02, 0), Vector3(g1 - g0, 0.05, 0.14), wood)
			t = g1
			var m := p + d * (g0 + g1) * 0.5
			_taken.append(Rect2(m - Vector2(0.62, 0.62), Vector2(1.24, 1.24)))
			_ways_in.append(_taken[-1])
		kit.box(Vector3((t + t1) * 0.5, 0, 0), Vector3(maxf(t1 - t, 0.01), high, 0.11), wall, true)
	kit.at = Transform3D()


# ------------------------------------------------------------------ what stands in them

func _furnish(q: Dictionary, y: float) -> void:
	var r: Rect2 = q.r.grow(-0.07)
	if q.role == "class":
		_class(q, y)
		return
	if _shed:                                             # goods along the walls, stacks and work tables down the middle
		for i in clampi(int(r.get_area() / 9.0), 6, 70):
			_place(PIECES.works[i % PIECES.works.size()], r, y, true)
		var n := int(r.size.y / 3.2)
		for j in n:
			for i in maxi(int(r.size.x / 6.5), 1):
				var c := r.position + Vector2(r.size.x * (i + 0.5) / maxi(int(r.size.x / 6.5), 1), r.size.y * (j + 0.5) / n)
				var s: Array = Kit.SIZE.crates
				if j > 0 and rng.randf() < 0.62 and _free(Rect2(c - Vector2(s[0], s[1]) * 0.5, Vector2(s[0], s[1])).grow(0.15)):
					_taken.append(Rect2(c - Vector2(s[0], s[1]) * 0.5, Vector2(s[0], s[1])).grow(0.6))
					kit.at = Transform3D(Basis(), Vector3(c.x, y + 0.02, c.y - float(s[1]) * 0.5))
					kit.thing("crates" if rng.randf() < 0.7 else "sacks", rng)
					kit.at = Transform3D()
	var all: Array = PIECES[q.role] if not _shed else []
	if rec.has("home") and OWN.has(q.role):                 # their own things first
		all = all.duplicate()
		var mine := []
		for it: String in rec.home.items:
			if OWN[q.role].has(it) and mine.size() < 6:
				mine.append(OWN[q.role][it])
				all.erase(OWN[q.role][it])
		for id: String in mine:
			_place(id, r, y)
	for id: String in all:
		if rng.randf() < 0.12:
			continue
		_place(id, r, y)
	if _shed:
		for i in clampi(int(r.size.x / 6.0), 1, 4):
			_lamp(Rect2(r.position.x + r.size.x * i / clampi(int(r.size.x / 6.0), 1, 4), r.position.y, r.size.x / clampi(int(r.size.x / 6.0), 1, 4), r.size.y), y, false)
		return
	_lamp(r, y, q.role in ["living", "bed", "study"])
	if q.role in ["living", "bed"]:
		_hang(r, y)


## Tries the walls of a room until the thing fits. Returns where it stands.
func _place(id: String, r: Rect2, y: float, anywhere := false) -> Vector2:
	var s: Array = Kit.SIZE[id]
	var w: float = s[0]
	var d: float = s[1]
	var start := rng.randi() % 4
	for i in 4:
		var e := (start + i) % 4
		var along := r.size.x if e % 2 == 0 else r.size.y
		if along < w + 0.1:
			continue
		for k: float in ([0.0, 1.0, 0.5, 0.25, 0.75] if not anywhere else [rng.randf(), rng.randf(), rng.randf()]):
			var t := lerpf(w * 0.5 + 0.04, along - w * 0.5 - 0.04, k)
			var foot: Vector2
			var into: Vector2
			match e:
				0: foot = Vector2(r.position.x + t, r.position.y); into = Vector2(0, 1)
				1: foot = Vector2(r.end.x, r.position.y + t); into = Vector2(-1, 0)
				2: foot = Vector2(r.position.x + t, r.end.y); into = Vector2(0, -1)
				3: foot = Vector2(r.position.x, r.position.y + t); into = Vector2(1, 0)
			var a := foot + into.orthogonal() * w * 0.5 + into * 0.02
			var b := foot - into.orthogonal() * w * 0.5 + into * d
			var area := Rect2(a, Vector2.ZERO).expand(b)
			if _free(area):
				_taken.append(area.grow(0.08))
				var z := Vector3(into.x, 0, into.y)
				kit.at = Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), Vector3(foot.x, y + 0.02, foot.y))
				kit.thing(id, rng)
				if id in ["sofa", "chair", "cot", "bed"]:
					var sit: float = {"sofa": 0.78, "chair": 0.60, "cot": 0.62, "bed": 1.62}[id]      # sitting hips are 0.32 behind the feet
					var to_side := into if id in ["sofa", "chair"] else into.orthogonal() * (1.0 if rng.randf() < 0.5 else -1.0)
					var place := foot + into * sit + (Vector2.ZERO if id in ["sofa", "chair"] else to_side * (w * 0.5 - 0.06))
					seats.append([Vector3(place.x, y + 0.02, place.y), atan2(to_side.x, to_side.y)])
				kit.at = Transform3D()
				return foot + into * d * 0.5
	return Vector2.INF


func _lamp(r: Rect2, y: float, fan: bool) -> void:
	var c := r.get_center()
	if not Geometry2D.is_point_in_polygon(c, inner):
		return
	# a tube light on the wall, or hanging where the wall isn't straight
	var wall := r.position.y < 0.5 and _room_in(Rect2(c.x - 0.6, r.position.y + 0.02, 1.2, 0.1))
	kit.box(Vector3(c.x, y + (2.55 if wall else high - 0.12), r.position.y + 0.06 if wall else c.y - 0.5), Vector3(1.15, 0.035, 0.035), Kit.paint(Color(0.95, 0.98, 1.0), Kit.LAMP))
	kit.box(Vector3(c.x, y + (2.585 if wall else high - 0.085), r.position.y + 0.05 if wall else c.y - 0.5), Vector3(1.22, 0.05, 0.05), Kit.paint(Color(0.85, 0.85, 0.82), Kit.PLASTIC))
	var l := OmniLight3D.new()
	l.position = Vector3(c.x, y + 2.3, c.y)
	l.omni_range = clampf(r.size.length() * 0.9, 3.5, 7.0) if not _shed else 11.0
	l.light_energy = 0.95 if not _shed else 1.5
	l.light_color = Color(1.0, 0.95, 0.86)
	l.light_specular = 0.2
	l.omni_attenuation = 0.8
	add_child(l)
	lamps.append(l)
	if fan and _free(Rect2(c - Vector2(0.1, 0.1), Vector2(0.2, 0.2))):
		var k := Kit.new()
		var brown := Kit.paint(Color(0.32, 0.20, 0.13), Kit.METAL)
		k.cyl(Vector3(0, -0.05, 0), 0.11, 0.09, 0.09, brown, 12)
		k.box(Vector3(0, 0.03, 0), Vector3(0.03, 0.35, 0.03), brown)
		for i in 3:
			k.at = Transform3D(Basis(Vector3.UP, TAU * i / 3.0) * Basis(Vector3.RIGHT, 0.12), Vector3.ZERO)
			k.box(Vector3(0.36, -0.02, 0), Vector3(0.52, 0.012, 0.13), brown)
		var f := MeshInstance3D.new()
		f.mesh = k.mesh()
		f.position = Vector3(c.x, y + 2.62, c.y)
		add_child(f)
		fans.append(f)


## no doorway or stairs here (furniture is lower than the pictures)
func _clear_wall(r: Rect2) -> bool:
	for t: Rect2 in _ways_in:
		if t.intersects(r):
			return false
	return not (_strip.size.x > 0.0 and _strip.grow(0.1).intersects(r))


## a calendar, a clock, a picture
func _hang(r: Rect2, y: float) -> void:
	for i in 1 + rng.randi() % 3:
		var t := lerpf(r.position.y + 0.6, r.end.y - 0.6, rng.randf())
		var right := rng.randf() < 0.5
		var x := r.end.x if right else r.position.x
		if not Geometry2D.is_point_in_polygon(Vector2(x + (-0.1 if right else 0.1), t), inner) or not _clear_wall(Rect2(x - 0.15, t - 0.35, 0.3, 0.7)):
			continue
		var w := 0.28 + 0.25 * rng.randf()
		var h := w * (1.35 if rng.randf() < 0.6 else 0.75)
		var z := Vector3(-1 if right else 1, 0, 0)
		kit.at = Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), Vector3(x, y + 1.65, t))
		kit.box(Vector3(0, 0, 0.012), Vector3(w + 0.05, h + 0.05, 0.02), Kit.paint(Color(0.20, 0.12, 0.07), Kit.WOOD))
		kit.quad([Vector3(-w * 0.5, 0.025, 0.024), Vector3(w * 0.5, 0.025, 0.024), Vector3(w * 0.5, h + 0.025, 0.024), Vector3(-w * 0.5, h + 0.025, 0.024)], Vector3.BACK, Kit.paint(Kit.FAB[rng.randi() % 7], Kit.PAPER), [Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)])
	kit.at = Transform3D()


func _class(q: Dictionary, y: float) -> void:
	var r: Rect2 = q.r.grow(-0.1)
	_lamp(r, y, true)
	kit.at = Transform3D(Basis(Vector3(0, 0, -1), Vector3.UP, Vector3(1, 0, 0)), Vector3(r.position.x, y + 0.02, r.get_center().y))
	if _room_in(Rect2(r.position + Vector2(0.05, r.size.y * 0.3), Vector2(0.2, r.size.y * 0.4))):
		kit.box(Vector3(0, 0.95, 0.03), Vector3(minf(r.size.y * 0.6, 2.6), 1.15, 0.03), Kit.paint(Color(0.07, 0.16, 0.12), Kit.CEMENT))
	for i in int((r.size.x - 2.2) / 1.05):
		for j in int((r.size.y - 0.8) / 1.75):
			var c := Vector2(r.position.x + 2.0 + i * 1.05, r.position.y + 1.2 + j * 1.75)
			if _free(Rect2(c - Vector2(0.1, 0.8), Vector2(0.95, 1.6))):
				kit.at = Transform3D(Basis(Vector3(0, 0, -1), Vector3.UP, Vector3(1, 0, 0)), Vector3(c.x, y + 0.02, c.y))
				kit.thing("bench", rng)
	kit.at = Transform3D()


## One shutter, one shop: the counter in front, shelves on three sides, as the facade shows it from the street.
func _shop_unit(q: Dictionary) -> void:
	var r: Rect2 = q.r.grow_individual(-0.08, 0, -0.08, -0.08)
	var wood := Kit.paint(Color(0.40, 0.25, 0.14), Kit.WOOD)
	var gap_right := rng.randf() < 0.5
	var w := r.size.x - 0.95
	var x := r.position.x + (w * 0.5 if gap_right else 0.95 + w * 0.5)
	kit.box(Vector3(x, 0.02, 0.95), Vector3(w, 0.86, 0.50), wood, true)
	kit.box(Vector3(x, 0.88, 0.95), Vector3(w + 0.04, 0.035, 0.56), Kit.paint(Color(0.52, 0.42, 0.30), Kit.WOOD))
	kit.quad([Vector3(x - w * 0.48, 0.10, 0.695), Vector3(x + w * 0.48, 0.10, 0.695), Vector3(x + w * 0.48, 0.80, 0.695), Vector3(x - w * 0.48, 0.80, 0.695)], Vector3.FORWARD, Color(rng.randi() % 200 / 255.0, 0, 0, Kit.GOODS / 20.0), [Vector2(0, 0), Vector2(w, 0), Vector2(w, 0.7), Vector2(0, 0.7)])
	kit.box(Vector3(x + w * 0.3, 0.915, 0.95), Vector3(0.32, 0.16, 0.26), Kit.paint(Color(0.25, 0.26, 0.28), Kit.PLASTIC))
	kit.cyl(Vector3(x - w * 0.25, 0.915, 0.92), 0.09, 0.09, 0.22, Kit.paint(Color(0.70, 0.55, 0.20), Kit.PLASTIC), 12)
	kit.cyl(Vector3(x - w * 0.25 + 0.22, 0.915, 0.94), 0.09, 0.09, 0.22, Kit.paint(Color(0.55, 0.20, 0.15), Kit.PLASTIC), 12)
	_taken.append(Rect2(r.position.x, 0, r.size.x, 2.1))
	for z: float in [1.75, 3.2]:
		for e: float in [0.0, 1.0]:
			var foot := Vector2(lerpf(r.position.x, r.end.x, e), z + 0.02)
			if z + 0.75 < r.end.y and _room_in(Rect2(Vector2(foot.x - 0.02 if e == 1.0 else foot.x, z - 0.7), Vector2(0.02, 1.4))):
				var into := Vector3(1.0 - 2.0 * e, 0, 0)
				kit.at = Transform3D(Basis(Vector3.UP.cross(into), Vector3.UP, into), Vector3(foot.x, 0.02, foot.y))
				kit.thing("rack", rng)
	var has_back := rooms.any(func(o): return o.role == "back")
	for i in int(r.size.x / 1.45):
		var xx := r.position.x + 0.75 + i * 1.45
		if (not has_back or absf(xx - r.get_center().x) > 1.2) and _room_in(Rect2(xx - 0.7, r.end.y - 0.4, 1.4, 0.35)):
			kit.at = Transform3D(Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD), Vector3(xx, 0.02, r.end.y))
			kit.thing("rack", rng)
	kit.at = Transform3D()
	_lamp(Rect2(r.position.x, 1.3, r.size.x, r.end.y - 1.3), 0.0, false)
	q["keeper"] = Vector3(r.get_center().x, 0.02, 1.62)


func _finish() -> void:
	var m := MeshInstance3D.new()
	m.mesh = kit.mesh()
	add_child(m)
	var b := StaticBody3D.new()
	b.collision_layer = LAYER
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var s := ConcavePolygonShape3D.new()
	s.backface_collision = true
	s.set_faces(kit.solid)
	cs.shape = s
	b.add_child(cs)
	add_child(b)
	if not _leaf.is_empty():                               # the door itself, closed until it is opened
		var k := Kit.new()
		var c := Kit.paint(Facade.wood(_k), Kit.WOOD)
		var w: float = _leaf[1]
		var h: float = _leaf[2]
		k.box(Vector3(w * 0.5, 0, 0), Vector3(w, h, 0.04), c)
		for i in 2:
			for j in 3:
				for z: float in [-0.024, 0.024]:
					k.box(Vector3(w * (0.27 + 0.46 * i), h * (0.05 + 0.32 * j), z), Vector3(w * 0.36, h * 0.25, 0.012), Kit.paint(Facade.wood(_k).darkened(0.12), Kit.WOOD))
		for z: float in [-0.05, 0.05]:
			k.box(Vector3(w * 0.90, h * 0.47, z), Vector3(0.025, 0.16, 0.05), Kit.paint(Color(0.65, 0.62, 0.55), Kit.STEEL))
		leaf = Node3D.new()
		var lm := MeshInstance3D.new()
		lm.mesh = k.mesh()
		leaf.add_child(lm)
		leaf.position = _leaf[0]
		add_child(leaf)
	# indoors the light comes from windows and lamps, not from the whole sky
	probe = ReflectionProbe.new()
	probe.size = Vector3(box.size.x + 0.5, _floors * STEP + 0.3, box.size.y + 0.5)
	probe.position = Vector3(box.get_center().x, _floors * STEP * 0.5, box.get_center().y)
	probe.origin_offset = Vector3(0, 1.5 - _floors * STEP * 0.5, 0)
	probe.interior = true
	probe.box_projection = true
	probe.blend_distance = 0.1
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = _hue.lerp(Color(1.0, 0.96, 0.88), 0.6)
	probe.ambient_color_energy = 0.30 if not _shed else 0.42
	probe.max_distance = 25.0
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(probe)


## by day the light of the street comes in at the windows and the open front; at night there are only the lamps
func daylight(night: float) -> void:
	if absf(night - _lit) < 0.02 or probe == null:
		return
	_lit = night
	probe.ambient_color_energy = lerpf(0.92, 0.36, night)
	for l: OmniLight3D in lamps:
		l.light_energy = lerpf(1.45, 0.95, night) if not _shed else lerpf(2.0, 1.5, night)


## swing the door open (or let it stand open at once)
func open_door(at_once := false) -> void:
	plane.w = 1.0
	if leaf == null:
		return
	if at_once or not is_inside_tree():
		leaf.rotation.y = _leaf_yaw()
	else:
		create_tween().tween_property(leaf, "rotation:y", _leaf_yaw(), 0.7).set_trans(Tween.TRANS_SINE)


func _leaf_yaw() -> float:
	return deg_to_rad(-98.0)


## a free place to stand in a room, or INF
func stand(q: Dictionary, r: RandomNumberGenerator) -> Vector3:
	for i in 14:
		var p: Vector2 = q.r.position + Vector2(r.randf_range(0.5, maxf(q.r.size.x - 0.5, 0.6)), r.randf_range(0.5, maxf(q.r.size.y - 0.5, 0.6)))
		var ok := _room_in(Rect2(p - Vector2(0.3, 0.3), Vector2(0.6, 0.6)))
		for t: Rect2 in _taken:
			ok = ok and not t.has_point(p)
		if ok:
			return Vector3(p.x, int(q.floor) * STEP + 0.02, p.y)
	return Vector3.INF


## the people who live or work here (main thread)
func populate(game: Node) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = int(rec.id) * 131 + 5
	for q: Dictionary in rooms:
		if q.has("keeper"):
			_person(game, int(rec.id) * 17 + int(q.bay), "man" if r.randf() < 0.78 else "woman", q.keeper, PI, "Idle", "keeper")
	if _shop or rec.kind == 4:
		return
	var free := seats.duplicate()
	if rec.has("home") and game and game.get("crowd"):
		_family(game, r, free)
		return
	for i in (1 + r.randi() % 3 if not _shed and rec.kind != 2 else 1):
		var who := int(rec.id) * 17 + 40 + i
		if not free.is_empty() and r.randf() < 0.55:
			var s: Array = free.pop_at(r.randi() % free.size())
			_person(game, who, "", s[0], s[1], "Sitting_Idle", "home")
			continue
		var on: Array = rooms.filter(func(o): return o.floor == 0)
		var p := stand(on[r.randi() % on.size()], r) if not on.is_empty() else Vector3.INF
		if p != Vector3.INF:
			_person(game, who, "", p, r.randf() * TAU, "Idle", "home")


## the people of the simulation whose house this is: whoever isn't out in the street
func _family(game: Node, r: RandomNumberGenerator, free: Array) -> void:
	var sim = game.sims.sim
	family = rec.home.name
	var there := []
	for id: int in rec.home.who:
		if sim.s.people.has(id) and sim.age_of(sim.s.people[id]) >= 3 and game.crowd.citizen(id) == null:
			there.append(id)
	if there.is_empty() and not rec.home.who.is_empty() and sim.s.people.has(rec.home.who[0]):
		there.append(rec.home.who[0])
	var on: Array = rooms.filter(func(o): return o.floor == 0)
	for id: int in there.slice(0, 5):
		game.crowd.call_in(id)
		var c := Citizen.new()
		c.id = id
		c.world = game.sims
		c.crowd = game.crowd
		c.player = game.player
		c.rig = Person.rig
		c.still = true
		c.place = self
		var at := Vector3.INF
		var yaw := r.randf() * TAU
		if not free.is_empty() and r.randf() < 0.6:
			var s: Array = free.pop_at(r.randi() % free.size())
			at = s[0]
			yaw = s[1]
			c.rest = "Sitting_Idle"
		elif not on.is_empty():
			at = stand(on[r.randi() % on.size()], r)
		if at == Vector3.INF:
			c.free()
			continue
		game.crowd.home[id] = c
		add_child(c)
		c.position = at
		c.rotation.y = yaw
		folk.append(c)
	var card := Yard.new()                                  # whose things these are, and why they have them
	card.home = rec.home.id
	card.world = game.sims
	var q: Vector2 = on[0].r.get_center() if not on.is_empty() else box.get_center()
	add_child(card)
	card.position = Vector3(q.x, 0.02, q.y)


func _person(game: Node, who: int, want: String, at: Vector3, yaw: float, clip: String, role: String) -> void:
	var n := Person.make(who, want)
	add_child(n)
	n.position = at
	n.rotation.y = yaw
	Person.play(n, clip)
	n.set_meta("sits", clip.begins_with("Sitting"))
	folk.append(n)
	if game and game.has_method("meet"):
		game.meet(n, who, role, self, int(who - int(rec.id) * 17) if role == "keeper" else -1)


func _process(dt: float) -> void:
	for f in fans:
		f.rotate_y(dt * 9.0)
