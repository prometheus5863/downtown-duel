extends RefCounted
## Vehicles of the streets here, modelled in code: scooter, motorcycle, bicycle, hatchback, jeep, e-rickshaw, tempo, tractor, truck, bus.
## They look along -Z, origin on the ground in the middle. Vertex colour alpha = material (shaders/twin/vehicle.gdshader).

const Loft := preload("res://scripts/twin/loft.gd")
const PAINT := Color(1, 1, 1, 0.9)
const DARK := Color(0.055, 0.055, 0.06, 1.0)
const RUB := Color(0.035, 0.035, 0.035, 0.8)
const STEEL := Color(0.62, 0.62, 0.64, 0.6)
const GLASS := Color(0.05, 0.065, 0.075, 0.4)
const HEAD := Color(1.0, 0.95, 0.85, 0.2)
const TAIL := Color(0.75, 0.03, 0.02, 0.2)
const SEAT := Color(0.09, 0.075, 0.07, 1.0)
const AMBER := Color(0.85, 0.34, 0.03, 0.4)
const CHROME := Color(0.80, 0.80, 0.82, 0.6)
const PLATE := Color(0.82, 0.82, 0.78, 1.0)
const YELLOW := Color(0.80, 0.55, 0.06, 1.0)
static var cache := {}


static func get_mesh(kind: String) -> ArrayMesh:
	if not cache.has(kind):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		match kind:
			"scooter": _scooter(s)
			"bike": _bike(s)
			"cycle": _cycle(s)
			"car": _car(s, false)
			"jeep": _car(s, true)
			"rickshaw": _rickshaw(s)
			"tempo": _tempo(s)
			"tractor": _tractor(s)
			"truck": _truck(s)
			"bus": _bus(s)
		s.generate_normals()
		s.index()
		cache[kind] = s.commit()
	return cache[kind]


## a smooth body through cross-sections [z, bottom, top, half width at the bottom, half width at the top]
static func _hull(s: SurfaceTool, sec: Array, c: Color, soft := 0.28, smooth := 1) -> void:
	var rings := []
	for q in sec:
		var y0: float = q[1]
		var y1: float = q[2]
		var w0: float = q[3]
		var w1: float = q[4]
		var h := y1 - y0
		var rx := minf(w1, h) * soft
		var ring := []
		for p in [[w0 - rx * 0.5, y0], [w0, y0 + rx * 0.5], [lerpf(w0, w1, 0.5) + 0.01, y0 + h * 0.5], [w1, y1 - rx], [w1 - rx * 0.35, y1 - rx * 0.3], [w1 - rx, y1]]:
			ring.append(Vector3(p[0], p[1], q[0]))
		for i in range(5, -1, -1):
			ring.append(Vector3(-ring[i].x, ring[i].y, q[0]))
		rings.append(ring)
	s.set_smooth_group(smooth)
	s.set_color(c)
	for i in rings.size() - 1:
		for j in 12:
			var a: Vector3 = rings[i][j]
			var b: Vector3 = rings[i][(j + 1) % 12]
			var d: Vector3 = rings[i + 1][j]
			var e: Vector3 = rings[i + 1][(j + 1) % 12]
			for v in [a, d, b, b, d, e]:
				s.add_vertex(v)
	s.set_smooth_group(-1)
	for end in [0, rings.size() - 1]:
		for j in range(1, 11):
			for v in ([rings[end][0], rings[end][j], rings[end][j + 1]] if end == 0 else [rings[end][0], rings[end][j + 1], rings[end][j]]):
				s.add_vertex(v)


static func _box(s: SurfaceTool, o: Vector3, h: Vector3, c: Color, tilt := 0.0) -> void:
	var b := Basis(Vector3.RIGHT, tilt)
	var p := []
	for y in [-1, 1]:
		for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			p.append(o + b * Vector3(q.x * h.x, y * h.y, q.y * h.z))
	s.set_smooth_group(-1)
	s.set_color(c)
	for f in [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [4, 5, 6, 7], [0, 3, 2, 1]]:
		for q in [0, 1, 2, 0, 2, 3]:
			s.add_vertex(p[f[q]])


static func _tube(s: SurfaceTool, a: Vector3, b: Vector3, r: float, c: Color, n := 6) -> void:
	var d := (b - a).normalized()
	var x := d.cross(Vector3(0.3, 0.9, 0.31)).normalized()
	var z := d.cross(x)
	s.set_smooth_group(2)
	s.set_color(c)
	for i in n:
		var u := (x * cos(TAU * i / n) + z * sin(TAU * i / n)) * r
		var v := (x * cos(TAU * (i + 1) / n) + z * sin(TAU * (i + 1) / n)) * r
		for q in [a + u, a + v, b + v, a + u, b + v, b + u]:
			s.add_vertex(q)


## tyre with round shoulders, rim with spokes
static func _wheel(s: SurfaceTool, o: Vector3, r: float, w: float, hub := 0.6, n := 20, spokes := 5) -> void:
	var tyre := [Vector2(-w * 0.70, r * hub), Vector2(-w, r * 0.80), Vector2(-w * 0.92, r * 0.94), Vector2(-w * 0.60, r), Vector2(w * 0.60, r), Vector2(w * 0.92, r * 0.94), Vector2(w, r * 0.80), Vector2(w * 0.70, r * hub)]
	for i in n:
		var p := Vector3(0, sin(TAU * i / n), cos(TAU * i / n))
		var q := Vector3(0, sin(TAU * (i + 1) / n), cos(TAU * (i + 1) / n))
		s.set_color(RUB)
		s.set_smooth_group(3)
		for j in tyre.size() - 1:
			var a: Vector2 = tyre[j]
			var b: Vector2 = tyre[j + 1]
			for v: Vector3 in [Vector3(a.x, 0, 0) + p * a.y, Vector3(b.x, 0, 0) + p * b.y, Vector3(b.x, 0, 0) + q * b.y, Vector3(a.x, 0, 0) + p * a.y, Vector3(b.x, 0, 0) + q * b.y, Vector3(a.x, 0, 0) + q * a.y]:
				s.add_vertex(o + v)
		s.set_smooth_group(-1)
		var spoke := posmod(i * spokes, n) < n * 0.45
		for side: float in [-1.0, 1.0]:
			for c: Array in [[0.0, 0.20, w * 0.62, w * 0.62, STEEL], [0.20, hub * 0.84, w * 0.62 if spoke else w * 0.25, w * 0.52 if spoke else w * 0.25, STEEL if spoke else DARK], [hub * 0.84, hub, w * 0.60, w * 0.72, STEEL]]:
				s.set_color(c[4])
				var e0 := o + Vector3(side * c[2], 0, 0)
				var e1 := o + Vector3(side * c[3], 0, 0)
				var f := [e0 + p * r * c[0], e1 + p * r * c[1], e1 + q * r * c[1], e0 + p * r * c[0], e1 + q * r * c[1], e0 + q * r * c[0]]
				for k: int in ([0, 1, 2, 3, 4, 5] if side < 0.0 else [0, 2, 1, 3, 5, 4]):
					s.add_vertex(f[k])


## a round lamp or badge, looking forward or back
static func _disc(s: SurfaceTool, o: Vector3, r: float, c: Color, back := false, n := 14) -> void:
	var d := 0.02 if back else -0.02
	for i in n:
		var p := Vector3(cos(TAU * i / n), sin(TAU * i / n), 0) * r
		var q := Vector3(cos(TAU * (i + 1) / n), sin(TAU * (i + 1) / n), 0) * r
		var e := Vector3(0, 0, d)
		s.set_color(c)
		s.set_smooth_group(-1)
		var f := [o + e, o + e + p, o + e + q, o + p, o + q, o + e + q, o + p, o + e + q, o + e + p]
		for k: int in ([0, 2, 1, 3, 5, 4, 6, 8, 7] if back else [0, 1, 2, 3, 4, 5, 6, 7, 8]):
			s.add_vertex(f[k])


## letters on the front or the back
static func _text(s: SurfaceTool, t: String, o: Vector3, size: float, c: Color, back := false) -> void:
	var m := TextMesh.new()
	m.text = t
	m.font_size = 24
	m.pixel_size = size / 24.0
	m.depth = 0.006
	m.curve_step = 8.0
	var a := m.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var b := Basis() if back else Basis(Vector3.UP, PI)
	s.set_color(c)
	s.set_smooth_group(-1)
	for i: int in a[Mesh.ARRAY_INDEX]:
		s.add_vertex(o + b * v[i])


## sand, gravel, vegetables: a heap with a rough surface
static func _heap(s: SurfaceTool, o: Vector3, half: Vector2, high: float, c: Color, n := 10) -> void:
	var p := func(i: int, j: int) -> Vector3:
		var u := i * 2.0 / n - 1.0
		var v := j * 2.0 / n - 1.0
		return o + Vector3(u * half.x, high * pow(maxf(1.0 - u * u, 0.0), 0.7) * pow(maxf(1.0 - v * v, 0.0), 0.6) * (0.85 + 0.15 * sin(i * 2.3 + j * 3.1)) , v * half.y)
	s.set_smooth_group(4)
	for i in n:
		for j in n:
			s.set_color(c * (0.86 + 0.14 * sin(i * 5.1 + j * 7.7)))
			for q: Vector3 in [p.call(i, j), p.call(i + 1, j), p.call(i + 1, j + 1), p.call(i, j), p.call(i + 1, j + 1), p.call(i, j + 1)]:
				s.add_vertex(q)


static func _sack(s: SurfaceTool, o: Vector3, h: Vector3, c: Color) -> void:
	_hull(s, [[o.z - h.z, o.y + h.y * 0.5, o.y + h.y * 1.1, h.x * 0.45, h.x * 0.40], [o.z - h.z * 0.75, o.y, o.y + h.y * 1.8, h.x * 0.95, h.x * 0.85], [o.z + h.z * 0.75, o.y, o.y + h.y * 1.9, h.x, h.x * 0.85], [o.z + h.z, o.y + h.y * 0.5, o.y + h.y * 1.1, h.x * 0.45, h.x * 0.40]], c, 0.5, 7)


## a small hatchback, or the high jeep of the hills
static func _car(s: SurfaceTool, tall: bool) -> void:
	var r := 0.355 if tall else 0.295
	var wheels := [Vector3(-1.22, r, r + 0.055), Vector3(1.24, r, r + 0.055)]
	var W := [[-1.90, 0.72], [-1.82, 0.79], [-1.60, 0.825], [1.60, 0.83], [1.84, 0.81], [1.90, 0.77]] if tall else [[-1.92, 0.56], [-1.87, 0.68], [-1.75, 0.76], [-1.50, 0.80], [-0.80, 0.82], [0.60, 0.825], [1.40, 0.81], [1.75, 0.77], [1.88, 0.70], [1.92, 0.62]]
	var top := [[-1.90, 0.95], [-1.80, 1.04], [-1.00, 1.10], [0.0, 1.12], [1.90, 1.12]] if tall else [[-1.92, 0.65], [-1.86, 0.735], [-1.65, 0.80], [-1.05, 0.92], [0.0, 0.95], [1.20, 0.975], [1.75, 0.985], [1.88, 0.95], [1.92, 0.88]]
	var low := [[-1.90, 0.46], [-1.70, 0.37], [1.70, 0.37], [1.90, 0.46]] if tall else [[-1.92, 0.34], [-1.80, 0.25], [-1.50, 0.21], [1.50, 0.21], [1.80, 0.28], [1.92, 0.36]]
	var roof := [[-0.98, 1.10], [-0.60, 1.74], [-0.42, 1.82], [1.55, 1.84], [1.83, 1.80], [1.88, 1.13]] if tall else [[-1.08, 0.92], [-0.36, 1.42], [-0.12, 1.465], [0.60, 1.485], [1.15, 1.46], [1.38, 1.39], [1.78, 1.00]]
	var body := Loft.new(s)
	body.build(low[0][0], low[-1][0], func(z: float) -> PackedVector2Array:
		var w := Loft.curve(W, z)
		var y1 := Loft.curve(top, z)
		var b := Loft.curve(low, z)
		var y0 := Loft.low(wheels, z, b)
		return PackedVector2Array([Vector2(w - 0.03, y0), Vector2(w, maxf(b + (y1 - b) * 0.42, y0 + 0.015)), Vector2(w - 0.006, maxf(b + (y1 - b) * 0.74, y0 + 0.03)), Vector2(w - 0.035, y1 - 0.035), Vector2(w - 0.10, y1), Vector2(0, y1 + 0.022)]), wheels)
	body.skin(func(_z: float, _j: int) -> Color: return PAINT)
	body.cap(0, PAINT)
	body.cap(1, PAINT)
	body.arches(wheels, 0.27, DARK, 0.045 if tall else 0.012, DARK)
	var front: float = roof[1][0]
	var tail: float = roof[-2][0] if not tall else 1.80
	var cab := Loft.new(s)
	cab.build(roof[0][0], roof[-1][0], func(z: float) -> PackedVector2Array:
		var y0 := Loft.curve(top, z) - 0.015
		var y1 := maxf(Loft.curve(roof, z, 0.03), y0 + 0.012)
		var h := y1 - y0
		var w := Loft.curve(W, z) - (0.045 if tall else 0.075)
		var lean := 0.13 if tall else 0.30
		return PackedVector2Array([Vector2(w, y0), Vector2(w - h * lean * 0.42, y0 + h * 0.5), Vector2(w - h * lean, y1 - minf(0.05, h * 0.4)), Vector2(w - h * lean - 0.05, y1), Vector2(0, y1 + 0.022)]))
	cab.skin(func(z: float, j: int) -> Color:
		if z < front:
			return PAINT if j == 2 else GLASS
		if z > tail:
			return GLASS if j == 3 and not tall else PAINT
		return PAINT if j >= 2 else GLASS, 2)
	# pillars, window frames, doors
	var split := 0.28
	var back := 1.10 if tall else 0.98
	cab.patch([split - 0.04, split - 0.03, split + 0.04, split + 0.03], 0.0, 2.05, DARK if not tall else PAINT, 0.004, 0, 1, 3)
	if tall:
		cab.patch([back + 0.02, back + 0.02, back + 0.10, back + 0.10], 0.0, 2.05, PAINT, 0.004, 0, 1, 3)
	else:
		cab.patch([1.12, 1.18, 1.40, 1.40], 0.0, 2.0, PAINT, 0.004, 0, 2, 3)
	cab.patch([front - 0.50 if not tall else front - 0.36, front - 0.02, front - 0.43 if not tall else front - 0.29, front + 0.05], 0.05, 2.0, DARK, 0.004, 0, 1, 4)
	cab.line([Vector2(front - 0.45, 0.10), Vector2(tail - (0.12 if not tall else 0.0), 0.10)], 0.022, DARK)
	cab.line([Vector2(front, 1.96), Vector2(tail - (0.20 if not tall else 0.0), 1.96)], 0.018, DARK)
	cab.line([Vector2(front - 0.62 if not tall else front - 0.33, 3.30), Vector2(front - 0.50 if not tall else front - 0.26, 3.95)], 0.016, DARK, 0.012)
	var h0 := front - 0.42 if not tall else front - 0.20
	for l: Array in [[Vector2(h0, 0.25), Vector2(h0, 1.6), Vector2(h0 + 0.02, 4.0)], [Vector2(split, 0.15), Vector2(split, 4.0)], [Vector2(0.86 if not tall else 0.80, 0.30), Vector2(0.88 if not tall else 0.84, 1.0), Vector2(back, 2.0), Vector2(back + 0.06, 4.0)], [Vector2(h0, 0.25), Vector2(0.85, 0.25)]]:
		body.line(l, 0.011, DARK)
	body.patch([-0.78, -0.78, 0.82, 0.82], 0.92, 1.12, DARK, 0.012, 0, 6, 1)
	for z0: float in [split - 0.17, back - 0.15]:
		var p := body.at(z0, 2.35)
		for x: float in [-1.0, 1.0]:
			_box(s, Vector3(x * (p.x + 0.012), p.y, z0), Vector3(0.014, 0.013, 0.075), PAINT if not tall else DARK)
			_box(s, Vector3(x * (p.x + 0.002), p.y - 0.008, z0), Vector3(0.006, 0.022, 0.055), DARK)
	# lamps
	if tall:
		for x: float in [-1.0, 1.0]:
			_disc(s, Vector3(x * 0.52, 0.80, -1.905), 0.115, CHROME)
			_disc(s, Vector3(x * 0.52, 0.80, -1.915), 0.095, HEAD)
			_box(s, Vector3(x * 0.66, 0.60, -1.895), Vector3(0.05, 0.035, 0.02), AMBER)
			_box(s, Vector3(x * 0.70, 0.88, 1.90), Vector3(0.05, 0.15, 0.02), TAIL)
			_box(s, Vector3(x * 0.70, 0.68, 1.90), Vector3(0.05, 0.05, 0.02), AMBER)
			_tube(s, Vector3(x * 0.88, 0.36, -0.75), Vector3(x * 0.88, 0.36, 0.78), 0.032, STEEL)            # step
			_tube(s, Vector3(x * 0.60, 1.90, -0.25), Vector3(x * 0.60, 1.90, 1.60), 0.016, DARK)              # carrier on the roof
			for z0: float in [-0.25, 0.65, 1.60]:
				_tube(s, Vector3(x * 0.60, 1.82, z0), Vector3(x * 0.60, 1.90, z0), 0.014, DARK)
		for i in 5:
			_tube(s, Vector3(-0.60, 1.90, -0.25 + i * 0.46), Vector3(0.60, 1.90, -0.25 + i * 0.46), 0.012, DARK)
		_box(s, Vector3(0, 0.80, -1.895), Vector3(0.36, 0.12, 0.02), DARK)
		for i in 5:
			_box(s, Vector3(0, 0.70 + i * 0.05, -1.915), Vector3(0.35, 0.010, 0.012), CHROME)
		_box(s, Vector3(0, 0.48, -1.96), Vector3(0.80, 0.075, 0.07), DARK)
		_box(s, Vector3(0, 0.48, 1.95), Vector3(0.80, 0.065, 0.06), DARK)
		_box(s, Vector3(0, 1.46, 1.862), Vector3(0.54, 0.19, 0.012), GLASS, -0.07)
		for v: Array in [[Vector3(0.10, 0.98, 1.99), 0.33]]:                                                 # spare wheel
			for i in 22:
				var a := TAU * i / 22.0
				var b := TAU * (i + 1) / 22.0
				_tube(s, v[0] + Vector3(cos(a), sin(a), 0) * 0.25, v[0] + Vector3(cos(b), sin(b), 0) * 0.25, 0.085, RUB, 8)
			_disc(s, v[0] + Vector3(0, 0, 0.03), 0.20, PAINT, true, 18)
		_box(s, Vector3(-0.42, 0.68, 1.915), Vector3(0.20, 0.05, 0.012), PLATE)
		_text(s, "UK 04", Vector3(-0.42, 0.68, 1.932), 0.09, DARK, true)
	else:
		body.patch([-1.895, -1.86, -1.70, -1.50], 1.35, 3.0, DARK, 0.004)
		body.patch([-1.888, -1.855, -1.73, -1.56], 1.50, 2.86, HEAD, 0.008)
		body.patch([-1.69, -1.675, -1.655, -1.62], 1.55, 2.3, AMBER, 0.009)
		body.patch([1.70, 1.66, 1.89, 1.885], 1.55, 3.6, TAIL, 0.006)
		body.patch([1.72, 1.71, 1.89, 1.888], 1.62, 1.98, AMBER, 0.009)
		body.patch([-1.90, -1.90, -1.58, -1.58], 0.0, 0.34, DARK, 0.006)
		body.patch([1.60, 1.60, 1.90, 1.90], 0.0, 0.42, DARK, 0.006)
		_box(s, Vector3(0, 0.585, -1.918), Vector3(0.40, 0.034, 0.012), DARK)
		_box(s, Vector3(0, 0.585, -1.932), Vector3(0.38, 0.006, 0.006), CHROME)
		_disc(s, Vector3(0, 0.615, -1.925), 0.045, CHROME)
		_box(s, Vector3(0, 0.40, -1.915), Vector3(0.44, 0.045, 0.012), DARK)
		_box(s, Vector3(0, 0.79, 1.918), Vector3(0.30, 0.075, 0.012), DARK)
		_tube(s, Vector3(-0.02, 1.10, 1.70), Vector3(0.24, 1.14, 1.665), 0.009, DARK)
		_tube(s, Vector3(0.44, 0.25, 1.70), Vector3(0.44, 0.25, 1.94), 0.026, STEEL, 8)
		_hull(s, [[1.24, 1.435, 1.475, 0.52, 0.50], [1.44, 1.415, 1.440, 0.50, 0.49]], PAINT, 0.3, 8)
		_box(s, Vector3(0, 1.424, 1.446), Vector3(0.12, 0.009, 0.006), TAIL)
		_tube(s, Vector3(0, 1.50, 1.05), Vector3(0, 1.62, 1.20), 0.005, DARK, 4)
	var yp := 0.485 if not tall else 0.50
	_box(s, Vector3(0, yp, -1.935 if not tall else -2.035), Vector3(0.22, 0.05, 0.008), PLATE)
	_text(s, "UK 04", Vector3(0, yp, -1.950 if not tall else -2.050), 0.09, DARK)
	if not tall:
		_box(s, Vector3(0, 0.79, 1.936), Vector3(0.22, 0.05, 0.006), PLATE)
		_text(s, "UK 04", Vector3(0, 0.79, 1.950), 0.09, DARK, true)
	for x: float in [-1.0, 1.0]:
		var y := 1.02 if not tall else 1.24
		var z1 := front - 0.30 if not tall else front - 0.02
		_box(s, Vector3(x * 0.915, y, z1), Vector3(0.085, 0.058, 0.040), PAINT if not tall else DARK)
		_box(s, Vector3(x * 0.915, y, z1 + 0.042), Vector3(0.072, 0.046, 0.003), CHROME)
		_tube(s, Vector3(x * 0.76, y - 0.05, z1), Vector3(x * 0.85, y - 0.02, z1), 0.016, DARK)
		for w: Vector3 in wheels:
			_wheel(s, Vector3(x * (0.715 if not tall else 0.735), r, w.x), r, 0.095 if not tall else 0.115, 0.62)
	_box(s, Vector3(0, low[2][1] + 0.05, 0), Vector3(0.50, 0.03, 1.60), DARK)


static func _two_wheels(s: SurfaceTool, r: float, base: float, w: float) -> void:
	_wheel(s, Vector3(0, r, -base), r, w, 0.5)
	_wheel(s, Vector3(0, r, base), r, w, 0.5)


static func _scooter(s: SurfaceTool) -> void:
	_two_wheels(s, 0.225, 0.62, 0.05)
	_hull(s, [[-0.02, 0.30, 0.42, 0.15, 0.13], [0.10, 0.28, 0.66, 0.17, 0.13], [0.45, 0.30, 0.74, 0.19, 0.14], [0.78, 0.44, 0.76, 0.15, 0.11], [0.90, 0.56, 0.72, 0.08, 0.07]], PAINT, 0.35)
	_hull(s, [[-0.46, 0.22, 0.27, 0.15, 0.15], [0.08, 0.22, 0.28, 0.17, 0.16]], DARK)
	_hull(s, [[-0.60, 0.40, 0.96, 0.07, 0.13], [-0.52, 0.30, 0.98, 0.17, 0.15], [-0.42, 0.24, 0.94, 0.19, 0.15]], PAINT, 0.3)
	_hull(s, [[-0.86, 0.36, 0.44, 0.06, 0.05], [-0.62, 0.40, 0.49, 0.08, 0.06], [-0.40, 0.32, 0.42, 0.08, 0.06]], PAINT, 0.4)
	_hull(s, [[0.02, 0.68, 0.77, 0.12, 0.11], [0.35, 0.72, 0.82, 0.15, 0.13], [0.76, 0.74, 0.83, 0.12, 0.10]], SEAT, 0.4)
	_hull(s, [[-0.62, 0.96, 1.05, 0.06, 0.05], [-0.52, 0.94, 1.10, 0.14, 0.12], [-0.42, 0.98, 1.06, 0.10, 0.08]], PAINT, 0.4)
	_box(s, Vector3(0, 1.02, -0.605), Vector3(0.07, 0.045, 0.02), HEAD)
	_box(s, Vector3(0, 0.66, 0.90), Vector3(0.09, 0.035, 0.02), TAIL)
	_box(s, Vector3(0, 0.52, 0.90), Vector3(0.10, 0.05, 0.008), Color(0.82, 0.82, 0.78, 1))
	_tube(s, Vector3(-0.33, 1.04, -0.40), Vector3(0.33, 1.04, -0.40), 0.016, DARK)
	for x in [-1.0, 1.0]:
		_tube(s, Vector3(x * 0.20, 1.04, -0.42), Vector3(x * 0.28, 1.25, -0.48), 0.008, STEEL)
		_box(s, Vector3(x * 0.30, 1.28, -0.48), Vector3(0.06, 0.035, 0.012), DARK)
	_tube(s, Vector3(0.13, 0.30, 0.25), Vector3(0.15, 0.36, 0.80), 0.035, STEEL)


static func _bike(s: SurfaceTool) -> void:
	_two_wheels(s, 0.30, 0.65, 0.045)
	_hull(s, [[-0.34, 0.74, 0.86, 0.07, 0.07], [-0.18, 0.72, 0.97, 0.14, 0.10], [0.08, 0.72, 0.92, 0.12, 0.09], [0.16, 0.74, 0.86, 0.08, 0.07]], PAINT, 0.4)
	_hull(s, [[0.10, 0.76, 0.84, 0.10, 0.09], [0.45, 0.78, 0.87, 0.13, 0.11], [0.86, 0.84, 0.92, 0.10, 0.08]], SEAT, 0.4)
	_hull(s, [[0.10, 0.52, 0.76, 0.07, 0.07], [0.50, 0.58, 0.80, 0.11, 0.09], [0.92, 0.72, 0.84, 0.05, 0.05]], PAINT, 0.35)
	_box(s, Vector3(0, 0.45, 0.0), Vector3(0.11, 0.17, 0.20), STEEL)
	_box(s, Vector3(0, 0.62, -0.05), Vector3(0.05, 0.10, 0.25), DARK)
	for x in [-1.0, 1.0]:
		_tube(s, Vector3(x * 0.07, 0.30, -0.65), Vector3(x * 0.09, 0.98, -0.40), 0.022, STEEL)
		_tube(s, Vector3(x * 0.06, 0.30, 0.65), Vector3(x * 0.09, 0.45, 0.05), 0.02, DARK)
		_tube(s, Vector3(x * 0.10, 0.32, 0.62), Vector3(x * 0.11, 0.74, 0.50), 0.022, STEEL)
		_tube(s, Vector3(x * 0.04, 1.02, -0.38), Vector3(x * 0.36, 1.06, -0.26), 0.014, DARK)
		_box(s, Vector3(x * 0.30, 1.24, -0.36), Vector3(0.06, 0.035, 0.012), DARK)
	_hull(s, [[-0.56, 0.86, 0.98, 0.06, 0.06], [-0.48, 0.82, 1.06, 0.10, 0.09], [-0.36, 0.90, 1.04, 0.07, 0.07]], PAINT, 0.4)
	_box(s, Vector3(0, 0.93, -0.555), Vector3(0.07, 0.05, 0.02), HEAD)
	_box(s, Vector3(0, 0.80, 0.94), Vector3(0.06, 0.03, 0.02), TAIL)
	_box(s, Vector3(0, 0.64, 0.97), Vector3(0.10, 0.05, 0.008), Color(0.82, 0.82, 0.78, 1), 0.3)
	_hull(s, [[-0.95, 0.56, 0.60, 0.05, 0.04], [-0.65, 0.61, 0.66, 0.06, 0.05], [-0.38, 0.52, 0.56, 0.05, 0.04]], PAINT, 0.4)
	_tube(s, Vector3(0.13, 0.34, 0.1), Vector3(0.15, 0.40, 0.86), 0.034, STEEL)


static func _cycle(s: SurfaceTool) -> void:
	for z in [-0.52, 0.52]:
		for i in 24:
			var a := TAU * i / 24.0
			var b := TAU * (i + 1) / 24.0
			_tube(s, Vector3(0, 0.34 + sin(a) * 0.33, z + cos(a) * 0.33), Vector3(0, 0.34 + sin(b) * 0.33, z + cos(b) * 0.33), 0.017, RUB, 4)
			if i % 3 == 0:
				_tube(s, Vector3(0, 0.34, z), Vector3(0, 0.34 + sin(a) * 0.32, z + cos(a) * 0.32), 0.002, STEEL, 3)
	var hub := Vector3(0, 0.30, 0.08)
	for t in [[Vector3(0, 0.34, -0.52), Vector3(0, 0.88, -0.34)], [Vector3(0, 0.82, -0.36), Vector3(0, 0.80, 0.22)], [Vector3(0, 0.74, -0.38), hub], [hub, Vector3(0, 0.92, 0.25)], [Vector3(0, 0.34, 0.52), hub], [Vector3(0, 0.34, 0.52), Vector3(0, 0.80, 0.22)]]:
		_tube(s, t[0], t[1], 0.016, PAINT)
	_tube(s, Vector3(0, 0.88, -0.34), Vector3(0, 1.02, -0.32), 0.014, STEEL)
	_tube(s, Vector3(-0.27, 1.02, -0.26), Vector3(0.27, 1.02, -0.26), 0.012, STEEL)
	_box(s, Vector3(0, 0.94, 0.27), Vector3(0.07, 0.025, 0.12), SEAT)
	_box(s, Vector3(0, 0.74, 0.60), Vector3(0.07, 0.01, 0.18), STEEL)


static func _rickshaw(s: SurfaceTool) -> void:                   # the battery rickshaw seen everywhere: open sides, flat roof
	_wheel(s, Vector3(0, 0.22, -1.05), 0.22, 0.05, 0.55)
	_hull(s, [[-1.30, 0.30, 0.36, 0.07, 0.06], [-1.18, 0.42, 0.47, 0.08, 0.07], [-0.92, 0.44, 0.49, 0.08, 0.07], [-0.80, 0.34, 0.40, 0.07, 0.06]], PAINT, 0.4, 8)
	var red := Color(0.42, 0.05, 0.05, 1.0)
	for x: float in [-1.0, 1.0]:
		_wheel(s, Vector3(x * 0.42, 0.22, 0.75), 0.22, 0.05, 0.55)
		for z: float in [-0.95, -0.25, 0.42, 1.12]:
			_tube(s, Vector3(x * 0.47, 0.34, z), Vector3(x * 0.47, 1.70, z + (0.12 if z < -0.5 else 0.0)), 0.016, CHROME)
		_box(s, Vector3(x * 0.475, 0.50, 0.45), Vector3(0.012, 0.16, 0.70), PAINT)
		_box(s, Vector3(x * 0.490, 0.56, 0.45), Vector3(0.004, 0.012, 0.68), CHROME)
		_box(s, Vector3(x * 0.490, 0.44, 0.45), Vector3(0.004, 0.030, 0.68), YELLOW)
		_tube(s, Vector3(x * 0.47, 0.92, -0.25), Vector3(x * 0.47, 0.92, 1.12), 0.012, CHROME)
		_disc(s, Vector3(x * 0.27, 0.66, -1.215), 0.062, CHROME)
		_disc(s, Vector3(x * 0.27, 0.66, -1.225), 0.050, HEAD)
		_box(s, Vector3(x * 0.37, 0.80, -1.11), Vector3(0.03, 0.03, 0.03), AMBER)
		_box(s, Vector3(x * 0.40, 0.55, 1.215), Vector3(0.05, 0.05, 0.02), TAIL)
		_tube(s, Vector3(x * 0.44, 1.10, -0.90), Vector3(x * 0.60, 1.16, -0.98), 0.008, DARK)
		_box(s, Vector3(x * 0.62, 1.18, -0.98), Vector3(0.05, 0.07, 0.012), DARK)
		_box(s, Vector3(x * 0.515, 1.64, 0.10), Vector3(0.004, 0.045, 1.12), red)                 # valance under the roof
		_hull_side(s, x)
	_box(s, Vector3(0, 0.30, 0.1), Vector3(0.48, 0.04, 1.10), DARK)
	_hull(s, [[-1.28, 0.36, 0.60, 0.14, 0.12], [-1.18, 0.32, 0.92, 0.34, 0.28], [-1.00, 0.32, 0.98, 0.45, 0.42]], PAINT, 0.35)
	_box(s, Vector3(0, 0.50, -1.265), Vector3(0.17, 0.045, 0.012), PLATE)
	_box(s, Vector3(0, 1.32, -0.92), Vector3(0.43, 0.33, 0.008), GLASS, 0.18)
	for e: Array in [[Vector3(-0.44, 1.00, -0.985), Vector3(0.44, 1.00, -0.985)], [Vector3(-0.44, 1.645, -0.868), Vector3(0.44, 1.645, -0.868)]]:
		_tube(s, e[0], e[1], 0.014, CHROME)
	_tube(s, Vector3(-0.05, 1.03, -0.990), Vector3(0.20, 1.24, -0.952), 0.007, DARK, 4)
	_hull(s, [[-1.05, 1.68, 1.72, 0.48, 0.44], [-0.9, 1.68, 1.77, 0.52, 0.46], [1.15, 1.68, 1.77, 0.52, 0.46], [1.25, 1.68, 1.72, 0.50, 0.44]], PAINT, 0.4)
	for i in 5:
		_tube(s, Vector3(-0.42, 1.80, -0.6 + i * 0.4), Vector3(0.42, 1.80, -0.6 + i * 0.4), 0.010, STEEL, 4)
	for z: float in [-0.40, 0.10, 0.98]:
		_hull(s, [[z - 0.20, 0.55, 0.64, 0.40, 0.39], [z - 0.17, 0.54, 0.69, 0.42, 0.40], [z + 0.17, 0.54, 0.69, 0.42, 0.40], [z + 0.20, 0.55, 0.64, 0.40, 0.39]], red, 0.5, 8)
	_box(s, Vector3(0, 0.88, -0.19), Vector3(0.42, 0.19, 0.035), red)
	_box(s, Vector3(0, 0.90, 1.18), Vector3(0.44, 0.28, 0.03), PAINT)
	_box(s, Vector3(0, 0.92, 1.213), Vector3(0.36, 0.17, 0.004), YELLOW)
	_text(s, "HALDWANI", Vector3(0, 0.92, 1.219), 0.13, red, true)
	_tube(s, Vector3(-0.26, 1.02, -0.86), Vector3(0.26, 1.02, -0.86), 0.014, DARK)
	_tube(s, Vector3(0, 0.60, -1.00), Vector3(0, 1.02, -0.86), 0.018, DARK)


static func _hull_side(s: SurfaceTool, x: float) -> void:         # the step beside the floor
	_box(s, Vector3(x * 0.52, 0.24, 0.05), Vector3(0.05, 0.012, 0.32), STEEL)


static func _tempo(s: SurfaceTool) -> void:                       # small goods carrier
	var r := 0.27
	var wheels := [Vector3(-1.25, r, r + 0.05)]
	var top := [[-1.88, 0.86], [-1.80, 0.99], [-1.70, 1.06], [-1.28, 1.70], [-1.08, 1.78], [-0.70, 1.79], [-0.62, 1.76]]
	var cab := Loft.new(s)
	cab.build(-1.88, -0.62, func(z: float) -> PackedVector2Array:
		var w := Loft.curve([[-1.88, 0.62], [-1.82, 0.70], [-1.65, 0.735], [-0.62, 0.735]], z)
		var y1 := Loft.curve(top, z, 0.03)
		var y0 := Loft.low(wheels, z, Loft.curve([[-1.88, 0.40], [-1.78, 0.30], [-0.62, 0.30]], z))
		var lean := clampf((y1 - 1.0) * 0.16, 0.0, 0.13)
		var sill := minf(1.02, y1 - 0.08)
		return PackedVector2Array([Vector2(w - 0.02, y0), Vector2(w, maxf(0.62, y0 + 0.015)), Vector2(w - 0.004, sill), Vector2(w - lean, y1 - 0.05), Vector2(w - lean - 0.06, y1), Vector2(0, y1 + 0.02)]), wheels)
	cab.skin(func(z: float, j: int) -> Color: return GLASS if j == 4 and z > -1.70 and z < -1.27 else PAINT)
	cab.cap(0, PAINT)
	cab.cap(1, PAINT)
	cab.arches(wheels, 0.25, DARK, 0.012, DARK)
	cab.patch([-1.52, -1.16, -0.78, -0.80], 2.10, 2.92, GLASS)
	cab.line([Vector2(-1.56, 2.04), Vector2(-0.75, 2.04), Vector2(-0.77, 2.96), Vector2(-1.17, 2.96), Vector2(-1.56, 2.04)], 0.018, DARK)
	cab.line([Vector2(-0.70, 0.2), Vector2(-0.70, 3.0)], 0.011, DARK)
	cab.line([Vector2(-1.60, 1.3), Vector2(-1.60, 2.0), Vector2(-1.24, 3.0)], 0.011, DARK)
	cab.patch([-1.868, -1.862, -1.76, -1.73], 1.05, 1.95, DARK, 0.004)
	cab.patch([-1.862, -1.858, -1.775, -1.75], 1.15, 1.85, HEAD, 0.008)
	cab.line([Vector2(-1.66, 4.35), Vector2(-1.52, 4.95)], 0.014, DARK, 0.012)
	_box(s, Vector3(0, 0.70, -1.885), Vector3(0.36, 0.045, 0.012), DARK)
	_box(s, Vector3(0, 0.44, -1.895), Vector3(0.60, 0.060, 0.022), DARK)
	_box(s, Vector3(0, 0.55, -1.900), Vector3(0.20, 0.045, 0.008), PLATE)
	_text(s, "UK 04", Vector3(0, 0.55, -1.916), 0.08, DARK)
	_disc(s, Vector3(0, 0.79, -1.885), 0.045, CHROME)
	for x: float in [-1.0, 1.0]:
		_tube(s, Vector3(x * 0.70, 1.10, -1.50), Vector3(x * 0.84, 1.20, -1.52), 0.010, DARK)
		_box(s, Vector3(x * 0.86, 1.24, -1.52), Vector3(0.055, 0.095, 0.015), DARK)
		_box(s, Vector3(x * 0.60, 0.58, 1.90), Vector3(0.09, 0.05, 0.02), TAIL)
		_box(s, Vector3(x * 0.45, 0.58, 1.90), Vector3(0.05, 0.05, 0.02), AMBER)
		_box(s, Vector3(x * 0.74, 0.92, 0.65), Vector3(0.02, 0.19, 1.22), PAINT)
		for i in 6:
			_box(s, Vector3(x * 0.768, 0.92, -0.50 + i * 0.46), Vector3(0.010, 0.19, 0.018), PAINT)
		for y: float in [0.74, 1.10]:
			_box(s, Vector3(x * 0.768, y, 0.65), Vector3(0.012, 0.016, 1.22), PAINT)
		_wheel(s, Vector3(x * 0.635, r, -1.25), r, 0.085, 0.60)
		_wheel(s, Vector3(x * 0.635, r, 1.10), r, 0.085, 0.60)
		_box(s, Vector3(x * 0.62, 0.60, 1.10), Vector3(0.12, 0.02, 0.36), DARK)
		_box(s, Vector3(x * 0.62, 0.34, 1.48), Vector3(0.10, 0.12, 0.008), DARK)
		_box(s, Vector3(x * 0.30, 0.46, 0.55), Vector3(0.045, 0.06, 1.30), DARK)
	_box(s, Vector3(0, 0.68, 0.65), Vector3(0.75, 0.05, 1.25), DARK)
	_box(s, Vector3(0, 0.92, 1.88), Vector3(0.75, 0.19, 0.02), PAINT)
	_text(s, "HORN PLEASE", Vector3(0, 0.93, 1.905), 0.15, YELLOW, true)
	_box(s, Vector3(-0.42, 0.40, 0.2), Vector3(0.18, 0.11, 0.30), STEEL)
	var tan_ := Color(0.50, 0.41, 0.26, 1.0)
	for q: Array in [[-0.36, 0.73, -0.15, 0.0], [0.36, 0.73, -0.10, 0.06], [-0.34, 0.73, 0.72, 0.09], [0.37, 0.73, 0.76, 0.0], [0.0, 1.08, 0.30, 0.06]]:
		_sack_at(s, q[0], q[1], q[2], tan_.lightened(q[3]))


static func _sack_at(s: SurfaceTool, x: float, y: float, z: float, c: Color) -> void:
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	_sack(t, Vector3(0, y, z), Vector3(0.33, 0.20, 0.40), c)
	var a := t.commit_to_arrays()
	s.set_smooth_group(7)
	for i in a[Mesh.ARRAY_VERTEX].size():
		s.set_color(a[Mesh.ARRAY_COLOR][i])
		s.add_vertex(a[Mesh.ARRAY_VERTEX][i] + Vector3(x, 0, 0))


static func _tractor(s: SurfaceTool) -> void:
	for x: float in [-1.0, 1.0]:
		_wheel(s, Vector3(x * 0.72, 0.68, 0.70), 0.68, 0.17, 0.55, 26, 6)
		_wheel(s, Vector3(x * 0.58, 0.36, -1.05), 0.36, 0.09, 0.55)
		for i in 26:                                                    # lugs of the big tyres
			var a := TAU * i / 26.0
			_tube(s, Vector3(x * 0.72 - 0.15, 0.68 + sin(a) * 0.69, 0.70 + cos(a) * 0.69), Vector3(x * 0.72 + 0.15, 0.68 + sin(a + 0.16) * 0.69, 0.70 + cos(a + 0.16) * 0.69), 0.022, RUB, 4)
		for i in 7:                                                     # mudguard round the wheel
			var a := lerpf(0.35, 2.65, i / 7.0)
			var b := lerpf(0.35, 2.65, (i + 1) / 7.0)
			var u := Vector3(0, sin(a), cos(a)) * 0.80
			var v := Vector3(0, sin(b), cos(b)) * 0.80
			var o := Vector3(x * 0.72, 0.66, 0.70)
			for k: Array in [[0.0, 0.18], [0.02, 0.18]]:
				var e := Vector3(k[1], 0, 0)
				var q := [o + u * (1.0 + k[0]) - e, o + u * (1.0 + k[0]) + e, o + v * (1.0 + k[0]) + e, o + v * (1.0 + k[0]) - e]
				s.set_smooth_group(9)
				s.set_color(PAINT)
				for j: int in ([0, 1, 2, 0, 2, 3] if k[0] == 0.0 else [0, 2, 1, 0, 3, 2]):
					s.add_vertex(q[j])
			var w := Vector3(x * 0.54, 0.66, 0.70)
			for j: Vector3 in [w + u, w + v, w + v * 0.72, w + u, w + v * 0.72, w + u * 0.72, w + u, w + v * 0.72, w + v, w + u, w + u * 0.72, w + v * 0.72]:
				s.add_vertex(j)
		_disc(s, Vector3(x * 0.15, 1.02, -1.405), 0.062, CHROME)
		_disc(s, Vector3(x * 0.15, 1.02, -1.415), 0.052, HEAD)
		_box(s, Vector3(x * 0.72, 1.18, 1.44), Vector3(0.07, 0.05, 0.02), TAIL)
		_box(s, Vector3(x * 0.256, 1.02, -0.70), Vector3(0.004, 0.055, 0.50), Color(0.72, 0.70, 0.64, 1))
		_tube(s, Vector3(x * 0.12, 0.42, -1.05), Vector3(x * 0.56, 0.38, -1.05), 0.05, DARK)
		_box(s, Vector3(x * 0.42, 0.62, 0.05), Vector3(0.14, 0.015, 0.20), STEEL)
	_hull(s, [[-1.40, 0.72, 1.12, 0.22, 0.20], [-1.30, 0.62, 1.22, 0.25, 0.22], [-0.10, 0.62, 1.30, 0.26, 0.23]], PAINT, 0.25)
	_box(s, Vector3(0, 0.84, -1.405), Vector3(0.17, 0.09, 0.008), DARK)
	for i in 5:
		_box(s, Vector3(0, 0.77 + i * 0.035, -1.415), Vector3(0.16, 0.006, 0.006), STEEL)
	_box(s, Vector3(0, 0.66, 0.2), Vector3(0.22, 0.18, 0.75), DARK)
	_box(s, Vector3(0, 0.55, -0.9), Vector3(0.10, 0.12, 0.50), DARK)
	_box(s, Vector3(0, 0.52, -1.44), Vector3(0.24, 0.10, 0.06), DARK)
	_hull(s, [[0.55, 1.05, 1.13, 0.22, 0.20], [0.95, 1.05, 1.15, 0.24, 0.22], [1.02, 1.05, 1.12, 0.22, 0.20]], SEAT, 0.4, 8)
	_box(s, Vector3(0, 1.32, 1.00), Vector3(0.22, 0.18, 0.04), SEAT, -0.12)
	_box(s, Vector3(0, 1.26, -0.10), Vector3(0.20, 0.10, 0.03), DARK)
	_tube(s, Vector3(0, 1.15, 0.0), Vector3(0, 1.45, 0.22), 0.02, DARK)
	for i in 16:
		var a := TAU * i / 16.0
		var b := TAU * (i + 1) / 16.0
		_tube(s, Vector3(cos(a) * 0.19, 1.46 + sin(a) * 0.10, 0.23 + sin(a) * -0.15), Vector3(cos(b) * 0.19, 1.46 + sin(b) * 0.10, 0.23 + sin(b) * -0.15), 0.014, DARK, 5)
	_tube(s, Vector3(0.18, 1.2, -0.75), Vector3(0.18, 1.95, -0.75), 0.03, DARK, 8)
	_tube(s, Vector3(0.18, 1.35, -0.75), Vector3(0.18, 1.75, -0.75), 0.05, DARK, 10)
	_box(s, Vector3(0, 0.55, 1.42), Vector3(0.05, 0.03, 0.12), STEEL)


static func _truck(s: SurfaceTool) -> void:                       # the river trucks: sand and gravel from the Gaula
	var r := 0.50
	var wheels := [Vector3(-2.50, r, r + 0.09)]
	var cab := Loft.new(s)
	cab.build(-3.36, -1.72, func(z: float) -> PackedVector2Array:
		var w := Loft.curve([[-3.36, 1.02], [-3.28, 1.09], [-3.10, 1.12], [-1.72, 1.12]], z)
		var y1 := Loft.curve([[-3.36, 2.44], [-3.26, 2.62], [-3.0, 2.68], [-1.72, 2.70]], z)
		return PackedVector2Array([Vector2(w - 0.02, Loft.low(wheels, z, 0.58)), Vector2(w, 1.12), Vector2(w - 0.005, 1.50), Vector2(w - 0.05, y1 - 0.12), Vector2(w - 0.14, y1), Vector2(0, y1 + 0.05)]), wheels)
	cab.skin(func(_z: float, _j: int) -> Color: return PAINT)
	cab.cap(0, PAINT)
	cab.cap(1, PAINT)
	cab.arches(wheels, 0.42, DARK, 0.05, YELLOW)
	cab.patch([-3.10, -3.04, -2.22, -2.22], 2.08, 2.90, GLASS)
	cab.line([Vector2(-3.14, 2.02), Vector2(-2.17, 2.02), Vector2(-2.17, 2.96), Vector2(-3.07, 2.96), Vector2(-3.14, 2.02)], 0.035, DARK)
	cab.line([Vector2(-2.10, 0.1), Vector2(-2.10, 3.1)], 0.014, DARK)
	cab.line([Vector2(-3.18, 0.8), Vector2(-3.18, 3.1)], 0.014, DARK)
	cab.patch([-3.20, -3.20, -1.74, -1.74], 1.15, 1.45, YELLOW, 0.006, 0, 6, 1)
	cab.line([Vector2(-3.20, 1.30), Vector2(-1.74, 1.30)], 0.05, Color(0.50, 0.05, 0.04, 1), 0.010)
	for x: float in [-0.47, 0.47]:                                       # split windscreen
		_box(s, Vector3(x, 1.93, -3.366), Vector3(0.44, 0.36, 0.012), GLASS)
	_box(s, Vector3(0, 1.93, -3.375), Vector3(0.022, 0.38, 0.012), DARK)
	for y: float in [1.555, 2.305]:
		_box(s, Vector3(0, y, -3.372), Vector3(0.94, 0.018, 0.012), DARK)
	for x: float in [-1.0, 1.0]:
		_box(s, Vector3(x * 0.925, 1.93, -3.372), Vector3(0.018, 0.38, 0.012), DARK)
		_tube(s, Vector3(x * 0.42 - 0.12, 1.60, -3.395), Vector3(x * 0.42 + 0.14, 1.92, -3.395), 0.010, DARK, 4)
	_box(s, Vector3(0, 2.36, -3.50), Vector3(0.98, 0.012, 0.16), PAINT, 0.25)                   # sun shade
	_box(s, Vector3(0, 2.82, -3.02), Vector3(1.00, 0.17, 0.03), YELLOW)                          # crown over the cab
	_box(s, Vector3(0, 2.82, -3.055), Vector3(0.94, 0.13, 0.006), Color(0.50, 0.05, 0.04, 1))
	_text(s, "GAULA RIVER", Vector3(0, 2.82, -3.066), 0.21, YELLOW)
	for x: float in [-1.0, 1.0]:
		_box(s, Vector3(x * 0.98, 2.80, -2.45), Vector3(0.02, 0.08, 0.60), YELLOW)
	_box(s, Vector3(0, 1.12, -3.372), Vector3(0.60, 0.20, 0.012), DARK)
	for i in 6:
		_box(s, Vector3(0, 0.96 + i * 0.064, -3.388), Vector3(0.58, 0.012, 0.010), CHROME)
	_disc(s, Vector3(0, 1.40, -3.365), 0.06, CHROME)
	_box(s, Vector3(0, 0.66, -3.46), Vector3(1.12, 0.12, 0.07), DARK)
	for i in 7:
		_box(s, Vector3(-0.96 + i * 0.32, 0.66, -3.535), Vector3(0.08, 0.115, 0.005), YELLOW)
	_box(s, Vector3(0, 0.84, -3.40), Vector3(0.26, 0.055, 0.010), PLATE)
	_text(s, "UK 04", Vector3(0, 0.84, -3.415), 0.10, DARK)
	_box(s, Vector3(0, 0.80, 0.80), Vector3(0.45, 0.12, 2.62), DARK)
	_box(s, Vector3(0, 1.06, 0.95), Vector3(1.18, 0.07, 2.55), Color(0.24, 0.14, 0.08, 1))
	for x: float in [-1.0, 1.0]:
		_disc(s, Vector3(x * 0.82, 0.98, -3.37), 0.135, CHROME)
		_disc(s, Vector3(x * 0.82, 0.98, -3.385), 0.110, HEAD)
		_box(s, Vector3(x * 0.82, 1.18, -3.37), Vector3(0.07, 0.035, 0.02), AMBER)
		_tube(s, Vector3(x * 1.05, 1.62, -3.25), Vector3(x * 1.30, 1.74, -3.36), 0.013, DARK)
		_tube(s, Vector3(x * 1.05, 2.24, -3.25), Vector3(x * 1.30, 2.12, -3.36), 0.013, DARK)
		_box(s, Vector3(x * 1.32, 1.93, -3.36), Vector3(0.09, 0.20, 0.02), DARK)
		_box(s, Vector3(x * 0.95, 0.88, 3.52), Vector3(0.10, 0.07, 0.02), TAIL)
		_box(s, Vector3(x * 0.72, 0.88, 3.52), Vector3(0.07, 0.07, 0.02), AMBER)
		_box(s, Vector3(x * 1.17, 1.60, 0.95), Vector3(0.035, 0.48, 2.55), PAINT)                 # boards of the bed, painted panels between posts
		for z in 7:
			_box(s, Vector3(x * 1.222, 1.60, -1.53 + z * 0.826), Vector3(0.022, 0.52, 0.045), YELLOW)
		for z in 6:
			_box(s, Vector3(x * 1.208, 1.60, -1.117 + z * 0.826), Vector3(0.006, 0.20, 0.24), [Color(0.10, 0.28, 0.42, 1), Color(0.50, 0.05, 0.04, 1), Color(0.08, 0.30, 0.14, 1)][z % 3])
		for y: float in [1.14, 2.07]:
			_box(s, Vector3(x * 1.215, y, 0.95), Vector3(0.018, 0.03, 2.57), YELLOW)
		_wheel(s, Vector3(x * 0.92, r, -2.50), r, 0.14, 0.58, 24)
		for z: float in [1.35, 2.45]:
			_wheel(s, Vector3(x * 0.86, r, z), r, 0.24, 0.55, 24)
		_box(s, Vector3(x * 0.88, 0.62, 3.05), Vector3(0.26, 0.24, 0.010), DARK)
		_box(s, Vector3(x * 0.70, 0.34, -3.30), Vector3(0.22, 0.02, 0.10), STEEL)
		var tank := 0.24 if x > 0.0 else 0.15                                                       # diesel on the right, air on the left
		_tube(s, Vector3(x * 0.92, 0.80, -1.20), Vector3(x * 0.92, 0.80, 0.20), tank, DARK, 14)
		_disc(s, Vector3(x * 0.92, 0.80, -1.20), tank, DARK)
		_disc(s, Vector3(x * 0.92, 0.80, 0.20), tank, DARK, true)
		_box(s, Vector3(x * 1.10, 0.78, 0.75), Vector3(0.015, 0.03, 0.50), YELLOW)
	_box(s, Vector3(0, 1.60, 3.50), Vector3(1.18, 0.48, 0.035), PAINT)
	_box(s, Vector3(0, 1.80, -1.60), Vector3(1.18, 0.70, 0.035), PAINT)
	_box(s, Vector3(0, 1.62, 3.54), Vector3(1.02, 0.30, 0.006), YELLOW)
	_text(s, "HORN PLEASE", Vector3(0, 1.62, 3.55), 0.27, Color(0.50, 0.05, 0.04, 1), true)
	_box(s, Vector3(0, 0.88, 3.53), Vector3(0.26, 0.055, 0.010), PLATE)
	_text(s, "UK 04", Vector3(0, 0.88, 3.545), 0.10, DARK, true)
	_box(s, Vector3(0, 0.62, 3.50), Vector3(1.10, 0.06, 0.04), DARK)
	_heap(s, Vector3(0, 1.55, 0.95), Vector2(1.13, 2.50), 0.85, Color(0.33, 0.30, 0.24, 1.0), 16)


static func _bus(s: SurfaceTool) -> void:
	var r := 0.48
	var wheels := [Vector3(-3.0, r, r + 0.09), Vector3(2.9, r, r + 0.09)]
	var cream := Color(0.72, 0.68, 0.56, 1.0)
	var body := Loft.new(s)
	body.build(-4.95, 4.90, func(z: float) -> PackedVector2Array:
		var w := Loft.curve([[-4.95, 1.08], [-4.88, 1.17], [-4.70, 1.215], [4.72, 1.215], [4.90, 1.12]], z)
		var y1 := Loft.curve([[-4.95, 2.78], [-4.85, 2.93], [-4.55, 3.0], [4.65, 3.0], [4.90, 2.86]], z)
		return PackedVector2Array([Vector2(w - 0.02, Loft.low(wheels, z, 0.46)), Vector2(w, 1.12), Vector2(w - 0.005, 1.58), Vector2(w - 0.045, 2.62), Vector2(w - 0.09, y1 - 0.09), Vector2(w - 0.20, y1), Vector2(0, y1 + 0.06)]), wheels)
	body.skin(func(_z: float, j: int) -> Color: return cream if j >= 4 else PAINT)
	body.cap(0, PAINT)
	body.cap(1, PAINT)
	body.arches(wheels, 0.40, DARK, 0.03, DARK)
	body.patch([-4.72, -4.72, 4.70, 4.70], 1.62, 1.86, cream, 0.005, 0, 20, 1)
	body.line([Vector2(-4.72, 1.52), Vector2(4.70, 1.52)], 0.035, YELLOW, 0.007, 0, 20)
	body.line([Vector2(-4.60, 0.22), Vector2(4.60, 0.22)], 0.012, DARK, 0.006, 0, 40)
	# windows: dark band, panes, bars; the door is on the left
	for side: int in [1, -1]:
		var z0 := -4.35 if side > 0 else -3.30
		body.patch([z0, z0, 4.45, 4.45], 2.06, 3.02, DARK, 0.006, side, 14, 2)
		var z := z0 + 0.06
		while z < 4.2:
			body.patch([z, z, z + 0.80, z + 0.80], 2.12, 2.96, GLASS, 0.012, side, 1, 2)
			body.line([Vector2(z + 0.40, 2.12), Vector2(z + 0.40, 2.96)], 0.018, STEEL, 0.016, side, 2)
			z += 0.87
		for t: float in [2.32, 2.52]:
			body.line([Vector2(z0 + 0.04, t), Vector2(4.42, t)], 0.016, STEEL, 0.030, side, 14)
	body.patch([-4.42, -4.42, -3.52, -3.52], 0.16, 3.02, DARK, 0.006, -1, 2, 6)
	body.patch([-4.34, -4.34, -4.00, -4.00], 1.5, 2.94, GLASS, 0.012, -1, 1, 3)
	body.patch([-3.94, -3.94, -3.60, -3.60], 1.5, 2.94, GLASS, 0.012, -1, 1, 3)
	for z: float in [-4.36, -3.97, -3.58]:
		body.line([Vector2(z, 0.18), Vector2(z, 2.98)], 0.022, CHROME, 0.016, -1, 6)
	# front
	for x: float in [-0.49, 0.49]:
		_box(s, Vector3(x, 1.98, -4.957), Vector3(0.46, 0.45, 0.012), GLASS)
	for q: Array in [[Vector3(0, 1.98, -4.966), Vector3(0.022, 0.47, 0.012)], [Vector3(0, 1.515, -4.966), Vector3(0.98, 0.02, 0.012)], [Vector3(0, 2.445, -4.966), Vector3(0.98, 0.02, 0.012)]]:
		_box(s, q[0], q[1], DARK)
	_box(s, Vector3(0, 2.61, -4.960), Vector3(0.80, 0.125, 0.018), Color(0.03, 0.03, 0.035, 1))
	_text(s, "HALDWANI - LALKUAN", Vector3(0, 2.61, -4.985), 0.16, Color(1.0, 0.62, 0.10, 0.2))
	_box(s, Vector3(0, 1.10, -4.957), Vector3(0.50, 0.17, 0.012), DARK)
	for i in 5:
		_box(s, Vector3(0, 0.97 + i * 0.065, -4.972), Vector3(0.48, 0.012, 0.010), CHROME)
	_disc(s, Vector3(0, 1.38, -4.95), 0.06, CHROME)
	_box(s, Vector3(0, 0.58, -5.0), Vector3(1.14, 0.13, 0.07), DARK)
	_box(s, Vector3(0, 0.80, -4.965), Vector3(0.26, 0.055, 0.010), PLATE)
	_text(s, "UK 04", Vector3(0, 0.80, -4.982), 0.10, DARK)
	# back
	_box(s, Vector3(0, 2.05, 4.905), Vector3(0.80, 0.36, 0.012), GLASS)
	_box(s, Vector3(0, 1.22, 4.905), Vector3(0.62, 0.20, 0.010), DARK)
	for i in 5:
		_box(s, Vector3(0, 1.07 + i * 0.075, 4.918), Vector3(0.60, 0.012, 0.008), PAINT)
	_box(s, Vector3(0, 0.56, 4.94), Vector3(1.12, 0.11, 0.06), DARK)
	_box(s, Vector3(0.0, 0.82, 4.905), Vector3(0.26, 0.055, 0.010), PLATE)
	_text(s, "UK 04", Vector3(0.0, 0.82, 4.922), 0.10, DARK, true)
	for x: float in [-1.0, 1.0]:
		_disc(s, Vector3(x * 0.80, 0.98, -4.95), 0.125, CHROME)
		_disc(s, Vector3(x * 0.80, 0.98, -4.965), 0.100, HEAD)
		_disc(s, Vector3(x * 0.80, 1.22, -4.95), 0.055, AMBER)
		_tube(s, Vector3(x * 0.42 - 0.14, 1.55, -4.985), Vector3(x * 0.42 + 0.14, 1.95, -4.985), 0.010, DARK, 4)
		_tube(s, Vector3(x * 1.12, 2.55, -4.86), Vector3(x * 1.34, 2.42, -5.10), 0.014, DARK)
		_box(s, Vector3(x * 1.34, 2.20, -5.10), Vector3(0.09, 0.20, 0.025), DARK)
		_box(s, Vector3(x * 0.98, 1.10, 4.90), Vector3(0.07, 0.20, 0.025), TAIL)
		_box(s, Vector3(x * 0.98, 1.40, 4.90), Vector3(0.07, 0.07, 0.025), AMBER)
		_tube(s, Vector3(x * 0.88, 3.20, -3.2), Vector3(x * 0.88, 3.20, 4.3), 0.018, STEEL)          # carrier on the roof
		for i in 6:
			_tube(s, Vector3(x * 0.88, 3.02, -3.2 + i * 1.5), Vector3(x * 0.88, 3.20, -3.2 + i * 1.5), 0.014, STEEL, 4)
		_tube(s, Vector3(0.62 + x * 0.17, 0.95, 4.96), Vector3(0.62 + x * 0.17, 3.12, 4.93), 0.014, STEEL)  # ladder
		for w: Vector3 in wheels:
			_wheel(s, Vector3(x * 1.04, r, w.x), r, 0.15 if w.x < 0.0 else 0.17, 0.58, 24)
	for i in 8:
		_tube(s, Vector3(0.45, 1.05 + i * 0.27, 4.96), Vector3(0.79, 1.05 + i * 0.27, 4.96), 0.011, STEEL, 4)
	for i in 6:
		_tube(s, Vector3(-0.88, 3.20, -3.2 + i * 1.5), Vector3(0.88, 3.20, -3.2 + i * 1.5), 0.012, STEEL, 4)
	for q: Array in [[-0.35, -2.2, Color(0.35, 0.16, 0.12, 1)], [0.38, -1.5, Color(0.50, 0.41, 0.26, 1)], [-0.30, 0.9, Color(0.16, 0.24, 0.40, 1)], [0.30, 1.7, Color(0.50, 0.41, 0.26, 1)]]:
		_sack_at(s, q[0], 3.10, q[1], q[2])
