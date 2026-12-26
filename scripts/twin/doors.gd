extends Node3D
## Lets the hero into the buildings. Shops that are open can simply be walked into; house doors, workshops and closed shutters open with F.
## The rooms (inside.gd) are built on a worker thread when you come near and thrown away when you've gone. While the hero is inside, or in
## a doorway, they bump into the rooms (layer 32) instead of the outer shell of the tile (layer 1).

const Geo := preload("res://scripts/twin/geo.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const Facade := preload("res://scripts/twin/facade.gd")
const Inside := preload("res://scripts/twin/inside.gd")
const Jobs := preload("res://scripts/twin/jobs.gd")
const MAX := 4                                     ## as many as the arrays in facade.gdshader
const NEAR := 7.5                                  ## shops this close get their rooms built
const FAR := 16.0
signal entered(place)
signal left

var world: Node3D
var player: CharacterBody3D
var mat: ShaderMaterial                             ## the wall shader with holes, for tiles with an open building
var places := {}                                   ## building id -> {b, side, bay, node, state, open}
var door := {}                                     ## the closed door in front of you: {b, w, label}
var inside: Node3D
var _t := 0.0
var _tiles := {}
var _jobs := Jobs.new()


func _ready() -> void:
	process_physics_priority = -10
	mat = ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = (load("res://shaders/twin/facade.gdshader") as Shader).code.replace("shader_type spatial;", "shader_type spatial;\n#define HOLES\n")
	mat.set_shader_parameter("detail", load("res://assets/generated/grain.png"))
	Inside.Kit.material()                              # here, not in the first job: loading on a worker thread can wait for this one for ever
	_uniforms()


## doors and shop fronts of a building: [{side, a, b (world), y0, type, bay}, ...]
static func ways(b: Dictionary) -> Array:
	var when: int = b.get("slot", Facade.slot)               # a building you've opened keeps its hours while you're near
	if b.has("ways") and b.ways_slot == when:
		return b.ways
	var out := []
	var k := Facade.seed_of(b.id)
	var m: int = b.ring.size()
	for i in m:
		var shop: bool = b.kind == 1 and (i == 0 or (i < 16 and int(b.fronts) >> i & 1 == 1))
		if i > 0 and not shop:
			continue
		var p: Vector2 = b.ring[i]
		var q: Vector2 = b.ring[(i + 1) % m]
		var l := p.distance_to(q)
		for o: Array in Facade.side(l, b.floors * 3.1 + (0.9 if b.kind != 3 else 1.2), k, shop, i == 0, 0, b.kind == 3, when):
			if o[4] != Facade.WINDOW:
				out.append({"side": i, "a": p.lerp(q, float(o[0]) / l), "b": p.lerp(q, float(o[1]) / l), "y0": o[2], "type": o[4], "bay": o[5]})
	b.ways = out
	b.ways_slot = when
	return out


func _physics_process(_dt: float) -> void:
	_jobs.collect()
	var now: Node3D = null
	if player and player.riding == null:
		for id in places:
			var e: Dictionary = places[id]
			if e.state == "ready" and e.open and (e.node.at_door(player.global_position) or e.node.contains(player.global_position)):
				now = e.node
	if now != inside:
		inside = now
		var on := now != null
		player.set_collision_mask_value(1, not on)
		player.set_collision_mask_value(6, on)
		player.rig.hard_mask = Inside.LAYER if on else 1
		if on:
			entered.emit(now)
		else:
			left.emit()


func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0 or player == null:
		return
	_t = 0.12
	var p := Vector2(player.global_position.x, player.global_position.z)
	var list := Streets.buildings_near(world, p, NEAR) if player.riding == null else []
	door = {}
	var best := 2.5
	for e: Array in list:
		var b: Dictionary = e[1]
		if absf(Streets.base_of(b) - player.global_position.y) > 3.0:
			continue
		var shop := {}
		var near := 1e9
		for w: Dictionary in ways(b):
			var d := Geometry2D.get_closest_point_to_segment(p, w.a, w.b).distance_to(p)
			if w.type == Facade.OPEN and d < near:
				near = d
				shop = w
			var have: Dictionary = places.get(b.id, {})
			var opened: bool = not have.is_empty() and have.open and have.side == w.side and (w.type == Facade.DOOR or have.bay == w.bay)
			if w.type != Facade.OPEN and d < best and not opened and inside == null:
				best = d
				door = {"b": b, "w": w}
		if not shop.is_empty() and near < NEAR and not places.has(b.id):
			_build(b, shop.side, -1, true)
	for id in places.keys():
		var e: Dictionary = places[id]
		if e.state == "ready":
			e.node.daylight(world.night)
		if e.state == "busy" or e.node == inside:
			continue
		var d := 1e9
		for i in e.b.ring.size():
			d = minf(d, Geometry2D.get_closest_point_to_segment(p, e.b.ring[i], e.b.ring[(i + 1) % e.b.ring.size()]).distance_to(p))
		if d > FAR or e.state == "none":
			_drop(id)
	_skin()


## Open what's in front of you. Returns the place, or null if it is still being built.
func open(d: Dictionary) -> void:
	var b: Dictionary = d.b
	var w: Dictionary = d.w
	var mid: Vector2 = (w.a + w.b) * 0.5
	get_tree().call_group("twin_sounds", "play", "shutter" if w.type == Facade.SHUT else "door", Vector3(mid.x, player.global_position.y, mid.y))
	if places.has(b.id):
		var e: Dictionary = places[b.id]
		if e.state == "busy":
			return
		if e.state == "ready" and e.side == w.side and w.type == Facade.DOOR:
			e.open = true
			e.node.open_door()
			_uniforms()
			return
		_drop(b.id)
	_build(b, w.side, w.bay if w.type == Facade.SHUT else -1, true, w.type == Facade.DOOR)


func _build(b: Dictionary, side: int, bay: int, open_: bool, swing := false) -> void:
	if places.size() >= MAX:
		var p := Vector2(player.global_position.x, player.global_position.z)
		var worst := -1.0
		var id := -1
		for k in places:
			var d: float = places[k].b.box.get_center().distance_to(p)
			if places[k].state != "busy" and places[k].node != inside and d > worst:
				worst = d
				id = k
		if id < 0 or worst < b.box.get_center().distance_to(p):
			return
		_drop(id)
	Streets.base_of(b)
	b.slot = Facade.slot
	b.erase("home")
	var h: Dictionary = get_parent().home_in(b) if get_parent().has_method("home_in") else {}
	if not h.is_empty():
		b.home = h
	var n := Inside.new()
	places[b.id] = {"b": b, "side": side, "bay": bay, "node": n, "state": "busy", "open": open_, "swing": swing}
	if world.threads:
		_jobs.add(_work.bind(b, side, bay, n))
	else:
		_work(b, side, bay, n)


func _work(b: Dictionary, side: int, bay: int, n: Node3D) -> void:
	var ok: bool = n.build(b, side, bay)
	_built.call_deferred(b.id, n, ok)


func _exit_tree() -> void:
	_jobs.finish()
	for id in places:
		if places[id].state == "busy":                   # built, but never put into the world
			places[id].node.free()
	places.clear()


func _built(id: int, n: Node3D, ok: bool) -> void:
	var e: Dictionary = places.get(id, {})
	if e.is_empty() or e.node != n or not ok:
		n.free()
		if not e.is_empty() and e.node == n:
			e.node = null
			e.state = "none"
		return
	add_child(n)
	e.state = "ready"
	if e.swing:
		n.open_door()
	n.populate(get_parent())
	_skin()
	_uniforms()


func _drop(id: int) -> void:
	var e: Dictionary = places[id]
	if e.state == "busy":
		return
	places.erase(id)
	e.b.erase("slot")
	if e.node:
		e.node.queue_free()
	_uniforms()


func clear() -> void:
	for id in places.keys():
		if places[id].state != "busy":
			_drop(id)
	door = {}


## tiles with an open building get the wall shader that can have holes
func _skin() -> void:
	var want := {}
	for id in places:
		if places[id].state == "ready":
			var c: Vector2 = places[id].b.ring[0]
			for r: Vector2 in [c, places[id].b.box.get_center()]:
				want[Vector2i(floori(r.x / 256.0), floori(r.y / 256.0))] = true
	for k in _tiles.keys():
		if not want.has(k):
			var w = world.tiles[k].get("wall") if world.tiles.has(k) else null
			if w:
				w.material_override = world.wall_mat
			_tiles.erase(k)
	for k in want:
		var w = world.tiles[k].get("wall") if world.tiles.has(k) else null
		if w and w.material_override != mat:
			w.material_override = mat
		_tiles[k] = true


func _uniforms() -> void:
	var k := PackedInt32Array([-1, -1, -1, -1])
	var box: Array[Vector4] = []
	var side: Array[Vector4] = []
	var bay: Array[Vector4] = []
	var slot := PackedFloat32Array([0, 0, 0, 0])
	var i := 0
	for id in places:
		var e: Dictionary = places[id]
		if e.state != "ready":
			continue
		k[i] = Facade.seed_of(id)
		slot[i] = e.b.get("slot", Facade.slot)
		var r: Rect2 = e.b.box.grow(0.3)
		box.append(Vector4(r.position.x, r.position.y, r.end.x, r.end.y))
		var s: Vector4 = e.node.plane
		s.w = 1.0 if e.open and (e.node.plane.w > 0.5) else 0.0
		side.append(s)
		var q: Vector4 = e.node.bay_at
		q.w = e.node._floors
		bay.append(q)
		i += 1
	while box.size() < MAX:
		box.append(Vector4.ZERO)
		side.append(Vector4.ZERO)
		bay.append(Vector4.ZERO)
	mat.set_shader_parameter("open_k", k)
	mat.set_shader_parameter("open_box", box)
	mat.set_shader_parameter("open_side", side)
	mat.set_shader_parameter("open_bay", bay)
	mat.set_shader_parameter("open_slot", slot)
	world.verge.mat.set_shader_parameter("open_box", box)
	world.verge.lawn.set_shader_parameter("open_box", box)


func label(d: Dictionary) -> String:
	var w: Dictionary = d.w
	if places.has(d.b.id) and places[d.b.id].state == "busy":
		return "..."
	if w.type == Facade.SHUT:
		return "Raise the shutter"
	if d.b.kind in [0, 1] and get_parent().has_method("home_in"):
		if int(get_parent().house.get("id", -1)) == int(d.b.id):
			return "Unlock your house"
		var h: Dictionary = get_parent().home_in(d.b)
		if not h.is_empty():
			return "Knock at the %s family's door" % h.name
	return "Open the gate" if d.b.kind == 3 else ("Open the door" if d.b.kind in [1, 2] else ("Go in" if d.b.kind == 4 else "Knock and go in"))
