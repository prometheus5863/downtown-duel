extends RefCounted
## Tree meshes, grown once at start: every tree is 1 unit high and scaled to its measured height.
## KINDS as in tools/twin/build_trees.py: 0 broadleaf, 1 mango / litchi, 2 poplar / eucalyptus, 3 chir pine, 4 shrub.

const NEAR := 0
const MID := 1
const FAR := 2
## crown: middle height, half width, half height, first branch, cards near / mid, card size, leaf picture
const SHAPE := [[0.64, 0.30, 0.34, 0.30, 150, 26, 0.115, 0], [0.60, 0.42, 0.37, 0.20, 170, 28, 0.135, 1], [0.62, 0.13, 0.37, 0.18, 110, 20, 0.085, 2],
	[0.70, 0.19, 0.30, 0.42, 110, 20, 0.105, 3], [0.50, 0.55, 0.46, 0.08, 44, 12, 0.26, 0]]
static var meshes := []               ## [kind][level]
static var mats := []


static func setup() -> void:
	if meshes.size() > 0:
		return
	var leaf := ShaderMaterial.new()
	leaf.shader = load("res://shaders/twin/leaves.gdshader")
	leaf.set_shader_parameter("leaves", load("res://assets/generated/leaves.png"))
	leaf.set_shader_parameter("detail", load("res://assets/generated/detail.png"))
	var blob := ShaderMaterial.new()
	blob.shader = load("res://shaders/twin/blob.gdshader")
	mats = [leaf, leaf, blob]
	for k in SHAPE.size():
		meshes.append([_grow(k, true), _grow(k, false), _ball(k)])


static func _grow(kind: int, near: bool) -> ArrayMesh:
	var s: Array = SHAPE[kind]
	var r := RandomNumberGenerator.new()
	r.seed = kind * 31 + 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Vector3(0, s[0], 0)
	var half := Vector3(s[1], s[2], s[1])
	# trunk and limbs
	var sides := 7 if near else 4
	var thick: float = [0.021, 0.027, 0.014, 0.017, 0.02][kind]
	var lean := Vector3(r.randf_range(-0.03, 0.03), 0, r.randf_range(-0.03, 0.03))
	var top := Vector3(0, s[0] + s[2] * (0.75 if kind in [2, 3] else 0.1), 0) + lean
	_limb(st, Vector3(0, -0.05, 0), Vector3(0, s[3], 0) + lean * 0.4, thick * 1.25, thick, sides)
	_limb(st, Vector3(0, s[3], 0) + lean * 0.4, top, thick, thick * 0.3, sides)
	if near:
		for i in 9 if kind != 2 else 12:
			var a := i * 2.4 + r.randf() * 0.6
			var y0 := lerpf(s[3], top.y * 0.92, i / 11.0)
			var out: Vector3 = Vector3(cos(a), 0, sin(a)) * s[1] * r.randf_range(0.6, 0.9)
			var from := Vector3(0, y0, 0) + lean * y0
			var to: Vector3 = from + out + Vector3(0, r.randf_range(0.08, 0.24) * (0.3 if kind == 3 else 1.0), 0)
			var mid := from.lerp(to, 0.5) + Vector3(0, 0.03, 0)
			_limb(st, from, mid, thick * 0.45, thick * 0.3, 5)
			_limb(st, mid, to, thick * 0.3, thick * 0.1, 4)
	# leaf cards on a lumpy ball, thinner inside
	var n: int = s[4] if near else s[5]
	var size: float = s[6] * (1.0 if near else 2.0)
	for i in n:
		var u := (i + 0.5) / n
		var y := 1.0 - 2.0 * u
		var a := i * 2.399963
		var d := Vector3(sqrt(1.0 - y * y) * cos(a), y, sqrt(1.0 - y * y) * sin(a))
		if d.y < -0.75:
			d.y = -0.75 + r.randf() * 0.3
		var lump := 0.86 + 0.2 * sin(a * 3.0 + y * 5.0 + kind)
		var depth := lerpf(0.55, 1.0, sqrt(r.randf())) * lump
		var p: Vector3 = c + d * half * depth
		if kind == 3:                                     # pines carry their needles in tiers
			p = c + Vector3(d.x * half.x * (1.15 - 0.55 * u) , d.y * half.y, d.z * half.z * (1.15 - 0.55 * u)) * depth
		var nn := (d + Vector3(0, 0.35, 0)).normalized()
		var face := (d + Vector3(r.randf_range(-0.9, 0.9), r.randf_range(-0.5, 0.8), r.randf_range(-0.9, 0.9))).normalized()
		var rt := face.cross(Vector3.UP).normalized().rotated(face, r.randf_range(-0.5, 0.5)) * size * r.randf_range(0.8, 1.2)
		var up := face.cross(rt.normalized()).normalized() * rt.length() * -1.0
		var shade := clampf(0.42 + 0.58 * depth * (0.62 + 0.38 * d.y), 0.3, 1.05)
		var q := [p - rt - up, p + rt - up, p + rt + up, p - rt + up]
		var t := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for j in [0, 2, 1, 0, 3, 2]:
			st.set_normal(nn)
			st.set_uv(Vector2((float(s[7]) + 0.004 + t[j].x * 0.992) / 4.0, t[j].y))
			st.set_color(Color(shade, clampf((q[j] - Vector3(0, s[3], 0)).length() * 1.6, 0.0, 1.0), 0.0))
			st.add_vertex(q[j])
	st.index()
	return st.commit()


static func _limb(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, sides: int) -> void:
	var d := (b - a).normalized()
	var x := d.cross(Vector3(0.31, 0.2, 0.93)).normalized()
	var z := d.cross(x)
	for i in sides:
		var t0 := TAU * i / sides
		var t1 := TAU * (i + 1) / sides
		var n0 := x * cos(t0) + z * sin(t0)
		var n1 := x * cos(t1) + z * sin(t1)
		var q := [[a + n0 * ra, n0, Vector2(t0, 0)], [a + n1 * ra, n1, Vector2(t1, 0)], [b + n1 * rb, n1, Vector2(t1, (b - a).length() * 12.0)], [b + n0 * rb, n0, Vector2(t0, (b - a).length() * 12.0)]]
		for j in [0, 1, 2, 0, 2, 3]:
			st.set_normal(q[j][1])
			st.set_uv(q[j][2])
			st.set_color(Color(0.95, clampf(q[j][0].y - 0.3, 0, 1) * 0.3, 1.0))
			st.add_vertex(q[j][0])


static func _ball(kind: int) -> ArrayMesh:
	var s: Array = SHAPE[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 3
	var seg := 6
	var p := func(i: int, j: int) -> Vector3:
		var y := cos(PI * i / rows)
		var k := sin(PI * i / rows) * (1.0 + 0.16 * sin(j * 2.1 + i))
		return Vector3(cos(TAU * j / seg + i * 0.5) * k * s[1] * 1.08, s[0] + y * s[2], sin(TAU * j / seg + i * 0.5) * k * s[1] * 1.08)
	for i in rows:
		for j in seg:
			var a: Vector3 = p.call(i, j)
			var b: Vector3 = p.call(i, j + 1)
			var c: Vector3 = p.call(i + 1, j + 1)
			var d: Vector3 = p.call(i + 1, j)
			for q: Vector3 in ([a, b, c, a, c, d] if i > 0 else [a, c, d]):
				st.set_normal((q - Vector3(0, s[0] - 0.15, 0)).normalized())
				st.set_color(Color((q.y - float(s[0])) / float(s[2]) * 0.5 + 0.5, 0, 0))
				st.add_vertex(q)
	st.index()
	return st.commit()
