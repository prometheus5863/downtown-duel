extends Node3D
## Cows on the road, dogs outside the shops, buffaloes and goats around the villages. They lie, graze, stand about and stroll; cars wait for them.

const Geo := preload("res://scripts/twin/geo.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const Animal := preload("res://scripts/twin/animal.gd")
const LINES := {"cow": ["It breathes out slowly and leans into your hand.", "It looks at you with very long lashes.", "Its forehead is warm from the sun."], "buffalo": ["It snorts. That was probably a thank you.", "It doesn't move at all. You feel accepted."],
	"goat": ["It tries to eat your sleeve.", "It bleats and wants more."], "dog": ["Its tail goes round and round.", "It rolls over. There's no way past that belly.", "It decides that you're a good one."]}
const EATS := {"cow": ["vegetables", "wheat", "sugarcane", "bread"], "buffalo": ["sugarcane", "vegetables", "wheat"], "goat": ["vegetables", "herbs", "berries"], "dog": ["bread", "milk", "fish", "eggs"]}

var world: Node3D
var player: Node3D
var game: Node3D
var most := 13
var list: Array = []                                ## {n, kind, do, t, goal, v, step, yaw, head, lie, size, along}
var rng := RandomNumberGenerator.new()
var _t := 0.0


func _ready() -> void:
	rng.seed = 41
	Animal.setup()


func clear() -> void:
	for b in list:
		b.n.queue_free()
	list.clear()


func _process(dt: float) -> void:
	if player == null:
		return
	var me := Vector2(player.global_position.x, player.global_position.z)
	_t -= dt
	if _t <= 0.0:
		_t = 0.25
		if list.size() < most:
			_spawn(me)
	for i in range(list.size() - 1, -1, -1):
		var b: Dictionary = list[i]
		if Vector2(b.n.position.x, b.n.position.z).distance_to(me) > 160.0:
			b.n.queue_free()
			list.remove_at(i)
		else:
			_live(b, dt, me)


func _spawn(me: Vector2) -> void:
	var a := rng.randf() * TAU
	var far := rng.randf_range(16.0, 60.0) if list.size() < most / 2 else rng.randf_range(45.0, 120.0)
	var p := me + Vector2(cos(a), sin(a)) * far
	if not Geo.inside(p.x, p.y, 60.0):
		return
	var on := Geo.ground(p.x, p.y)
	var s := Streets.near(world, p.x, p.y, 6, 0)
	var shops := Streets.busy(world, p, 50.0)
	var k := ""
	var n := 1
	var do_ := "stand"
	if s.has("way") and s.d < 9.0 and shops > 0:                     # in the bazaar: a cow at the kerb, dogs asleep in the shade
		k = "cow" if rng.randf() < 0.42 else "dog"
		if k == "cow" and s.way.w < 3.4:
			return
		var u: Vector2 = s.dir
		p = s.p + Vector2(u.y, -u.x) * (1.0 if rng.randf() < 0.5 else -1.0) * (s.way.w * 0.5 + (rng.randf_range(-0.5, 0.5) if k == "cow" else rng.randf_range(0.2, 1.1)))
		do_ = "lie" if rng.randf() < 0.55 else "stand"
	elif on in [Geo.CLASS.YARD, Geo.CLASS.GRASS, Geo.CLASS.ORCHARD] and shops < 3:
		var r := rng.randf()
		k = "cow" if r < 0.30 else ("buffalo" if r < 0.52 else ("goat" if r < 0.76 else "dog"))
		n = rng.randi_range(2, 4) if k == "goat" else (rng.randi_range(1, 2) if k != "dog" else 1)
		do_ = "graze" if k != "dog" and rng.randf() < 0.6 else ("lie" if rng.randf() < 0.5 else "stand")
	elif on == Geo.CLASS.CROP and rng.randf() < 0.25 and Geo.parcel(p.x, p.y)[1] in [0, 4]:       # on stubble and fallow fields
		k = "buffalo" if rng.randf() < 0.5 else "cow"
		n = rng.randi_range(1, 3)
		do_ = "graze"
	if k == "":
		return
	for i in n:
		if list.size() >= most + 3:
			return
		var q := p + (Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3)) if i > 0 else Vector2.ZERO)
		if not _free(q, Animal.INFO[k][6] + 0.35, null):
			continue
		_add(k, q, do_)


func _add(k: String, p: Vector2, do_: String) -> Dictionary:
	var m := Animal.make(k, rng.randi() % 100000)
	add_child(m)
	var info: Array = Animal.INFO[k]
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = 8
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var c := CapsuleShape3D.new()
	c.radius = info[6]
	c.height = maxf(info[7], info[6] * 2.0)
	cs.shape = c
	cs.rotation.x = PI / 2
	cs.position.y = info[8] * 0.62
	body.add_child(cs)
	m.add_child(body)
	var b := {"n": m, "kind": k, "do": do_, "t": rng.randf_range(6.0, 40.0), "goal": p, "v": 0.0, "step": rng.randf() * TAU, "yaw": rng.randf() * TAU, "head": 0.0, "lie": 1.0 if do_ == "lie" else 0.0, "away": 0.0}
	list.append(b)
	m.position = Vector3(p.x, Geo.height(p.x, p.y) + 0.05, p.y)
	m.rotation.y = b.yaw
	return b


## nothing solid here?
func _free(p: Vector2, r: float, but: Node3D) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = r
	q.shape = ball
	q.transform = Transform3D(Basis(), Vector3(p.x, Geo.height(p.x, p.y) + r + 0.35, p.y))
	q.collision_mask = 1 | 8
	if but:
		q.exclude = [but.get_child(0).get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _live(b: Dictionary, dt: float, me: Vector2) -> void:
	var info: Array = Animal.INFO[b.kind]
	var n: MeshInstance3D = b.n
	var pos := Vector2(n.position.x, n.position.z)
	b.t -= dt
	if b.t <= 0.0:
		_next(b, pos, me)
	var want := 0.0
	if b.do == "walk" and b.lie < 0.1:
		var to: Vector2 = b.goal - pos
		if to.length() < 0.5:
			b.t = 0.0
		else:
			b.yaw = lerp_angle(b.yaw, atan2(to.x, to.y), 1.0 - exp(-2.2 * dt))
			want = info[3] * (1.6 if b.away > 0.0 else 1.0)
	b.away = maxf(b.away - dt, 0.0)
	b.v = move_toward(b.v, want, 1.2 * dt)
	if b.v > 0.01:
		var f := Vector2(sin(b.yaw), cos(b.yaw))
		var q: Vector2 = pos + f * b.v * dt
		if Engine.get_physics_frames() % 12 == 0 and not _free(q + f * info[7] * 0.45, info[6] * 0.8, n):
			b.t = 0.0                                                   # a wall or a parked scooter: think again
			b.v = 0.0
		else:
			pos = q
		b.step += b.v * dt * info[4]
		n.position = Vector3(pos.x, Geo.height(pos.x, pos.y) + 0.05, pos.y)
	n.rotation.y = b.yaw
	b.lie = move_toward(b.lie, 1.0 if b.do == "lie" else 0.0, dt * 0.8)
	b.head = move_toward(b.head, 1.0 if b.do == "graze" and b.v < 0.05 else (0.25 if b.do == "lie" and b.kind == "dog" else 0.0), dt * 0.9)
	Animal.pose(n, b.step, 0.42 * clampf(b.v / info[3], 0.0, 1.0), b.head, b.lie)


func _next(b: Dictionary, pos: Vector2, me: Vector2) -> void:
	var r := rng.randf()
	b.t = rng.randf_range(8.0, 30.0)
	if b.do != "walk" and r < (0.55 if b.kind in ["dog", "goat"] else 0.35):
		for i in 5:
			var a := rng.randf() * TAU
			var g := pos + Vector2(cos(a), sin(a)) * rng.randf_range(3.0, 11.0)
			if b.kind == "dog" and i == 0 and me.distance_to(pos) < 14.0 and rng.randf() < 0.5:
				g = me + (pos - me).normalized() * 1.8                      # comes over to see who you are
			var s := Streets.near(world, g.x, g.y, 3, 0)
			if s.has("way") and s.d < s.way.w * 0.5 - 0.8:                   # not into the middle of a big road
				continue
			if _free(g, Animal.INFO[b.kind][6] + 0.2, b.n):
				b.goal = g
				b.do = "walk"
				b.t = 14.0
				return
	b.do = "lie" if r > 0.8 else ("graze" if b.kind != "dog" and Geo.ground(pos.x, pos.y) in [0, 1, 2, 3] else ("lie" if r > 0.55 else "stand"))


## the closest one within reach: {n, kind, ...} or {}
func close(p: Vector3) -> Dictionary:
	var best := 1e9
	var out := {}
	for b in list:
		var d: float = Vector2(b.n.position.x - p.x, b.n.position.z - p.z).length() - float(Animal.INFO[b.kind][7]) * 0.3
		if d < 1.7 and d < best and absf(b.n.position.y - p.y) < 2.0:
			best = d
			out = b
	return out


func label(b: Dictionary) -> String:
	return ("Feed the %s" if food(b) != "" else "Pet the %s") % b.kind


func food(b: Dictionary) -> String:
	for g in EATS[b.kind]:
		if player.item_count(g) > 0:
			return g
	return ""


func pet(b: Dictionary) -> void:
	var g := food(b)
	if g != "":
		player.remove_item(g)
		game.sims.sim.deed("gift", game.sims.nearest_town(player.global_position), 0.03, "fed a hungry %s" % b.kind)
	if player.hero:
		player.hero.act("Interact", 1.3)
	b.do = "stand" if b.lie < 0.5 else "lie"
	b.t = 9.0
	var to := Vector2(player.global_position.x - b.n.position.x, player.global_position.z - b.n.position.z)
	if b.lie < 0.5:
		b.yaw = lerp_angle(b.yaw, atan2(to.x, to.y), 0.6)
	game.hud.say(LINES[b.kind][rng.randi() % LINES[b.kind].size()])
