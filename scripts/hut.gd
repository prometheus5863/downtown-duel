extends RefCounted
## A family's house, built from boxes the way the region builds them: mud and thatch, stone and slate in the hills,
## brick and tiles, painted plaster with a tin roof, flat concrete with a black water tank, and glass in the last age.
## `build(style, hill, hue)` returns one shared mesh per look; the door is on the +Z side.

const SIZE := Vector3(3.8, 2.35, 2.4)
const WASH := [Color(0.86, 0.80, 0.66), Color(0.52, 0.72, 0.74), Color(0.86, 0.66, 0.58), Color(0.90, 0.78, 0.46), Color(0.70, 0.80, 0.62), Color(0.80, 0.78, 0.84)]
const TRIM := [Color(0.20, 0.36, 0.52), Color(0.46, 0.20, 0.14), Color(0.18, 0.40, 0.30), Color(0.34, 0.22, 0.13)]

static var _cache := {}
static var _wall: StandardMaterial3D
static var _glass: StandardMaterial3D


static func build(style: int, hill: bool, hue: int) -> ArrayMesh:
	var key := "%d %s %d" % [style, hill, hue % 12]
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gl := SurfaceTool.new()
	gl.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wash: Color = WASH[hue % WASH.size()]
	var trim: Color = TRIM[hue % TRIM.size()]
	var wall: Color = [Color(0.56, 0.43, 0.30), Color(0.60, 0.48, 0.35), Color(0.58, 0.31, 0.22), wash, wash.lerp(Color.WHITE, 0.25), Color(0.88, 0.89, 0.92)][style]
	var roof: Color = [Color(0.56, 0.46, 0.26), Color(0.50, 0.41, 0.24), Color(0.50, 0.24, 0.16), Color(0.36, 0.44, 0.48), Color(0.62, 0.60, 0.57), Color(0.30, 0.33, 0.40)][style]
	if hill and style < 3:
		wall = Color(0.50, 0.48, 0.44)
		roof = Color(0.27, 0.29, 0.32)                   # slate
	var w := SIZE.x * 0.5
	var h := SIZE.y
	var d := SIZE.z * 0.5
	_box(st, Vector3(0, 0.12, 0), Vector3(SIZE.x + 0.5, 0.24, SIZE.z + 0.5), Color(0.45, 0.42, 0.38))
	_box(st, Vector3(0, 0.24 + h * 0.5, 0), Vector3(SIZE.x, h, SIZE.z), wall)
	if style >= 3:                                      # the painted band at the foot of the wall
		_box(st, Vector3(0, 0.5, 0), Vector3(SIZE.x + 0.03, 0.55, SIZE.z + 0.03), trim)
	# door and windows
	_box(st, Vector3(-0.35, 1.12, d + 0.02), Vector3(0.98, 1.86, 0.08), trim.darkened(0.25) if style != 0 else Color(0.30, 0.21, 0.13))
	_box(st, Vector3(-0.35, 1.08, d + 0.05), Vector3(0.78, 1.70, 0.08), trim if style != 0 else Color(0.40, 0.29, 0.18))
	_box(st, Vector3(-0.35, 0.18, d + 0.42), Vector3(1.1, 0.14, 0.4), Color(0.50, 0.47, 0.42))
	for q in [Vector3(1.05, 1.45, d), Vector3(-1.45, 1.45, d)]:
		var small: float = 0.62 if style > 0 else 0.42
		if q.x < 0.0 and style == 0:
			continue
		_box(st, q + Vector3(0, 0, 0.02), Vector3(small + 0.16, small + 0.2, 0.07), trim)
		_box(gl, q + Vector3(0, 0, 0.05), Vector3(small, small + 0.04, 0.05), Color.WHITE)
		if style > 0 and style < 5:
			_box(st, q + Vector3(0, 0, 0.08), Vector3(0.05, small, 0.04), trim)
	_box(gl, Vector3(w, 1.45, 0), Vector3(0.05, 0.6, 0.7), Color.WHITE)
	var top := h + 0.24
	if style <= 3:                                      # a pitched roof with deep eaves over the porch
		var rise: float = [1.15, 1.1, 0.95, 0.6][style]
		_gable(st, top, w + 0.35, d + 0.45, rise, 0.16 if style < 2 else 0.09, roof, wall)
		if style >= 2:
			_box(st, Vector3(w - 0.6, top + rise * 0.7, -0.4), Vector3(0.36, 1.0, 0.36), wall.darkened(0.2))
	else:
		_box(st, Vector3(0, top + 0.06, 0.1), Vector3(SIZE.x + 0.5, 0.16, SIZE.z + 0.7), roof)
		for q in [[Vector3(0, top + 0.36, d + 0.05), Vector3(SIZE.x + 0.1, 0.44, 0.1)], [Vector3(0, top + 0.36, -d), Vector3(SIZE.x + 0.1, 0.44, 0.1)],
				[Vector3(w, top + 0.36, 0), Vector3(0.1, 0.44, SIZE.z)], [Vector3(-w, top + 0.36, 0), Vector3(0.1, 0.44, SIZE.z)]]:
			_box(st, q[0], q[1], wall.darkened(0.06))
		if style == 4:
			_drum(st, Vector3(-w + 0.75, top + 0.14, -0.45), 0.42, 0.95, Color(0.07, 0.07, 0.08))
			for i in 3:                                  # iron rods left standing for the next floor
				_box(st, Vector3(w - 0.12, top + 0.75, -0.9 + i * 0.25), Vector3(0.03, 0.8, 0.03), Color(0.35, 0.20, 0.13))
		else:
			_box(gl, Vector3(0.3, top + 0.42, -0.1), Vector3(2.2, 0.05, 1.3), Color(0.25, 0.35, 0.7))
	if style <= 2 or style == 4:                        # porch posts
		for x in [-w - 0.12, w + 0.12]:
			_box(st, Vector3(x, 0.24 + h * 0.5, d + 0.28), Vector3(0.12, h, 0.12), trim if style > 0 else Color(0.36, 0.26, 0.16))
	st.generate_tangents()
	var m := st.commit()
	gl.commit(m)
	m.surface_set_material(0, _mat())
	m.surface_set_material(1, _pane())
	_cache[key] = m
	return m


static func _mat() -> Material:
	if _wall == null:
		_wall = StandardMaterial3D.new()
		_wall.vertex_color_use_as_albedo = true
		_wall.vertex_color_is_srgb = true
		_wall.roughness = 0.92
		var n := FastNoiseLite.new()
		n.frequency = 0.03
		n.fractal_octaves = 4
		var t := NoiseTexture2D.new()                   # soft stains and brush marks
		t.width = 256
		t.height = 256
		t.seamless = true
		t.noise = n
		var g := Gradient.new()
		g.set_color(0, Color(0.90, 0.89, 0.87))
		g.set_color(1, Color(1.05, 1.04, 1.02))
		t.color_ramp = g
		_wall.albedo_texture = t
		_wall.uv1_triplanar = true
		_wall.uv1_scale = Vector3.ONE * 0.45
	return _wall


static func _pane() -> Material:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.vertex_color_use_as_albedo = true
		_glass.albedo_color = Color(0.30, 0.34, 0.38)
		_glass.metallic = 0.4
		_glass.roughness = 0.12
		_glass.emission_enabled = true
		_glass.emission = Color(1.0, 0.72, 0.38)
		_glass.emission_energy_multiplier = 0.35
	return _glass


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	for q in [[a, Vector2(0, 1)], [b, Vector2(1, 1)], [c, Vector2(1, 0)], [a, Vector2(0, 1)], [c, Vector2(1, 0)], [d, Vector2(0, 0)]]:
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(q[1])
		st.add_vertex(q[0])


static func _box(st: SurfaceTool, at: Vector3, size: Vector3, col: Color) -> void:
	var s := size * 0.5
	var p := func(x, y, z): return at + Vector3(x * s.x, y * s.y, z * s.z)
	_quad(st, p.call(1, -1, 1), p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(1, 1, 1), col)
	_quad(st, p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(-1, 1, -1), col)
	_quad(st, p.call(1, -1, -1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(1, 1, -1), col)
	_quad(st, p.call(-1, -1, 1), p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(-1, 1, 1), col)
	_quad(st, p.call(1, 1, 1), p.call(-1, 1, 1), p.call(-1, 1, -1), p.call(1, 1, -1), col)
	_quad(st, p.call(1, -1, -1), p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(1, -1, 1), col)


static func _gable(st: SurfaceTool, y: float, w: float, d: float, rise: float, thick: float, roof: Color, wall: Color) -> void:
	var drop := 0.16
	for s in [1.0, -1.0]:
		var e := [Vector3(w, y - drop, s * d), Vector3(-w, y - drop, s * d), Vector3(-w, y + rise, 0), Vector3(w, y + rise, 0)]
		if s < 0.0:
			e = [e[1], e[0], e[3], e[2]]
		var up := Vector3(0, thick, 0)
		_quad(st, e[0] + up, e[1] + up, e[2] + up, e[3] + up, roof)
		_quad(st, e[1], e[0], e[3], e[2], roof.darkened(0.45))
		_quad(st, e[0], e[1], e[1] + up, e[0] + up, roof.darkened(0.15))
		_quad(st, e[3], e[0], e[0] + up, e[3] + up, roof.darkened(0.15))
		_quad(st, e[1], e[2], e[2] + up, e[1] + up, roof.darkened(0.15))
	var x := SIZE.x * 0.5
	var z := SIZE.z * 0.5
	var top := y + rise * (1.0 - z / d) + 0.0
	for s in [1.0, -1.0]:                               # the gable walls
		var a := Vector3(s * x, y - 0.02, s * z)
		var b := Vector3(s * x, y - 0.02, -s * z)
		var c := Vector3(s * x, top, -s * z)
		var e2 := Vector3(s * x, top, s * z)
		_quad(st, b, a, e2, c, wall)
		var m := Vector3(s * x, y + rise - 0.02, 0)
		_quad(st, c, e2, m, m, wall)
	for s in [1.0, -1.0]:
		_quad(st, Vector3(s * x, y - 0.02, s * z), Vector3(-s * x, y - 0.02, s * z), Vector3(-s * x, top, s * z), Vector3(s * x, top, s * z), wall)


static func _drum(st: SurfaceTool, at: Vector3, r: float, h: float, col: Color) -> void:
	for i in 10:
		var a := i * TAU / 10.0
		var b := (i + 1) * TAU / 10.0
		var p := Vector3(cos(a) * r, 0, sin(a) * r) + at
		var q := Vector3(cos(b) * r, 0, sin(b) * r) + at
		var up := Vector3(0, h, 0)
		_quad(st, p, q, q + up, p + up, col)
		_quad(st, p + up, q + up, at + up * 1.12, at + up * 1.12, col)
