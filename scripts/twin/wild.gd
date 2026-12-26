extends Node3D
## Creatures of the wild: in the sal forest, in the river bed, in orchards and on fallow fields, never close to houses. They appear and vanish
## with the land around you. How strong and how friendly each kind is follows the living world (sim.gd: species change with what people do).

const Geo := preload("res://scripts/twin/geo.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const Enemy := preload("res://scripts/enemy.gd")
const Data := preload("res://scripts/data.gd")
## land -> [how many at once, kinds: the first ones close to town, the later ones deep in the wild]
const LAND := {
	Geo.CLASS.FOREST: [8, ["Blob/GreenBlob", "Blob/Mushnub", "Big/Bunny", "Flying/Hywirl", "Blob/Ninja", "Big/Monkroose", "Blob/Orc", "Blob/Mushnub_Evolved", "Flying/Ghost", "Big/Orc", "Big/Dino", "Flying/Dragon"]],
	Geo.CLASS.SCRUB: [5, ["Blob/Cactoro", "Blob/Yeti", "Blob/GreenSpikyBlob", "Big/Cactoro", "Flying/Tribal", "Big/Tribal"]],
	Geo.CLASS.GRAVEL: [5, ["Blob/Fish", "Big/Frog", "Flying/Goleling", "Flying/Glub", "Big/Fish", "Flying/Goleling_Evolved"]],
	Geo.CLASS.WATER: [4, ["Blob/Fish", "Big/Frog", "Flying/Squidle", "Flying/Glub", "Flying/Glub_Evolved"]],
	Geo.CLASS.ORCHARD: [4, ["Blob/Birb", "Flying/Armabee", "Blob/PinkBlob", "Big/Bunny", "Blob/Chicken"]],
	Geo.CLASS.CROP: [3, ["Blob/Pigeon", "Flying/Pigeon", "Blob/Chicken", "Flying/Alpaking", "Big/Birb"]]}
const HOUSES := 55.0                                 ## m to the next house at least

var world: Node3D
var player: CharacterBody3D
var game: Node3D
var list: Array = []
var rng := RandomNumberGenerator.new()
var _t := 1.0
var _next := {}                                       ## {species, level, at} waiting for its model


func _ready() -> void:
	rng.randomize()


func clear() -> void:
	for e in list:
		if is_instance_valid(e) and not e.friend:
			e.queue_free()
	list.clear()
	_next = {}


func _process(dt: float) -> void:
	if player == null:
		return
	for e in list:                                      # the floor under them only reaches as far as you see them move
		if is_instance_valid(e) and not e.friend:
			var y := Geo.height(e.global_position.x, e.global_position.z)
			if e.global_position.y < y - 0.4:
				e.global_position.y = y + 0.1
				e.velocity.y = 0.0
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.7
	for i in range(list.size() - 1, -1, -1):
		var e = list[i]
		if not is_instance_valid(e) or e.friend:
			list.remove_at(i)
			continue
		var d: float = e.global_position.distance_to(player.global_position)
		if (d > 130.0 or (player.riding and d > 95.0)) and not e.is_engaged() and (e.bond == 0 or d > 260.0):
			e.queue_free()
			list.remove_at(i)
	if not _next.is_empty():
		var path: String = "res://" + String(Data.creature(_next.species).model)
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_make(_next, ResourceLoader.load_threaded_get(path))
			_next = {}
		return
	_plan()


func _plan() -> void:
	var me := Vector2(player.global_position.x, player.global_position.z)
	var a := rng.randf() * TAU
	var far := rng.randf_range(38.0, 88.0)
	var p := me + Vector2(cos(a), sin(a)) * far
	var ahead: Vector3 = -player.camera.global_basis.z
	if far < 60.0 and Vector2(ahead.x, ahead.z).normalized().dot(Vector2(cos(a), sin(a))) > 0.45:      # not out of thin air before your eyes
		return
	if not Geo.inside(p.x, p.y, 80.0):
		return
	var on := Geo.ground(p.x, p.y)
	if not LAND.has(on) or list.size() >= LAND[on][0] or not Streets.buildings_near(world, p, HOUSES).is_empty():
		return
	var kinds: Array = LAND[on][1]
	var deep := wildness(p)                                # 0 at the edge of town .. 1 deep in the forest
	var i := clampi(int(rng.randf() * kinds.size() * clampf(0.35 + deep * 0.8, 0.35, 1.0)), 0, kinds.size() - 1)
	var lv := clampi(1 + int(deep * 9.0) + rng.randi() % 3, 1, 14)
	_next = {"species": kinds[i], "level": lv, "at": p, "bold": i >= kinds.size() / 2 and rng.randf() < 0.55 and on in [Geo.CLASS.FOREST, Geo.CLASS.SCRUB, Geo.CLASS.GRAVEL]}
	ResourceLoader.load_threaded_request("res://" + String(Data.creature(kinds[i]).model))


## how far from people a place is, 0..1
func wildness(p: Vector2) -> float:
	var best := 6000.0
	for a in Streets.places:
		if a[2] == "place" and a[3] in ["town", "village", "suburb", "hamlet", "city"]:
			best = minf(best, p.distance_to(Vector2(a[0], a[1])))
	return clampf((best - 300.0) / 2600.0, 0.0, 1.0)


func _make(q: Dictionary, scene: PackedScene) -> CharacterBody3D:
	var c := Data.creature(q.species)
	var e := CharacterBody3D.new()
	e.set_script(Enemy)
	e.name = "Wild_%d" % (rng.randi() % 1000000)
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	mesh.mesh = CapsuleMesh.new()
	e.add_child(mesh)
	var col := CollisionShape3D.new()
	col.name = "Collision"
	e.add_child(col)
	e.display_name = c.name
	e.model_scene = scene
	e.model_scale = float(c.get("scale", 0.6))
	e.height = float(c.get("height", 1.5))
	e.radius = float(c.get("radius", 0.5))
	e.level = q.level
	e.max_hp = int(Data.companion_hp(q.species, q.level) * 0.9)
	e.attack_damage = int(Data.companion_atk(q.species, q.level) * 0.9)
	e.move_speed = float(c.get("speed", 2.0))
	e.wander_radius = 11.0
	e.aggressive = q.bold
	e.leash = 32.0
	e.respawn_time = 1e9                                  # gone is gone; others come
	e.position = Vector3(q.at.x, Geo.height(q.at.x, q.at.y) + 0.3, q.at.y)
	add_child(e)
	e.reset_physics_interpolation()
	e.died.connect(func() -> void: get_tree().create_timer(6.0).timeout.connect(func() -> void:
		if is_instance_valid(e):
			e.queue_free()))
	list.append(e)
	var S: Dictionary = game.sims.sim.s.species.get(q.species, {})
	if not S.is_empty():
		e.apply_nature(S)
	return e
