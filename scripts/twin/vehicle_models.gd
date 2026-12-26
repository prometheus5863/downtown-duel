extends RefCounted
## Vehicles of the streets here, modelled in code: scooter, motorcycle, bicycle, hatchback, jeep, e-rickshaw, tempo, tractor, truck, bus.
## They look along -Z, origin on the ground in the middle. Vertex colour alpha = material (shaders/twin/vehicle.gdshader).

const PAINT := Color(1, 1, 1, 0.9)
const DARK := Color(0.055, 0.055, 0.06, 1.0)
const RUB := Color(0.035, 0.035, 0.035, 0.8)
const STEEL := Color(0.62, 0.62, 0.64, 0.6)
const GLASS := Color(0.05, 0.065, 0.075, 0.4)
const HEAD := Color(1.0, 0.95, 0.85, 0.2)
const TAIL := Color(0.75, 0.03, 0.02, 0.2)
const SEAT := Color(0.09, 0.075, 0.07, 1.0)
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


static func _wheel(s: SurfaceTool, o: Vector3, r: float, w: float, hub := 0.6, n := 18) -> void:
	for k in 2:
		var x := (k * 2 - 1) * w
		for i in n:
			var a := TAU * i / n
			var b := TAU * (i + 1) / n
			var p := Vector3(0, sin(a), cos(a))
			var q := Vector3(0, sin(b), cos(b))
			var e := Vector3(x, 0, 0)
			var tri := [[o + e, o + e + p * r * hub, o + e + q * r * hub, STEEL], [o + e + p * r * hub, o + e + p * r * 0.94, o + e + q * r * 0.94, RUB], [o + e + p * r * hub, o + e + q * r * 0.94, o + e + q * r * hub, RUB]]
			for t in tri:
				s.set_smooth_group(-1)
				s.set_color(t[3])
				for v in ([t[0], t[2], t[1]] if k == 1 else [t[0], t[1], t[2]]):
					s.add_vertex(v)
			if k == 1:
				s.set_smooth_group(3)
				s.set_color(RUB)
				for v in [o - e + p * r, o + e + p * r, o + e + q * r, o - e + p * r, o + e + q * r, o - e + q * r]:
					s.add_vertex(v)


static func _car(s: SurfaceTool, tall: bool) -> void:
	var u := 0.22 if tall else 0.0
	_hull(s, [[-1.92, 0.36, 0.60, 0.60, 0.56], [-1.84, 0.26, 0.72 + u * 0.6, 0.76, 0.70], [-1.2, 0.22, 0.86 + u, 0.82, 0.74], [-0.8, 0.22, 0.93 + u, 0.83, 0.77], [0.6, 0.22, 0.96 + u, 0.84, 0.78], [1.6, 0.24, 0.98 + u, 0.82, 0.75], [1.88, 0.32, 0.92 + u, 0.76, 0.68], [1.93, 0.42, 0.80 + u, 0.70, 0.62]], PAINT, 0.22)
	var y := 0.90 + u
	_hull(s, [[-0.98, y, y + 0.03, 0.72, 0.70], [-0.36, y, y + 0.50, 0.76, 0.59], [0.95, y, y + 0.55, 0.76, 0.60], [1.55, y, y + 0.42, 0.72, 0.56], [1.80 if not tall else 1.72, y, y + (0.05 if not tall else 0.40), 0.68, 0.58]], GLASS, 0.2)
	_hull(s, [[-0.44, y + 0.47, y + 0.50, 0.56, 0.52], [-0.2, y + 0.49, y + 0.56, 0.62, 0.55], [0.95, y + 0.52, y + 0.60, 0.63, 0.55], [1.58, y + 0.40, y + 0.46, 0.58, 0.50]], PAINT, 0.3)
	for x in [-1.0, 1.0]:
		_tube(s, Vector3(x * 0.745, y, -0.92), Vector3(x * 0.61, y + 0.51, -0.36), 0.032, PAINT)
		_tube(s, Vector3(x * 0.79, y, 0.32), Vector3(x * 0.64, y + 0.53, 0.36), 0.035, DARK)
		_tube(s, Vector3(x * 0.74, y, 1.70), Vector3(x * 0.60, y + 0.46, 1.32), 0.05, PAINT)
		_box(s, Vector3(x * 0.60, 0.66 + u * 0.7, -1.84), Vector3(0.14, 0.065, 0.05), HEAD)
		_box(s, Vector3(x * 0.66, 0.80 + u, 1.88), Vector3(0.09, 0.09, 0.05), TAIL)
		_box(s, Vector3(x * 0.92, y + 0.10, -0.62), Vector3(0.09, 0.06, 0.05), PAINT)
		_box(s, Vector3(x * 0.845, 0.66 + u, 0.10), Vector3(0.012, 0.012, 0.09), DARK)
		_box(s, Vector3(x * 0.79, 0.30, 0.0), Vector3(0.055, 0.07, 0.95), DARK)
		for z in [-1.22, 1.24]:
			_box(s, Vector3(x * 0.72, 0.40, z), Vector3(0.105, 0.24, 0.34), DARK)
			_wheel(s, Vector3(x * 0.755, 0.30 + u * 0.3, z), 0.30 + u * 0.3, 0.10)
	_box(s, Vector3(0, 0.40, -1.90), Vector3(0.62, 0.09, 0.05), DARK)
	_box(s, Vector3(0, 0.64 + u * 0.5, -1.90), Vector3(0.34, 0.05, 0.03), DARK)
	_box(s, Vector3(0, 0.42, 1.92), Vector3(0.66, 0.10, 0.04), DARK)
	_box(s, Vector3(0, 0.45, -1.955), Vector3(0.25, 0.055, 0.008), Color(0.82, 0.82, 0.78, 1))
	_box(s, Vector3(0, 0.66 + u, 1.95), Vector3(0.25, 0.055, 0.008), Color(0.82, 0.82, 0.78, 1))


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
	_wheel(s, Vector3(0, 0.22, -1.05), 0.22, 0.05, 0.5)
	for x in [-1.0, 1.0]:
		_wheel(s, Vector3(x * 0.42, 0.22, 0.75), 0.22, 0.05, 0.5)
		for z in [-0.95, -0.25, 1.12]:
			_tube(s, Vector3(x * 0.46, 0.34, z), Vector3(x * 0.46, 1.70, z + (0.12 if z < -0.5 else 0.0)), 0.018, STEEL)
		_box(s, Vector3(x * 0.47, 0.50, 0.45), Vector3(0.015, 0.16, 0.70), PAINT)
		_box(s, Vector3(x * 0.30, 0.62, -1.20), Vector3(0.05, 0.05, 0.03), HEAD)
		_box(s, Vector3(x * 0.40, 0.55, 1.20), Vector3(0.05, 0.05, 0.02), TAIL)
	_box(s, Vector3(0, 0.30, 0.1), Vector3(0.48, 0.04, 1.10), DARK)
	_hull(s, [[-1.28, 0.36, 0.60, 0.14, 0.12], [-1.18, 0.32, 0.92, 0.34, 0.28], [-1.00, 0.32, 0.98, 0.45, 0.42]], PAINT, 0.35)
	_box(s, Vector3(0, 1.32, -0.92), Vector3(0.43, 0.33, 0.008), GLASS, 0.18)
	_hull(s, [[-1.05, 1.68, 1.72, 0.48, 0.44], [-0.9, 1.68, 1.77, 0.52, 0.46], [1.15, 1.68, 1.77, 0.52, 0.46], [1.25, 1.68, 1.72, 0.50, 0.44]], PAINT, 0.4)
	for z in [-0.40, 0.10, 0.98]:
		_box(s, Vector3(0, 0.62, z), Vector3(0.42, 0.06, 0.19), Color(0.35, 0.06, 0.05, 1.0))
	_box(s, Vector3(0, 0.85, -0.20), Vector3(0.42, 0.20, 0.04), Color(0.35, 0.06, 0.05, 1.0))
	_box(s, Vector3(0, 0.90, 1.18), Vector3(0.44, 0.28, 0.03), PAINT)
	_tube(s, Vector3(-0.26, 1.02, -0.86), Vector3(0.26, 1.02, -0.86), 0.014, DARK)


static func _tempo(s: SurfaceTool) -> void:                       # small goods carrier
	_hull(s, [[-1.88, 0.40, 0.80, 0.62, 0.58], [-1.78, 0.32, 1.10, 0.72, 0.66], [-1.35, 0.30, 1.72, 0.74, 0.62], [-0.70, 0.30, 1.80, 0.74, 0.64], [-0.62, 0.34, 1.76, 0.72, 0.62]], PAINT, 0.2)
	_box(s, Vector3(0, 1.36, -1.60), Vector3(0.56, 0.28, 0.02), GLASS, 0.60)
	for x in [-1.0, 1.0]:
		_box(s, Vector3(x * 0.70, 1.34, -1.05), Vector3(0.02, 0.20, 0.28), GLASS)
		_box(s, Vector3(x * 0.52, 0.72, -1.87), Vector3(0.11, 0.08, 0.03), HEAD)
		_box(s, Vector3(x * 0.60, 0.60, 1.90), Vector3(0.08, 0.05, 0.02), TAIL)
		_box(s, Vector3(x * 0.74, 0.92, 0.65), Vector3(0.02, 0.19, 1.22), PAINT)
		for z in [-1.25, 1.10]:
			_wheel(s, Vector3(x * 0.64, 0.27, z), 0.27, 0.08)
	_box(s, Vector3(0, 0.68, 0.65), Vector3(0.75, 0.05, 1.25), DARK)
	_box(s, Vector3(0, 0.92, 1.88), Vector3(0.75, 0.19, 0.02), PAINT)
	_box(s, Vector3(0, 0.46, 0.4), Vector3(0.30, 0.10, 1.40), DARK)


static func _tractor(s: SurfaceTool) -> void:
	for x in [-1.0, 1.0]:
		_wheel(s, Vector3(x * 0.72, 0.68, 0.70), 0.68, 0.17, 0.55, 22)
		_wheel(s, Vector3(x * 0.58, 0.36, -1.05), 0.36, 0.09, 0.55)
		_box(s, Vector3(x * 0.70, 1.42, 0.72), Vector3(0.19, 0.03, 0.42), PAINT)
		_box(s, Vector3(x * 0.20, 1.02, -1.42), Vector3(0.07, 0.06, 0.03), HEAD)
	_hull(s, [[-1.40, 0.72, 1.12, 0.22, 0.20], [-1.30, 0.62, 1.22, 0.25, 0.22], [-0.10, 0.62, 1.30, 0.26, 0.23]], PAINT, 0.25)
	_box(s, Vector3(0, 0.66, 0.2), Vector3(0.22, 0.18, 0.75), DARK)
	_box(s, Vector3(0, 0.55, -0.9), Vector3(0.10, 0.12, 0.50), DARK)
	_box(s, Vector3(0, 1.10, 0.78), Vector3(0.24, 0.05, 0.22), SEAT)
	_box(s, Vector3(0, 1.32, 1.00), Vector3(0.22, 0.20, 0.04), SEAT)
	_tube(s, Vector3(0, 1.15, 0.0), Vector3(0, 1.45, 0.22), 0.02, DARK)
	for i in 12:
		var a := TAU * i / 12.0
		var b := TAU * (i + 1) / 12.0
		_tube(s, Vector3(cos(a) * 0.19, 1.46 + sin(a) * 0.10, 0.23 + sin(a) * -0.15), Vector3(cos(b) * 0.19, 1.46 + sin(b) * 0.10, 0.23 + sin(b) * -0.15), 0.014, DARK, 4)
	_tube(s, Vector3(0.18, 1.2, -0.75), Vector3(0.18, 1.95, -0.75), 0.03, DARK)


static func _truck(s: SurfaceTool) -> void:
	_hull(s, [[-3.35, 0.70, 1.20, 1.02, 1.00], [-3.28, 0.55, 2.10, 1.10, 1.04], [-3.10, 0.52, 2.62, 1.12, 1.02], [-1.75, 0.52, 2.68, 1.12, 1.04]], PAINT, 0.12)
	_box(s, Vector3(0, 1.92, -3.24), Vector3(0.94, 0.36, 0.02), GLASS, 0.12)
	_box(s, Vector3(0, 2.52, -3.12), Vector3(0.95, 0.12, 0.06), Color(0.75, 0.50, 0.08, 1))
	_box(s, Vector3(0, 0.95, -3.36), Vector3(0.62, 0.22, 0.03), DARK)
	_box(s, Vector3(0, 0.55, -3.36), Vector3(1.10, 0.12, 0.08), Color(0.70, 0.55, 0.10, 1))
	_box(s, Vector3(0, 0.80, 0.80), Vector3(0.45, 0.14, 2.60), DARK)
	_box(s, Vector3(0, 1.08, 0.95), Vector3(1.18, 0.09, 2.55), Color(0.24, 0.14, 0.08, 1))
	for x in [-1.0, 1.0]:
		_box(s, Vector3(x * 1.11, 1.90, -2.50), Vector3(0.02, 0.32, 0.38), GLASS)
		_box(s, Vector3(x * 0.82, 0.92, -3.36), Vector3(0.13, 0.11, 0.03), HEAD)
		_box(s, Vector3(x * 0.95, 0.85, 3.50), Vector3(0.10, 0.07, 0.02), TAIL)
		_box(s, Vector3(x * 1.17, 1.72, 0.95), Vector3(0.035, 0.56, 2.55), PAINT)
		for z in 7:
			_box(s, Vector3(x * 1.215, 1.72, -1.45 + z * 0.80), Vector3(0.02, 0.58, 0.04), Color(0.68, 0.45, 0.08, 1))
		_wheel(s, Vector3(x * 0.92, 0.50, -2.50), 0.50, 0.14)
		for z in [1.35, 2.45]:
			_wheel(s, Vector3(x * 0.88, 0.50, z), 0.50, 0.24)
	_box(s, Vector3(0, 1.72, 3.50), Vector3(1.18, 0.56, 0.035), PAINT)
	_box(s, Vector3(0, 1.80, -1.60), Vector3(1.18, 0.66, 0.035), PAINT)


static func _bus(s: SurfaceTool) -> void:
	_hull(s, [[-4.95, 0.60, 2.60, 1.10, 1.02], [-4.85, 0.45, 2.95, 1.20, 1.10], [-4.4, 0.42, 3.02, 1.22, 1.12], [4.7, 0.42, 3.02, 1.22, 1.12], [4.9, 0.50, 2.90, 1.18, 1.08]], PAINT, 0.12)
	_box(s, Vector3(0, 1.95, -4.93), Vector3(1.04, 0.52, 0.02), GLASS, 0.04)
	_box(s, Vector3(0, 2.68, -4.93), Vector3(0.75, 0.12, 0.03), Color(0.72, 0.55, 0.10, 1))
	_box(s, Vector3(0, 0.62, -4.98), Vector3(1.14, 0.14, 0.06), DARK)
	for x in [-1.0, 1.0]:
		for i in 9:
			_box(s, Vector3(x * 1.185, 2.05, -4.0 + i * 1.0), Vector3(0.02, 0.38, 0.42), GLASS)
		_box(s, Vector3(x * 1.215, 1.25, 0.1), Vector3(0.012, 0.10, 4.6), Color(0.62, 0.10, 0.06, 1))
		_box(s, Vector3(x * 0.86, 0.95, -4.96), Vector3(0.14, 0.10, 0.03), HEAD)
		_box(s, Vector3(x * 0.98, 0.95, 4.90), Vector3(0.09, 0.14, 0.03), TAIL)
		for z in [-3.0, 2.9]:
			_box(s, Vector3(x * 1.06, 0.52, z), Vector3(0.175, 0.44, 0.60), DARK)
			_wheel(s, Vector3(x * 1.05, 0.48, z), 0.48, 0.18)
