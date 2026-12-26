extends RefCounted
## A body drawn through cross-sections along z (front = -z). Every section has the same number of points, from the lower edge of the right side up
## to the middle of the top; the left side is its mirror image. Windows, lamps, door gaps and trim are thin patches and lines that lie on it.
## A place on the surface is (z, t): t = 0 at the lower edge, 1 at the second point of the section, and so on.

var s: SurfaceTool
var z := PackedFloat32Array()
var ring: Array[PackedVector2Array] = []


func _init(to: SurfaceTool) -> void:
	s = to


static func _line(k: Array, x: float) -> float:
	var i := 0
	while i < k.size() - 2 and x > k[i + 1][0]:
		i += 1
	return lerpf(k[i][1], k[i + 1][1], clampf((x - k[i][0]) / (k[i + 1][0] - k[i][0]), 0.0, 1.0))


## a curve through knots [[z, value], ...] with its corners rounded off
static func curve(k: Array, x: float, soft := 0.05) -> float:
	return (_line(k, x - soft) + 2.0 * _line(k, x) + _line(k, x + soft)) * 0.25


## the lower edge of the side: `base`, or higher over a wheel. wheels = [Vector3(z, height of the axle, radius of the arch), ...]
static func low(wheels: Array, x: float, base: float) -> float:
	for w: Vector3 in wheels:
		if absf(x - w.x) <= w.z:
			return maxf(base, w.y + sqrt(maxf(w.z * w.z - (x - w.x) * (x - w.x), 0.0)))
	return base


## sect(z) -> the points of the section there
func build(z0: float, z1: float, sect: Callable, wheels: Array = []) -> void:
	var at_ := [z0, z1]
	for i in 5:
		at_.append(z0 + 0.03 + 0.04 * i)
		at_.append(z1 - 0.03 - 0.04 * i)
	var x := z0 + 0.25
	while x < z1 - 0.25:
		at_.append(x)
		x += 0.12
	for w: Vector3 in wheels:
		at_ = at_.filter(func(q: float) -> bool: return absf(q - w.x) > w.z + 0.01)
		at_.append(w.x - w.z - 0.002)
		at_.append(w.x + w.z + 0.002)
		for i in 17:
			at_.append(w.x + w.z * cos(PI * i / 16.0))
	at_.sort()
	for q: float in at_:
		if q >= z0 and q <= z1 and (z.is_empty() or q - z[-1] > 0.0012):
			z.append(q)
			ring.append(sect.call(q))


func at(x: float, t: float) -> Vector3:
	var i := 0
	while i < z.size() - 2 and x > z[i + 1]:
		i += 1
	var k := clampf((x - z[i]) / (z[i + 1] - z[i]), 0.0, 1.0)
	var j := clampi(int(t), 0, ring[0].size() - 2)
	var p := ring[i][j].lerp(ring[i][j + 1], t - j).lerp(ring[i + 1][j].lerp(ring[i + 1][j + 1], t - j), k)
	return Vector3(p.x, p.y, x)


func normal(x: float, t: float) -> Vector3:
	var last := float(ring[0].size() - 1)
	var dz := at(minf(x + 0.03, z[-1]), t) - at(maxf(x - 0.03, z[0]), t)
	var dt := at(x, minf(t + 0.15, last)) - at(x, maxf(t - 0.15, 0.0))
	return dt.cross(dz).normalized()


func on(x: float, t: float, lift: float) -> Vector3:
	return at(x, t) + normal(x, t) * lift


## four corners in order round the edge, seen from the side n points to. side: 0 = also mirrored to the left, 1 = right only, -1 = left only
func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color, side := 0) -> void:
	var o := [a, b, c, a, c, d] if (a - c).cross(a - b).dot(n) + (a - d).cross(a - c).dot(n) > 0.0 else [a, c, b, a, d, c]
	s.set_color(col)
	if side >= 0:
		for v: Vector3 in o:
			s.add_vertex(v)
	if side <= 0:
		for i: int in [0, 2, 1, 3, 5, 4]:
			s.add_vertex(o[i] * Vector3(-1, 1, 1))


## pick(z, j) -> colour of the strip between the points j and j + 1
func skin(pick: Callable, group := 1) -> void:
	for i in z.size() - 1:
		for j in ring[0].size() - 1:
			var p := [Vector3(ring[i][j].x, ring[i][j].y, z[i]), Vector3(ring[i][j + 1].x, ring[i][j + 1].y, z[i]), Vector3(ring[i + 1][j + 1].x, ring[i + 1][j + 1].y, z[i + 1]), Vector3(ring[i + 1][j].x, ring[i + 1][j].y, z[i + 1])]
			if (p[0] - p[3]).length() + (p[1] - p[2]).length() < 0.0001:
				continue
			s.set_smooth_group(group)
			face(p[0], p[1], p[2], p[3], normal((z[i] + z[i + 1]) * 0.5, j + 0.5), pick.call((z[i] + z[i + 1]) * 0.5, j))


## the flat front (end 0) and back (end 1)
func cap(end: int, col: Color) -> void:
	var r := ring[0 if end == 0 else -1]
	var q := z[0 if end == 0 else -1]
	var n := Vector3(0, 0, -1 if end == 0 else 1)
	s.set_smooth_group(-1)
	for j in r.size() - 1:
		face(Vector3(0, r[j].y, q), Vector3(r[j].x, r[j].y, q), Vector3(r[j + 1].x, r[j + 1].y, q), Vector3(0, r[j + 1].y, q), n, col)


## inside of the wheel arches, and a trim of width `lip` along their edge
func arches(wheels: Array, deep: float, col: Color, lip := 0.0, lip_col := Color.BLACK) -> void:
	var floor_ := 1e9
	for r in ring:
		floor_ = minf(floor_, r[0].y)
	for w: Vector3 in wheels:
		for i in z.size() - 1:
			var m := (z[i] + z[i + 1]) * 0.5
			if absf(m - w.x) > w.z:
				continue
			var a := Vector3(ring[i][0].x, ring[i][0].y, z[i])
			var b := Vector3(ring[i + 1][0].x, ring[i + 1][0].y, z[i + 1])
			var o := Vector3(deep, 0, 0)
			s.set_smooth_group(6)
			face(a, b, b - o, a - o, Vector3(0, w.y - a.y, w.x - m), col)
			s.set_smooth_group(-1)
			face(a - o, b - o, Vector3(b.x - deep, floor_, b.z), Vector3(a.x - deep, floor_, a.z), Vector3.RIGHT, col)
			if lip > 0.0:
				var c := Vector3(0, w.y, w.x)
				var u := (Vector3(0, a.y, a.z) - c).normalized() * lip
				var v := (Vector3(0, b.y, b.z) - c).normalized() * lip
				var x := Vector3(0.012, 0, 0)
				face(a + x, b + x, b + v + x, a + u + x, Vector3.RIGHT, lip_col)
				face(a, b, b + x, a + x, Vector3(0, w.y - a.y, w.x - m), lip_col)


## q = z at [front low, front high, back low, back high]
func patch(q: Array, t0: float, t1: float, col: Color, lift := 0.004, side := 0, nz := 4, nt := 2) -> void:
	for i in nz:
		for j in nt:
			var p := []
			for o: Vector2 in [Vector2(i, j), Vector2(i, j + 1), Vector2(i + 1, j + 1), Vector2(i + 1, j)]:
				var v := o.y / nt
				p.append(on(lerpf(lerpf(q[0], q[1], v), lerpf(q[2], q[3], v), o.x / nz), lerpf(t0, t1, v), lift))
			s.set_smooth_group(5)
			face(p[0], p[1], p[2], p[3], normal(lerpf(q[0], q[2], (i + 0.5) / nz), lerpf(t0, t1, (j + 0.5) / nt)), col, side)


## a line through places (z, t)
func line(pts: Array, w: float, col: Color, lift := 0.005, side := 0, n := 5) -> void:
	for k in pts.size() - 1:
		for i in n:
			var a: Vector2 = (pts[k] as Vector2).lerp(pts[k + 1], float(i) / n)
			var b: Vector2 = (pts[k] as Vector2).lerp(pts[k + 1], float(i + 1) / n)
			var pa := on(a.x, a.y, lift)
			var pb := on(b.x, b.y, lift)
			var d := (pb - pa).normalized()
			var na := normal(a.x, a.y)
			var u := d.cross(na).normalized() * w * 0.5
			var v := d.cross(normal(b.x, b.y)).normalized() * w * 0.5
			s.set_smooth_group(5)
			face(pa - u, pa + u, pb + v, pb - v, na, col, side)
