extends Node3D
## The things of a plan as they would stand there: barriers, gates, stage, tents, stalls, first aid, ambulance, toilets, lights.
## show_plan() builds only what has changed since the last time.

const Geo := preload("res://scripts/twin/geo.gd")
const Kit := preload("res://scripts/twin/kit.gd")
const Loft := preload("res://scripts/twin/loft.gd")
const Models := preload("res://scripts/twin/vehicle_models.gd")
const Vehicle := preload("res://scripts/twin/vehicle.gd")
const Plan := preload("res://scripts/plan/plan.gd")
const Shade := preload("res://scripts/twin/shade.gd")
const FEST := [Color(0.72, 0.10, 0.10), Color(0.90, 0.62, 0.10), Color(0.10, 0.38, 0.30), Color(0.55, 0.12, 0.40), Color(0.12, 0.28, 0.55), Color(0.86, 0.36, 0.10)]
const GOODS := {"food": [Color(0.86, 0.55, 0.16), Color(0.92, 0.74, 0.30), Color(0.65, 0.22, 0.10)], "shop": [Color(0.80, 0.16, 0.40), Color(0.20, 0.45, 0.70), Color(0.95, 0.80, 0.20)]}
const PIECE := 2.2                                     ## metres of one steel barrier
static var _barrier: Mesh
static var _cars := {}

var night := 0.0:
	set(v):
		if (v > 0.35) != (night > 0.35):
			for l: Light3D in _lights:
				if is_instance_valid(l):
					l.visible = v > 0.35
		night = v
var _have := {}                                        ## key -> [text of the item, node]
var _lights: Array = []


static func ground(p: Vector2) -> float:
	return Geo.height(p.x, p.y) + 0.07


func clear() -> void:
	for k in _have:
		_have[k][1].queue_free()
	_have.clear()
	_lights.clear()


func show_plan(plan: Dictionary) -> void:
	var want := {}
	for i: Dictionary in plan.items:
		if i.type in ["stage", "tent", "stall", "service"]:
			want["i%d" % int(i.id)] = [JSON.stringify(i), i]
	for g: Dictionary in Plan.gates(plan):
		want["g%d" % int(g.id)] = [JSON.stringify([g.a.x, g.a.y, g.b.x, g.b.y, g.n.x, g.n.y, g.lanes, g.name, g.item.mode, g.item.get("check", "")]), g]
	var f := Plan.fences(plan)
	var t := ""
	for q: Dictionary in f:
		t += str(q.line)
	for i: Dictionary in plan.items:
		if i.type == "street" and i.p.size() > 1:
			t += str(i.p) + str(i.w)
	want["fences"] = [t, f]
	for k in _have.keys():
		if not want.has(k) or want[k][0] != _have[k][0]:
			_have[k][1].queue_free()
			_have.erase(k)
	for k: String in want:
		if _have.has(k):
			continue
		var n: Node3D
		if k == "fences":
			n = _fences(f, plan)
		elif k[0] == "g":
			n = _gate(want[k][1])
		else:
			n = _thing(want[k][1])
		add_child(n)
		_have[k] = [want[k][0], n]
	_lights = _lights.filter(func(l): return is_instance_valid(l) and not l.is_queued_for_deletion())


func _put(k: Kit, parent: Node3D, far := 900.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	if k.v.size() > 0:
		m.mesh = k.mesh()
		Shade.cast(m)
	m.visibility_range_end = far
	parent.add_child(m)
	return m


func _sign(parent: Node3D, text: String, at: Vector3, yaw: float, size: float, c := Color.WHITE, wide := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 96
	l.pixel_size = size / 96.0
	l.outline_size = 0
	l.modulate = c
	l.double_sided = false
	l.shaded = false
	l.position = at
	l.rotation.y = yaw
	l.visibility_range_end = 160.0
	if wide > 0.0:                                         # long names get smaller letters
		l.pixel_size = minf(l.pixel_size, wide / maxf(text.length() * 58.0, 1.0))
	parent.add_child(l)
	return l


func _lamp(parent: Node3D, at: Vector3, reach: float, power: float) -> void:
	if _lights.size() > 40 or Shade.on:
		return
	var l := OmniLight3D.new()
	l.position = at
	l.omni_range = reach
	l.light_energy = power
	l.light_color = Color(1.0, 0.93, 0.80)
	l.omni_attenuation = 1.1
	l.distance_fade_enabled = true
	l.distance_fade_begin = 260.0
	l.distance_fade_length = 80.0
	l.visible = night > 0.35
	parent.add_child(l)
	_lights.append(l)


# ------------------------------------------------------------------ barriers and gates

## a steel crowd barrier as the police use them: yellow frame, bars, feet
static func barrier() -> Mesh:
	if _barrier == null:
		var k := Kit.new()
		var y := Kit.paint(Color(0.86, 0.66, 0.08), Kit.METAL)
		var g := Kit.paint(Color(0.55, 0.56, 0.58), Kit.STEEL)
		var h := PIECE * 0.5 - 0.02
		for x: float in [-h, h]:
			k.box(Vector3(x, 0.05, 0), Vector3(0.05, 1.15, 0.05), y)
			k.box(Vector3(x * 0.82, 0.0, 0), Vector3(0.05, 0.05, 0.62), g)
		for u: float in [0.22, 1.15]:
			k.box(Vector3(0, u, 0), Vector3(PIECE - 0.04, 0.05, 0.05), y)
		for i in 9:
			k.box(Vector3(-h + (i + 1) * 2.0 * h / 10.0, 0.25, 0), Vector3(0.022, 0.92, 0.022), g)
		k.box(Vector3(0, 0.62, 0), Vector3(0.86, 0.26, 0.03), y)
		_barrier = k.mesh()
	return _barrier


func _fences(f: Array, plan: Dictionary) -> Node3D:
	var at: Array[Transform3D] = []
	for q: Dictionary in f:
		_row(q.line, at)
	for i: Dictionary in plan.items:                      # a closed street has barriers across both ends
		if i.type != "street" or i.p.size() < 2:
			continue
		var l := Plan.line(i)
		for e: Array in [[l[0], l[1]], [l[-1], l[-2]]]:
			var d := (Vector2(e[1]) - Vector2(e[0])).normalized()
			var s := Vector2(-d.y, d.x)
			var half := float(i.w) * 0.5
			for side: float in [-1.0, 1.0]:                  # with a gap for walkers in the middle
				_row(PackedVector2Array([e[0] + s * side * half, e[0] + s * side * 0.9]), at)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = barrier()
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i])
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.visibility_range_end = 700.0
	return n


func _row(l: PackedVector2Array, at: Array[Transform3D]) -> void:
	for k in l.size() - 1:
		var s := l[k].distance_to(l[k + 1])
		if s < 0.3:
			continue
		var many := maxi(roundi(s / PIECE), 1)
		for i in many:
			var a := l[k].lerp(l[k + 1], float(i) / many)
			var b := l[k].lerp(l[k + 1], float(i + 1) / many)
			var p := Vector3(a.x, ground(a), a.y)
			var q := Vector3(b.x, ground(b), b.y)
			var x := q - p
			var z := x.cross(Vector3.UP).normalized()
			at.append(Transform3D(Basis(x / PIECE, Vector3.UP, z), (p + q) * 0.5))


func _gate(g: Dictionary) -> Node3D:
	var n := Node3D.new()
	var a: Vector2 = g.a
	var b: Vector2 = g.b
	var m := (a + b) * 0.5
	var w: float = g.w
	var into: Vector2 = g.n
	n.position = Vector3(m.x, ground(m), m.y)
	n.rotation.y = atan2(into.x, into.y)                   # local +z points in, x runs along the opening
	var k := Kit.new()
	var steel := Kit.paint(Color(0.62, 0.63, 0.65), Kit.STEEL)
	var mode: String = g.item.mode
	var cloth: Color = {"in": Color(0.10, 0.34, 0.62), "out": Color(0.10, 0.45, 0.22), "both": Color(0.42, 0.24, 0.55), "alarm": Color(0.10, 0.45, 0.22)}[mode]
	var high := 3.6 if w > 3.5 else 3.0
	for x: float in [-1.0, 1.0]:
		k.box(Vector3(x * (w * 0.5 + 0.12), -0.3, 0), Vector3(0.22, high + 0.3, 0.22), Kit.paint(cloth, Kit.CLOTH))
	k.box(Vector3(0, high - 0.75, 0), Vector3(w + 0.46, 0.85, 0.16), Kit.paint(cloth, Kit.CLOTH))
	k.box(Vector3(0, high + 0.10, 0), Vector3(w + 0.60, 0.08, 0.24), Kit.paint(Color(0.93, 0.72, 0.16), Kit.CLOTH))
	k.box(Vector3(0, high - 0.80, 0), Vector3(w + 0.60, 0.07, 0.24), Kit.paint(Color(0.93, 0.72, 0.16), Kit.CLOTH))
	if g.service > 0.0:
		var many: int = g.lanes
		var lane := w / many
		for i in many + 1:                                    # rails between the lanes, waiting people stand outside (-z)
			var x := -w * 0.5 + lane * i
			k.box(Vector3(x, 0.95, -1.6), Vector3(0.05, 0.05, 3.0), steel)
			for z: float in [-3.05, -1.6, -0.15]:
				k.box(Vector3(x, -0.05, z), Vector3(0.05, 1.05, 0.05), steel)
		for i in many:
			var x := -w * 0.5 + lane * (i + 0.5)
			if g.item.check in ["bag", "search"]:                # a metal detector frame
				var half := minf(lane * 0.5 - 0.08, 0.45)
				for s: float in [-1.0, 1.0]:
					k.box(Vector3(x + s * half, 0, 0.0), Vector3(0.10, 2.15, 0.45), Kit.paint(Color(0.80, 0.81, 0.82), Kit.PLASTIC))
				k.box(Vector3(x, 2.10, 0.0), Vector3(half * 2.0 + 0.1, 0.18, 0.45), Kit.paint(Color(0.24, 0.26, 0.30), Kit.PLASTIC))
				if i % 2 == 0:
					k.box(Vector3(x + lane * 0.5, 0.0, 1.5), Vector3(0.55, 0.78, 1.2), Kit.paint(Color(0.48, 0.34, 0.20), Kit.WOOD))
			else:                                                 # a turnstile
				k.box(Vector3(x - lane * 0.32, 0, 0), Vector3(0.22, 0.95, 0.65), steel)
				k.box(Vector3(x, 0.78, 0), Vector3(lane * 0.5, 0.05, 0.05), steel)
	elif mode == "alarm":                                    # closed until the alarm
		var many := maxi(roundi(w / PIECE), 1)
		for i in many:
			var x := -w * 0.5 + w / many * (i + 0.5)
			k.box(Vector3(x, 0.55, 0), Vector3(w / many - 0.06, 0.55, 0.05), Kit.paint(Color(0.90, 0.90, 0.88) if i % 2 else Color(0.10, 0.50, 0.24), Kit.METAL))
			k.box(Vector3(x, 0, 0), Vector3(0.06, 1.1, 0.4), steel)
	_put(k, n)
	var text := String(g.name).to_upper()
	for s: float in [-1.0, 1.0]:
		_sign(n, text, Vector3(0, high - 0.33, s * 0.09), 0.0 if s > 0 else PI, 0.55, Color(1, 1, 1), w * 0.95)
	if w > 3.0:
		_lamp(n, Vector3(0, high + 1.0, 0.8), 13.0, 1.6)
	return n


# ------------------------------------------------------------------ single things

func _thing(i: Dictionary) -> Node3D:
	var n := Node3D.new()
	var p := Plan.v(i.p[0])
	n.position = Vector3(p.x, ground(p), p.y)
	n.rotation.y = -float(i.get("a", 0.0))                  # plan angles run from east to south
	match i.type:
		"stage": _stage(n, i)
		"tent": _tent(n, float(i.w), float(i.d), int(i.id))
		"stall": _stalls(n, i, p)
		"service": _service(n, i)
	return n


func _stage(n: Node3D, i: Dictionary) -> void:
	var k := Kit.new()
	var w := float(i.w)
	var d := float(i.d)
	var steel := Kit.paint(Color(0.70, 0.71, 0.73), Kit.STEEL)
	k.box(Vector3(0, -0.5, 0), Vector3(w, 1.62, d), Kit.paint(FEST[0], Kit.CLOTH))
	k.box(Vector3(0, 1.12, 0), Vector3(w + 0.1, 0.10, d + 0.1), Kit.paint(Color(0.30, 0.20, 0.13), Kit.WOOD))
	k.box(Vector3(0, 0.95, d * 0.5 + 0.06), Vector3(w + 0.1, 0.16, 0.04), Kit.paint(FEST[1], Kit.CLOTH))
	var top := 6.2
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var o := Vector3(x * (w * 0.5 - 0.2), 0, z * (d * 0.5 - 0.2))
			for q: Vector2 in [Vector2(-0.12, -0.12), Vector2(0.12, -0.12), Vector2(0.12, 0.12), Vector2(-0.12, 0.12)]:
				k.box(o + Vector3(q.x, 0, q.y), Vector3(0.05, top, 0.05), steel)
			for h in 12:
				k.box(o + Vector3(0, 0.3 + h * 0.5, 0), Vector3(0.26, 0.03, 0.26), steel)
		k.box(Vector3(x * (w * 0.5 - 0.2), top, 0), Vector3(0.26, 0.26, d - 0.1), steel)
		for h in 3:                                             # loudspeakers
			k.box(Vector3(x * (w * 0.5 + 0.75), 0.05 + h * 0.95, d * 0.5 - 0.5), Vector3(0.95, 0.9, 0.8), Kit.paint(Color(0.05, 0.05, 0.055), Kit.PLASTIC))
	for z: float in [-1.0, 1.0]:
		k.box(Vector3(0, top, z * (d * 0.5 - 0.2)), Vector3(w - 0.1, 0.26, 0.26), steel)
	k.box(Vector3(0, top + 0.26, 0), Vector3(w + 0.3, 0.05, d + 0.3), Kit.paint(Color(0.86, 0.85, 0.80), Kit.CLOTH))
	k.box(Vector3(0, 1.2, -d * 0.5 + 0.35), Vector3(w - 0.6, top - 1.3, 0.06), Kit.paint(Color(0.38, 0.07, 0.16), Kit.CLOTH))
	k.box(Vector3(0, 2.0, -d * 0.5 + 0.42), Vector3(w * 0.6, top - 3.0, 0.05), Kit.paint(FEST[1], Kit.CLOTH))
	for x in 7:
		k.box(Vector3((x - 3) * w / 8.0, top - 0.28, d * 0.5 - 0.2), Vector3(0.22, 0.26, 0.22), Kit.paint(Color(0.9, 0.85, 0.7) if x % 2 else Color(0.9, 0.55, 0.3), Kit.LAMP))
	_put(k, n)
	_sign(n, Plan.title_of(i).to_upper(), Vector3(0, top - 1.3, -d * 0.5 + 0.47), 0.0, 0.9, Color(0.45, 0.05, 0.08), w * 0.55)
	_lamp(n, Vector3(0, top - 1.0, d * 0.35), 20.0, 3.2)


func _tent(n: Node3D, w: float, d: float, id: int) -> void:
	var k := Kit.new()
	var pole := Kit.paint(Color(0.55, 0.40, 0.24), Kit.WOOD)
	var nx := maxi(roundi(w / 5.0), 1)
	var nz := maxi(roundi(d / 5.0), 1)
	var hi := func(x: float, z: float) -> float: return 3.1 + 1.5 * minf(1.0 - absf(x) / (w * 0.5), 1.0 - absf(z) / (d * 0.5)) * minf(minf(w, d) / 12.0, 1.4)
	for x in nx + 1:
		for z in nz + 1:
			var o := Vector3(-w * 0.5 + w * x / nx, 0, -d * 0.5 + d * z / nz)
			k.box(o - Vector3(0, 0.3, 0), Vector3(0.09, hi.call(o.x, o.z) + 0.3, 0.09), pole)
	var sx := maxi(roundi(w / 1.6), 2)
	var sz := maxi(roundi(d / 1.6), 2)
	var c1: Color = FEST[id % FEST.size()]
	var c2 := Color(0.93, 0.90, 0.82)
	for x in sx:
		for z in sz:
			var q := []
			for o: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				var px := -w * 0.5 + w * (x + o.x) / sx
				var pz := -d * 0.5 + d * (z + o.y) / sz
				q.append(Vector3(px, hi.call(px, pz), pz))
			var nn: Vector3 = (q[2] - q[0]).cross(q[1] - q[3]).normalized()
			nn = nn if nn.y > 0 else -nn
			var c := Kit.paint(c1 if (x + z) % 2 == 0 else c2, Kit.CLOTH)
			for s: float in [1.0, -1.0]:
				k.quad(q, nn * s, c, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	for x in sx:                                              # the frill around the edge
		for z: float in [-1.0, 1.0]:
			k.box(Vector3(-w * 0.5 + w * (x + 0.5) / sx, 2.75, z * d * 0.5), Vector3(w / sx, 0.35, 0.02), Kit.paint(c2 if x % 2 else c1, Kit.CLOTH))
	for z in sz:
		for x: float in [-1.0, 1.0]:
			k.box(Vector3(x * w * 0.5, 2.75, -d * 0.5 + d * (z + 0.5) / sz), Vector3(0.02, 0.35, d / sz), Kit.paint(c2 if z % 2 else c1, Kit.CLOTH))
	for x in nx:
		for z in nz:
			var o := Vector3(-w * 0.5 + w * (x + 0.5) / nx, 0, -d * 0.5 + d * (z + 0.5) / nz)
			k.box(o + Vector3(0, hi.call(o.x, o.z) - 0.35, 0), Vector3(1.1, 0.05, 0.10), Kit.paint(Color(0.92, 0.95, 1.0), Kit.LAMP))
	_put(k, n)
	_lamp(n, Vector3(0, 3.6, 0), maxf(w, d) * 0.8, 1.6)


func _stalls(n: Node3D, i: Dictionary, p0: Vector2) -> void:
	var k := Kit.new()
	n.rotation = Vector3.ZERO
	var r := RandomNumberGenerator.new()
	r.seed = int(i.id) * 31 + 5
	var goods: Array = GOODS.get(i.get("sell", ""), GOODS.shop)
	var d := float(i.d)
	var no := 0
	for q: PackedVector2Array in Plan.stalls(i):
		var along := (q[1] - q[0]).normalized()
		var back := (q[3] - q[0]).normalized()
		var many := roundi(q[0].distance_to(q[1]) / 3.0)
		for s in many:
			var c := q[0] + along * (s * 3.0 + 1.5) + back * d * 0.5
			var x := Vector3(along.x, 0, along.y)
			var z := Vector3(-back.x, 0, -back.y)                # to the customers
			if x.cross(Vector3.UP).dot(z) < 0.0:
				x = -x
			k.at = Transform3D(Basis(x, Vector3.UP, z), Vector3(c.x - p0.x, ground(c) - ground(p0), c.y - p0.y))
			var c1: Color = FEST[(no + int(i.id)) % FEST.size()]
			var pole := Kit.paint(Color(0.60, 0.60, 0.62), Kit.STEEL)
			for px: float in [-1.42, 1.42]:
				k.box(Vector3(px, -0.2, d * 0.5 - 0.1), Vector3(0.05, 2.45, 0.05), pole)
				k.box(Vector3(px, -0.2, -d * 0.5 + 0.1), Vector3(0.05, 2.85, 0.05), pole)
			for b in 6:                                            # striped awning
				var x0 := -1.5 + b * 0.5
				var col := Kit.paint(c1 if b % 2 == 0 else Color(0.92, 0.89, 0.82), Kit.CLOTH)
				var a := [Vector3(x0, 2.68, -d * 0.5), Vector3(x0 + 0.5, 2.68, -d * 0.5), Vector3(x0 + 0.5, 2.22, d * 0.5 + 0.45), Vector3(x0, 2.22, d * 0.5 + 0.45)]
				for u: float in [1.0, -1.0]:
					k.quad(a, Vector3(0, 1, 0.2) * u, col, [Vector2(0, 0), Vector2(0.5, 0), Vector2(0.5, 2), Vector2(0, 2)])
				k.box(Vector3(x0 + 0.25, 1.98, d * 0.5 + 0.45), Vector3(0.5, 0.25, 0.015), col)
			k.box(Vector3(0, 0, -d * 0.5 + 0.05), Vector3(2.9, 2.55, 0.03), Kit.paint(c1.darkened(0.25), Kit.CLOTH))
			k.box(Vector3(0, 0, d * 0.5 - 0.42), Vector3(2.8, 0.86, 0.62), Kit.paint(Color(0.88, 0.85, 0.78), Kit.CLOTH))
			k.box(Vector3(0, 0.86, d * 0.5 - 0.42), Vector3(2.86, 0.03, 0.68), Kit.paint(Color(0.45, 0.31, 0.18), Kit.WOOD))
			for g in 8:
				var gx := -1.2 + g * 0.34 + r.randf_range(-0.05, 0.05)
				var gc: Color = goods[r.randi() % goods.size()]
				if r.randf() < 0.55:
					k.cyl(Vector3(gx, 0.89, d * 0.5 - 0.42 + r.randf_range(-0.12, 0.12)), 0.14, 0.15, r.randf_range(0.08, 0.26), Kit.paint(gc, Kit.PLASTIC), 7)
				else:
					k.box(Vector3(gx, 0.89, d * 0.5 - 0.42 + r.randf_range(-0.10, 0.10)), Vector3(0.26, r.randf_range(0.10, 0.34), 0.24), Kit.paint(gc, Kit.CLOTH))
			k.box(Vector3(0, 2.25, 0.2), Vector3(0.9, 0.05, 0.08), Kit.paint(Color(0.95, 0.93, 0.85), Kit.LAMP))
			if no % 3 == 1:
				_lamp(n, k.at * Vector3(0, 2.1, d * 0.4), 9.0, 1.1)
			no += 1
	k.at = Transform3D()
	_put(k, n)


func _service(n: Node3D, i: Dictionary) -> void:
	var k := Kit.new()
	var s: Dictionary = Plan.SERVICES[i.kind]
	var w: float = Plan.foot(i).x
	var d: float = Plan.foot(i).y
	var units := Plan.units(i)
	var white := Kit.paint(Color(0.93, 0.93, 0.91), Kit.CLOTH)
	var green := Kit.paint(Color(0.07, 0.48, 0.24), Kit.CLOTH)
	var steel := Kit.paint(Color(0.62, 0.63, 0.65), Kit.STEEL)
	match i.kind:
		"firstaid":
			_hut(k, w, d, 2.2, 1.0, white, white)
			for q: Array in [[0.0, d * 0.5 + 0.02, 0.0], [0.0, -d * 0.5 - 0.02, PI]]:
				k.at = Transform3D(Basis(Vector3.UP, q[2]), Vector3(-w * 0.28 if q[2] == 0.0 else w * 0.28, 1.05, q[1]))
				k.box(Vector3(0, 0.0, 0), Vector3(0.28, 0.9, 0.02), green)
				k.box(Vector3(0, 0.31, 0), Vector3(0.9, 0.28, 0.025), green)
			k.at = Transform3D()
			for x: float in [-1.0, 1.0]:                          # beds inside, seen through the open front
				k.box(Vector3(x * 1.2, 0.42, -0.5), Vector3(0.75, 0.10, 1.9), white)
				k.box(Vector3(x * 1.2, 0, -0.5), Vector3(0.65, 0.42, 1.8), steel)
		"ambulance", "fire":
			for x in units:
				var m: MeshInstance3D = _car(i.kind)
				m.rotation.y = PI * 0.5
				m.position.z = (x - (units - 1) * 0.5) * (float(s.d) + 1.0)
				n.add_child(m)
		"water":
			var tanks := maxi(int(w / 1.4), 1)
			for x in tanks:
				var at := (x + 0.5) / tanks * w - w * 0.5
				k.box(Vector3(at, 0, -0.2), Vector3(minf(1.2, w), 0.95, 1.1), steel)
				k.cyl(Vector3(at, 0.95, -0.2), 0.55, 0.52, 1.15, Kit.paint(Color(0.10, 0.32, 0.62), Kit.PLASTIC), 14)
			k.box(Vector3(0, 0.62, 0.62), Vector3(w - 0.1, 0.06, 0.40), steel)
			for x in units:
				k.box(Vector3((x + 0.5) * w / units - w * 0.5, 0.86, 0.48), Vector3(0.05, 0.12, 0.18), Kit.paint(Color(0.80, 0.66, 0.25), Kit.STEEL))
		"toilet":
			var many := roundi(w / 1.2)
			var rows := 1 if units <= 12 else 2
			for x in units:
				var back := x / many
				var side := 1.0 if back == 0 else -1.0
				var o := Vector3(-w * 0.5 + 1.2 * (x % many + 0.5), 0, 0.8 * side if rows > 1 else 0.0)
				k.box(o, Vector3(1.12, 2.25, 1.4), Kit.paint(Color(0.16, 0.38, 0.62) if x % many < many / 2 else Color(0.58, 0.28, 0.46), Kit.PLASTIC))
				k.box(o + Vector3(0, 2.25, 0), Vector3(1.18, 0.10, 1.5), Kit.paint(Color(0.92, 0.92, 0.90), Kit.PLASTIC))
				k.box(o + Vector3(0, 0.12, 0.71 * side), Vector3(0.74, 1.90, 0.03), Kit.paint(Color(0.90, 0.90, 0.88), Kit.PLASTIC))
		"police":
			_hut(k, w, d, 2.2, 0.7, Kit.paint(Color(0.62, 0.52, 0.34), Kit.CLOTH), Kit.paint(Color(0.15, 0.22, 0.42), Kit.CLOTH))
			k.box(Vector3(0, 0, d * 0.5 - 0.35), Vector3(1.6, 0.78, 0.6), Kit.paint(Color(0.42, 0.30, 0.18), Kit.WOOD))
		"info":
			_hut(k, w, d, 2.2, 0.7, Kit.paint(Color(0.88, 0.48, 0.10), Kit.CLOTH), white)
			k.box(Vector3(0, 0, d * 0.5 - 0.3), Vector3(2.2, 0.9, 0.5), Kit.paint(Color(0.92, 0.88, 0.80), Kit.CLOTH))
		"control":
			k.box(Vector3(0, 0.25, 0), Vector3(w, 2.45, d), Kit.paint(Color(0.88, 0.88, 0.86), Kit.METAL))
			k.box(Vector3(0, -0.2, 0), Vector3(w - 0.3, 0.45, d - 0.3), Kit.paint(Color(0.35, 0.35, 0.36), Kit.CEMENT))
			for x: float in [-1.6, 0.4]:
				k.box(Vector3(x, 1.25, d * 0.5), Vector3(1.4, 0.95, 0.04), Kit.paint(Color(0.10, 0.16, 0.22), Kit.GRANITE))
			k.box(Vector3(2.15, 0.25, d * 0.5), Vector3(0.9, 2.05, 0.05), Kit.paint(Color(0.35, 0.40, 0.46), Kit.METAL))
			k.box(Vector3(-w * 0.5 + 0.4, 2.7, 0), Vector3(0.06, 4.2, 0.06), steel)
			k.box(Vector3(-w * 0.5 + 0.4, 6.0, 0), Vector3(0.7, 0.04, 0.04), steel)
		"tower":
			for x: float in [-1.0, 1.0]:
				for z: float in [-1.0, 1.0]:
					k.box(Vector3(x * 1.0, -0.2, z * 1.0), Vector3(0.12, 6.6, 0.12), Kit.paint(Color(0.55, 0.40, 0.22), Kit.WOOD))
				for h in 3:
					k.box(Vector3(x * 1.0, 1.0 + h * 1.5, 0), Vector3(0.06, 0.08, 2.0), Kit.paint(Color(0.50, 0.36, 0.20), Kit.WOOD))
					k.box(Vector3(0, 1.0 + h * 1.5, x * 1.0), Vector3(2.0, 0.08, 0.06), Kit.paint(Color(0.50, 0.36, 0.20), Kit.WOOD))
			k.box(Vector3(0, 4.2, 0), Vector3(2.3, 0.10, 2.3), Kit.paint(Color(0.42, 0.30, 0.18), Kit.WOOD))
			for z: float in [-1.0, 1.0]:
				k.box(Vector3(0, 5.15, z * 1.08), Vector3(2.2, 0.07, 0.05), steel)
				k.box(Vector3(z * 1.08, 5.15, 0), Vector3(0.05, 0.07, 2.2), steel)
			k.box(Vector3(0, 6.35, 0), Vector3(2.6, 0.06, 2.6), Kit.paint(Color(0.15, 0.22, 0.42), Kit.CLOTH))
			for h in 10:
				k.box(Vector3(0.55, 0.35 + h * 0.4, 1.12), Vector3(0.45, 0.05, 0.05), steel)
			for x: float in [0.33, 0.77]:
				k.box(Vector3(x, 0, 1.12), Vector3(0.05, 4.3, 0.05), steel)
		"light":
			k.box(Vector3(0, -0.1, 0), Vector3(0.75, 0.55, 0.75), Kit.paint(Color(0.50, 0.49, 0.46), Kit.CEMENT))
			k.cyl(Vector3.ZERO, 0.10, 0.06, 9.0, steel, 8)
			k.box(Vector3(0, 8.9, 0), Vector3(2.0, 0.08, 0.08), steel)
			for x in 4:
				k.box(Vector3(-0.78 + x * 0.52, 8.98, 0.05), Vector3(0.42, 0.34, 0.12), Kit.paint(Color(0.18, 0.18, 0.19), Kit.METAL))
				k.box(Vector3(-0.78 + x * 0.52, 9.01, 0.12), Vector3(0.36, 0.28, 0.02), Kit.paint(Color(0.95, 0.95, 0.92), Kit.LAMP if night > 0.35 else Kit.PLASTIC))
			_lamp(n, Vector3(0, 8.6, 2.0), 42.0, 5.0)
		"power":
			k.box(Vector3(0, 0.25, 0), Vector3(w, 1.55, d), Kit.paint(Color(0.12, 0.34, 0.22), Kit.METAL))
			k.box(Vector3(0, 0.0, 0), Vector3(w - 0.2, 0.25, d - 0.4), Kit.paint(Color(0.08, 0.08, 0.08), Kit.METAL))
			for x in 6:
				k.box(Vector3(-w * 0.5 + 0.5 + x * 0.2, 0.7, d * 0.5), Vector3(0.12, 0.75, 0.02), Kit.paint(Color(0.05, 0.10, 0.07), Kit.METAL))
			k.cyl(Vector3(w * 0.35, 1.8, 0), 0.07, 0.07, 0.55, steel, 8)
		"assembly":
			k.box(Vector3(0, 0, 0), Vector3(0.09, 3.0, 0.09), steel)
			for s_: float in [-1.0, 1.0]:
				k.box(Vector3(0, 2.2, s_ * 0.06), Vector3(1.3, 1.3, 0.03), Kit.paint(Color(0.05, 0.50, 0.26), Kit.METAL))
	_put(k, n)
	var high: float = {"firstaid": 3.4, "ambulance": 0.0, "fire": 0.0, "water": 2.6, "toilet": 2.75, "police": 3.1, "tower": 6.9, "control": 3.0, "info": 3.1, "light": 0.0, "power": 0.0, "assembly": 2.85}[i.kind]
	if high > 0.0:
		for r: float in [0.0, PI]:
			var text: String = {"toilet": "TOILETS", "firstaid": "FIRST AID", "water": "DRINKING WATER", "police": "POLICE", "control": "CONTROL ROOM", "info": "INFORMATION", "tower": "", "assembly": "ASSEMBLY\nPOINT"}.get(i.kind, "")
			_sign(n, text, Vector3(0, high, (0.09 if i.kind == "assembly" else 0.0) * (1.0 if r == 0.0 else -1.0)), r, 0.42 if i.kind != "assembly" else 0.24, Color(1, 1, 1) if i.kind == "assembly" else Color(s.c).lightened(0.15)).outline_size = 0 if i.kind == "assembly" else 18
	if i.kind in ["firstaid", "police", "info", "water", "toilet", "control"]:
		_lamp(n, Vector3(0, 2.9, d * 0.5 + 0.8), 8.0, 1.0)


## a small gable tent, open at the front
func _hut(k: Kit, w: float, d: float, high: float, roof: float, side: Color, top: Color) -> void:
	for x: float in [-1.0, 1.0]:
		k.box(Vector3(x * w * 0.5, 0, 0), Vector3(0.03, high, d), side)
		k.box(Vector3(x * w * 0.36, 0, d * 0.5), Vector3(w * 0.28, high, 0.03), side)
		var q := [Vector3(x * (w * 0.5 + 0.15), high - 0.05, -d * 0.5 - 0.15), Vector3(x * (w * 0.5 + 0.15), high - 0.05, d * 0.5 + 0.15), Vector3(0, high + roof, d * 0.5 + 0.15), Vector3(0, high + roof, -d * 0.5 - 0.15)]
		var nn := Vector3(x * roof, w * 0.5, 0).normalized()
		for u: float in [1.0, -1.0]:
			k.quad(q, nn * u, top, [Vector2(0, 0), Vector2(d, 0), Vector2(d, 2), Vector2(0, 2)])
			var t := Vector3(0, 0, u * d * 0.5)
			k.quad([Vector3(-w * 0.5, high - 0.05, 0) + t, Vector3(w * 0.5, high - 0.05, 0) + t, Vector3(0, high + roof, 0) + t, Vector3(0, high + roof, 0) + t], Vector3(0, 0, u), side, [Vector2(0, 0), Vector2(w, 0), Vector2(w * 0.5, roof), Vector2(w * 0.5, roof)])
	k.box(Vector3(0, 0, -d * 0.5), Vector3(w, high, 0.03), side)


## a van with a blue light, or a red fire engine: along z, front to -z
static func _car(kind: String) -> MeshInstance3D:
	if not _cars.has(kind):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		if kind == "ambulance":
			_van(s)
		else:
			_engine(s)
		s.generate_normals()
		s.index()
		_cars[kind] = s.commit()
	Vehicle.model("car", Color.WHITE).free()                 # makes the shared material
	var m := MeshInstance3D.new()
	m.mesh = _cars[kind]
	m.material_override = Vehicle.mat
	m.set_instance_shader_parameter("paint", Color(0.92, 0.92, 0.90) if kind == "ambulance" else Color(0.62, 0.03, 0.02))
	m.visibility_range_end = 900.0
	return m


static func _van(s: SurfaceTool) -> void:
	var r := 0.34
	var wheels := [Vector3(-1.75, r, r + 0.07), Vector3(1.55, r, r + 0.07)]
	var top := [[-2.62, 0.95], [-2.45, 1.12], [-1.75, 1.32], [-1.05, 2.18], [-0.75, 2.36], [2.60, 2.40], [2.70, 2.30]]
	var red := Color(0.62, 0.03, 0.02, 1.0)
	var b := Loft.new(s)
	b.build(-2.62, 2.70, func(z: float) -> PackedVector2Array:
		var w := Loft.curve([[-2.62, 0.72], [-2.50, 0.86], [-2.1, 0.94], [2.62, 0.95], [2.70, 0.90]], z)
		var y1 := Loft.curve(top, z, 0.04)
		var y0 := Loft.low(wheels, z, 0.30)
		var lean := clampf((y1 - 1.1) * 0.12, 0.0, 0.14)
		var sill := minf(1.25, y1 - 0.10)
		return PackedVector2Array([Vector2(w - 0.03, y0), Vector2(w, maxf(0.72, y0 + 0.015)), Vector2(w - 0.004, sill), Vector2(w - lean, y1 - 0.09), Vector2(w - lean - 0.10, y1), Vector2(0, y1 + 0.03)]), wheels)
	b.skin(func(z: float, j: int) -> Color: return Models.GLASS if j == 4 and z > -1.72 and z < -1.02 else Models.PAINT)
	b.cap(0, Models.PAINT)
	b.cap(1, Models.PAINT)
	b.arches(wheels, 0.30, Models.DARK, 0.02, Models.DARK)
	b.patch([-1.45, -1.05, -0.45, -0.45], 2.12, 2.90, Models.GLASS)
	b.patch([-0.20, -0.20, 1.00, 1.00], 2.15, 2.80, Models.GLASS)
	b.line([Vector2(-2.30, 1.30), Vector2(2.62, 1.30)], 0.075, red, 0.006, 0, 20)
	b.line([Vector2(-0.35, 0.2), Vector2(-0.35, 2.95)], 0.012, Models.DARK)
	b.line([Vector2(1.10, 0.2), Vector2(1.10, 2.95)], 0.012, Models.DARK)
	for x: float in [-1.0, 1.0]:
		for q: Array in [[Vector3(0.02, 0.30, 0.09)], [Vector3(0.02, 0.09, 0.30)]]:      # a green cross on the side
			Models._box(s, Vector3(x * 0.945, 1.50, 1.85), q[0], Color(0.05, 0.42, 0.20, 1.0))
		Models._disc(s, Vector3(x * 0.62, 0.78, -2.60), 0.11, Models.HEAD)
		Models._box(s, Vector3(x * 0.80, 0.95, 2.70), Vector3(0.06, 0.18, 0.02), Models.TAIL)
		for w: Vector3 in wheels:
			Models._wheel(s, Vector3(x * 0.82, r, w.x), r, 0.11, 0.60)
	Models._box(s, Vector3(0, 0.46, -2.66), Vector3(0.80, 0.10, 0.05), Models.DARK)
	Models._box(s, Vector3(0, 0.46, 2.72), Vector3(0.88, 0.10, 0.05), Models.DARK)
	Models._box(s, Vector3(0, 1.70, 2.70), Vector3(0.62, 0.36, 0.012), Models.GLASS)
	Models._box(s, Vector3(0, 2.46, -0.55), Vector3(0.60, 0.07, 0.13), Color(0.05, 0.15, 0.80, 0.2))
	Models._text(s, "AMBULANCE", Vector3(0, 1.17, -2.42), 0.20, red)
	Models._text(s, "AMBULANCE", Vector3(0, 1.15, 2.72), 0.22, red, true)


static func _engine(s: SurfaceTool) -> void:
	var r := 0.48
	var yellow := Color(0.85, 0.62, 0.05, 1.0)
	Models._hull(s, [[-3.70, 0.65, 2.55, 1.10, 1.02], [-3.60, 0.55, 2.72, 1.18, 1.08], [-1.95, 0.55, 2.78, 1.20, 1.10]], Models.PAINT, 0.10)
	Models._box(s, Vector3(0, 1.78, 0.95), Vector3(1.20, 0.98, 2.80), Models.PAINT)
	Models._box(s, Vector3(0, 0.66, 0.0), Vector3(0.95, 0.16, 3.55), Models.DARK)
	Models._box(s, Vector3(0, 1.98, -3.71), Vector3(0.94, 0.42, 0.02), Models.GLASS)
	Models._box(s, Vector3(0, 0.62, -3.74), Vector3(1.16, 0.14, 0.07), Models.CHROME)
	for x: float in [-1.0, 1.0]:
		Models._box(s, Vector3(x * 1.17, 2.0, -2.75), Vector3(0.02, 0.36, 0.55), Models.GLASS)
		Models._box(s, Vector3(x * 1.215, 1.02, 0.95), Vector3(0.012, 0.09, 2.78), yellow)
		for i in 4:
			Models._box(s, Vector3(x * 1.215, 1.90, -1.15 + i * 1.40), Vector3(0.012, 0.66, 0.60), Models.STEEL)
			for h in 6:
				Models._box(s, Vector3(x * 1.23, 1.35 + h * 0.22, -1.15 + i * 1.40), Vector3(0.006, 0.012, 0.58), Models.DARK)
		Models._disc(s, Vector3(x * 0.80, 1.05, -3.71), 0.14, Models.HEAD)
		Models._box(s, Vector3(x * 1.0, 1.05, 3.76), Vector3(0.08, 0.20, 0.02), Models.TAIL)
		Models._tube(s, Vector3(x * 0.24, 2.98, -2.4), Vector3(x * 0.24, 2.98, 3.6), 0.035, Models.STEEL)
		for w: float in [-2.75, 1.95]:
			Models._wheel(s, Vector3(x * 1.0, r, w), r, 0.16, 0.58, 22)
	for i in 16:
		Models._tube(s, Vector3(-0.24, 2.98, -2.2 + i * 0.38), Vector3(0.24, 2.98, -2.2 + i * 0.38), 0.02, Models.STEEL, 4)
	Models._box(s, Vector3(0, 2.92, -2.9), Vector3(0.75, 0.08, 0.14), Color(0.05, 0.15, 0.80, 0.2))
	Models._text(s, "FIRE", Vector3(0, 1.40, -3.74), 0.34, yellow)
	Models._text(s, "FIRE SERVICE", Vector3(0, 1.9, 3.77), 0.26, yellow, true)
