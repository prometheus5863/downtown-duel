extends RefCounted
## The animals of the streets and villages here: cows, buffaloes, goats, dogs. Built in code (no models to download), moved by
## shaders/twin/animal.gdshader. They look along +Z like the people.

const KINDS := ["cow", "buffalo", "goat", "dog"]
## neck pivot (z, y), how far the body sinks when lying, walking speed, steps per metre, head down angle, collider (radius, length, height)
const INFO := {"cow": [0.56, 1.02, 0.52, 0.75, 2.6, 1.02, 0.36, 1.7, 1.3], "buffalo": [0.62, 1.02, 0.55, 0.65, 2.5, 0.85, 0.42, 1.9, 1.35], "goat": [0.27, 0.56, 0.30, 0.9, 5.0, 1.0, 0.20, 0.9, 0.75], "dog": [0.24, 0.46, 0.27, 1.25, 6.5, 0.7, 0.16, 0.8, 0.6]}
const COATS := {"cow": [[Color(0.80, 0.77, 0.72), Color(0.45, 0.40, 0.36), 0.0], [Color(0.82, 0.79, 0.75), Color(0.20, 0.17, 0.16), 0.42], [Color(0.52, 0.34, 0.22), Color(0.80, 0.75, 0.68), 0.22], [Color(0.66, 0.63, 0.59), Color(0.40, 0.37, 0.35), 0.4], [Color(0.21, 0.18, 0.17), Color(0.80, 0.78, 0.74), 0.38]],
	"buffalo": [[Color(0.21, 0.195, 0.19), Color(0.29, 0.26, 0.24), 0.3], [Color(0.27, 0.24, 0.225), Color(0.20, 0.18, 0.17), 0.4]],
	"goat": [[Color(0.44, 0.30, 0.20), Color(0.78, 0.74, 0.67), 0.3], [Color(0.19, 0.17, 0.16), Color(0.76, 0.73, 0.68), 0.2], [Color(0.79, 0.75, 0.69), Color(0.42, 0.29, 0.20), 0.3]],
	"dog": [[Color(0.60, 0.46, 0.32), Color(0.76, 0.68, 0.57), 0.25], [Color(0.20, 0.175, 0.165), Color(0.68, 0.60, 0.50), 0.25], [Color(0.77, 0.71, 0.62), Color(0.50, 0.37, 0.26), 0.35], [Color(0.47, 0.35, 0.25), Color(0.25, 0.20, 0.17), 0.35]]}
static var meshes := {}
static var mat: ShaderMaterial


static func setup() -> void:
	if mat:
		return
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/twin/animal.gdshader")
	mat.set_shader_parameter("detail", load("res://assets/generated/detail.png"))
	for k in KINDS:
		meshes[k] = _build(k)


static func make(k: String, seed_: int) -> MeshInstance3D:
	setup()
	var r := RandomNumberGenerator.new()
	r.seed = seed_ * 131 + 7
	var m := MeshInstance3D.new()
	m.mesh = meshes[k]
	m.material_override = mat
	var c: Array = COATS[k][r.randi() % COATS[k].size()]
	m.set_instance_shader_parameter("coat", Color(c[0].r, c[0].g, c[0].b, c[2]))
	m.set_instance_shader_parameter("coat2", c[1])
	m.set_instance_shader_parameter("neck", Vector4(INFO[k][0], INFO[k][1], INFO[k][2], r.randf()))
	m.scale = Vector3.ONE * r.randf_range(0.88, 1.06) * (0.62 if r.randf() < 0.12 else 1.0)          # now and then a calf or a pup
	m.set_meta("kind", k)
	return m


## step = radians of the stride, stride = how far the legs swing, head = 0 up .. 1 in the grass, lie = 0 / 1
static func pose(m: MeshInstance3D, step: float, stride: float, head: float, lie: float) -> void:
	m.set_instance_shader_parameter("pose", Vector4(step, stride, head * INFO[m.get_meta("kind")][5], lie))


static func _build(k: String) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := Color(1, 1, 1, 0)
	var dark := Color(0.22, 0.20, 0.19, 0)
	match k:
		"cow", "buffalo":
			var b := 1.0 if k == "cow" else 1.12                       # buffaloes are broader and carry the head low
			var hy := 0.0 if k == "cow" else -0.10
			_tube(s, [[-0.845, 1.05, 0.0, 0.0], [-0.84, 1.04, 0.05, 0.06], [-0.80, 1.00, 0.15, 0.17], [-0.66, 0.96, 0.25 * b, 0.27], [-0.44, 0.93, 0.29 * b, 0.32 * b], [-0.10, 0.88, 0.33 * b, 0.36 * b], [0.20, 0.90, 0.30 * b, 0.35 * b], [0.42, 0.97, 0.25 * b, 0.33], [0.56, 1.03, 0.19 * b, 0.27]], w, 0.0, 14)
			_tube(s, [[0.50, 1.03, 0.18 * b, 0.27], [0.68, 1.08 + hy * 0.3, 0.13 * b, 0.21], [0.86, 1.19 + hy, 0.10 * b, 0.15], [0.97, 1.27 + hy, 0.10 * b, 0.12], [1.08, 1.26 + hy, 0.105 * b, 0.125], [1.20, 1.18 + hy, 0.085 * b, 0.095], [1.32, 1.09 + hy, 0.065 * b, 0.07]], w, 1.0, 12)
			_tube(s, [[1.31, 1.095 + hy, 0.066 * b, 0.071], [1.40, 1.04 + hy, 0.065 * b, 0.06], [1.45, 1.015 + hy, 0.04, 0.035], [1.46, 1.01 + hy, 0.01, 0.01]], Color(0.25, 0.22, 0.21, 0) if k == "cow" else w, 1.0, 10)
			if k == "cow":
				_ball(s, Vector3(0, 1.235, 0.37), Vector3(0.115, 0.155, 0.22), w, 0.0)                     # the hump of the hill cattle
				_leaf(s, [Vector3(0, 1.02, 0.86), Vector3(0, 0.88, 0.76), Vector3(0, 0.72, 0.62), Vector3(0, 0.60, 0.50), Vector3(0, 0.62, 0.38), Vector3(0, 0.90, 0.56)], 0.014, w, 0.0)
			for x: float in [-1.0, 1.0]:
				if k == "cow":
					_horn(s, [Vector3(0.07 * x, 1.36, 0.99), Vector3(0.15 * x, 1.44, 0.98), Vector3(0.19 * x, 1.55, 0.99), Vector3(0.16 * x, 1.66, 1.02)], 0.026, Color(0.45, 0.40, 0.33, 1))
				else:
					_horn(s, [Vector3(0.08 * x, 1.26, 0.96), Vector3(0.26 * x, 1.26, 0.86), Vector3(0.36 * x, 1.34, 0.70), Vector3(0.28 * x, 1.46, 0.62), Vector3(0.16 * x, 1.49, 0.66)], 0.038, Color(1.6, 1.5, 1.4, 1))
				_leaf(s, [Vector3(0.09 * x, 1.31 + hy, 0.98), Vector3(0.20 * x, 1.34 + hy, 0.95), Vector3(0.32 * x, 1.28 + hy, 0.94), Vector3(0.21 * x, 1.23 + hy, 0.96)], 0.012, w, 1.0)
				_ball(s, Vector3(0.088 * x * b, 1.27 + hy, 1.10), Vector3(0.018, 0.022, 0.024), Color(0.05, 0.04, 0.04, 0), 1.0)
				_leg(s, Vector3(0.15 * x * b, 0.80, 0.42), 0.095, 0.045, x < 0.0, 0.0, w, dark)
				_leg(s, Vector3(0.16 * x * b, 0.84, -0.62), 0.125, 0.048, x > 0.0, 0.25, w, dark)
			_ball(s, Vector3(0, 0.60, -0.42), Vector3(0.12, 0.09, 0.13), Color(1.0, 0.80, 0.76, 0) if k == "cow" else w, 0.0)
			_tail(s, Vector3(0, 1.06, -0.83), 0.72, 0.020, w, dark)
		"goat":
			_tube(s, [[-0.402, 0.58, 0.0, 0.0], [-0.40, 0.58, 0.03, 0.04], [-0.37, 0.57, 0.08, 0.10], [-0.24, 0.55, 0.12, 0.14], [0.0, 0.53, 0.14, 0.16], [0.18, 0.55, 0.12, 0.15], [0.29, 0.58, 0.08, 0.12]], w, 0.0, 12)
			_tube(s, [[0.25, 0.59, 0.08, 0.11], [0.35, 0.69, 0.055, 0.08], [0.42, 0.79, 0.05, 0.065], [0.48, 0.81, 0.052, 0.06], [0.57, 0.75, 0.036, 0.042], [0.63, 0.71, 0.028, 0.03], [0.645, 0.70, 0.008, 0.008]], w, 1.0, 10)
			for x: float in [-1.0, 1.0]:
				_horn(s, [Vector3(0.025 * x, 0.86, 0.46), Vector3(0.035 * x, 0.94, 0.42), Vector3(0.05 * x, 0.99, 0.34)], 0.014, Color(0.35, 0.30, 0.25, 1))
				_leaf(s, [Vector3(0.045 * x, 0.83, 0.46), Vector3(0.10 * x, 0.80, 0.46), Vector3(0.11 * x, 0.70, 0.47), Vector3(0.07 * x, 0.74, 0.47)], 0.008, w, 1.0)
				_ball(s, Vector3(0.045 * x, 0.815, 0.51), Vector3(0.010, 0.012, 0.013), Color(0.06, 0.05, 0.04, 0), 1.0)
				_leg(s, Vector3(0.075 * x, 0.47, 0.20), 0.042, 0.019, x < 0.0, 0.0, w, dark)
				_leg(s, Vector3(0.075 * x, 0.49, -0.30), 0.055, 0.020, x > 0.0, 0.25, w, dark)
			_leaf(s, [Vector3(0, 0.69, 0.60), Vector3(0, 0.60, 0.60), Vector3(0, 0.68, 0.55)], 0.008, w, 1.0)
			_tail(s, Vector3(0, 0.62, -0.40), 0.12, 0.018, w, w)
		"dog":
			_tube(s, [[-0.342, 0.47, 0.0, 0.0], [-0.34, 0.47, 0.03, 0.04], [-0.31, 0.46, 0.07, 0.08], [-0.18, 0.45, 0.085, 0.10], [0.0, 0.43, 0.095, 0.115], [0.16, 0.42, 0.10, 0.135], [0.26, 0.45, 0.075, 0.105]], w, 0.0, 12)
			_tube(s, [[0.22, 0.46, 0.075, 0.10], [0.31, 0.55, 0.055, 0.07], [0.37, 0.61, 0.058, 0.062], [0.43, 0.62, 0.060, 0.060], [0.49, 0.595, 0.040, 0.042], [0.58, 0.57, 0.028, 0.028], [0.60, 0.572, 0.008, 0.008]], w, 1.0, 10)
			_ball(s, Vector3(0, 0.582, 0.595), Vector3(0.016, 0.013, 0.014), Color(0.08, 0.07, 0.07, 0), 1.0)
			for x: float in [-1.0, 1.0]:
				_leaf(s, [Vector3(0.022 * x, 0.665, 0.39), Vector3(0.045 * x, 0.745, 0.385), Vector3(0.062 * x, 0.65, 0.385)], 0.010, Color(0.7, 0.7, 0.7, 0), 1.0)
				_ball(s, Vector3(0.036 * x, 0.632, 0.475), Vector3(0.009, 0.010, 0.010), Color(0.06, 0.05, 0.04, 0), 1.0)
				_leg(s, Vector3(0.060 * x, 0.40, 0.19), 0.038, 0.018, x < 0.0, 0.0, w, w)
				_leg(s, Vector3(0.060 * x, 0.42, -0.25), 0.050, 0.018, x > 0.0, 0.25, w, w)
			_horn(s, [Vector3(0, 0.50, -0.33), Vector3(0, 0.62, -0.42), Vector3(0, 0.71, -0.36), Vector3(0, 0.69, -0.27)], 0.022, w)
	s.generate_normals()
	return s.commit()


static func _vert(s: SurfaceTool, c: Color, head: float, uv := Vector2.ZERO, uv2 := Vector2.ZERO) -> void:
	s.set_color(Color(c.r, c.g, c.b, head))
	s.set_uv(uv)
	s.set_uv2(uv2)


## rings of [z, y, half width, half height] joined to a skin; head > 0: it follows the head, more towards the front
static func _tube(s: SurfaceTool, r: Array, c: Color, head: float, n: int) -> void:
	s.set_smooth_group(1 if head == 0.0 else 2)
	for i in r.size() - 1:
		for j in n:
			var q := []
			for e in [[i, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]]:
				var a := TAU * float(e[1] % n) / n
				var p: Array = r[e[0]]
				q.append([Vector3(sin(a) * p[2], p[1] + cos(a) * p[3], p[0]), head * smoothstep(0.0, 0.3, float(e[0]) / (r.size() - 1)) if r.size() > 5 else head])
			for t in [0, 2, 1, 0, 3, 2]:
				_vert(s, c, q[t][1])
				s.add_vertex(q[t][0])


static func _ball(s: SurfaceTool, o: Vector3, r: Vector3, c: Color, head: float) -> void:
	s.set_smooth_group(3)
	for i in 6:
		for j in 8:
			var q := []
			for e in [[i, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]]:
				var a := PI * float(e[0]) / 6.0
				var b := TAU * float(e[1] % 8) / 8.0
				q.append(o + Vector3(sin(a) * cos(b) * r.x, cos(a) * r.y, sin(a) * sin(b) * r.z))
			for t in [0, 1, 2, 0, 2, 3]:
				_vert(s, c, head)
				s.add_vertex(q[t])


## a thin flat shape (ears, dewlap), seen from both sides
static func _leaf(s: SurfaceTool, p: Array, thick: float, c: Color, head: float) -> void:
	s.set_smooth_group(-1)
	var n: Vector3 = (p[1] - p[0]).cross(p[2] - p[0]).normalized() * thick
	for i in range(1, p.size() - 1):
		for t in [[p[0] + n, p[i + 1] + n, p[i] + n], [p[0] - n, p[i] - n, p[i + 1] - n]]:
			for v in t:
				_vert(s, c, head)
				s.add_vertex(v)
	for i in p.size():
		var a: Vector3 = p[i]
		var b: Vector3 = p[(i + 1) % p.size()]
		for v in [a - n, a + n, b + n, a - n, b + n, b - n]:
			_vert(s, c, head)
			s.add_vertex(v)


## a pointed tube along some points (horns, a curled tail); c.a > 0: part of the head
static func _horn(s: SurfaceTool, p: Array, r: float, c: Color) -> void:
	s.set_smooth_group(4)
	var n := 6
	for i in p.size() - 1:
		for j in n:
			var q := []
			for e in [[i, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]]:
				var d: Vector3 = (p[mini(e[0] + 1, p.size() - 1)] - p[maxi(e[0] - 1, 0)]).normalized()
				var x := d.cross(Vector3(0.1, 0.3, 1.0)).normalized()
				var y := d.cross(x)
				var a := TAU * float(e[1] % n) / n
				q.append(p[e[0]] + (x * cos(a) + y * sin(a)) * r * (1.0 - 0.85 * e[0] / (p.size() - 1.0)))
			for t in [0, 1, 2, 0, 2, 3]:
				_vert(s, c, c.a)
				s.add_vertex(q[t])


static func _leg(s: SurfaceTool, top: Vector3, r0: float, r1: float, late: bool, hind: float, c: Color, foot: Color) -> void:
	s.set_smooth_group(5)
	var y := top.y
	var prof := [[1.20, r0 * 0.25, 0.0], [1.12, r0 * 0.75, 0.0], [0.96, r0, 0.0], [0.72, r0 * 0.82, 0.0], [0.52, r1 * 1.45, -0.03 if hind > 0.0 else 0.0], [0.40, r1 * 1.1, -0.045 if hind > 0.0 else 0.0], [0.12, r1 * 0.95, 0.0], [0.055, r1 * 1.3, 0.0], [0.0, r1 * 1.45, 0.01]]
	var n := 8
	for i in prof.size() - 1:
		for j in n:
			var q := []
			for e in [[i, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]]:
				var a := TAU * float(e[1] % n) / n
				var p: Array = prof[e[0]]
				q.append(Vector3(top.x * (0.75 if e[0] < 2 else (0.92 if e[0] == 2 else 1.0)) + cos(a) * p[1], p[0] * y, top.z + sin(a) * p[1] * (1.35 if e[0] < 4 else 1.0) + p[2] * y))
			for t in [0, 1, 2, 0, 2, 3]:
				_vert(s, c if i < 6 else foot, 0.0, Vector2(top.z, y), Vector2((0.5 if late else 0.0) + hind, 1.0))
				s.add_vertex(q[t])


static func _tail(s: SurfaceTool, top: Vector3, l: float, r: float, c: Color, tuft: Color) -> void:
	s.set_smooth_group(6)
	var prof := [[0.0, r * 1.5, 0.0], [0.15, r * 1.1, -0.06], [0.7, r * 0.7, -0.05], [0.76, r * 1.7, -0.05], [0.92, r * 1.9, -0.05], [1.0, r * 0.2, -0.05]]
	for i in prof.size() - 1:
		for j in 6:
			var q := []
			for e in [[i, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]]:
				var a := TAU * float(e[1] % 6) / 6.0
				var p: Array = prof[e[0]]
				q.append(top + Vector3(cos(a) * p[1], -p[0] * l, sin(a) * p[1] + p[2]))
			for t in [0, 1, 2, 0, 2, 3]:
				_vert(s, c if i < 3 else tuft, 0.0, Vector2(top.z, top.y), Vector2(0.0, 2.0))
				s.add_vertex(q[t])
