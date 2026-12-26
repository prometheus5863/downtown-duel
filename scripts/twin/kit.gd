extends RefCounted
## Collects boxes, cylinders and panels into one mesh (shaders/twin/inside.gdshader) and knows how to build the things in a home or a shop.
## `at` places the next piece: x along the wall, y up, z into the room.

enum { ROPE = 3, PRINT, PAPER, REXINE, GRANITE, CLAY, PLASTIC, SCREEN, LAMP, GOODS, STEEL, METAL, CLOTH, WOOD, CEMENT, TILES, PLASTER, WALL }
var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var uv := PackedVector2Array()
var solid := PackedVector3Array()                   ## triangles that stop you
var at := Transform3D()
static var mat: ShaderMaterial


static func material() -> ShaderMaterial:
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = load("res://shaders/twin/inside.gdshader")
		mat.set_shader_parameter("detail", load("res://assets/generated/grain.png"))
	return mat


func mesh() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = uv
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(0, material())
	return m


static func paint(col: Color, what: int) -> Color:
	return Color(col.r, col.g, col.b, what / 20.0)


## four corners in order round the edge, seen from the side `nn` points to
func quad(p: Array, nn: Vector3, col: Color, uvs: Array, hard := false) -> void:
	var q: Array[Vector3] = []
	for x: Vector3 in p:
		q.append(at * x)
	var m := (at.basis * nn).normalized()
	var o := [0, 1, 2, 0, 2, 3] if (q[1] - q[0]).cross(q[2] - q[0]).dot(m) < 0.0 else [0, 2, 1, 0, 3, 2]
	for i: int in o:
		v.append(q[i])
		n.append(m)
		c.append(col)
		uv.append(uvs[i])
		if hard:
			solid.append(q[i])


## o = middle of the foot, s = full size
func box(o: Vector3, s: Vector3, col: Color, hard := false) -> void:
	var h := s * 0.5
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var r := Vector3.UP.cross(d)
		var w := absf(r.x * h.x + r.z * h.z)
		var f := o + Vector3(d.x * h.x, 0, d.z * h.z)
		quad([f - r * w, f + r * w, f + r * w + Vector3.UP * s.y, f - r * w + Vector3.UP * s.y], d, col, [Vector2(0, 0), Vector2(w * 2, 0), Vector2(w * 2, s.y), Vector2(0, s.y)], hard)
	var t := o + Vector3.UP * s.y
	var us := [Vector2(0, 0), Vector2(s.x, 0), Vector2(s.x, s.z), Vector2(0, s.z)]
	quad([t + Vector3(-h.x, 0, -h.z), t + Vector3(h.x, 0, -h.z), t + Vector3(h.x, 0, h.z), t + Vector3(-h.x, 0, h.z)], Vector3.UP, col, us, hard)
	if o.y > 0.05:
		quad([o + Vector3(-h.x, 0, -h.z), o + Vector3(h.x, 0, -h.z), o + Vector3(h.x, 0, h.z), o + Vector3(-h.x, 0, h.z)], Vector3.DOWN, col, us)


func cyl(o: Vector3, r0: float, r1: float, h: float, col: Color, seg := 12, cap := true) -> void:
	for i in seg:
		var a := TAU * i / seg
		var b := TAU * (i + 1) / seg
		var p := Vector3(cos(a), 0, sin(a))
		var q := Vector3(cos(b), 0, sin(b))
		quad([o + p * r0, o + q * r0, o + q * r1 + Vector3.UP * h, o + p * r1 + Vector3.UP * h], p + q, col, [Vector2(a * r0, 0), Vector2(b * r0, 0), Vector2(b * r0, h), Vector2(a * r0, h)])
		if cap:
			var t := o + Vector3.UP * h
			quad([t, t + p * r1, t + q * r1, t], Vector3.UP, col, [Vector2.ZERO, Vector2(p.x, p.z) * r1, Vector2(q.x, q.z) * r1, Vector2.ZERO])


## a round thing with smooth shading
func ball(o: Vector3, r: float, col: Color, seg := 7, rows := 4) -> void:
	var p := func(i: int, j: int) -> Vector3: return Vector3(sin(PI * i / rows) * cos(TAU * j / seg), cos(PI * i / rows), sin(PI * i / rows) * sin(TAU * j / seg))
	for i in rows:
		for j in seg:
			var q := [p.call(i, j), p.call(i, j + 1), p.call(i + 1, j + 1), p.call(i + 1, j)]
			for k: int in ([0, 1, 2, 0, 2, 3] if i > 0 else [0, 2, 3]):
				v.append(at * (o + q[k] * r))
				n.append((at.basis * q[k]).normalized())
				c.append(col)
				uv.append(Vector2(q[k].x + q[k].z, q[k].y) * r)


## only stops you
func block(o: Vector3, s: Vector3) -> void:
	var k := v.size()
	var was := solid.size()
	box(o, s, Color.WHITE, true)
	v.resize(k)
	n.resize(k)
	c.resize(k)
	uv.resize(k)
	assert(solid.size() > was)


# ------------------------------------------------------------------ things: [width, depth, height] and how to build them

const SIZE := {"bed": [1.55, 2.05, 1.0], "cot": [0.95, 1.95, 0.45], "almirah": [0.92, 0.50, 1.95], "sofa": [1.85, 0.80, 0.85], "chair": [0.52, 0.52, 0.85], "tea_table": [0.95, 0.52, 0.42], "tv": [1.25, 0.42, 1.25],
	"fridge": [0.60, 0.64, 1.50], "kitchen": [2.30, 0.60, 0.88], "shelf": [0.90, 0.32, 1.80], "puja": [0.60, 0.36, 1.25], "desk": [1.10, 0.95, 0.78], "books": [0.80, 0.32, 1.70], "matka": [0.80, 0.42, 0.95],
	"wash": [0.80, 0.80, 0.50], "rack": [1.45, 0.38, 2.20], "sacks": [1.20, 0.60, 0.80], "bench": [1.50, 0.85, 0.75], "cooler": [0.62, 0.55, 1.10], "trunk": [0.85, 0.50, 0.45], "crates": [2.1, 1.3, 1.6], "sewing": [0.95, 0.50, 0.95]}
const FAB := [Color(0.55, 0.14, 0.14), Color(0.16, 0.30, 0.42), Color(0.62, 0.48, 0.22), Color(0.22, 0.38, 0.28), Color(0.44, 0.20, 0.36), Color(0.60, 0.36, 0.20), Color(0.38, 0.36, 0.34)]


func thing(id: String, r: RandomNumberGenerator) -> void:
	var f: Color = FAB[r.randi() % FAB.size()]
	var f2: Color = FAB[r.randi() % FAB.size()]
	var wood := paint([Color(0.40, 0.24, 0.13), Color(0.30, 0.17, 0.09), Color(0.52, 0.35, 0.20)][r.randi() % 3], WOOD)
	var steel := paint(Color(0.78, 0.79, 0.80), STEEL)
	var dark := paint(Color(0.10, 0.10, 0.11), PLASTIC)
	var s: Array = SIZE[id]
	block(Vector3(0, 0, float(s[1]) * 0.5), Vector3(s[0], minf(s[2], 1.9), s[1]))
	match id:
		"bed":                                       # double bed against the wall, head at the wall
			box(Vector3(0, 0.0, 1.02), Vector3(1.5, 0.34, 2.0), wood)
			box(Vector3(0, 0.34, 1.02), Vector3(1.46, 0.15, 1.92), paint(f.lightened(0.25), PRINT))
			box(Vector3(0, 0.0, 0.04), Vector3(1.55, 0.95, 0.07), wood)
			for x: float in [-0.36, 0.36]:
				box(Vector3(x, 0.49, 0.30), Vector3(0.58, 0.11, 0.36), paint(Color(0.86, 0.84, 0.78), CLOTH))
			box(Vector3(0, 0.485, 1.62), Vector3(1.48, 0.06, 0.62), paint(f2, CLOTH))
		"cot":                                       # charpai: a rope bed
			for x: float in [-0.42, 0.42]:
				box(Vector3(x, 0.36, 0.97), Vector3(0.07, 0.07, 1.9), wood)
				for z: float in [0.06, 1.88]:
					box(Vector3(x, 0, z), Vector3(0.07, 0.46, 0.07), wood)
			for z: float in [0.06, 1.88]:
				box(Vector3(0, 0.36, z), Vector3(0.84, 0.07, 0.07), wood)
			box(Vector3(0, 0.38, 0.97), Vector3(0.80, 0.03, 1.8), paint(Color(0.74, 0.64, 0.44), ROPE))
			box(Vector3(0, 0.41, 0.35), Vector3(0.70, 0.05, 0.55), paint(f, CLOTH))
		"almirah":                                   # steel cupboard
			var m := paint([Color(0.42, 0.46, 0.50), Color(0.38, 0.27, 0.20), Color(0.30, 0.40, 0.36)][r.randi() % 3], METAL)
			box(Vector3(0, 0.08, 0.25), Vector3(0.90, 1.85, 0.48), m)
			box(Vector3(0, 0.10, 0.495), Vector3(0.012, 1.80, 0.01), dark)
			box(Vector3(0.09, 0.95, 0.50), Vector3(0.03, 0.16, 0.04), steel)
			box(Vector3(-0.24, 0.55, 0.493), Vector3(0.30, 1.1, 0.012), paint(Color(0.55, 0.60, 0.62), STEEL))
		"sofa":
			var m := paint(f, REXINE if r.randf() < 0.5 else CLOTH)
			box(Vector3(0, 0.08, 0.42), Vector3(1.80, 0.30, 0.76), m)
			box(Vector3(0, 0.38, 0.13), Vector3(1.80, 0.46, 0.20), m)
			for x: float in [-0.84, 0.84]:
				box(Vector3(x, 0.38, 0.45), Vector3(0.15, 0.22, 0.70), m)
			for x: float in [-0.50, 0.0, 0.50]:
				box(Vector3(x, 0.38, 0.50), Vector3(0.48, 0.10, 0.56), paint(f.lightened(0.10), CLOTH))
		"chair":                                     # moulded plastic chair, the one in every home
			var m := paint([Color(0.45, 0.10, 0.08), Color(0.10, 0.20, 0.42), Color(0.75, 0.74, 0.70), Color(0.20, 0.36, 0.20)][r.randi() % 4], PLASTIC)
			box(Vector3(0, 0.40, 0.28), Vector3(0.46, 0.04, 0.44), m)
			box(Vector3(0, 0.44, 0.07), Vector3(0.44, 0.42, 0.04), m)
			for x: float in [-0.21, 0.21]:
				for z: float in [0.08, 0.47]:
					box(Vector3(x, 0, z), Vector3(0.04, 0.42, 0.04), m)
				box(Vector3(x, 0.62, 0.27), Vector3(0.05, 0.03, 0.42), m)
		"tea_table":
			box(Vector3(0, 0.36, 0.26), Vector3(0.92, 0.05, 0.50), wood)
			for x: float in [-0.40, 0.40]:
				box(Vector3(x, 0, 0.26), Vector3(0.05, 0.36, 0.40), wood)
			for i in 3:
				cyl(Vector3(-0.25 + i * 0.22, 0.41, 0.2 + 0.08 * (i % 2)), 0.028, 0.036, 0.075, steel, 8)
			box(Vector3(0.28, 0.41, 0.3), Vector3(0.22, 0.012, 0.30), paint(Color(0.8, 0.78, 0.72), PAPER))
		"tv":
			box(Vector3(0, 0, 0.21), Vector3(1.20, 0.50, 0.40), wood)
			box(Vector3(0, 0.54, 0.16), Vector3(1.06, 0.62, 0.05), dark)
			quad([Vector3(-0.50, 0.57, 0.188), Vector3(0.50, 0.57, 0.188), Vector3(0.50, 1.13, 0.188), Vector3(-0.50, 1.13, 0.188)], Vector3.BACK, paint(Color.WHITE, SCREEN), [Vector2(0, 0), Vector2(1, 0), Vector2(1, 0.56), Vector2(0, 0.56)])
			box(Vector3(0.48, 0.5, 0.3), Vector3(0.18, 0.05, 0.12), dark)
		"fridge":
			var m := paint([Color(0.55, 0.10, 0.12), Color(0.72, 0.73, 0.74), Color(0.20, 0.26, 0.40)][r.randi() % 3], METAL)
			box(Vector3(0, 0.04, 0.32), Vector3(0.58, 1.44, 0.60), m)
			box(Vector3(0, 1.08, 0.622), Vector3(0.58, 0.012, 0.01), dark)
			box(Vector3(-0.24, 0.80, 0.635), Vector3(0.03, 0.24, 0.03), steel)
			box(Vector3(0, 1.48, 0.3), Vector3(0.45, 0.03, 0.4), paint(f, PRINT))
		"kitchen":                                   # stone counter with stove, sink, gas cylinder and a rack of steel
			box(Vector3(0, 0.80, 0.30), Vector3(2.30, 0.06, 0.60), paint(Color(0.13, 0.13, 0.14), GRANITE))
			for x: float in [-1.10, -0.30, 1.10]:
				box(Vector3(x, 0, 0.29), Vector3(0.10, 0.80, 0.54), paint(Color(0.72, 0.70, 0.66), PLASTER))
			quad([Vector3(-1.15, 0.86, 0.004), Vector3(1.15, 0.86, 0.004), Vector3(1.15, 1.46, 0.004), Vector3(-1.15, 1.46, 0.004)], Vector3.BACK, paint(Color(0.70, 0.76, 0.74), TILES), [Vector2(0, 0), Vector2(2.3, 0), Vector2(2.3, 0.6), Vector2(0, 0.6)])
			box(Vector3(-0.55, 0.86, 0.32), Vector3(0.62, 0.09, 0.34), steel)
			for x: float in [-0.71, -0.39]:
				cyl(Vector3(x, 0.95, 0.32), 0.085, 0.085, 0.02, dark, 10)
			cyl(Vector3(-0.71, 0.97, 0.32), 0.11, 0.14, 0.13, steel, 14)
			cyl(Vector3(-0.72, 0.02, 0.30), 0.155, 0.155, 0.52, paint(Color(0.62, 0.08, 0.06), METAL), 14)
			cyl(Vector3(-0.72, 0.54, 0.30), 0.10, 0.10, 0.10, paint(Color(0.62, 0.08, 0.06), METAL), 10)
			box(Vector3(0.62, 0.82, 0.30), Vector3(0.52, 0.045, 0.42), steel)
			box(Vector3(0.62, 0.86, 0.06), Vector3(0.03, 0.26, 0.03), steel)
			for y: float in [1.62, 1.92]:
				box(Vector3(0.35, y, 0.12), Vector3(1.25, 0.02, 0.22), steel)
				for i in 7:
					var rr := 0.045 + 0.035 * r.randf()
					cyl(Vector3(-0.16 + i * 0.17, y + 0.02, 0.12), rr, rr * 1.05, 0.08 + 0.12 * r.randf(), steel if r.randf() < 0.75 else paint(f, PLASTIC), 9)
		"shelf":
			for i in 4:
				box(Vector3(0, 0.30 + i * 0.45, 0.15), Vector3(0.88, 0.03, 0.30), wood)
				for k in 5:
					if r.randf() < 0.8:
						var h := 0.10 + 0.2 * r.randf()
						if r.randf() < 0.5:
							cyl(Vector3(-0.34 + k * 0.17, 0.33 + i * 0.45, 0.15), 0.05, 0.05, h, steel if r.randf() < 0.5 else paint(FAB[r.randi() % 7], PLASTIC), 8)
						else:
							box(Vector3(-0.34 + k * 0.17, 0.33 + i * 0.45, 0.15), Vector3(0.13, h, 0.2), paint(FAB[r.randi() % 7], PAPER))
			for x: float in [-0.43, 0.43]:
				box(Vector3(x, 0, 0.15), Vector3(0.03, 1.80, 0.30), wood)
		"puja":                                      # a small shrine with a lamp
			box(Vector3(0, 0, 0.18), Vector3(0.56, 0.62, 0.34), wood)
			box(Vector3(0, 0.62, 0.02), Vector3(0.50, 0.52, 0.03), paint(Color(0.62, 0.10, 0.08), CLOTH))
			for x: float in [-0.24, 0.24]:
				box(Vector3(x, 0.62, 0.28), Vector3(0.035, 0.50, 0.035), wood)
			box(Vector3(0, 1.12, 0.17), Vector3(0.58, 0.05, 0.36), wood)
			box(Vector3(0, 1.17, 0.17), Vector3(0.36, 0.08, 0.24), wood)
			box(Vector3(0, 0.66, 0.05), Vector3(0.24, 0.32, 0.015), paint(Color(0.70, 0.45, 0.15), PAPER))
			cyl(Vector3(0.12, 0.62, 0.24), 0.03, 0.045, 0.03, paint(Color(0.62, 0.45, 0.16), STEEL), 8)
			cyl(Vector3(0.12, 0.65, 0.24), 0.010, 0.002, 0.045, paint(Color(1.0, 0.70, 0.28), LAMP), 6, false)
		"desk":
			box(Vector3(0, 0.72, 0.26), Vector3(1.05, 0.035, 0.52), wood)
			for x: float in [-0.49, 0.49]:
				box(Vector3(x, 0, 0.26), Vector3(0.04, 0.72, 0.48), wood)
			for i in 4:
				box(Vector3(-0.34, 0.755 + i * 0.035, 0.22), Vector3(0.24, 0.032, 0.18), paint(FAB[(r.randi() + i) % 7], PAPER))
			box(Vector3(0.18, 0.755, 0.28), Vector3(0.30, 0.012, 0.22), paint(Color(0.85, 0.84, 0.78), PAPER))
			box(Vector3(0.1, 0.40, 0.72), Vector3(0.40, 0.035, 0.38), wood)
			box(Vector3(0.1, 0.43, 0.90), Vector3(0.40, 0.42, 0.03), wood)
			for x: float in [-0.08, 0.28]:
				for z: float in [0.55, 0.90]:
					box(Vector3(x, 0, z), Vector3(0.035, 0.40, 0.035), wood)
		"books":
			for x: float in [-0.39, 0.39]:
				box(Vector3(x, 0, 0.15), Vector3(0.03, 1.70, 0.30), wood)
			for i in 5:
				box(Vector3(0, 0.06 + i * 0.40, 0.15), Vector3(0.76, 0.03, 0.30), wood)
				var x := -0.34
				while x < 0.30 and i < 4:
					var t := 0.025 + 0.03 * r.randf()
					box(Vector3(x + t * 0.5, 0.09 + i * 0.40, 0.14), Vector3(t * 0.92, 0.20 + 0.10 * r.randf(), 0.18), paint(FAB[r.randi() % 7], PAPER))
					x += t
		"matka":                                     # water pots on a stand
			box(Vector3(0, 0, 0.21), Vector3(0.78, 0.38, 0.38), paint(Color(0.55, 0.54, 0.50), CEMENT))
			for x: float in [-0.18, 0.20]:
				cyl(Vector3(x, 0.38, 0.21), 0.10, 0.19, 0.16, paint(Color(0.60, 0.30, 0.17), CLAY), 14, false)
				cyl(Vector3(x, 0.54, 0.21), 0.19, 0.08, 0.13, paint(Color(0.60, 0.30, 0.17), CLAY), 14, false)
				cyl(Vector3(x, 0.67, 0.21), 0.09, 0.10, 0.04, steel, 12)
		"wash":
			quad([Vector3(-0.4, 0.004, 0), Vector3(0.4, 0.004, 0), Vector3(0.4, 0.004, 0.8), Vector3(-0.4, 0.004, 0.8)], Vector3.UP, paint(Color(0.52, 0.56, 0.56), TILES), [Vector2(0, 0), Vector2(0.8, 0), Vector2(0.8, 0.8), Vector2(0, 0.8)])
			cyl(Vector3(-0.12, 0, 0.36), 0.13, 0.17, 0.30, paint(Color(0.12, 0.26, 0.50), PLASTIC), 14, false)
			cyl(Vector3(-0.12, 0.24, 0.36), 0.158, 0.158, 0.004, paint(Color(0.25, 0.35, 0.40), PLASTIC), 14)
			cyl(Vector3(0.22, 0, 0.30), 0.06, 0.075, 0.12, paint(Color(0.60, 0.12, 0.10), PLASTIC), 10)
			box(Vector3(-0.12, 0.62, 0.05), Vector3(0.03, 0.03, 0.12), steel)
		"rack":                                      # shop shelves, the goods painted by the same shader as in the shop fronts
			box(Vector3(0, 0, 0.17), Vector3(1.45, 2.15, 0.34), wood)
			quad([Vector3(-0.71, 0.03, 0.345), Vector3(0.71, 0.03, 0.345), Vector3(0.71, 2.12, 0.345), Vector3(-0.71, 2.12, 0.345)], Vector3.BACK, Color(r.randi() % 200 / 255.0, 0, 0, GOODS / 20.0), [Vector2(0, 0), Vector2(1.42, 0), Vector2(1.42, 2.09), Vector2(0, 2.09)])
		"sacks":
			for i in 5:
				var p := Vector3(-0.38 + (i % 3) * 0.38, 0.0 if i < 3 else 0.40, 0.30)
				cyl(p, 0.20, 0.22, 0.32, paint(Color(0.66, 0.56, 0.40), CLOTH), 10, false)
				cyl(p + Vector3.UP * 0.32, 0.22, 0.12, 0.08, paint([Color(0.80, 0.74, 0.55), Color(0.62, 0.36, 0.14), Color(0.80, 0.78, 0.70)][i % 3], CLAY), 10)
		"crates":                                    # crates of vegetables and fruit on a pallet, as in the mandi
			box(Vector3(0, 0, 0.65), Vector3(2.0, 0.12, 1.2), wood)
			for i in 4:
				for j in 2:
					for k in 1 + r.randi() % 4:
						var p := Vector3(-0.75 + i * 0.5, 0.13 + k * 0.33, 0.35 + j * 0.6)
						var m := paint([Color(0.16, 0.34, 0.55), Color(0.20, 0.44, 0.25), Color(0.62, 0.20, 0.13)][r.randi() % 3], PLASTIC)
						for e: float in [-1.0, 1.0]:
							box(p + Vector3(0.235 * e, 0, 0), Vector3(0.02, 0.31, 0.56), m)
							box(p + Vector3(0, 0, 0.27 * e), Vector3(0.46, 0.31, 0.02), m)
						box(p + Vector3(0, 0.02, 0), Vector3(0.44, 0.24, 0.50), paint([Color(0.62, 0.14, 0.08), Color(0.30, 0.42, 0.14), Color(0.70, 0.42, 0.12), Color(0.55, 0.45, 0.30)][r.randi() % 4], PRINT))
		"bench":                                     # school bench with its desk
			box(Vector3(0, 0.70, 0.22), Vector3(1.50, 0.035, 0.36), wood)
			box(Vector3(0, 0.40, 0.66), Vector3(1.50, 0.035, 0.28), wood)
			for x: float in [-0.68, 0.68]:
				box(Vector3(x, 0, 0.42), Vector3(0.035, 0.40, 0.75), dark)
				box(Vector3(x, 0.40, 0.22), Vector3(0.035, 0.30, 0.10), dark)
		"cooler":
			box(Vector3(0, 0, 0.27), Vector3(0.60, 1.05, 0.52), paint(Color(0.66, 0.67, 0.64), PLASTIC))
			box(Vector3(0, 0.50, 0.535), Vector3(0.50, 0.44, 0.01), dark)
			for i in 7:
				box(Vector3(0, 0.53 + i * 0.06, 0.545), Vector3(0.50, 0.012, 0.02), paint(Color(0.66, 0.67, 0.64), PLASTIC))
		"trunk":
			box(Vector3(0, 0, 0.25), Vector3(0.82, 0.38, 0.46), paint(f, METAL))
			box(Vector3(0, 0.38, 0.25), Vector3(0.84, 0.05, 0.48), paint(f.darkened(0.2), METAL))
			box(Vector3(0, 0.43, 0.25), Vector3(0.70, 0.10, 0.40), paint(f2, PRINT))
		"sewing":
			box(Vector3(0, 0.70, 0.25), Vector3(0.90, 0.04, 0.44), wood)
			for x: float in [-0.38, 0.38]:
				box(Vector3(x, 0, 0.25), Vector3(0.05, 0.70, 0.38), dark)
			box(Vector3(0.05, 0.74, 0.25), Vector3(0.42, 0.06, 0.16), dark)
			box(Vector3(0.22, 0.80, 0.25), Vector3(0.08, 0.14, 0.10), dark)
			box(Vector3(0.02, 0.92, 0.25), Vector3(0.44, 0.07, 0.09), dark)
			box(Vector3(-0.25, 0.745, 0.32), Vector3(0.30, 0.02, 0.26), paint(f, CLOTH))
