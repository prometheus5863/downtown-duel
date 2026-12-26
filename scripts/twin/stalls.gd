extends Node3D
## What stands at the edge of the shopping streets by day: carts with fruit, vegetables and peanuts, tea stalls, momos, sugarcane juice, with the
## people who run them and those who wait. Invented, but always the same ones at the same spots (the dice come from the street and the metre).
## They sell through trades.gd like any shop; "snack" is what you can have on the spot: [what, coins, health, how it was].

const Streets := preload("res://scripts/twin/streets.gd")
const Geo := preload("res://scripts/twin/geo.gd")
const Person := preload("res://scripts/twin/person.gd")
const Kit := preload("res://scripts/twin/kit.gd")
const KIND := {
	"fruit": {"job": "fruit seller", "name": "Fruit cart", "tab": "food", "board": 6, "snack": ["Half a dozen bananas (8 coins)", 8, 35.0, "Small, sweet ones. You eat two on the spot."]},
	"veg": {"job": "vegetable seller", "name": "Vegetable cart", "tab": "food", "board": 6},
	"tea": {"job": "tea seller", "name": "Tea stall", "tab": "food", "board": 8, "snack": ["A cup of chai (3 coins)", 3, 20.0, "Ginger, cardamom, far too much sugar. Perfect."]},
	"momo": {"job": "momo seller", "name": "Momo stall", "tab": "food", "board": 28, "snack": ["A plate of momos (10 coins)", 10, 45.0, "Eight of them, with red chutney. Your ears glow."]},
	"juice": {"job": "juice seller", "name": "Juice cart", "tab": "food", "board": 29, "snack": ["A glass of sugarcane juice (5 coins)", 5, 30.0, "With lemon and black salt, ice cold."]},
	"nuts": {"job": "peanut seller", "name": "Peanut cart", "tab": "food", "board": 6, "snack": ["A paper bag of peanuts (4 coins)", 4, 20.0, "Still warm from the sand. You leave a trail of shells."]}}
const FAR := 85.0
var world: Node3D
var player: Node3D
var game: Node3D
var most := 13
var list := {}                                      ## key -> node
var _spots: Array = []
var _spots_at := Vector2(1e9, 0)
var _t := 0.0
static var meshes := {}


func _ready() -> void:
	for k: String in KIND:
		for v in 3:
			make(k, v).free()


func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0 or player == null:
		return
	_t = 0.15
	var me := Vector2(player.global_position.x, player.global_position.z)
	var open: bool = game.light.hour > 7.7 and game.light.hour < 20.6
	for k: String in list.keys():
		if not open or Vector2(list[k].position.x, list[k].position.z).distance_to(me) > FAR + 15.0:
			list[k].queue_free()
			list.erase(k)
			break
	if not open:
		_spots_at = Vector2(1e9, 0)
		return
	if _spots_at.distance_to(me) > 20.0:
		_spots_at = me
		_look(me)
	while not _spots.is_empty() and list.size() < most:
		if _put(_spots.pop_front()):
			break


func clear() -> void:
	for k in list:
		list[k].queue_free()
	list.clear()
	_spots_at = Vector2(1e9, 0)


## is there a cart on this spot?
func taken(p: Vector2, r: float) -> bool:
	for k in list:
		if absf(list[k].position.x - p.x) < r + 0.6 and absf(list[k].position.z - p.y) < r + 0.6:
			return true
	return false


func _look(me: Vector2) -> void:
	_spots.clear()
	var c := Vector2i(floori(me.x / 256.0), floori(me.y / 256.0))
	for z in range(-1, 2):
		for x in range(-1, 2):
			for w: Dictionary in Streets.tile(world, c + Vector2i(x, z)):
				if w.kind < 0 or w.kind > 5 or w.w < 3.0 or w.len < 14.0:
					continue
				var h := hash(Vector2(w.p[0]) * 8.0 + Vector2(3, 5))
				var s := 6.0
				var i := 0
				while s < w.len - 6.0:
					i += 1
					var r := hash(h + i * 9151)
					s += 4.6 + float(r % 100) * 0.05
					var a: Array = game.traffic._at(w, s, true)
					var d: float = a[0].distance_to(me)
					var key := "%d_%d" % [h, i]
					if d < FAR and not list.has(key):
						_spots.append([d, w, a, r, key])
	_spots.sort_custom(func(a, b): return a[0] < b[0])


func _put(q: Array) -> bool:
	var r := int(q[3])
	if (r >> 8) % 100 >= mini(Streets.busy(world, q[2][0], 28.0) * 8, 72):
		return false
	var side := 1.0 if (r >> 16) % 2 == 0 or int(q[1].flags) & 4 else -1.0
	var u: Vector2 = q[2][1]
	var out := Vector2(u.y, -u.x) * side                          # from the middle of the street to its edge
	var at := Vector3.INF
	var tight := false                                            # no room behind the cart: the seller stands at its end
	for o: Array in [[1.35, false], [0.95, false], [0.55, false], [0.80, true], [0.42, true]]:      # beside the street, or with two wheels on it
		var p: Vector2 = q[2][0] + out * (float(q[1].w) * 0.5 + o[0])
		if _fits(p, out, o[0], o[1]):
			at = Vector3(p.x, Geo.height(p.x, p.y) + (0.02 if o[0] > 0.7 else 0.08), p.y)
			tight = o[1]
			break
	if at == Vector3.INF:
		return false
	var kind: String = ["fruit", "tea", "veg", "momo", "fruit", "nuts", "juice", "tea", "veg", "momo"][(r >> 4) % 10]
	if tight and kind == "tea":
		kind = "fruit"
	var n := make(kind, r % 3)
	add_child(n)
	n.position = at
	n.rotation.y = atan2(-out.x, -out.y)                          # the customers' side looks at the street
	list[q[4]] = n
	_people(n, kind, r, tight)
	return true


## still looking for places? (parked scooters wait until the carts stand)
func looking() -> bool:
	return not _spots.is_empty() and list.size() < most


func _fits(p: Vector2, out: Vector2, off: float, tight: bool) -> bool:
	if Streets.built_on(world, p) or Streets.built_on(world, p + out * (1.15 if not tight else 0.58)):
		return false
	var s := Streets.near(world, p.x, p.y, 7, 0)
	if not s.has("way") or s.d < float(s.way.w) * 0.5 + off - 0.35:      # stands on another street
		return false
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0, 1.3, 1.9) if not tight else Vector3(3.0, 1.3, 1.1)
	var qp := PhysicsShapeQueryParameters3D.new()
	qp.shape = shape
	var b := Basis(Vector3.UP, atan2(-out.x, -out.y))
	qp.transform = Transform3D(b, Vector3(p.x, Geo.height(p.x, p.y) + 0.87, p.y) + b * (Vector3(0, 0, -0.35) if not tight else Vector3(0.45, 0, 0)))
	qp.collision_mask = 1 | 8
	return get_world_3d().direct_space_state.intersect_shape(qp, 1).is_empty()


## the seller behind it, and sometimes somebody in front
func _people(n: Node3D, kind: String, r: int, tight := false) -> void:
	var seller := Person.make(r % 90001, "man" if r % 5 else "woman")
	n.add_child(seller)
	seller.position = Vector3(0.1 if kind != "tea" else -0.2, 0.06, -0.86 if kind != "tea" else -0.70)
	if tight:
		seller.position = Vector3(1.28, 0.02, -0.05)
		seller.rotation.y = -0.5
	Person.play(seller, "Idle_Talking" if r % 3 == 0 else "Idle")
	var k: Dictionary = KIND[kind]
	var t: Node3D = game.meet(seller, r % 90001, "keeper", null, -1, {"name": k.name, "real": false, "tab": k.tab, "board": k.board, "snack": k.get("snack", [])})
	t._job = k.job
	var guests: int = [0, 1, 1, 2][(r >> 9) % 4]
	for i in guests:
		var who := (r >> 3) % 80021 + i * 13
		var c := Person.make(who)
		n.add_child(c)
		if kind == "tea" and i == 0:
			c.position = Vector3(0.42, 0.02, 1.29)
			c.set_meta("sits", true)
			Person.play(c, "Sitting_Idle")
		else:
			c.position = Vector3(-0.45 + i * 0.95, 0.06, 0.94 + 0.10 * i)
			c.rotation.y = PI + (0.5 - i) * 0.5
			Person.play(c, "Idle_Talking" if (r >> 5) % 2 == 0 else "Idle")
		game.meet(c, who)


# ------------------------------------------------------------------ the carts. x along the street, z = towards it

static func make(kind: String, v: int) -> Node3D:
	var key := "%s%d" % [kind, v]
	if not meshes.has(key):
		var k := Kit.new()
		var r := RandomNumberGenerator.new()
		r.seed = hash(key)
		match kind:
			"tea": _tea(k, r)
			"momo": _momo(k, r)
			"juice": _juice(k, r)
			_: _cart(k, r, kind)
		meshes[key] = k.mesh()
	var n := MeshInstance3D.new()
	n.mesh = meshes[key]
	n.visibility_range_end = 130.0
	var b := StaticBody3D.new()
	b.collision_layer = 8
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.75, 1.0, 0.95 if kind != "tea" else 0.7)
	cs.shape = bx
	cs.position.y = 0.55
	b.add_child(cs)
	n.add_child(b)
	var words: String = {"tea": "CHAI", "momo": "MOMOS", "juice": "SUGARCANE JUICE"}.get(kind, "")
	if words != "":
		var l := Label3D.new()
		l.text = words
		l.font_size = 48
		l.pixel_size = 0.0040 if kind != "juice" else 0.0026
		l.outline_size = 0
		l.modulate = [Color(0.55, 0.04, 0.03), Color(0.95, 0.80, 0.20), Color(0.96, 0.95, 0.90)][["tea", "momo", "juice"].find(kind)]
		l.shaded = true
		l.double_sided = false
		l.position = {"tea": Vector3(0, 0.55, 0.292), "momo": Vector3(0, 0.60, 0.452), "juice": Vector3(0, 0.60, 0.452)}[kind]
		n.add_child(l)
	return n


static func _wheels(k: Kit, z: float, r := 0.30) -> void:
	for x: float in [-0.60, 0.60]:
		for e: float in [-z, z]:
			for i in 16:
				k.at = Transform3D(Basis(Vector3.BACK, TAU * i / 16.0), Vector3(x, r, e))
				k.box(Vector3(0, r - 0.045, 0), Vector3(r * 0.42, 0.045, 0.035), Kit.paint(Color(0.07, 0.07, 0.07), Kit.PLASTIC))
				if i % 2 == 0:
					k.box(Vector3(0, 0, 0), Vector3(0.007, r - 0.03, 0.007), Kit.paint(Color(0.7, 0.7, 0.7), Kit.STEEL))
			k.at = Transform3D()


## a flat wooden cart on four bicycle wheels: the thela
static func _thela(k: Kit, r: RandomNumberGenerator) -> float:
	var wood := Kit.paint([Color(0.42, 0.30, 0.18), Color(0.36, 0.24, 0.14), Color(0.20, 0.34, 0.40)][r.randi() % 3], Kit.WOOD)
	_wheels(k, 0.43)
	for z: float in [-0.43, 0.43]:
		k.box(Vector3(0, 0.29, z), Vector3(1.35, 0.03, 0.03), Kit.paint(Color(0.12, 0.12, 0.12), Kit.METAL))
		for x: float in [-0.60, 0.60]:
			k.box(Vector3(x, 0.30, z * 0.92), Vector3(0.05, 0.42, 0.05), wood)
	for i in 7:
		k.box(Vector3(-0.78 + i * 0.26, 0.72, 0), Vector3(0.245, 0.035, 0.98), wood)
	for z: float in [-0.49, 0.49]:
		k.box(Vector3(0, 0.70, z), Vector3(1.84, 0.10, 0.03), wood)
	for x: float in [-0.91, 0.91]:
		k.box(Vector3(x, 0.70, 0), Vector3(0.03, 0.10, 0.98), wood)
	return 0.755


## balls piled up on a w x d patch
static func _pile(k: Kit, r: RandomNumberGenerator, o: Vector3, w: float, d: float, ball: float, c: Color, c2: Color, layers := 3) -> void:
	for l in layers:
		var nx := maxi(int(w / (ball * 2.0)) - l, 1)
		var nz := maxi(int(d / (ball * 2.0)) - l, 1)
		for i in nx:
			for j in nz:
				if l < layers - 1 and i > 0 and j > 0 and i < nx - 1 and j < nz - 1:
					continue                                       # nobody sees the ones in the middle
				var p := o + Vector3((i - (nx - 1) * 0.5) * ball * 2.0, ball * 0.9 + l * ball * 1.45, (j - (nz - 1) * 0.5) * ball * 2.0)
				k.ball(p + Vector3(r.randf_range(-0.2, 0.2), 0, r.randf_range(-0.2, 0.2)) * ball, ball * r.randf_range(0.92, 1.08), Kit.paint(c.lerp(c2, r.randf()), Kit.PLASTIC), 7 if ball > 0.05 else 6, 4 if ball > 0.05 else 3)


static func _parasol(k: Kit, o: Vector3, high: float, wide: float, a: Color, b: Color) -> void:
	k.cyl(o, 0.02, 0.02, high, Kit.paint(Color(0.75, 0.75, 0.75), Kit.STEEL), 6)
	var t := o + Vector3.UP * high
	for i in 10:
		var p := Vector3(cos(TAU * i / 10.0), 0, sin(TAU * i / 10.0)) * wide
		var q := Vector3(cos(TAU * (i + 1) / 10.0), 0, sin(TAU * (i + 1) / 10.0)) * wide
		var y := Vector3.UP * wide * 0.36
		var c := Kit.paint(a if i % 2 else b, Kit.CLOTH)
		var uv := [Vector2(0, 0), Vector2(0.5, 0), Vector2(0.5, 0.05), Vector2(0, 0.05)]
		for up: float in [1.0, -1.0]:
			k.quad([t + p * 0.55 - y * 0.42, t + q * 0.55 - y * 0.42, t, t], ((p + q).normalized() * 0.4 + Vector3.UP) * up, c, uv)
			k.quad([t + p - y, t + q - y, t + q * 0.55 - y * 0.42, t + p * 0.55 - y * 0.42], ((p + q).normalized() * 0.6 + Vector3.UP) * up, c, uv)


static func _bulb(k: Kit, o: Vector3) -> void:
	k.box(o, Vector3(0.008, 0.25, 0.008), Kit.paint(Color(0.08, 0.08, 0.08), Kit.PLASTIC))
	k.ball(o - Vector3(0, 0.035, 0), 0.035, Kit.paint(Color(0.9, 0.92, 0.95), Kit.LAMP))


static func _scale(k: Kit, o: Vector3) -> void:                    # a balance with two pans
	var s := Kit.paint(Color(0.6, 0.6, 0.6), Kit.STEEL)
	k.box(o, Vector3(0.14, 0.02, 0.10), s)
	k.box(o, Vector3(0.015, 0.30, 0.015), s)
	k.box(o + Vector3(0, 0.29, 0), Vector3(0.36, 0.012, 0.012), s)
	for x: float in [-0.17, 0.17]:
		k.box(o + Vector3(x, 0.09, 0), Vector3(0.004, 0.20, 0.004), s)
		k.cyl(o + Vector3(x, 0.07, 0), 0.05, 0.075, 0.02, s, 10)


static func _cart(k: Kit, r: RandomNumberGenerator, kind: String) -> void:
	var y := _thela(k, r)
	var cloth: Color = Kit.FAB[r.randi() % Kit.FAB.size()]
	k.box(Vector3(0, y, 0), Vector3(1.78, 0.012, 0.92), Kit.paint(cloth.lightened(0.1), Kit.CLOTH))
	if kind == "nuts":
		k.cyl(Vector3(0, y + 0.01, 0.02), 0.44, 0.10, 0.20, Kit.paint(Color(0.66, 0.50, 0.30), Kit.PRINT), 18)
		k.cyl(Vector3(0, y + 0.20, 0.02), 0.075, 0.095, 0.10, Kit.paint(Color(0.45, 0.22, 0.13), Kit.CLAY), 12)
		k.cyl(Vector3(0, y + 0.295, 0.02), 0.07, 0.06, 0.015, Kit.paint(Color(0.9, 0.25, 0.05), Kit.LAMP), 10)
		for i in 5:
			k.cyl(Vector3(0.58 + 0.10 * (i % 2), y + 0.01, -0.30 + i * 0.13), 0.02, 0.045, 0.13, Kit.paint(Color(0.80, 0.78, 0.70), Kit.PAPER), 7)
		_pile(k, r, Vector3(-0.66, y + 0.01, 0.05), 0.34, 0.60, 0.028, Color(0.55, 0.34, 0.16), Color(0.70, 0.52, 0.30), 2)
		_scale(k, Vector3(0.55, y + 0.01, 0.34))
		_bulb(k, Vector3(-0.85, 1.55, -0.40))
		k.box(Vector3(-0.85, y, -0.44), Vector3(0.03, 1.05, 0.03), Kit.paint(Color(0.42, 0.30, 0.18), Kit.WOOD))
		return
	var what := [[Color(0.62, 0.05, 0.04), Color(0.72, 0.20, 0.08), 0.040], [Color(0.85, 0.40, 0.03), Color(0.90, 0.52, 0.06), 0.040], [Color(0.42, 0.55, 0.12), Color(0.55, 0.62, 0.18), 0.043], [Color(0.85, 0.66, 0.10), Color(0.80, 0.55, 0.10), 0.055], [Color(0.25, 0.05, 0.14), Color(0.35, 0.08, 0.20), 0.030], [Color(0.55, 0.10, 0.08), Color(0.70, 0.24, 0.10), 0.046]]
	if kind == "veg":
		what = [[Color(0.72, 0.08, 0.04), Color(0.80, 0.18, 0.06), 0.034], [Color(0.55, 0.40, 0.24), Color(0.64, 0.50, 0.32), 0.036], [Color(0.55, 0.16, 0.24), Color(0.62, 0.28, 0.32), 0.034], [Color(0.80, 0.78, 0.64), Color(0.88, 0.86, 0.74), 0.085], [Color(0.20, 0.38, 0.08), Color(0.30, 0.46, 0.12), 0.030], [Color(0.24, 0.06, 0.24), Color(0.32, 0.10, 0.30), 0.045]]
	var shift := r.randi() % 6
	for i in 6:
		var w: Array = what[(i + shift) % 6]
		var o := Vector3(-0.60 + (i % 3) * 0.60, y + 0.012, -0.23 + (i / 3) * 0.46)
		_pile(k, r, o, 0.52, 0.40, w[2], w[0], w[1], 2 if w[2] > 0.08 else (4 if w[2] < 0.032 else 3))
	if kind == "fruit":                                          # bananas hang from a pole over the cart
		for x: float in [-0.86, 0.86]:
			k.box(Vector3(x, y, -0.42), Vector3(0.03, 1.15, 0.03), Kit.paint(Color(0.45, 0.33, 0.20), Kit.WOOD))
		k.box(Vector3(0, y + 1.13, -0.42), Vector3(1.75, 0.03, 0.03), Kit.paint(Color(0.45, 0.33, 0.20), Kit.WOOD))
		for b in 4:
			for i in 9:
				var a := TAU * i / 9.0
				k.at = Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.55), Vector3(-0.55 + b * 0.36, y + 0.98 - 0.03 * (i % 3), -0.42))
				k.cyl(Vector3(0, -0.17, 0.02), 0.012, 0.020, 0.17, Kit.paint(Color(0.80, 0.62, 0.08).lerp(Color(0.60, 0.62, 0.14), r.randf() * 0.5), Kit.PLASTIC), 6)
			k.at = Transform3D()
			k.box(Vector3(-0.55 + b * 0.36, y + 0.96, -0.42), Vector3(0.008, 0.17, 0.008), Kit.paint(Color(0.4, 0.33, 0.2), Kit.ROPE))
		_bulb(k, Vector3(0.70, y + 0.86, -0.40))
	else:
		_parasol(k, Vector3(-0.75, 0.75, -0.38), 1.45, 1.15, [Color(0.60, 0.08, 0.06), Color(0.08, 0.22, 0.45), Color(0.10, 0.36, 0.20)][r.randi() % 3], Color(0.85, 0.72, 0.22))
	_scale(k, Vector3(0.70, y + 0.02, 0.36))


static func _tea(k: Kit, r: RandomNumberGenerator) -> void:
	var wood := Kit.paint([Color(0.40, 0.27, 0.16), Color(0.24, 0.38, 0.42), Color(0.48, 0.36, 0.22)][r.randi() % 3], Kit.WOOD)
	var steel := Kit.paint(Color(0.72, 0.73, 0.74), Kit.STEEL)
	var bamboo := Kit.paint(Color(0.58, 0.46, 0.27), Kit.WOOD)
	k.box(Vector3(0, 0, 0), Vector3(1.50, 0.84, 0.56), wood)
	k.box(Vector3(0, 0.84, 0), Vector3(1.60, 0.04, 0.64), Kit.paint(Color(0.55, 0.55, 0.53), Kit.STEEL))
	k.box(Vector3(0, 0.40, 0.283), Vector3(1.10, 0.30, 0.006), Kit.paint(Color(0.88, 0.80, 0.50), Kit.PLASTIC))
	# stove, pan, kettle, glasses, jars
	k.box(Vector3(-0.42, 0.88, 0.02), Vector3(0.50, 0.10, 0.34), Kit.paint(Color(0.16, 0.16, 0.17), Kit.METAL))
	k.cyl(Vector3(-0.54, 0.985, 0.02), 0.045, 0.055, 0.012, Kit.paint(Color(0.25, 0.45, 1.0), Kit.LAMP), 10)
	k.cyl(Vector3(-0.54, 1.00, 0.02), 0.085, 0.115, 0.10, steel, 14, false)
	k.cyl(Vector3(-0.54, 1.075, 0.02), 0.105, 0.105, 0.004, Kit.paint(Color(0.45, 0.27, 0.15), Kit.PLASTIC), 14)
	k.box(Vector3(-0.72, 1.06, 0.02), Vector3(0.16, 0.015, 0.02), Kit.paint(Color(0.08, 0.08, 0.08), Kit.PLASTIC))
	k.cyl(Vector3(-0.30, 0.985, 0.02), 0.095, 0.105, 0.09, Kit.paint(Color(0.46, 0.47, 0.48), Kit.STEEL), 14, false)
	k.cyl(Vector3(-0.30, 1.075, 0.02), 0.105, 0.045, 0.07, Kit.paint(Color(0.46, 0.47, 0.48), Kit.STEEL), 14)
	k.ball(Vector3(-0.30, 1.16, 0.02), 0.018, Kit.paint(Color(0.08, 0.08, 0.08), Kit.PLASTIC))
	k.at = Transform3D(Basis(Vector3.BACK, -0.75), Vector3(-0.21, 1.02, 0.02))
	k.cyl(Vector3.ZERO, 0.020, 0.012, 0.13, Kit.paint(Color(0.46, 0.47, 0.48), Kit.STEEL), 8)
	k.at = Transform3D()
	for i in 10:
		k.cyl(Vector3(0.02 + (i % 5) * 0.062, 0.88, 0.10 + (i / 5) * 0.075), 0.019, 0.026, 0.075, Kit.paint(Color(0.62, 0.66, 0.66) if i % 3 else Color(0.62, 0.40, 0.24), Kit.STEEL if i % 3 else Kit.PLASTIC), 8)
	for i in 4:
		var c: Color = [Color(0.74, 0.52, 0.26), Color(0.82, 0.66, 0.40), Color(0.60, 0.30, 0.12), Color(0.78, 0.60, 0.20)][i]
		k.cyl(Vector3(0.40 + (i % 2) * 0.19, 0.88, -0.14 + (i / 2) * 0.20), 0.075, 0.075, 0.17, Kit.paint(c, Kit.PRINT), 12)
		k.cyl(Vector3(0.40 + (i % 2) * 0.19, 1.05, -0.14 + (i / 2) * 0.20), 0.078, 0.070, 0.035, Kit.paint([Color(0.60, 0.08, 0.06), Color(0.10, 0.25, 0.50)][i % 2], Kit.PLASTIC), 12)
	# roof: a tarpaulin on four bamboo poles
	for x: float in [-0.98, 0.98]:
		k.box(Vector3(x, 0, 0.62), Vector3(0.045, 2.22, 0.045), bamboo)
		k.box(Vector3(x, 0, -1.02), Vector3(0.045, 1.98, 0.045), bamboo)
	var tarp := Kit.paint([Color(0.10, 0.24, 0.52), Color(0.62, 0.44, 0.08), Color(0.12, 0.34, 0.24)][r.randi() % 3], Kit.PLASTIC)
	var a := [Vector3(-1.10, 2.00, -1.12), Vector3(1.10, 1.98, -1.12), Vector3(1.10, 2.22, 0.78), Vector3(-1.10, 2.24, 0.78)]
	var uv := [Vector2(0, 0), Vector2(2.2, 0), Vector2(2.2, 1.9), Vector2(0, 1.9)]
	k.quad(a, Vector3(0, 1, -0.12), tarp, uv)
	k.quad(a, Vector3(0, -1, 0.12), tarp, uv)
	for i in 8:                                                  # its edge hangs down in waves
		var x0 := -1.10 + i * 0.275
		var drop := 0.17 + 0.05 * (i % 2)
		for e: float in [1.0, -1.0]:
			k.quad([Vector3(x0, 2.23 - drop, 0.79), Vector3(x0 + 0.275, 2.23 - drop, 0.79), Vector3(x0 + 0.275, 2.23, 0.78), Vector3(x0, 2.23, 0.78)], Vector3(0, 0, e), tarp, [Vector2(0, 0), Vector2(0.3, 0), Vector2(0.3, 0.2), Vector2(0, 0.2)])
	_bulb(k, Vector3(0.1, 1.80, 0.10))
	# bench, bucket, crate
	k.box(Vector3(0.10, 0.41, 0.98), Vector3(1.50, 0.04, 0.27), bamboo)
	for x: float in [-0.55, 0.75]:
		for z: float in [0.88, 1.08]:
			k.box(Vector3(x, 0, z), Vector3(0.045, 0.41, 0.045), bamboo)
	k.cyl(Vector3(-0.95, 0, 0.30), 0.11, 0.145, 0.27, Kit.paint(Color(0.10, 0.28, 0.52), Kit.PLASTIC), 14, false)
	k.cyl(Vector3(0.62, 0.0, -0.62), 0.155, 0.155, 0.52, Kit.paint(Color(0.62, 0.08, 0.06), Kit.METAL), 14)
	k.cyl(Vector3(0.62, 0.52, -0.62), 0.10, 0.10, 0.09, Kit.paint(Color(0.62, 0.08, 0.06), Kit.METAL), 10)


static func _stand(k: Kit, c: Color) -> void:                      # a closed steel counter on wheels
	_wheels(k, 0.36, 0.20)
	k.box(Vector3(0, 0.30, 0), Vector3(1.60, 0.62, 0.86), Kit.paint(c, Kit.METAL))
	k.box(Vector3(0, 0.92, 0), Vector3(1.68, 0.035, 0.94), Kit.paint(Color(0.72, 0.73, 0.74), Kit.STEEL))
	for y: float in [0.31, 0.89]:
		k.box(Vector3(0, y, 0.434), Vector3(1.60, 0.025, 0.008), Kit.paint(Color(0.86, 0.72, 0.24), Kit.METAL))


static func _momo(k: Kit, r: RandomNumberGenerator) -> void:
	_stand(k, [Color(0.52, 0.06, 0.05), Color(0.60, 0.10, 0.05), Color(0.10, 0.26, 0.40)][r.randi() % 3])
	var alu := Kit.paint(Color(0.68, 0.69, 0.70), Kit.STEEL)
	k.box(Vector3(-0.42, 0.955, 0), Vector3(0.52, 0.09, 0.50), Kit.paint(Color(0.15, 0.15, 0.16), Kit.METAL))
	for i in 4:                                                  # steamers, one on the other
		k.cyl(Vector3(-0.42, 1.045 + i * 0.105, 0), 0.215, 0.215, 0.088, alu, 18)
		k.cyl(Vector3(-0.42, 1.133 + i * 0.105, 0), 0.225, 0.225, 0.017, alu, 18)
	k.cyl(Vector3(-0.42, 1.465, 0), 0.215, 0.06, 0.09, alu, 18)
	k.ball(Vector3(-0.42, 1.57, 0), 0.022, Kit.paint(Color(0.08, 0.08, 0.08), Kit.PLASTIC))
	for i in 3:
		k.cyl(Vector3(0.10 + i * 0.19, 0.955, 0.26), 0.055, 0.08, 0.02, Kit.paint(Color(0.82, 0.82, 0.78), Kit.PAPER), 12)
		for j in 5:
			k.ball(Vector3(0.10 + i * 0.19 + cos(j * 1.257) * 0.038, 0.988, 0.26 + sin(j * 1.257) * 0.038), 0.021, Kit.paint(Color(0.86, 0.82, 0.70), Kit.PLASTIC))
	for i in 2:
		k.cyl(Vector3(0.22 + i * 0.24, 0.955, -0.10), 0.075, 0.085, 0.12, alu, 14, false)
		k.cyl(Vector3(0.22 + i * 0.24, 1.06, -0.10), 0.08, 0.08, 0.004, Kit.paint([Color(0.62, 0.07, 0.03), Color(0.72, 0.60, 0.36)][i], Kit.PLASTIC), 14)
	k.cyl(Vector3(0.70, 0.955, 0.10), 0.04, 0.03, 0.18, Kit.paint(Color(0.55, 0.06, 0.04), Kit.PLASTIC), 10)
	_parasol(k, Vector3(0.74, 0.92, -0.38), 1.35, 1.25, Color(0.60, 0.08, 0.06), Color(0.86, 0.80, 0.62))
	_bulb(k, Vector3(0.62, 1.78, -0.28))


static func _juice(k: Kit, r: RandomNumberGenerator) -> void:
	_stand(k, [Color(0.08, 0.34, 0.16), Color(0.10, 0.40, 0.30), Color(0.52, 0.40, 0.06)][r.randi() % 3])
	var green := Kit.paint(Color(0.06, 0.30, 0.14), Kit.METAL)
	k.box(Vector3(-0.35, 0.955, -0.05), Vector3(0.34, 0.52, 0.36), green)
	for y: float in [1.12, 1.25, 1.36]:                          # the rollers
		k.at = Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(-0.35, y, -0.02))
		k.cyl(Vector3(0, 0, 0), 0.05, 0.05, 0.30, Kit.paint(Color(0.70, 0.70, 0.70), Kit.STEEL), 12)
	k.at = Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(-0.56, 1.24, -0.05))
	k.cyl(Vector3(0, 0, 0), 0.27, 0.27, 0.05, Kit.paint(Color(0.55, 0.06, 0.05), Kit.METAL), 22)
	k.cyl(Vector3(0, 0.05, 0), 0.05, 0.05, 0.05, Kit.paint(Color(0.70, 0.70, 0.70), Kit.STEEL), 10)
	k.at = Transform3D()
	k.box(Vector3(-0.35, 0.99, 0.20), Vector3(0.14, 0.03, 0.18), Kit.paint(Color(0.7, 0.7, 0.7), Kit.STEEL))
	k.cyl(Vector3(-0.35, 0.955, 0.34), 0.07, 0.085, 0.14, Kit.paint(Color(0.7, 0.7, 0.7), Kit.STEEL), 14, false)
	k.cyl(Vector3(-0.35, 1.07, 0.34), 0.08, 0.08, 0.004, Kit.paint(Color(0.52, 0.55, 0.20), Kit.PLASTIC), 14)
	for i in 16:                                                 # sugarcane leaning at the side
		k.at = Transform3D(Basis(Vector3.BACK, 0.20 + 0.012 * (i % 4)) * Basis(Vector3.RIGHT, 0.05 * ((i % 5) - 2)), Vector3(0.98 + 0.045 * (i % 3), 0.02, -0.30 + i * 0.036))
		k.cyl(Vector3.ZERO, 0.017, 0.015, 1.9 + 0.2 * r.randf(), Kit.paint(Color(0.42, 0.44, 0.16).lerp(Color(0.40, 0.18, 0.20), r.randf() * 0.6), Kit.PLASTIC), 6)
	k.at = Transform3D()
	for i in 6:
		k.cyl(Vector3(0.10 + (i % 3) * 0.09, 0.955, 0.22 + (i / 3) * 0.10), 0.026, 0.034, 0.12, Kit.paint(Color(0.66, 0.70, 0.70), Kit.STEEL), 9)
	_pile(k, r, Vector3(0.58, 0.955, 0.20), 0.24, 0.30, 0.026, Color(0.76, 0.68, 0.12), Color(0.62, 0.64, 0.16), 3)
	k.box(Vector3(0.48, 0.955, -0.22), Vector3(0.46, 0.26, 0.30), Kit.paint(Color(0.10, 0.28, 0.52), Kit.PLASTIC))
	_bulb(k, Vector3(0.0, 1.62, -0.36))
	k.box(Vector3(0.0, 0.95, -0.40), Vector3(0.03, 0.95, 0.03), Kit.paint(Color(0.42, 0.30, 0.18), Kit.WOOD))
