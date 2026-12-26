extends Node3D
## What grows (or lies) on the ground close to you: grass, weeds, the crop of each field plot, river stones. 32 m squares around the
## camera, filled on worker threads from the ground classes and the plots in geo.gd.

const Geo := preload("res://scripts/twin/geo.gd")
const Tile := preload("res://scripts/twin/tile.gd")
const Jobs := preload("res://scripts/twin/jobs.gd")
const C := 32.0
const LAWN := 30.0                             ## short dense blades between the tufts, this far from you
enum { GRASS, PADDY, GREEN, CANE, STUBBLE, WEED, STONE, PEBBLES }
var reach := 92.0
var world: Node3D                              ## world.gd: the street data, so that nothing grows on a road
var meshes := []
var mat := ShaderMaterial.new()
var lawn := ShaderMaterial.new()
var carpet: Mesh
var dense := true                              ## options.gd: not on the lowest quality
var stone := ShaderMaterial.new()
var gravel := ShaderMaterial.new()
var cells := {}
var busy := {}
var done := []
var lock := Mutex.new()
var jobs := Jobs.new()


func _ready() -> void:
	mat.shader = load("res://shaders/twin/verge.gdshader")
	mat.set_shader_parameter("reach", reach)
	lawn.shader = mat.shader
	lawn.set_shader_parameter("reach", LAWN)
	carpet = _tuft(72, 0.05, 0.15, 0.0075, 0.06, Color(0.20, 0.25, 0.08), Color(0.40, 0.40, 0.17))
	stone.shader = load("res://shaders/twin/stone.gdshader")
	stone.set_shader_parameter("reach", reach)
	stone.set_shader_parameter("detail", load("res://assets/generated/grain.png"))
	gravel.shader = stone.shader
	gravel.set_shader_parameter("reach", LAWN + C * 0.5)
	gravel.set_shader_parameter("detail", load("res://assets/generated/grain.png"))
	meshes = [_tuft(20, 0.10, 0.27, 0.014, 0.10, Color(0.24, 0.30, 0.09), Color(0.42, 0.42, 0.16)), _tuft(26, 0.55, 0.80, 0.013, 0.22, Color(0.38, 0.36, 0.12), Color(0.66, 0.50, 0.17)),
		_tuft(26, 0.20, 0.36, 0.016, 0.10, Color(0.13, 0.27, 0.05), Color(0.24, 0.40, 0.09)), _cane(), _tuft(20, 0.08, 0.16, 0.012, 0.02, Color(0.42, 0.34, 0.18), Color(0.62, 0.53, 0.32)),
		_tuft(14, 0.30, 0.75, 0.020, 0.22, Color(0.20, 0.25, 0.08), Color(0.50, 0.45, 0.22)), _stones(1, 9, 7), _stones(13, 6, 4)]


static func _blade(st: SurfaceTool, o: Vector3, a: float, h: float, wide: float, bend: float, c0: Color, c1: Color) -> void:
	var d := Vector3(cos(a), 0, sin(a))
	var s := Vector3(-d.z, 0, d.x) * wide
	var m := o + Vector3(0, h * 0.55, 0) + d * bend * 0.3
	var t := o + Vector3(0, h, 0) + d * bend
	var cm := c0.lerp(c1, 0.5)
	for q in [[o - s, 0.0, c0], [o + s, 0.0, c0], [m + s * 0.8, 0.55, cm], [o - s, 0.0, c0], [m + s * 0.8, 0.55, cm], [m - s * 0.8, 0.55, cm], [m - s * 0.8, 0.55, cm], [m + s * 0.8, 0.55, cm], [t, 1.0, c1]]:
		st.set_normal(d)
		st.set_uv(Vector2(0, q[1]))
		st.set_color(q[2])
		st.add_vertex(q[0])


static func _tuft(n: int, lo: float, hi: float, wide: float, bend: float, c0: Color, c1: Color) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = n * 7 + int(hi * 100)
	for i in n:
		_blade(st, Vector3(r.randf_range(-0.55, 0.55), 0, r.randf_range(-0.55, 0.55)), r.randf() * TAU, r.randf_range(lo, hi), wide * r.randf_range(0.8, 1.6), bend * r.randf_range(0.4, 1.3), c0, c1.lerp(c0, r.randf() * 0.5))
	return st.commit()


static func _cane() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for i in 9:
		var o := Vector3(r.randf_range(-0.5, 0.5), 0, r.randf_range(-0.22, 0.22))
		var h := r.randf_range(1.5, 2.1)
		_blade(st, o, r.randf() * TAU, h * 1.15, 0.022, 0.1, Color(0.36, 0.30, 0.12), Color(0.30, 0.36, 0.12))
		for k in 5:
			_blade(st, o + Vector3(0, h * (0.35 + 0.15 * k), 0), r.randf() * TAU, r.randf_range(0.5, 0.95), 0.028, r.randf_range(0.35, 0.8), Color(0.17, 0.27, 0.06), Color(0.32, 0.42, 0.13))
	return st.commit()


## one stone a metre long, or a handful of small ones on a square metre
static func _stones(n: int, seg: int, rows: int) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 41 + n
	for i in n:
		var o := Vector3(r.randf_range(-0.55, 0.55), 0.0, r.randf_range(-0.55, 0.55)) if n > 1 else Vector3.ZERO
		var size := (Vector3(1.0, 0.62, r.randf_range(0.65, 0.95)) * (0.030 + 0.085 * pow(r.randf(), 2.0))) if n > 1 else Vector3(0.5, 0.36, 0.41)
		var turn := Basis(Vector3.UP, r.randf() * TAU)
		var w := [r.randf() * TAU, r.randf() * TAU, r.randf() * TAU]
		var p := func(a: int, b: int) -> Vector3:
			var t := PI * a / rows
			var f := TAU * posmod(b, seg) / seg
			var k := 1.0 + (0.13 * sin(2.0 * f + w[0]) + 0.09 * sin(3.0 * f + w[1] + t * 2.0)) * sin(t) + 0.07 * sin(4.0 * t + w[2] + f)
			return o + turn * (Vector3(sin(t) * cos(f), cos(t), sin(t) * sin(f)) * size * k)
		for a in rows:
			for b in seg:
				var q := [p.call(a, b), p.call(a, b + 1), p.call(a + 1, b + 1), p.call(a + 1, b)]
				st.set_smooth_group(0)
				for k: int in ([0, 1, 2, 0, 2, 3] if a > 0 and a < rows - 1 else ([0, 2, 3] if a == 0 else [0, 1, 2])):
					st.add_vertex(q[k])
	st.index()
	st.generate_normals()
	return st.commit()


func _exit_tree() -> void:
	jobs.finish()


func _process(_dt: float) -> void:
	jobs.collect()
	var cam := get_viewport().get_camera_3d()
	if cam == null or Geo.w == 0:
		return
	var p := cam.global_position
	lock.lock()
	var got := done.slice(0, 2)
	done = done.slice(got.size())
	lock.unlock()
	for g in got:
		busy.erase(g[0])
		if cells.has(g[0]):
			continue
		var n := Node3D.new()
		n.position = Vector3(g[0].x * C, 0, g[0].y * C)
		for t in g[1]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = meshes[t]
			mm.instance_count = g[1][t].size() / 16
			mm.buffer = g[1][t]
			var i := MultiMeshInstance3D.new()
			i.multimesh = mm
			i.material_override = mat if t < STONE else (stone if t == STONE else gravel)
			if t == PEBBLES:
				i.visibility_range_end = LAWN + C * 0.75
			i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if t == CANE else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.add_child(i)
			if t == GRASS and dense:
				var low := mm.duplicate()
				low.mesh = carpet
				low.buffer = g[1][t]
				var l := MultiMeshInstance3D.new()
				l.multimesh = low
				l.material_override = lawn
				l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				l.visibility_range_end = LAWN + C * 0.75
				n.add_child(l)
		add_child(n)
		cells[g[0]] = n
	if p.y - Geo.height(p.x, p.z) > reach:
		_drop(p, 0.0)
		return
	var c := Vector2i(floori(p.x / C), floori(p.z / C))
	var r := ceili(reach / C)
	var want := []
	for z in range(-r, r + 1):
		for x in range(-r, r + 1):
			var k := c + Vector2i(x, z)
			var gap := _gap(k, p)
			if gap < reach and not cells.has(k) and not busy.has(k):
				want.append([gap, k])
	want.sort_custom(func(a, b): return a[0] < b[0])
	for w in want.slice(0, maxi(0, 6 - busy.size())):
		busy[w[1]] = true
		jobs.add(_fill.bind(w[1]))
	_drop(p, reach + 12.0)


func _drop(p: Vector3, far: float) -> void:
	for k in cells.keys():
		if _gap(k, p) >= far:
			cells[k].queue_free()
			cells.erase(k)


func _gap(k: Vector2i, p: Vector3) -> float:
	var a := Vector2(k) * C
	return Vector2(maxf(maxf(a.x - p.x, p.x - a.x - C), 0.0), maxf(maxf(a.y - p.z, p.z - a.y - C), 0.0)).length()


## pieces of street near a square: [from, to, half width squared]
func _streets(k: Vector2i) -> Array:
	var out := []
	var box := Rect2(Vector2(k) * C, Vector2(C, C)).grow(8.0)
	var tk := Vector2i(floori(k.x * C / 256.0), floori(k.y * C / 256.0))
	var s: Vector2i = world._span("lines", tk)
	var d: PackedByteArray = world.data.lines
	var at := s.x
	while at < s.y:
		var kind := d.decode_u8(at)
		var hw := d.decode_u16(at + 2) * 0.005 + 0.15
		var cnt := d.decode_u16(at + 6)
		at += 12
		if kind <= 10:
			for i in cnt - 1:
				var a := Vector2(tk) * 256.0 + Vector2(d.decode_s16(at + i * 4), d.decode_s16(at + i * 4 + 2)) * 0.0625
				var b := Vector2(tk) * 256.0 + Vector2(d.decode_s16(at + i * 4 + 4), d.decode_s16(at + i * 4 + 6)) * 0.0625
				if box.intersects(Rect2(a, Vector2.ZERO).expand(b).grow(0.01)):
					out.append([a, b, hw * hw])
		at += cnt * 4
	return out


func _fill(k: Vector2i) -> void:
	var out := {}
	var n := 32
	var streets := _streets(k)
	for j in n:
		for i in n:
			var id := ((k.x * 73856093) ^ (k.y * 19349663) ^ (j * 32 + i) * 83492791) & 0x7fffffff
			var r := Tile.rnd(id)
			var r2 := Tile.rnd(id + 77)
			var lx := i + 0.5 + (r - 0.5) * 0.9
			var lz := j + 0.5 + (r2 - 0.5) * 0.9
			var x := k.x * C + lx
			var z := k.y * C + lz
			var g := Geo.ground(x + (r2 - 0.5) * 3.0, z + (r - 0.5) * 3.0)
			var real := Geo.ground(x, z)
			var r3 := Tile.rnd(id + 991)
			var kind := -1
			var turn := r * TAU
			var size := 0.8 + 0.5 * r2
			var tone := Color(0.85 + 0.3 * r2, 0.9 + 0.2 * r, 0.85 + 0.2 * r3)
			if real == 9 or real == Geo.CLASS.WATER or real == Geo.CLASS.PAVED:
				continue
			var on_street := false
			for q: Array in streets:
				if Geometry2D.get_closest_point_to_segment(Vector2(x, z), q[0], q[1]).distance_squared_to(Vector2(x, z)) < q[2]:
					on_street = true
					break
			if on_street:
				continue
			match g:
				Geo.CLASS.GRASS:
					kind = GRASS if r3 < 0.85 else (WEED if r3 > 0.985 else -1)
				Geo.CLASS.YARD:
					kind = GRASS if r3 < 0.16 else (WEED if r3 > 0.992 else -1)
				Geo.CLASS.ORCHARD, Geo.CLASS.SCRUB:
					kind = GRASS if r3 < 0.6 else (WEED if r3 > 0.93 else -1)
				Geo.CLASS.FOREST:
					kind = GRASS if r3 < 0.30 else (WEED if r3 > 0.80 else -1)
				Geo.CLASS.GRAVEL:
					kind = STONE if r3 < 0.42 else (WEED if r3 > 0.988 else (PEBBLES if dense and r3 < 0.86 else -1))
				Geo.CLASS.CROP:
					var p := Geo.parcel(x, z)
					if p[0] < 0.6:
						kind = GRASS if r3 < 0.8 else WEED
					else:
						kind = [-1, PADDY, GREEN, CANE, STUBBLE][p[1]]
						turn = -p[3] + (PI if r > 0.5 else 0.0) if kind == CANE else turn
						size = 0.9 + 0.25 * r2
						var t: float = (p[2] >> 16 & 255) / 255.0
						tone *= 0.85 + 0.3 * t
						if kind == GREEN and p[2] >> 8 & 3 == 0:
							tone = Color(tone.r * 2.6, tone.g * 1.5, tone.b * 1.3)          # mustard coming into flower
			if kind < 0:
				continue
			var y := Geo.height(x, z)
			var sx := size
			var sy := size * (0.85 + 0.35 * r3)
			if kind == STONE:
				sx = 0.14 + 0.55 * r * r * r2 if r3 > 0.008 else 0.7 + 0.8 * r2      # now and then a boulder the monsoon brought down
				sy = sx * (0.75 + 0.4 * r2)
			var c := cos(turn) * sx
			var s := sin(turn) * sx
			if not out.has(kind):
				out[kind] = PackedFloat32Array()
			out[kind].append_array([c, 0.0, s, lx, 0.0, sy, 0.0, y - 0.02, -s, 0.0, c, lz, tone.r, tone.g, tone.b, 1.0])
	lock.lock()
	done.append([k, out])
	lock.unlock()
