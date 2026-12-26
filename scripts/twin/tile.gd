extends RefCounted
## Builds the meshes of one 256 m tile from the packed data, on a worker thread (no scene tree access here).
## Level 0 = close (roof edges, water tanks, balconies, stairs, collision), 1 = plain blocks with the facade shader, 2 = far blocks.

const Geo := preload("res://scripts/twin/geo.gd")
const Facade := preload("res://scripts/twin/facade.gd")
const T := 256.0
## paint of house walls seen around Haldwani: whites, creams, yellows, pinks, greens, blues
const PAINT := [Color(0.80, 0.77, 0.70), Color(0.78, 0.70, 0.52), Color(0.76, 0.60, 0.36), Color(0.72, 0.50, 0.42), Color(0.55, 0.66, 0.55), Color(0.50, 0.62, 0.70),
	Color(0.74, 0.56, 0.56), Color(0.62, 0.60, 0.55), Color(0.80, 0.78, 0.76), Color(0.70, 0.62, 0.68), Color(0.82, 0.68, 0.44), Color(0.58, 0.56, 0.52)]
enum KIND { HOUSE, SHOP, BRICK, SHED, HALL }

var v := PackedVector3Array()
var n := PackedVector3Array()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var col := PackedColorArray()
var sd := PackedFloat32Array()
var rv := PackedVector3Array()               ## roofs and concrete details
var rn := PackedVector3Array()
var rc := PackedColorArray()
var sv := PackedVector3Array()               ## painted shop boards (assets/generated/shop_signs.png, 4 x 12)
var sn := PackedVector3Array()
var su := PackedVector2Array()
var real: Array = []                         ## real names of this tile (geo.gd signs): no invented board there
var plots := Vector2i.ZERO                    ## span in walls.bin
var plot_data: PackedByteArray
var hedges := PackedFloat32Array()
var solid := PackedVector3Array()             ## faces you bump into
static var now := 255                          ## years since 1834 shown on the map (buildings younger than that are left out)
var ox := 0.0
var oz := 0.0


static func rnd(i: int) -> float:
	var x := (i * 1103515245 + 12345) & 0x7fffffff
	x = ((x >> 13) ^ x) * 1274126177 & 0x7fffffff
	return float((x >> 7) & 0xffff) / 65535.0


## data: packed records of the tile. Returns {walls, roofs, faces, tanks, list}
func buildings(data: PackedByteArray, from: int, to: int, tx: int, tz: int, level: int) -> Dictionary:
	ox = tx * T
	oz = tz * T
	var tanks: Array[Transform3D] = []
	var faces := solid
	var list := []
	var at := from
	while at < to:
		var kind := data.decode_u8(at)
		var floors := data.decode_u8(at + 1) & 15
		var room := (data.decode_u8(at + 1) >> 4) * 0.2       # free space in front of the street side
		var corners := data.decode_u8(at + 2)
		if data.decode_u8(at + 3) > now:
			at += 12 + corners * 4
			continue
		var named := data.decode_u16(at + 4)
		var id := data.decode_u32(at + 8)
		var fronts := data.decode_u16(at + 6)             # sides that look at a street
		at += 12
		var ring := PackedVector2Array()
		for i in corners:
			ring.append(Vector2(data.decode_s16(at) * 0.0625, data.decode_s16(at + 2) * 0.0625))
			at += 4
		var s := rnd(id * 7 + 3)
		var low := 1e9
		var high := -1e9
		var mid := Vector2.ZERO
		for p in ring:
			var y := Geo.height(ox + p.x, oz + p.y)
			low = minf(low, y)
			high = maxf(high, y)
			mid += p / corners
		var base := high + (0.35 if kind != KIND.SHED else 0.1)
		var tall := floors * 3.1 + (0.9 if kind != KIND.SHED else 1.2) if level < 2 else floors * 3.1 + 0.5
		var paint: Color = PAINT[int(rnd(id * 13 + 1) * PAINT.size()) % PAINT.size()].lerp(Color(0.72, 0.70, 0.66), rnd(id * 5) * 0.3)
		var rcol := Geo.roof(id)
		if kind == KIND.SHED:
			paint = rcol.lerp([Color(0.45, 0.50, 0.54), Color(0.30, 0.42, 0.56), Color(0.55, 0.54, 0.50)][id % 3], 0.35) * 1.15
		paint = Color(paint.r * 0.78, paint.g * 0.76, paint.b * 0.72, kind * 0.2)
		var roof_y := base + tall
		if named > 0:
			list.append([named, ox + mid.x, oz + mid.y, roof_y])
		# walls: one quad per side, from below the ground to the parapet
		for i in corners:
			var a := ring[i]
			var b := ring[(i + 1) % corners]
			var l := a.distance_to(b)
			if l < 0.05:
				continue
			var nn := Vector3(b.y - a.y, 0, a.x - b.x) / -l
			_wall(Vector3(a.x, base, a.y), Vector3(b.x, base, b.y), low - base - 0.6, tall, l, nn, paint if kind != KIND.SHOP or i == 0 or (i < 16 and fronts >> i & 1) else Color(paint.r, paint.g, paint.b, 0.0), Facade.seed_of(id) + (65536 if i == 0 else 0))
			if level == 0:
				faces.append_array([Vector3(a.x, low - 1, a.y), Vector3(b.x, roof_y, b.y), Vector3(b.x, low - 1, b.y), Vector3(a.x, low - 1, a.y), Vector3(a.x, roof_y, a.y), Vector3(b.x, roof_y, b.y)])
		var tri := Geometry2D.triangulate_polygon(ring)
		var deck := roof_y if level == 2 or kind == KIND.SHED else roof_y - 0.9
		if kind == KIND.SHED:
			rcol.a = 0.0                                   # corrugated sheet
		for i in range(0, tri.size(), 3):
			var a := ring[tri[i]]
			var b := ring[tri[i + 1]]
			var c := ring[tri[i + 2]]
			if (b - a).cross(c - a) < 0.0:
				var q := b
				b = c
				c = q
			_tri(Vector3(a.x, deck, a.y), Vector3(b.x, deck, b.y), Vector3(c.x, deck, c.y), Vector3.UP, rcol)
			if level == 0:
				faces.append_array([Vector3(a.x, deck, a.y), Vector3(b.x, deck, b.y), Vector3(c.x, deck, c.y)])
		if level == 2 or kind == KIND.SHED:
			continue
		_parapet(ring, deck, roof_y, paint)
		var area := absf(_area(ring))
		if level == 0:
			_details(ring, id, kind, floors, base, deck, paint, area, fronts, room)
		# black or white water tanks and the stair head: every flat roof here has them
		if area > 28.0 and kind != KIND.BRICK:
			for k in 1 + int(area > 110.0) + int(rnd(id * 19) > 0.6):
				var p := mid.lerp(ring[(id + k * 2) % corners], 0.5 + 0.12 * k)
				if Geometry2D.is_point_in_polygon(p, ring):
					tanks.append(Transform3D(Basis().rotated(Vector3.UP, s * 6.0).scaled(Vector3.ONE * (0.85 + 0.4 * rnd(id * 23 + k))), Vector3(p.x, deck + (1.0 if rnd(id + k) > 0.5 else 0.0), p.y)))
	if level < 2:
		_plots(faces, level)
	return {"walls": _mesh_walls(), "roofs": _mesh_roofs(), "signs": _mesh_signs(), "faces": faces, "tanks": tanks, "named": list, "hedges": hedges}


## boundary walls of house plots, with a gate towards the street
func _plots(faces: PackedVector3Array, level: int) -> void:
	var at := plots.x
	while at < plots.y:
		var cnt := plot_data.decode_u8(at)
		var style := plot_data.decode_u8(at + 1)
		var high := plot_data.decode_u8(at + 2) * 0.1
		var id := plot_data.decode_u8(at + 3) + cnt * 256
		var gate_at := plot_data.decode_u8(at + 4)
		var sides := cnt - plot_data.decode_u8(at + 5)      # a run that ends at the house has no closing side
		at += 6
		var q := PackedVector2Array()
		for i in cnt:
			q.append(Vector2(plot_data.decode_s16(at) * 0.0625, plot_data.decode_s16(at + 2) * 0.0625))
			at += 4
		var c: Color = PAINT[int(rnd(id * 13 + 1) * PAINT.size()) % PAINT.size()]
		c = Color(c.r * 0.68, c.g * 0.66, c.b * 0.62, 0.4 if style == 1 else 1.0)
		for i in sides:
			var a := q[i]
			var b := q[(i + 1) % cnt]
			var l := a.distance_to(b)
			if l < 0.3:
				continue
			var d := (b - a) / l
			if i != gate_at:
				_run(a, b, high, c, style, faces, level)
				continue
			var gate := 2.6 if l > 5.0 else 1.3
			var g0 := a + d * (l - gate) * 0.5
			var g1 := g0 + d * gate
			_run(a, g0, high, c, style, faces, level)
			_run(g1, b, high, c, style, faces, level)
			if level == 0:
				var rt := Vector3(d.x, 0, d.y)
				var fw := Vector3(-d.y, 0, d.x)
				for g in [g0, g1]:
					box(Vector3(g.x, Geo.height(ox + g.x, oz + g.y) - 0.3, g.y), rt * 0.2, fw * 0.2, high + 0.65, Color(c.r, c.g, c.b))
				# steel gate, sometimes left open
				var steel: Color = [Color(0.06, 0.08, 0.10), Color(0.10, 0.20, 0.14), Color(0.22, 0.09, 0.07), Color(0.30, 0.30, 0.31)][id % 4]
				var open := rnd(id * 3) < 0.3
				for side: float in [-1.0, 1.0]:
					var hinge := g0 if side < 0 else g1
					var dir := (rt * -side) if not open else fw * -1.0
					var o := Vector3(hinge.x, Geo.height(ox + hinge.x, oz + hinge.y) + 0.12, hinge.y) + rt * -side * 0.2
					var leaf := gate * 0.5 - 0.22
					var thick := fw * 0.02 if not open else rt * 0.02
					box(o + dir * leaf * 0.5, dir * leaf * 0.5, thick, high * 0.45, steel)
					var bars := int(leaf / 0.14)
					for k in bars + 1:
						box(o + dir * leaf * (float(k) / maxi(bars, 1)) + Vector3(0, high * 0.45, 0), dir * 0.012, thick * 0.6, high * 0.5, steel)
					box(o + dir * leaf * 0.5 + Vector3(0, high * 0.95, 0), dir * leaf * 0.5, thick, 0.05, steel)


func _run(a: Vector2, b: Vector2, high: float, c: Color, style: int, faces: PackedVector3Array, level: int) -> void:
	var l := a.distance_to(b)
	if l < 0.2:
		return
	var d := (b - a) / l
	var ya := Geo.height(ox + a.x, oz + a.y)
	var yb := Geo.height(ox + b.x, oz + b.y)
	if style == 2:
		var n_ := maxi(int(l / 0.8), 1)
		for i in n_:
			var p := a.lerp(b, (i + 0.5) / n_)
			var r := rnd(int(p.x * 91.0) + int(p.y * 57.0))
			hedges.append_array([1.1, 0.0, 0.5, p.x, 0.0, 1.3 + 0.4 * r, 0.0, lerpf(ya, yb, (i + 0.5) / n_), -0.5, 0.0, 1.1, p.y, 0.9 + 0.2 * r, 1.0, 0.9, 1.0])
	else:
		var s := Vector2(-d.y, d.x) * 0.06
		var nn := Vector3(-d.y, 0, d.x)
		for side: float in [1.0, -1.0]:                    # outer and inner face, following the slope
			var p := a + s if side > 0 else b - s
			var q := b + s if side > 0 else a - s
			var yp := ya if side > 0 else yb
			var yq := yb if side > 0 else ya
			var a0 := Vector3(p.x, yp - 0.4, p.y)
			var b0 := Vector3(q.x, yq - 0.4, q.y)
			var a1 := Vector3(p.x, yp + high, p.y)
			var b1 := Vector3(q.x, yq + high, q.y)
			v.append_array([a0, b1, b0, a0, a1, b1])
			uv.append_array([Vector2(0, -0.4), Vector2(l, high), Vector2(l, -0.4), Vector2(0, -0.4), Vector2(0, high), Vector2(l, high)])
			for i in 6:
				n.append(nn * side)
				uv2.append(Vector2(l, high))
				col.append(c)
				sd.append(-1.0)
		var e := s * 1.7
		_quad(Vector3(a.x - e.x, ya + high, a.y - e.y), Vector3(a.x + e.x, ya + high, a.y + e.y), Vector3(b.x + e.x, yb + high, b.y + e.y), Vector3(b.x - e.x, yb + high, b.y - e.y), Color(0.44, 0.42, 0.38))
	if level == 0:
		faces.append_array([Vector3(a.x, ya - 1, a.y), Vector3(b.x, yb + high, b.y), Vector3(b.x, yb - 1, b.y), Vector3(a.x, ya - 1, a.y), Vector3(a.x, ya + high, a.y), Vector3(b.x, yb + high, b.y)])


## a board with one of the painted signs, hanging at o (its foot), facing out
func _board(o: Vector3, rt: Vector3, out: Vector3, half: float, high: float, pic: int) -> void:
	var u := Vector3(0, high, 0)
	var p := [o - rt * half, o + rt * half, o + rt * half + u, o - rt * half + u]
	var x := (pic % 4) / 4.0
	var y := (pic / 4 % 12) / 12.0
	var t := [Vector2(x + 0.002, y + 1.0 / 12.0 - 0.002), Vector2(x + 0.248, y + 1.0 / 12.0 - 0.002), Vector2(x + 0.248, y + 0.002), Vector2(x + 0.002, y + 0.002)]
	var flip := rt.cross(Vector3.UP).dot(out) < 0.0                  # left and right as the reader sees them
	for i in ([0, 2, 1, 0, 3, 2] if not flip else [0, 1, 2, 0, 2, 3]):
		sv.append(p[i])
		sn.append(out)
		su.append(t[i] if not flip else t[[1, 0, 3, 2][i]])


func _mesh_signs() -> ArrayMesh:
	if sv.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = sv
	arr[Mesh.ARRAY_NORMAL] = sn
	arr[Mesh.ARRAY_TEX_UV] = su
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _area(r: PackedVector2Array) -> float:
	var a := 0.0
	for i in r.size():
		a += r[i].cross(r[(i + 1) % r.size()])
	return a * 0.5


func _wall(a: Vector3, b: Vector3, dn: float, up: float, l: float, nn: Vector3, c: Color, s: float) -> void:
	var a0 := a + Vector3(0, dn, 0)
	var b0 := b + Vector3(0, dn, 0)
	var a1 := a + Vector3(0, up, 0)
	var b1 := b + Vector3(0, up, 0)
	v.append_array([a0, b1, b0, a0, a1, b1])
	uv.append_array([Vector2(0, dn), Vector2(l, up), Vector2(l, dn), Vector2(0, dn), Vector2(0, up), Vector2(l, up)])
	for i in 6:
		n.append(nn)
		uv2.append(Vector2(l, up))
		col.append(c)
		sd.append(s)


func _tri(a: Vector3, b: Vector3, c: Vector3, nn: Vector3, co: Color) -> void:
	rv.append_array([a, b, c])
	for i in 3:
		rn.append(nn)
		rc.append(co)


func _quad(a: Vector3, b: Vector3, c: Vector3, e: Vector3, co: Color) -> void:
	var nn := (c - a).cross(b - a).normalized()
	_tri(a, b, c, nn, co)
	_tri(a, c, e, nn, co)


## a box with its own directions: middle of the foot, half sizes
func box(o: Vector3, rt: Vector3, fw: Vector3, up: float, co: Color, under := false) -> void:
	var u := Vector3(0, up, 0)
	var p := [o - rt - fw, o + rt - fw, o + rt + fw, o - rt + fw]
	for i in 4:
		var a: Vector3 = p[i]
		var b: Vector3 = p[(i + 1) % 4]
		_quad(b, b + u, a + u, a, co)
	_quad(p[0] + u, p[1] + u, p[2] + u, p[3] + u, co)
	if under:
		_quad(p[0], p[3], p[2], p[1], co * 0.8)


func _parapet(ring: PackedVector2Array, deck: float, top: float, paint: Color) -> void:
	var c := Color(paint.r, paint.g, paint.b).lerp(Color(0.5, 0.48, 0.45), 0.35)
	var m := ring.size()
	var q := PackedVector2Array()
	for i in m:                                    # the inner edge: each corner moved in along its bisector
		var d0 := (ring[i] - ring[i - 1]).normalized()
		var d1 := (ring[(i + 1) % m] - ring[i]).normalized()
		var n0 := Vector2(d0.y, -d0.x)
		var n1 := Vector2(d1.y, -d1.x)
		var bi := (n0 + n1).normalized()
		q.append(ring[i] + bi * 0.13 / maxf(bi.dot(n1), 0.35))
	for i in m:
		var a := ring[i]
		var b := ring[(i + 1) % m]
		var a2 := q[i]
		var b2 := q[(i + 1) % m]
		_quad(Vector3(a.x, top, a.y), Vector3(a2.x, top, a2.y), Vector3(b2.x, top, b2.y), Vector3(b.x, top, b.y), c)
		_quad(Vector3(a2.x, top, a2.y), Vector3(a2.x, deck, a2.y), Vector3(b2.x, deck, b2.y), Vector3(b2.x, top, b2.y), c * 0.9)


## A concrete slab sticking out of a wall; the camera and the hero can't pass through it. o = middle of its lower inner edge.
func _slab(o: Vector3, rt: Vector3, out: Vector3, half: float, deep: float, thick: float, c: Color) -> void:
	box(o + out * deep * 0.5, rt * half, out * deep * 0.5, thick, c, true)
	for y: float in [0.0, thick]:
		var u := Vector3(0, y, 0)
		solid.append_array([o - rt * half + u, o + rt * half + u, o + rt * half + out * deep + u, o - rt * half + u, o + rt * half + out * deep + u, o - rt * half + out * deep + u])


## [depth, half width] of the balconies on the street side; no depth = none
static func balcony(id: int, kind: int, floors: int, l: float, room: float) -> Vector2:
	var wide := l * (0.5 if rnd(id * 37) > 0.4 else 0.28)
	if l > 4.5 and floors >= 2 and kind != KIND.BRICK and rnd(id * 29) > 0.25 and room > 1.2:
		return Vector2(minf(0.9 + rnd(id * 31) * 0.4, room - 0.5), wide)
	return Vector2(0.0, wide)


func _details(ring: PackedVector2Array, id: int, kind: int, floors: int, base: float, deck: float, paint: Color, area: float, fronts: int, room: float) -> void:
	var m := ring.size()
	var side := 0                                  # the street side: the packer puts it first
	var a := ring[side]
	var b := ring[(side + 1) % m]
	var l := a.distance_to(b)
	var rt := Vector3(b.x - a.x, 0, b.y - a.y) / maxf(l, 0.1)
	var out := Vector3(b.y - a.y, 0, a.x - b.x) / -maxf(l, 0.1)
	var conc := Color(0.60, 0.58, 0.54)
	var body := Color(paint.r, paint.g, paint.b)
	var mid := Vector3((a.x + b.x) * 0.5, base, (a.y + b.y) * 0.5)
	# step at the door, slabs of the balconies with railings
	var foot := mid
	for q in Facade.side(l, floors * 3.1 + 0.9, Facade.seed_of(id), kind == KIND.SHOP, true, 0):
		if q[4] == Facade.DOOR:
			foot = Vector3(a.x, base, a.y) + rt * (float(q[0]) + float(q[1])) * 0.5
	var tread := clampf(room * 0.45, 0.25, 0.45)
	box(foot + out * tread + Vector3(0, -0.5, 0), rt * minf(l * 0.3, 1.2), out * tread, 0.42, conc)
	var air := balcony(id, kind, floors, l, room)     # balconies, where there is air for them
	var deep := air.x
	var wide := air.y
	if deep > 0.0:
		for f in range(1, floors):
			_slab(mid + Vector3(0, f * 3.1 - 0.16, 0), rt, out, wide, deep, 0.16, conc)
			var up := Vector3(0, 0.95, 0)              # its railing stops people and the camera
			var c := [mid - rt * wide, mid - rt * wide + out * deep, mid + rt * wide + out * deep, mid + rt * wide]
			for i in 3:
				var p0: Vector3 = c[i] + Vector3(0, f * 3.1, 0)
				var p1: Vector3 = c[i + 1] + Vector3(0, f * 3.1, 0)
				solid.append_array([p0, p1, p1 + up, p0, p1 + up, p0 + up])
			var o2 := mid + out * (deep - 0.04) + Vector3(0, f * 3.1, 0)
			if rnd(id * 41) > 0.5:
				box(o2, rt * wide, out * 0.05, 0.9, body)
			else:
				var bars := int(wide * 2.0 / 0.35)
				for i in bars + 1:
					box(o2 + rt * (wide * (2.0 * i / maxi(bars, 1) - 1.0)), rt * 0.015, out * 0.015, 0.9, Color(0.16, 0.16, 0.17))
				box(o2 + Vector3(0, 0.9, 0), rt * wide, out * 0.03, 0.05, Color(0.16, 0.16, 0.17), true)
	# shade over the shops, sign board above the shutters
	if kind == KIND.SHOP:
		for j in mini(m, 16):
			if fronts >> j & 1:
				_shops(ring[j], ring[(j + 1) % m], base, id + j * 101, conc, deep if j == 0 else 0.0, wide)
	# stair head on the roof, columns waiting for the next storey
	_roof_top(ring, id, kind, base, deck, paint, area, mid, rt, out)


## shade and boards over the shutters; where there is a balcony, the boards hang on its front
func _shops(a: Vector2, b: Vector2, base: float, id: int, conc: Color, deep: float, wide: float) -> void:
	var l := a.distance_to(b)
	if l < 2.5:
		return
	var rt := Vector3(b.x - a.x, 0, b.y - a.y) / l
	var out := Vector3(b.y - a.y, 0, a.x - b.x) / -l
	var mid := Vector3((a.x + b.x) * 0.5, base, (a.y + b.y) * 0.5)
	_slab(mid + Vector3(0, 2.72, 0), rt, out, l * 0.5, 1.0, 0.1, conc)
	var bays := maxi(int(l / 3.0), 1)
	for i in bays:
		if rnd(id * 43 + i) < 0.80:
			var x := l * (i + 0.5) / bays
			var o := Vector3(a.x, base + 2.84, a.y) + rt * x + out * (deep + 0.08 if deep > 0.0 and absf(x - l * 0.5) < wide else 1.0)
			var taken := false
			for q in real:
				taken = taken or (absf(q[0] - ox - o.x) < 2.6 and absf(q[1] - oz - o.z) < 2.6)
			if not taken:
				var half := minf(l / bays * 0.47, 2.2)
				box(o - out * 0.04, rt * half, out * 0.03, 0.8, Color(0.22, 0.22, 0.23))
				_board(o, rt, out, half, 0.8, int(rnd(id * 47 + i) * 47.99))


func _roof_top(ring: PackedVector2Array, id: int, _kind: int, _base: float, deck: float, paint: Color, area: float, mid: Vector3, rt: Vector3, out: Vector3) -> void:
	var m := ring.size()
	var conc := Color(0.60, 0.58, 0.54)
	var body := Color(paint.r, paint.g, paint.b)
	if area > 45.0:
		var c := Vector3.ZERO
		for p in ring:
			c += Vector3(p.x, 0, p.y) / m
		var q := c.lerp(Vector3(ring[2 % m].x, 0, ring[2 % m].y), 0.45)
		if Geometry2D.is_point_in_polygon(Vector2(q.x, q.z), ring):
			q.y = deck
			box(q, rt * 1.3, out * 1.5, 2.3, body)
			box(q + Vector3(0, 2.3, 0), rt * 1.5, out * 1.75, 0.12, conc, true)
	if rnd(id * 59) > 0.55:
		for p in ring:
			var q := Vector3(p.x, deck, p.y).lerp(Vector3(mid.x, deck, mid.z), 0.04)
			for k in 4:
				box(q + Vector3(0.08 * (k % 2), 0.6, 0.08 * (k / 2)), rt * 0.008, out * 0.008, 1.0 + 0.5 * rnd(id + k), Color(0.30, 0.17, 0.11))


func _mesh_walls() -> ArrayMesh:
	if v.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_CUSTOM0] = sd
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


func _mesh_roofs() -> ArrayMesh:
	if rv.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = rv
	arr[Mesh.ARRAY_NORMAL] = rn
	arr[Mesh.ARRAY_COLOR] = rc
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## roads, rails, canals of the tile as ribbons; dividers; electric poles, their cables and street lamps.
## town = built-up: lamps on the poles. Returns {roads, poles, wires, arms (lamps on poles), masts (on dividers), heads, bushes, kerbs, stops}
func lines(data: PackedByteArray, from: int, to: int, tx: int, tz: int, level: int, town := false) -> Dictionary:
	ox = tx * T
	oz = tz * T
	var got := {"poles": [] as Array[Transform3D], "arms": [] as Array[Transform3D], "masts": [] as Array[Transform3D], "heads": PackedVector3Array(), "bushes": PackedFloat32Array(), "kerbs": PackedVector3Array(), "stops": PackedVector3Array()}
	var wv := PackedVector3Array()
	var wn := PackedVector3Array()
	var wu := PackedVector2Array()
	var pv := PackedVector3Array()
	var pn := PackedVector3Array()
	var pu := PackedVector2Array()
	var pu2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var recs := []
	var meet := {}                                     # point -> [[arms, half width, line], ...]
	var at := from
	while at < to:
		var kind := data.decode_u8(at)
		var flags := data.decode_u8(at + 1)
		var wide := data.decode_u16(at + 2) * 0.01
		if kind == 13 or kind == 14:
			wide = 2.6 if kind == 13 else 1.3
		var cnt := data.decode_u16(at + 6)
		var s := data.decode_float(at + 8)
		at += 12
		if kind == 12 or kind > 14 or (level > 0 and kind >= 7 and kind != 10 and kind != 9) or (level > 1 and kind == 9):
			at += cnt * 4
			continue
		var pts := PackedVector2Array()
		for i in cnt:
			var x := data.decode_s16(at)
			var z := data.decode_s16(at + 2)
			pts.append(Vector2(x * 0.0625, z * 0.0625))
			at += 4
			if kind <= 6 and level < 2:
				var q := Vector2i(x, z)
				if not meet.has(q):
					meet[q] = []
				meet[q].append([1 if i == 0 or i == cnt - 1 else 2, wide * 0.5, recs.size()])
		recs.append([kind, flags, wide * 0.5, s, pts])
	for r in recs.size():
		var kind: int = recs[r][0]
		var flags: int = recs[r][1]
		var hw: float = recs[r][2]
		var s: float = recs[r][3]
		var pts: PackedVector2Array = recs[r][4]
		# distances along the line where the ribbon gets a rib: corners, every few metres, and where the paint stops at a junction
		var ds := PackedFloat32Array([0.0])
		var cum := PackedFloat32Array([0.0])
		var every := 8.0 if level == 0 else 24.0
		for i in pts.size() - 1:
			var l := pts[i].distance_to(pts[i + 1])
			var k := maxi(int(ceil(l / every)), 1)
			for j in k:
				ds.append(cum[i] + l * (j + 1) / k)
			cum.append(cum[i] + l)
		var total := cum[-1]
		var cuts := []
		if kind <= 3 and level < 2:
			for i in pts.size():
				var arms := 0
				var wide := 0.0
				for m: Array in meet.get(Vector2i(roundi(pts[i].x * 16.0), roundi(pts[i].y * 16.0)), []):
					arms += m[0]
					if m[2] != r:
						wide = maxf(wide, m[1])
				if arms > 2:
					cuts.append(Vector2(cum[i], wide + 1.0))
					for d: float in [-wide - 1.4, -wide - 1.0, wide + 1.0, wide + 1.4]:
						if cum[i] + d > 0.0 and cum[i] + d < total:
							ds.append(cum[i] + d)
			ds.sort()
		var fine := PackedVector2Array()
		var fd := PackedFloat32Array()
		var seg := 0
		for d in ds:
			if not fd.is_empty() and d - fd[-1] < 0.05:
				continue
			while seg < pts.size() - 2 and cum[seg + 1] < d:
				seg += 1
			fd.append(d)
			fine.append(pts[seg].lerp(pts[seg + 1], clampf((d - cum[seg]) / maxf(cum[seg + 1] - cum[seg], 0.001), 0.0, 1.0)))
		if fine.size() < 2:
			continue
		var sides := PackedVector2Array()                  # to the right of the line at every rib
		for i in fine.size():
			var a := maxi(i - 1, 0)
			var b := mini(i + 1, fine.size() - 1)
			while a > 0 and fd[i] - fd[a] < 1.0:
				a -= 1
			while b < fine.size() - 1 and fd[b] - fd[i] < 1.0:
				b += 1
			var t := (fine[b] - fine[a]).normalized()
			sides.append(Vector2(-t.y, t.x))
		if kind == 9:
			_divider(fine, sides, fd, hw, level, pv, pn, pu, pu2, idx, got)
			continue
		var lift := 0.13 - 0.008 * kind if kind < 10 else (0.22 if kind == 10 else 0.16)
		var bridge := flags & 2
		var ya := Geo.height(ox + fine[0].x, oz + fine[0].y)
		var yb := Geo.height(ox + fine[-1].x, oz + fine[-1].y)
		var code := float(kind + (flags & 1) * 32 + (flags >> 2 & 1) * 64)
		var first := pv.size()
		for i in fine.size():
			var bare := 0.0
			for c: Vector2 in cuts:
				if absf(fd[i] - c.x) < c.y + 0.05:
					bare = 0.4
			for k: float in [-1.0, 1.0]:
				var q := fine[i] + sides[i] * (hw + 0.45) * k
				var y := lerpf(ya, yb, fd[i] / maxf(total, 0.1)) + 0.4 if bridge else Geo.height(ox + q.x, oz + q.y)
				pv.append(Vector3(q.x, y + lift, q.y))
				pn.append(Vector3.UP)
				pu.append(Vector2((hw + 0.45) * k, s + fd[i]))
				pu2.append(Vector2(hw, code + bare))
			if i > 0:
				var b := first + i * 2
				idx.append_array([b - 2, b, b - 1, b - 1, b, b + 1])
		if kind == 10 and level == 0:
			for k: float in [-0.838, 0.838]:                  # rails of the broad gauge line
				first = pv.size()
				for i in fine.size():
					var side := sides[i]
					var q := fine[i] + side * k
					var y := Geo.height(ox + q.x, oz + q.y) + lift
					for e: Array in [[-0.05, 0.0], [-0.036, 0.15], [0.036, 0.15], [0.05, 0.0]]:
						pv.append(Vector3(q.x + side.x * e[0], y + e[1], q.y + side.y * e[0]))
						pn.append(Vector3(side.x * signf(e[0]), 0.6, side.y * signf(e[0])).normalized())
						pu.append(Vector2.ZERO)
						pu2.append(Vector2(9.0, 11.0))
					if i > 0:
						for j in 3:
							var b := first + i * 4 + j
							idx.append_array([b - 4, b, b - 3, b - 3, b, b + 1])
		if kind <= 5 and total > 12.0:
			_cables(fine, hw, s, -1.0 if flags & 4 else 1.0, town, level, got, wv, wn, wu)
	if wv.size() > 0:
		var w := []
		w.resize(Mesh.ARRAY_MAX)
		w[Mesh.ARRAY_VERTEX] = wv
		w[Mesh.ARRAY_NORMAL] = wn
		w[Mesh.ARRAY_TEX_UV] = wu
		var wm := ArrayMesh.new()
		wm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, w)
		got["wires"] = wm
	if pv.is_empty():
		return got
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pv
	arr[Mesh.ARRAY_NORMAL] = pn
	arr[Mesh.ARRAY_TEX_UV] = pu
	arr[Mesh.ARRAY_TEX_UV2] = pu2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	got["roads"] = m
	return got


## the raised strip between the two carriageways of a main road: painted kerb, plants, lamp posts with two arms
func _divider(p: PackedVector2Array, sides: PackedVector2Array, fd: PackedFloat32Array, hw: float, level: int, pv: PackedVector3Array, pn: PackedVector3Array, pu: PackedVector2Array, pu2: PackedVector2Array, idx: PackedInt32Array, got: Dictionary) -> void:
	const HIGH := 0.26
	var kind := Vector2(hw, 9.0)
	var l: Array[Vector3] = []
	var r: Array[Vector3] = []
	for i in p.size():
		var s := Vector3(sides[i].x, 0, sides[i].y)
		var a := p[i] - sides[i] * hw
		var b := p[i] + sides[i] * hw
		var y := maxf(Geo.height(ox + a.x, oz + a.y), Geo.height(ox + b.x, oz + b.y)) + 0.13 + HIGH
		l.append(Vector3(a.x, y, a.y))
		r.append(Vector3(b.x, y, b.y))
		var f := pv.size()
		var dn := Vector3(0, HIGH + 0.4, 0)
		pv.append_array([l[i] - dn, l[i], l[i], r[i], r[i], r[i] - dn])
		pn.append_array([-s, -s, Vector3.UP, Vector3.UP, s, s])
		for x: float in [-hw, -hw, -hw, hw, hw, hw]:
			pu.append(Vector2(x, fd[i]))
			pu2.append(kind)
		if i > 0:
			for k: int in [0, 2, 4]:
				idx.append_array([f - 6 + k, f + k, f - 5 + k, f - 5 + k, f + k, f + 1 + k])
			if level == 0:
				var e := s * 0.28
				var u := Vector3(0, HIGH + 0.02, 0)
				var e0 := Vector3(sides[i - 1].x, 0, sides[i - 1].y) * 0.28
				for q: Array in [[l[i - 1], l[i], r[i], r[i - 1]], [l[i - 1] - e0 - u, l[i] - e - u, l[i], l[i - 1]], [r[i - 1], r[i], r[i] + e - u, r[i - 1] + e0 - u]]:
					got.kerbs.append_array([q[0], q[1], q[2], q[0], q[2], q[3]])
				var up := Vector3(0, 1.0, 0)                 # wheels don't get over it
				for q: Array in [[l[i - 1], l[i]], [r[i - 1], r[i]]]:
					got.stops.append_array([q[0] - up, q[1] + up, q[1] - up, q[0] - up, q[0] + up, q[1] + up])
	for end: int in [0, p.size() - 1]:                     # its two ends
		var f := pv.size()
		var n_ := Vector3(sides[end].y, 0, -sides[end].x) * (-1.0 if end == 0 else 1.0)
		var dn := Vector3(0, HIGH + 0.4, 0)
		pv.append_array([l[end] - dn, r[end] - dn, r[end], l[end]])
		for x: float in [0.0, 1.0, 1.0, 0.0]:
			pn.append(n_)
			pu.append(Vector2(0, x * hw * 2.0))
			pu2.append(kind)
		idx.append_array([f, f + 1, f + 2, f, f + 2, f + 3])
	var run := 0.0
	var next := 15.0 if fd[-1] > 30.0 else fd[-1] * 0.5
	var bush := 1.0
	for i in range(1, p.size()):
		var a := fd[i - 1]
		var d := maxf(fd[i] - a, 0.01)
		while next <= fd[i]:
			var q := l[i - 1].lerp(l[i], (next - a) / d).lerp(r[i - 1].lerp(r[i], (next - a) / d), 0.5)
			var s := Vector3(sides[i].x, 0, sides[i].y)
			got.masts.append(Transform3D(Basis(s, Vector3.UP, s.cross(Vector3.UP)), q))
			got.heads.append_array([q + s * 2.0 + Vector3(0, 7.9, 0), q - s * 2.0 + Vector3(0, 7.9, 0)])
			next += 30.0
		if hw > 0.55 and level == 0:
			while bush <= fd[i]:
				var id := int(absf(p[i].x * 17.0 + p[i].y * 31.0 + bush * 7.0)) + 5
				var k := rnd(id)
				if k > 0.35:
					var q := l[i - 1].lerp(l[i], (bush - a) / d).lerp(r[i - 1].lerp(r[i], (bush - a) / d), 0.35 + 0.3 * rnd(id + 3))
					var w := lerpf(0.5, 0.95, rnd(id + 7)) * minf(hw * 1.1, 1.1)
					got.bushes.append_array([w, 0.0, w * 0.4, q.x, 0.0, lerpf(0.5, 1.15, k), 0.0, q.y - 0.05, -w * 0.4, 0.0, w, q.z, 0.8 + 0.35 * k, 0.95, 0.8, 1.0])
				bush += 1.3 + 3.4 * rnd(id + 11)


## poles every 38 m along one side of the street, counted from the start of the whole street so that tiles agree. way = 1 right, -1 left
func _cables(p: PackedVector2Array, hw: float, start: float, way: float, town: bool, level: int, got: Dictionary, wv: PackedVector3Array, wn: PackedVector3Array, wu: PackedVector2Array) -> void:
	const GAP := 38.0
	if level > 1 and not town:
		return
	var run := start
	var last: Variant = null
	for i in p.size():
		var t := (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]).normalized()
		var side := Vector2(-t.y, t.x) * way
		var l := p[i].distance_to(p[i - 1]) if i > 0 else 0.0
		var on_border := p[i].x < 0.2 or p[i].y < 0.2 or p[i].x > T - 0.2 or p[i].y > T - 0.2
		if i == 0 and on_border:
			var q := p[0] + side * (hw + 0.9)
			last = [Vector3(q.x, Geo.height(ox + q.x, oz + q.y) + 7.2, q.y), side]
		if i > 0:
			var k := ceili(run / GAP)
			while k * GAP < run + l:
				var q := p[i - 1].lerp(p[i], (k * GAP - run) / l) + side * (hw + 0.9)
				var y := Geo.height(ox + q.x, oz + q.y)
				if town:
					got.heads.append(Vector3(q.x - side.x * 1.75, y + 6.45, q.y - side.y * 1.75))
				if level < 2:
					var pole := Transform3D(Basis(Vector3(side.x, 0, side.y), Vector3.UP, Vector3(side.x, 0, side.y).cross(Vector3.UP)), Vector3(q.x, y, q.y))
					got.poles.append(pole)
					if town:
						got.arms.append(pole)
					var here := [Vector3(q.x, y + 7.2, q.y), side]
					if last != null:
						_span(last, here, wv, wn, wu)
					last = here
				k += 1
			run += l
			if i == p.size() - 1 and on_border and last != null and level < 2:
				var q := p[i] + side * (hw + 0.9)
				_span(last, [Vector3(q.x, Geo.height(ox + q.x, oz + q.y) + 7.2, q.y), side], wv, wn, wu)


func _span(a: Array, b: Array, wv: PackedVector3Array, wn: PackedVector3Array, wu: PackedVector2Array) -> void:
	var l: float = a[0].distance_to(b[0])
	var d: Vector3 = (b[0] - a[0]) / maxf(l, 0.01)
	var nn := Vector3(-d.z, 0, d.x)
	for w: Array in [[-0.55, 0.12], [0.0, 0.28], [0.55, 0.12], [0.06, -0.9]]:
		var last := Vector3.ZERO
		for i in 6:
			var t := i / 5.0
			var q: Vector3 = a[0].lerp(b[0], t) + Vector3(lerpf(a[1].x, b[1].x, t) * w[0], w[1] - l * 0.022 * 4.0 * t * (1.0 - t), lerpf(a[1].y, b[1].y, t) * w[0])
			if i > 0:
				wv.append_array([last, last, q, last, q, q])
				wn.append_array([nn, nn, nn, nn, nn, nn])
				wu.append_array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 0), Vector2(0, 0), Vector2(1, 0), Vector2(0, 0)])
			last = q
