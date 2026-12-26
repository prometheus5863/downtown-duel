extends RefCounted
## Tree meshes, grown once at start: every tree is 1 unit high and scaled to its measured height.
## Kinds 0-4 as in tools/twin/build_trees.py: broadleaf, mango / litchi, poplar / eucalyptus, chir pine, shrub. 5-7 are other shapes of the
## first two (world.gd _trees picks one per tree): 0 tall like sal, 5 open like shisham, 6 broad like peepal, 1 mango dome, 7 low litchi.

const NEAR := 0
const MID := 1
const FAR := 2
## crown: middle height, half width, half height, first branch, leaf picture, trunk radius, clumps, clump radius
const SHAPE := [[0.63, 0.25, 0.37, 0.30, 0, 0.0125, 15, 0.105], [0.57, 0.38, 0.41, 0.17, 1, 0.019, 14, 0.150], [0.62, 0.13, 0.37, 0.18, 2, 0.012, 0, 0.0],
	[0.70, 0.19, 0.30, 0.42, 3, 0.015, 0, 0.0], [0.48, 0.46, 0.44, 0.06, 0, 0.016, 5, 0.25], [0.60, 0.33, 0.39, 0.20, 0, 0.015, 13, 0.115],
	[0.58, 0.41, 0.40, 0.17, 0, 0.022, 16, 0.135], [0.53, 0.45, 0.44, 0.10, 1, 0.020, 14, 0.170]]
static var meshes := []               ## [kind][level]
static var mats := []


static func setup() -> void:
	if meshes.size() > 0:
		return
	var leaf := ShaderMaterial.new()
	leaf.shader = load("res://shaders/twin/leaves.gdshader")
	leaf.set_shader_parameter("leaves", load("res://assets/generated/leaves.png"))
	leaf.set_shader_parameter("detail", load("res://assets/generated/grain.png"))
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
	if s[6] == 0:
		_spire(st, kind, near, r)
	else:
		_crown(st, s, near, r)
	st.index()
	return st.commit()


## broad crowns: clumps of leaves at the ends of the limbs, bright on top, dark below, sky between them
static func _crown(st: SurfaceTool, s: Array, near: bool, r: RandomNumberGenerator) -> void:
	var n: int = s[6]
	var half := Vector3(s[1], s[2], s[1])
	var mid := Vector3(0, s[0], 0)
	var fork := Vector3(r.randf_range(-0.015, 0.015), s[3], r.randf_range(-0.015, 0.015))
	var thick: float = s[5]
	var sides := 8 if near else 4
	var clumps: Array[Vector4] = []
	for i in n:
		var y := lerpf(-0.62, 1.0, (i + 0.5) / n)
		var a := i * 2.399963 + r.randf_range(-0.35, 0.35)
		var k := sqrt(maxf(1.0 - y * y, 0.0))
		var size: float = s[7] * r.randf_range(0.80, 1.22)
		var out := Vector3(cos(a) * k, y, sin(a) * k) * (half - Vector3(size, size * 0.8, size)) * r.randf_range(0.82, 1.04)
		clumps.append(Vector4(out.x, mid.y + out.y, out.z, size))
	clumps.append(Vector4(0, mid.y, 0, s[7] * 1.1))                      # its heart, so that you don't look through
	_limb(st, Vector3(0, -0.05, 0), Vector3(0, 0.03, 0), thick * 1.75, thick * 1.2, sides)
	_limb(st, Vector3(0, 0.03, 0), fork, thick * 1.2, thick * 0.95, sides)
	var top := Vector3(fork.x, mid.y + half.y * 0.35, fork.z)
	_limb(st, fork, top, thick * 0.9, thick * 0.35, sides - 2 if near else 3)
	for i in n:
		var c := Vector3(clumps[i].x, clumps[i].y, clumps[i].z)
		if not near and i % 3 > 0:
			continue
		var from := fork.lerp(top, clampf((c.y - fork.y) / maxf(top.y - fork.y, 0.01) - 0.45, 0.0, 0.85))
		var knee := from.lerp(c, 0.5) + Vector3(c.x, 0, c.z) * 0.10 + Vector3(0, -0.02, 0)
		_limb(st, from, knee, thick * 0.55, thick * 0.34, 5 if near else 3)
		_limb(st, knee, c, thick * 0.34, thick * 0.10, 4 if near else 3)
	for i in clumps.size():
		var at := Vector3(clumps[i].x, clumps[i].y, clumps[i].z)
		var size := clumps[i].w
		var cards := maxi(roundi((36.0 if near else 6.0) * minf(12.0 / n, 1.6)), 4)
		for j in cards:
			var y := 1.0 - 2.0 * (j + 0.5) / cards
			var a := j * 2.399963 + i
			var d := Vector3(sqrt(1.0 - y * y) * cos(a), y, sqrt(1.0 - y * y) * sin(a))
			var p := at + d * Vector3(size, size * 0.74, size) * (lerpf(0.60, 1.30, r.randf()) if near else lerpf(0.7, 1.1, r.randf()))
			var hid := 0.0                                                        # how deep it sits inside the other clumps
			for q in clumps.size():
				if q != i:
					hid = maxf(hid, 1.0 - p.distance_to(Vector3(clumps[q].x, clumps[q].y, clumps[q].z)) / clumps[q].w)
			if hid > 0.45 and near:
				continue
			var shade := (0.62 + 0.30 * d.y + 0.16 * (p.y - mid.y) / half.y) * (1.0 - 0.75 * hid)
			var round_ := (p - mid + Vector3(0, half.y * 0.4, 0)).normalized()
			_card(st, r, p, d, (d * 0.65 + round_ * 0.75).normalized(), size * (0.56 if near else 1.06), shade, s)


## poplars and pines: one narrow crown, the needles of a pine in tiers
static func _spire(st: SurfaceTool, kind: int, near: bool, r: RandomNumberGenerator) -> void:
	var s: Array = SHAPE[kind]
	var c := Vector3(0, s[0], 0)
	var half := Vector3(s[1], s[2], s[1])
	var sides := 7 if near else 4
	var thick: float = s[5]
	var lean := Vector3(r.randf_range(-0.03, 0.03), 0, r.randf_range(-0.03, 0.03))
	var top := Vector3(0, s[0] + s[2] * 0.75, 0) + lean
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
	var n := 110 if near else 20
	var size := (0.085 if kind == 2 else 0.105) * (1.0 if near else 2.0)
	for i in n:
		var u := (i + 0.5) / n
		var y := 1.0 - 2.0 * u
		var a := i * 2.399963
		var d := Vector3(sqrt(1.0 - y * y) * cos(a), y, sqrt(1.0 - y * y) * sin(a))
		if d.y < -0.75:
			d.y = -0.75 + r.randf() * 0.3
		var depth := lerpf(0.55, 1.0, sqrt(r.randf())) * (0.86 + 0.2 * sin(a * 3.0 + y * 5.0 + kind))
		var p: Vector3 = c + d * half * depth
		if kind == 3:
			p = c + Vector3(d.x * half.x * (1.15 - 0.55 * u), d.y * half.y, d.z * half.z * (1.15 - 0.55 * u)) * depth
		_card(st, r, p, d, (d + Vector3(0, 0.35, 0)).normalized(), size, clampf(0.42 + 0.58 * depth * (0.62 + 0.38 * d.y), 0.3, 1.05), s)


## a square with a cluster of leaves on it. d = which way it looks (roughly), nn = the normal it is lit by
static func _card(st: SurfaceTool, r: RandomNumberGenerator, p: Vector3, d: Vector3, nn: Vector3, size: float, shade: float, s: Array) -> void:
	var face := (d + Vector3(r.randf_range(-0.9, 0.9), r.randf_range(-0.5, 0.8), r.randf_range(-0.9, 0.9))).normalized()
	var rt := face.cross(Vector3.UP).normalized().rotated(face, r.randf_range(-0.5, 0.5)) * size * r.randf_range(0.8, 1.2)
	var up := face.cross(rt.normalized()).normalized() * rt.length() * -1.0
	var q := [p - rt - up, p + rt - up, p + rt + up, p - rt + up]
	var t := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	for j: int in [0, 2, 1, 0, 3, 2]:
		st.set_normal(nn)
		st.set_uv(Vector2((float(s[4]) + 0.004 + t[j].x * 0.992) / 4.0, t[j].y))
		st.set_color(Color(clampf(shade, 0.34, 1.08), clampf((q[j] - Vector3(0, s[3], 0)).length() * 1.6, 0.0, 1.0), 0.0))
		st.add_vertex(q[j])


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
