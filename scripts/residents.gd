extends Node3D
## The people of the simulation (scripts/sim/) who are out and about in the town the player is in. A few are visible at
## a time: whoever the player is looking for, whoever has a story, deals to make, and then by chance, changing each month.

const Citizen := preload("res://scripts/citizen.gd")

@export var rig: PackedScene
@export var men: Array[PackedScene] = []           ## head, then outfits
@export var women: Array[PackedScene] = []
@export var hair_m: Array[PackedScene] = []        ## the last one is a beard, worn on top
@export var hair_f: Array[PackedScene] = []
@export var cloth_m: Array[Texture2D] = []         ## outfit textures; [0] fits outfit 1 (peasant), [1] outfit 2 (ranger)
@export var cloth_f: Array[Texture2D] = []

var limit := 12
var dresser: Callable                              ## real-size map: func(model, person, age) puts everyday clothes on them
var router: Callable                               ## real-size map: func(from, to) -> corners of the way along the streets
var _world: Node
var _player: Node3D
var _land: Node
var _town := ""
var home := {}                                     ## people at home while the player is in their house (real-size map): id -> citizen
var _out := {}                                     ## person id -> citizen
var _todo: Array = []
var _t := 0.0


func _ready() -> void:
	add_to_group("residents")
	if OS.has_feature("web"):
		limit = 7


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
	if _t <= 0.0:
		_t = 0.5
		var t: String = _world.town_at(_player.global_position, 45.0)
		if t != _town:
			clear()
			_town = t
			refresh()
	if not _todo.is_empty():                       # one a frame: dressing a person takes a few ms
		_spawn(_todo.pop_front())


func clear() -> void:
	for id in _out.keys():
		_remove(id)
	_todo.clear()
	_town = ""


func citizen(id: int) -> Node3D:
	return _out.get(id)


func refresh() -> void:
	if _town == "" or _world.sim == null:
		return
	var sim = _world.sim
	var dealers := {}
	for d in sim.s.deals:
		if d.town == _town:
			dealers[int(d.who)] = true
	var list := []
	for id in sim.folk(_town):
		var p: Dictionary = sim.s.people[id]
		if sim.age_of(p) < 5 or home.has(id):
			continue
		var v: float = sim.rnd(id, 400)
		if _out.has(id):
			v += 0.7                                   # nobody vanishes in the middle of the street without need
		if not sim.story_of(id).is_empty():
			v += 2.0
		if dealers.has(id):
			v += 1.0
		if id == int(_world.tracked):
			v += 9.0
		list.append([v, id])
	list.sort_custom(func(a, b): return a[0] > b[0])
	var want := {}
	for x in list.slice(0, limit):
		want[x[1]] = true
	for id in _out.keys():
		if not want.has(id) and not _out[id].talking:
			_remove(id)
		else:
			_out[id].update_tag()
	_todo = want.keys().filter(func(id): return not _out.has(id))


## Somebody goes home: off the street.
func call_in(id: int) -> void:
	_todo.erase(id)
	if _out.has(id):
		_remove(id)


func _remove(id: int) -> void:
	_out[id].leave()
	_out.erase(id)


func _spawn(id: int) -> void:
	if _town == "" or not _world.sim.s.people.has(id) or _world.sim.s.people[id].town != _town:
		return
	var c: Node3D = Citizen.new()
	c.id = id
	c.world = _world
	c.crowd = self
	c.land = _land
	c.player = _player
	c.rig = rig
	c.look = look_of(_world.sim, _world.sim.s.people[id]) if not dresser.is_valid() else {}
	add_child(c)
	var at := c.start_spot() as Vector3
	c.global_position = at
	_out[id] = c


func others() -> Array:
	return _out.values()


## Clothes and hair from who they are: work and wealth pick the outfit, the family its colour, age the hair.
func look_of(sim, p: Dictionary) -> Dictionary:
	var man: bool = p.sex == "m"
	var set_: Array = men if man else women
	var hairs: Array = hair_m if man else hair_f
	var age: int = sim.age_of(p)
	var out := 2 if p.job in ["forester", "warden", "miner", "trader"] and set_.size() > 2 else 1
	var parts: Array[PackedScene] = [set_[0], hairs[int(sim.rnd(p.id, 410) * 0.0) + p.id % maxi(hairs.size() - int(man), 1)]]
	if man and age > 24 and p.id % 3 != 0:
		parts.append(hairs[-1])
	parts.append(set_[out])
	var dark: Color = [Color(0.05, 0.04, 0.04), Color(0.10, 0.06, 0.04), Color(0.16, 0.09, 0.05)][p.id % 3]
	var grey := clampf((age - 44) / 24.0, 0.0, 1.0)
	var family := String(p.name).get_slice(" ", 1).hash()
	var tint := Color.from_hsv(fposmod(family * 0.0137, 1.0), 0.30 + 0.12 * (p.id % 3), 1.0)
	var cloth: Array = cloth_m if man else cloth_f
	var tones := [Color(0.86, 0.68, 0.54), Color(0.74, 0.55, 0.42), Color(0.64, 0.46, 0.34), Color(0.80, 0.62, 0.48)]
	return {"parts": parts, "tex": cloth[out - 1] if p.id % 2 and cloth.size() >= out else null, "tint": tint,
		"hair": dark.lerp(Color(0.72, 0.71, 0.69), grey), "skin": tones[absi(family) % 4]}
