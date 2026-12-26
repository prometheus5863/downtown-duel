extends Node3D
## Shows the homes of the town the player is in: every family's plot with the things they chose (scripts/sim/homes.gd),
## placed by who they are. Plots are built a few things per frame and taken down again when the player leaves.

const Data := preload("res://scripts/data.gd")
const Homes := preload("res://scripts/sim/homes.gd")
const Yard := preload("res://scripts/yard.gd")
const Hut := preload("res://scripts/hut.gd")

@export var ids := PackedStringArray()            ## data/assets.json ids, same order as models
@export var models: Array[PackedScene] = []

var _world: Node
var _player: Node3D
var _land: Node
var _town := ""
var _yards := {}                                  ## home id -> yard node
var _todo: Array = []
var _model := {}
var _t := 0.0


func _ready() -> void:
	add_to_group("yards")
	for i in ids.size():
		_model[ids[i]] = models[i]


func _process(delta: float) -> void:
	if _world == null:
		_world = get_tree().get_first_node_in_group("world_state")
		_player = get_tree().get_first_node_in_group("player")
		_land = get_tree().get_first_node_in_group("terrain")
		if _world:
			_world.month_passed.connect(refresh)
			_world.changed.connect(clear)
		return
	_t -= delta
	if _t <= 0.0 and _player:
		_t = 0.5
		var t: String = _world.town_at(_player.global_position, 55.0)
		if t != _town:
			clear()
			_town = t
			refresh()
	for i in 4:
		if _todo.is_empty():
			break
		_put(_todo.pop_front())


func clear() -> void:
	_todo.clear()
	for y in _yards.values():
		y.queue_free()
	_yards.clear()
	_town = ""


## Homes that changed since they were drawn are drawn again.
func refresh() -> void:
	if _town == "":
		return
	var alive := {}
	for h in _world.sim.s.homes.values():
		if h.t != _town or h.plot < 0:
			continue
		alive[h.id] = true
		var sign := hash([h.items.map(func(it): return it[0]), h.plot, int(_world.sim.s.month) / 24, h.who.size()])
		var y: Node3D = _yards.get(h.id)
		if y and y.sign == sign:
			continue
		if y:
			_drop(y)
		y = Yard.new()
		y.sign = sign
		y.home = h.id
		y.world = _world
		var plot: Array = _world.sim.towns[_town].plots[h.plot]
		var ground: float = _land.height_at(plot[0], plot[1]) if _land else 0.0
		y.position = Vector3(plot[0], ground, plot[1])
		y.rotation.y = plot[2]
		add_child(y)
		_yards[h.id] = y
		_house(y, h, ground > 8.0)
		for spot in Homes.layout(_world.sim, h):
			_todo.append([y, spot])
	for id in _yards.keys():
		if not alive.has(id):
			_drop(_yards[id])
			_yards.erase(id)


## The house itself, in the style of the age the family settled here (rich families have built anew since).
func _house(y: Node3D, h: Dictionary, hill: bool) -> void:
	var sim = _world.sim
	var rich := 0.0
	for w in h.who:
		if sim.s.people.has(w):
			rich += float(sim.s.people[w].wealth)
	var style: int = int(sim.s.age) if rich > 60.0 * h.who.size() + 60.0 else int(h.get("age", 0))
	var m := MeshInstance3D.new()
	m.mesh = Hut.build(clampi(style, 0, 5), hill, h.id)
	m.position.z = Homes.HUT_Z
	m.visibility_range_end = 130.0
	y.add_child(m)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(Hut.SIZE.x + 0.1, 3.0, Hut.SIZE.z + 0.1)
	cs.shape = box
	cs.position = Vector3(0, 1.5, Homes.HUT_Z)
	body.add_child(cs)
	y.add_child(body)


func _drop(y: Node3D) -> void:
	_todo = _todo.filter(func(j): return j[0] != y)
	y.queue_free()


func _put(job: Array) -> void:
	var y: Node3D = job[0]
	var spot: Array = job[1]
	if not is_instance_valid(y) or not _model.has(spot[0]):
		return
	var m: Node3D = _model[spot[0]].instantiate()
	m.position = Vector3(spot[1], spot[2], spot[3])
	m.rotation.y = spot[4]
	m.scale = Vector3.ONE * float(spot[5])
	y.add_child(m)
	for g in m.find_children("*", "GeometryInstance3D", true, false):
		g.visibility_range_end = 85.0
	var a: Dictionary = Data.table("assets")[spot[0]]
	var size := Vector3(a.size[0], a.size[1], a.size[2]) * float(spot[5]) / float(a.scale)
	if a.spot != "top" and size.y > 0.45 and maxf(size.x, size.z) > 0.55:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		if a.spot == "tree":
			size = Vector3(0.12, 1.0, 0.12) * size.y * Vector3(0.7, 1, 0.7)
		box.size = size.max(Vector3(0.1, 0.1, 0.1))
		cs.shape = box
		cs.position = Vector3(a.mid[0] if a.spot != "tree" else 0.0, float(a.low) + size.y * 0.5, a.mid[1] if a.spot != "tree" else 0.0)
		body.set_meta("thin", true)                  # follow_cam.gd: garden furniture doesn't push the camera
		body.position = m.position
		body.rotation.y = spot[4]
		body.add_child(cs)
		y.add_child(body)
