extends Node3D
## Cars, scooters, rickshaws and people around you. They follow the real streets (left side, as in India), slow down for what's in front of
## them and for you, and leave when you're far away. Crowds follow the shops: busy bazaars, quiet lanes, tractors between the fields.

const Streets := preload("res://scripts/twin/streets.gd")
const Vehicle := preload("res://scripts/twin/vehicle.gd")
const Models := preload("res://scripts/twin/vehicle_models.gd")
const Person := preload("res://scripts/twin/person.gd")
const Geo := preload("res://scripts/twin/geo.gd")
const COLORS := [Color(0.75, 0.75, 0.75), Color(0.70, 0.70, 0.68), Color(0.32, 0.33, 0.35), Color(0.06, 0.06, 0.07), Color(0.45, 0.05, 0.05), Color(0.07, 0.13, 0.30), Color(0.40, 0.33, 0.24), Color(0.10, 0.28, 0.35)]
var world: Node3D
var player: Node3D
var game: Node3D                                  ## game.gd: makes the people in the street talk
var max_cars := 34
var max_people := 44
var max_parked := 44
var parked := {}                                  ## key -> node, vehicles left in front of the shops
var _spots: Array = []
var _spots_at := Vector2(1e9, 0)
var cars: Array = []                              ## {n, way, fwd, s, v, want, len, kind, body}
var walkers: Array = []
var hour := 10.0
var _t := 0.0
var _n := 0
var _n_frame := 0
var _fresh := 4.0                                 ## while the curtain is down people may appear anywhere
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = 77
	Person.setup()
	for k: String in Vehicle.KIND:                     # all bodies now, not when the first bus comes round the corner
		Models.get_mesh(k)


func _process(dt: float) -> void:
	if player == null:
		return
	var me := Vector2(player.global_position.x, player.global_position.z)
	_t -= dt
	_n_frame += 1
	_fresh -= dt
	if _t <= 0.0:
		_t = 0.12
		var busy := 1.0 if hour > 7.5 and hour < 21.0 else 0.25
		if cars.size() < int(max_cars * busy):
			_spawn_car(me)
		if walkers.size() < int(max_people * busy):
			_spawn_walker(me)
		_park(me)
	for i in range(cars.size() - 1, -1, -1):
		if not _move(cars[i], dt, me):
			cars[i].n.queue_free()
			cars.remove_at(i)
	for i in range(walkers.size() - 1, -1, -1):
		var w: Dictionary = walkers[i]
		w.dt = w.get("dt", 0.0) + dt
		if not w.new and (_n_frame + i) % 3 and w.get("far", false):      # those far off take three steps at once
			continue
		if not _walk(w, w.dt, me):
			w.n.queue_free()
			walkers.remove_at(i)
		w.dt = 0.0


func clear() -> void:
	for a in cars + walkers:
		a.n.queue_free()
	for k in parked:
		parked[k].queue_free()
	cars.clear()
	walkers.clear()
	parked.clear()
	_spots_at = Vector2(1e9, 0)
	_fresh = 4.0


## a random bit of street between lo and hi metres away; big roads and shop streets are the likely ones
func _way_near(me: Vector2, lo: float, hi: float, most: int, crowd := false) -> Dictionary:
	var best := {}
	var top := 0.0
	for i in 7:
		var a := rng.randf() * TAU
		var p := me + Vector2(cos(a), sin(a)) * rng.randf_range(lo, hi)
		var s := Streets.near(world, p.x, p.y, most, 0)
		if not s.has("way") or s.d > 45.0 or s.p.distance_to(me) < lo * 0.8:
			continue
		var kind: int = mini(s.way.kind, 6)
		var w: float = [5.0, 8.0, 5.0, 4.0, 1.4, 0.5, 0.25][kind] if not crowd else (1.0 + Streets.busy(world, s.p) * 1.2 + (1.0 if kind in [1, 2, 3] else 0.0))
		w *= pow(rng.randf(), 0.7)
		if w > top:
			top = w
			best = s
	return best


func _spawn_car(me: Vector2) -> void:
	var far := cars.size() > max_cars / 3
	var s := _way_near(me, 80.0 if far else 30.0, 230.0 if far else 110.0, 5 if rng.randf() < 0.35 else 4)
	if s.is_empty() or s.way.w < 2.8:
		return
	var big: bool = s.way.kind <= 2
	var r := rng.randf()
	var k := "scooter"
	if big:
		k = "bike" if r < 0.27 else ("scooter" if r < 0.46 else ("car" if r < 0.68 else ("jeep" if r < 0.77 else ("rickshaw" if r < 0.85 else ("tempo" if r < 0.90 else ("truck" if r < 0.95 else "bus"))))))
	else:
		k = "bike" if r < 0.30 else ("scooter" if r < 0.56 else ("cycle" if r < 0.68 else ("car" if r < 0.80 else ("rickshaw" if r < 0.90 else "tractor"))))
	var info: Array = Vehicle.KIND[k]
	_n += 1
	var n := Vehicle.model(k, Color(0.10, 0.32, 0.55) if k == "rickshaw" and r < 0.86 else (Color(0.12, 0.36, 0.16) if k == "rickshaw" else (Color(0.62, 0.10, 0.06) if k == "tractor" else (Color(0.62, 0.42, 0.10) if k == "truck" else COLORS[rng.randi() % COLORS.size()]))))
	add_child(n)
	Vehicle.light_up(n, k)
	var rider: Node3D = Vehicle.rider(k, _n * 31 + 7, "driver" if rng.randf() < 0.75 or k in ["rickshaw", "tractor"] else "woman")
	if rider:
		n.add_child(rider)
	if k == "rickshaw":
		for q in rng.randi_range(0, 2):
			var p := Person.make(_n * 57 + q)
			p.position = Vector3(-0.2 + 0.4 * q, 0.08, 0.92)
			p.rotation.y = PI
			var ap: AnimationPlayer = p.find_children("*", "AnimationPlayer", true, false)[0]
			ap.play("Sitting_Idle")
			n.add_child(p)
	var b := AnimatableBody3D.new()
	b.sync_to_physics = false
	b.collision_layer = 8
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(info[4] * 2.0, 1.4, info[5] * 2.0)
	cs.shape = bx
	cs.position.y = 0.9
	b.add_child(cs)
	n.add_child(b)
	var fwd: bool = rng.randf() < 0.5 or s.way.flags & 4 != 0
	var c := {"n": n, "way": s.way, "fwd": fwd, "s": _along(s, fwd), "v": 0.0, "kind": k, "half": info[5], "want": minf(info[0] * 0.8, [19.0, 15.0, 13.0, 11.0, 8.5, 6.5][mini(s.way.kind, 5)]) * rng.randf_range(0.75, 1.1), "yaw": null, "y": 0.0}
	c.v = c.want * 0.7
	cars.append(c)
	_place(c, 1.0)


func _along(s: Dictionary, fwd: bool) -> float:
	var l := 0.0
	for i in s.seg:
		l += s.way.p[i].distance_to(s.way.p[i + 1])
	l += s.way.p[s.seg].distance_to(s.p)
	return l if fwd else s.way.len - l


## scooters, motorcycles, now and then a car, left at the edge of shopping streets. Always the same ones at the same spots.
func _park(me: Vector2) -> void:
	if _spots_at.distance_to(me) > 25.0:
		_spots_at = me
		_spots.clear()
		var c := Vector2i(floori(me.x / 256.0), floori(me.y / 256.0))
		for z in range(-1, 2):
			for x in range(-1, 2):
				for w in Streets.tile(world, c + Vector2i(x, z)):
					if w.kind < 1 or w.kind > 6 or w.w < 2.6:
						continue
					var h := hash(Vector2(w.p[0]) * 8.0)
					var s := 5.0
					var i := 0
					while s < w.len - 5.0:
						i += 1
						var r := hash(h + i * 7717)
						s += 2.4 + float(r % 100) * 0.05
						if (r >> 8) % 100 < 45:
							var a := _at(w, s, true)
							if a[0].distance_to(me) < 115.0:
								_spots.append([a[0].distance_to(me), w, a, r, "%d_%d" % [h, i]])
		_spots.sort_custom(func(a, b): return a[0] < b[0])
		for k in parked.keys():
			if Vector2(parked[k].position.x, parked[k].position.z).distance_to(me) > 150.0:
				parked[k].queue_free()
				parked.erase(k)
	if game and game.stalls.looking():
		return
	var space := get_world_3d().direct_space_state
	var n := 0
	while not _spots.is_empty() and parked.size() < max_parked and n < 4:
		n += 1
		var q: Array = _spots.pop_front()
		if parked.has(q[4]) or (Streets.busy(world, q[2][0], 26.0) == 0 and int(q[3]) % 9 > 0):
			continue
		var side := 1.0 if (int(q[3]) >> 16) % 2 == 0 or int(q[1].flags) & 4 else -1.0        # one way: the divider is on the right
		var u: Vector2 = q[2][1]
		var v := Vector2(u.y, -u.x) * side
		var r: int = (int(q[3]) >> 4) % 100
		var k := "scooter" if r < 40 else ("bike" if r < 78 else ("cycle" if r < 88 else ("car" if r < 95 else "rickshaw")))
		var long: bool = k in ["car", "rickshaw"]
		var p: Vector2 = q[2][0] + v * (float(q[1].w) * 0.5 + (0.75 if long else 0.95))
		var at := Vector3(p.x, Geo.height(p.x, p.y) + 0.1, p.y)
		var shape := SphereShape3D.new()
		shape.radius = 0.95 if long else 0.7
		var qp := PhysicsShapeQueryParameters3D.new()
		qp.shape = shape
		qp.transform = Transform3D(Basis(), at + Vector3.UP * 1.3)
		qp.collision_mask = 1 | 8
		if not space.intersect_shape(qp, 1).is_empty() or Streets.built_on(world, p):
			continue
		var m := Vehicle.model(k, COLORS[(int(q[3]) >> 12) % COLORS.size()])
		add_child(m)
		m.position = at
		m.rotation.y = atan2(-u.x, -u.y) + (0.0 if long else side * (0.9 + (r % 10) * 0.06))
		if not long:
			m.rotation.z = 0.14 * side
		var b := StaticBody3D.new()
		b.collision_layer = 8
		b.collision_mask = 0
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		var info: Array = Vehicle.KIND[k]
		bx.size = Vector3(info[4] * 2.0, 1.2, info[5] * 2.0)
		cs.shape = bx
		cs.position.y = 0.7
		b.add_child(cs)
		m.add_child(b)
		parked[q[4]] = m


## point and direction at distance s along a way, seen in the travel direction
static func _at(w: Dictionary, s: float, fwd: bool) -> Array:
	var l: float = s if fwd else w.len - s
	var p: PackedVector2Array = w.p
	for i in p.size() - 1:
		var d := p[i].distance_to(p[i + 1])
		if l <= d or i == p.size() - 2:
			var u := (p[i + 1] - p[i]) / maxf(d, 0.01)
			return [p[i] + u * clampf(l, 0.0, d), u if fwd else -u]
		l -= d
	return [p[0], Vector2.RIGHT]


func _move(c: Dictionary, dt: float, me: Vector2) -> bool:
	var pos := Vector2(c.n.position.x, c.n.position.z)
	var d := pos.distance_to(me)
	if d > 330.0:
		return false
	var dir: Vector2 = c.get("dir", Vector2.UP)
	c.scan = c.get("scan", 0.0) - dt                   # look ahead ten times a second
	if c.scan <= 0.0:
		c.scan = rng.randf_range(0.08, 0.12)
		c.room = _room(c, pos, dir, me)
	else:
		c.room -= c.v * dt * 0.5
	var room: float = c.room
	var bend: float = c.get("bend", 0.0)
	var go: float = minf(c.want / (1.0 + bend * 3.0), sqrt(maxf(room, 0.0) * 5.0))
	c.v = move_toward(c.v, go, (2.2 if go > c.v else 7.0) * dt)
	c.stuck = c.get("stuck", 0.0) + dt if c.v < 0.2 else 0.0
	if c.stuck > 12.0 and d > 45.0:
		return false
	c.s += c.v * dt
	if c.s >= c.way.len:
		var end: Vector2 = c.way.p[-1] if c.fwd else c.way.p[0]
		var on := Streets.onward(end, c.way)
		var ok := []
		for e in on:
			if e[0].kind <= 6 and (e[1] == 0 or e[0].flags & 4 == 0):
				var u: Vector2 = _at(e[0], 0.5, e[1] == 0)[1]
				if u.dot(dir) > -0.5:
					ok.append([e, (u.dot(dir) + 1.0) * (1.6 if e[0].kind == c.way.kind else 1.0) * rng.randf_range(0.6, 1.4)])
		if ok.is_empty():
			if d > 60.0:
				return false
			c.s = 0.0                                          # end of the street: turn round
			c.fwd = not c.fwd
		else:
			ok.sort_custom(func(a, b): return a[1] > b[1])
			c.s -= c.way.len
			c.way = ok[0][0][0]
			c.fwd = ok[0][0][1] == 0
			c.want = minf(Vehicle.KIND[c.kind][0] * 0.8, [19.0, 15.0, 13.0, 11.0, 8.5, 6.5, 5.0][mini(c.way.kind, 6)]) * rng.randf_range(0.75, 1.1)
	_place(c, dt)
	return true


## free road ahead (m)
func _room(c: Dictionary, pos: Vector2, dir: Vector2, me: Vector2) -> float:
	var room := 60.0
	for o in cars:
		if not is_same(o, c):
			var q: Vector2 = Vector2(o.n.position.x, o.n.position.z) - pos
			var f := q.dot(dir)
			if f > 0.0 and f < 30.0 and absf(q.cross(dir)) < 1.7 and o.get("dir", dir).dot(dir) > -0.3:
				room = minf(room, f - o.half - c.half - 1.2)
	var q := me - pos
	var f := q.dot(dir)
	if f > 0.0 and f < 26.0 and absf(q.cross(dir)) < 1.9:
		room = minf(room, f - c.half - 1.8)
	for w in walkers:
		q = Vector2(w.n.position.x, w.n.position.z) - pos
		f = q.dot(dir)
		if f > 0.0 and f < 12.0 and absf(q.cross(dir)) < 1.0:
			room = minf(room, f - c.half - 1.0)
	for b in game.beasts.list if game else []:
		q = Vector2(b.n.position.x, b.n.position.z) - pos
		f = q.dot(dir)
		if f > 0.0 and f < 16.0 and absf(q.cross(dir)) < 1.35:
			room = minf(room, f - c.half - 1.7)
	return room


func _place(c: Dictionary, dt: float) -> void:
	var a := _at(c.way, c.s, c.fwd)
	var b := _at(c.way, minf(c.s + 5.0 + c.v * 0.5, c.way.len), c.fwd)
	var u: Vector2 = a[1]
	var side := Vector2(u.y, -u.x)                       # left of the travel direction (x east, z south)
	var off: float = 0.0 if c.way.flags & 4 and c.way.w < 5.0 else clampf(c.way.w * 0.25, 0.7, 2.4)
	var p: Vector2 = a[0] + side * off
	c.bend = 1.0 - clampf(u.dot(b[1]), 0.0, 1.0)
	c.dir = u
	var y := Geo.height(p.x, p.y) + 0.14
	var yaw := atan2(-u.x, -u.y)
	c.yaw = yaw if c.yaw == null else lerp_angle(c.yaw, yaw, 1.0 - exp(-6.0 * dt))
	var at := Vector3(p.x, y, p.y)
	c.n.position = at if dt >= 1.0 or c.n.position.distance_to(at) > 12.0 else c.n.position.lerp(at, 1.0 - exp(-14.0 * dt))
	var l: float = c.half
	var fw := Vector3(-sin(c.yaw), 0, -cos(c.yaw))
	var pitch := atan2(Geo.height(p.x + fw.x * l, p.y + fw.z * l) - Geo.height(p.x - fw.x * l, p.y - fw.z * l), l * 2.0)
	c.n.rotation = Vector3(pitch, c.yaw, 0)


func _spawn_walker(me: Vector2) -> void:
	var close := 0
	for w in walkers:
		close += 1 if Vector2(w.n.position.x, w.n.position.z).distance_squared_to(me) < 2500.0 else 0
	var near := close < max_people / 2
	var s := _way_near(me, 9.0 if near else 40.0, 50.0 if near else 105.0, 6, true)
	if s.is_empty() or (_fresh <= 0.0 and _seen(s.p)):
		return
	var shops := Streets.busy(world, s.p)
	if rng.randf() > 0.12 + shops * 0.12:
		return
	_n += 1
	var group := 1 if rng.randf() < 0.6 else 2
	var fwd := rng.randf() < 0.5
	var pace := rng.randf_range(0.95, 1.45)
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	if int(s.way.flags) & 4:                             # one way: on the side of the houses, not along the divider
		side = 1.0 if fwd else -1.0
	var stands := rng.randf() < 0.32
	for g in group:
		var n := Person.make(_n * 91 + g * 17)
		add_child(n)
		var ap: AnimationPlayer = n.find_children("*", "AnimationPlayer", true, false)[0]
		var clip: String = ("Idle_Talking" if group == 2 or rng.randf() < 0.3 else "Idle") if stands else "Walk"
		ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		ap.play(clip, -1, pace / 1.35 if not stands else 1.0)
		ap.seek(rng.randf() * 2.0, true)
		walkers.append({"talk": game.meet(n, _n * 91 + g * 17) if game else null, "n": n, "way": s.way, "fwd": fwd, "s": _along(s, fwd) - g * 0.15, "v": 0.0 if stands else pace, "off": side * (s.way.w * 0.5 + (0.7 if s.way.kind < 5 else 0.1) + g * 0.75), "face": (g * PI + rng.randf_range(-0.5, 0.5)) if group == 2 else rng.randf() * TAU, "ap": ap, "new": true})


## would you see somebody appear there?
func _seen(p: Vector2) -> bool:
	var v: Vector3 = Vector3(p.x, player.global_position.y, p.y) - player.camera.global_position
	return v.length() < 46.0 and v.normalized().dot(-player.camera.global_basis.z) > 0.5


## a parked vehicle or a cart
func _stuff_at(p: Vector2) -> bool:
	for k in parked:
		var q: Vector3 = parked[k].position
		if absf(q.x - p.x) < 0.8 and absf(q.z - p.y) < 0.8:
			return true
	return game != null and game.stalls.taken(p, 0.35)


func _walk(w: Dictionary, dt: float, me: Vector2) -> bool:
	var pos := Vector2(w.n.position.x, w.n.position.z)
	w.far = pos.distance_to(me) > 45.0
	if not w.new and pos.distance_to(me) > 118.0:
		return false
	if w.talk and w.talk.talking:
		w.n.rotation.y = lerp_angle(w.n.rotation.y, atan2(me.x - pos.x, me.y - pos.y), 1.0 - exp(-6.0 * dt))
		return true
	w.s += w.v * dt
	if w.s >= w.way.len:
		var on := Streets.onward(w.way.p[-1] if w.fwd else w.way.p[0], w.way)
		if on.is_empty():
			w.fwd = not w.fwd
			w.s = 0.0
		else:
			var e: Array = on[rng.randi() % on.size()]
			w.s = 0.0
			w.way = e[0]
			w.fwd = e[1] == 0
			w.off = signf(w.off) * (w.way.w * 0.5 + 0.5)
		if int(w.way.flags) & 4:
			w.off = absf(w.off) * (1.0 if w.fwd else -1.0)
	var a := _at(w.way, w.s, w.fwd)
	var u: Vector2 = a[1]
	w.look = w.get("look", 0.0) - dt
	if w.look <= 0.0:                                    # houses reach into narrow lanes: walk closer to the middle there
		w.look = 0.3
		var ahead := _at(w.way, minf(w.s + w.v * 1.2, w.way.len), w.fwd)
		w.k = 0.0
		for k: float in [1.0, 0.7, 0.4]:
			var v: Vector2 = Vector2(ahead[1].y, -ahead[1].x) * (w.off * k + signf(w.off) * 0.25)
			if not Streets.built_on(world, ahead[0] + v) and not _stuff_at(ahead[0] + v) and (w.v > 0.0 or not (Streets.built_on(world, a[0] + v) or _stuff_at(a[0] + v))):
				w.k = k
				break
	var p: Vector2 = a[0] + Vector2(u.y, -u.x) * w.off * w.k
	var push := pos - me                                 # step aside for the player
	if push.length() < 1.1 and w.v > 0.0:
		p += push.normalized() * (1.1 - push.length())
	var at := Vector3(p.x, Geo.height(p.x, p.y) + 0.08, p.y)
	if w.new:
		w.n.position = at
		w.n.rotation.y = atan2(u.x, u.y) if w.v > 0.0 else w.face
		w.new = false
	else:
		w.n.position = w.n.position.lerp(at, 1.0 - exp(-5.0 * dt))
		if w.v > 0.0:
			w.n.rotation.y = lerp_angle(w.n.rotation.y, atan2(u.x, u.y), 1.0 - exp(-5.0 * dt))
	return true
