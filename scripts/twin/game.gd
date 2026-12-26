extends Node3D
## The real-size Haldwani: puts the hero into it, keeps the world loaded around them, vehicles to ride, travel by map, clock, saving.
## The living world (scripts/sim, world_state.gd) runs beside it: its towns stand on real streets, its families live in real houses.

const Geo := preload("res://scripts/twin/geo.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const Vehicle := preload("res://scripts/twin/vehicle.gd")
const Traffic := preload("res://scripts/twin/traffic.gd")
const Stalls := preload("res://scripts/twin/stalls.gd")
const Limbs := preload("res://scripts/twin/limbs.gd")
const Person := preload("res://scripts/twin/person.gd")
const Hud := preload("res://scripts/twin/hud.gd")
const MapView := preload("res://scripts/twin/map_view.gd")
const Doors := preload("res://scripts/twin/doors.gd")
const Passer := preload("res://scripts/twin/passer.gd")
const Keeper := preload("res://scripts/twin/keeper.gd")
const Beasts := preload("res://scripts/twin/beasts.gd")
const Wild := preload("res://scripts/twin/wild.gd")
const Harvest := preload("res://scripts/twin/harvest.gd")
const Tile := preload("res://scripts/twin/tile.gd")
const Options := preload("res://scripts/twin/options.gd")
const Sounds := preload("res://scripts/twin/sounds.gd")
const Session := preload("res://scripts/game.gd")
const SaveGame := preload("res://scripts/save_game.gd")
const Residents := preload("res://scripts/residents.gd")
const Data := preload("res://scripts/data.gd")
const Homes := preload("res://scripts/sim/homes.gd")
const SAVE := "user://haldwani.json"
const PACE := 150.0 / 45.0                        ## a month of the living world = 2.5 minutes, so one day of the clock = one year
## the invented boards (tools/twin/make_signs.gd) whose shops sell food; the rest open on goods
const FOOD := [0, 2, 6, 8, 9, 18, 19, 26, 28, 29, 37, 41]
const BOARDS := ["General Store", "Medical Store", "Sweets & Snacks", "Hardware & Paints", "Mobile Repair", "Tailors", "Fruits & Vegetables", "Electricals", "Tea Stall", "Pure Veg Dhaba", "Cloth House", "Book Depot", "Tyre & Puncture", "Auto Parts", "Photostat & Internet", "Beauty Parlour",
	"Hair Salon", "Seeds & Fertiliser", "Dairy", "Bakery", "Furniture House", "Steel Utensils", "Footwear", "Jewellers", "Opticals", "Building Material", "Flour Mill", "Two Wheeler Repair", "Momo & Chowmein", "Fresh Juice", "Coaching Classes", "Property Dealer",
	"Gift Corner", "Sports Goods", "Electronics", "Watch Repair", "Stationers", "Cold Drinks", "Computer Centre", "Tent House", "Paints & Sanitary", "Spices", "Tiles & Marble", "Dental Clinic", "Pathology Lab", "Tour & Travels", "Garments", "Farm Tools"]
const LOOK := 2.4                                 ## how much it counts what you look at, against what is closest (m)
const START := Vector2(1580, 508)                 ## the busiest shop street in the middle of town, the morning sun behind you
const KIND_KEYS := ["scooter", "bike", "car", "jeep", "cycle", "tractor"]
static var save_path := SAVE

@onready var world: Node3D = $World
@onready var light: Node3D = $Env
var player: CharacterBody3D
var traffic: Node3D
var stalls: Node3D                                ## carts and tea stalls at the edge of the street
var hud: CanvasLayer
var map: Control
var options: CanvasLayer                          ## Esc: pause, picture, sound, quit
var doors: Node3D
var beasts: Node3D                                ## cows, dogs, goats, buffaloes
var wild: Node3D                                  ## creatures out in the forest and the river bed
var ride: CharacterBody3D                         ## the player's own vehicle
var near_ride := false
var session: Node                                 ## scripts/game.gd: the save file, with the living world below it
var sims: Node                                    ## world_state.gd
var crowd: Node3D                                 ## residents.gd: the people of the simulation who are out in the street
var target := {}                                  ## what F does now: {kind, label, node}
var mark := {}                                    ## where you want to go: {at: Vector2, name, pay, left (seconds)}
var house := {}                                   ## the house you bought: {id, x, z}
var paints := {}                                  ## vehicle -> its colour, if you had it painted
var errands := {}                                 ## people you ran an errand for
var learned := 0
var _aim_t := 0.0
var _where_t := 0.0
var _ways := {}                                   ## town -> its streets as a graph
var _busy := false
var _gather_t := 0.0


func _ready() -> void:
	add_to_group("twin_game")
	if "check" in OS.get_cmdline_user_args():             # tools/build_windows.py tries the finished program without touching your save
		save_path = "user://check.json"
	Streets.setup()
	Person.setup()
	player = load("res://scenes/player.tscn").instantiate()
	player.name = "Player"
	add_child(player)
	Person.dress(player._model, 1, "hero")
	player.hero.model = player._model
	player.collision_mask |= 8
	var cap := CapsuleShape3D.new()                   # as wide as a person: real doors are 90 cm
	cap.radius = 0.3
	cap.height = 2.0
	player.get_node("CollisionShape3D").shape = cap
	player.camera.far = 60000.0
	player.camera.near = 0.12
	player.camera.fov = 65.0
	player.dresser = func(m: Node3D) -> void: Person.dress(m, 1, "hero")
	world.eye = player
	_society()
	Person.limbs = Limbs.new()
	add_child(Person.limbs)
	traffic = Traffic.new()
	traffic.world = world
	traffic.player = player
	traffic.game = self
	add_child(traffic)
	stalls = Stalls.new()
	stalls.world = world
	stalls.player = player
	stalls.game = self
	add_child(stalls)
	beasts = Beasts.new()
	beasts.world = world
	beasts.player = player
	beasts.game = self
	add_child(beasts)
	wild = Wild.new()
	wild.world = world
	wild.player = player
	wild.game = self
	add_child(wild)
	doors = Doors.new()
	doors.world = world
	doors.player = player
	add_child(doors)
	hud = Hud.new()
	hud.game = self
	add_child(hud)
	map = MapView.new()
	map.game = self
	hud.add_child(map)
	options = Options.new()
	options.game = self
	add_child(options)
	var d: Dictionary = session.flags.get("twin", {})
	if d.is_empty():
		player.coins = 150                              # a little money for the road
		player.progress_changed.emit()
	house = d.get("house", {})
	paints = d.get("paints", {})
	learned = int(d.get("learned", 0))
	if d.has("hero"):
		dress_hero(d.hero)
	light.hour = d.get("hour", 9.3)
	light.speed = 1.0 / 75.0                          # an hour of the day passes in 75 seconds
	var at := Vector2(d.get("x", START.x), d.get("z", START.y))
	ride = Vehicle.new()
	ride.kind = d.get("ride", "scooter")
	ride.paint = _paint(ride.kind)
	add_child(ride)
	var ears := Sounds.new()
	ears.game = self
	add_child(ears)
	travel(at, d.is_empty(), d.get("yaw", deg_to_rad(75)))


## the living world: simulation, saving, the people of the simulation in the streets
func _society() -> void:
	var spots: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/twin/towns.json"))
	for t in spots:
		Data.table("world").towns[t].name = spots[t].name
	Session.override_path = save_path
	Session.load_on_start = false
	session = Session.new()
	session.name = "Game"
	add_child(session)
	sims = session.world
	sims.pace = PACE
	sims.spots = spots
	var d := SaveGame.read(save_path)
	if not d.is_empty():
		session.apply(d)
	crowd = Residents.new()
	crowd.rig = Person.rig
	crowd.limit = 14
	crowd.dresser = func(m: Node3D, p: Dictionary, age: int) -> void:
		Person.dress(m, int(p.id) * 7 + 3, "man" if p.sex == "m" else "woman", age)
		Person.limbs.add(m)
	crowd.router = _route
	add_child(crowd)


func _route(a: Vector2, b: Vector2) -> PackedVector2Array:
	var t: String = sims.town_at(Vector3(b.x, 0, b.y), 300.0)
	if t == "":
		return PackedVector2Array()
	if not _ways.has(t):
		_ways.clear()
		var T: Dictionary = sims.spot(t)
		_ways[t] = Streets.graph(world, Vector2(T.pos[0], T.pos[1]), 300.0)
	return Streets.route(_ways[t], a, b)


func save() -> bool:
	_note()
	return session.save()


func _note() -> void:
	session.flags["twin"] = {"hero": Person.hero.duplicate(), "house": house.duplicate(), "paints": paints.duplicate(), "learned": learned, "x": snappedf(player.global_position.x, 0.01), "z": snappedf(player.global_position.z, 0.01), "yaw": snappedf(player.rotation.y, 0.001), "hour": snappedf(light.hour, 0.001), "ride": ride.kind}


# ------------------------------------------------------------------ people, homes, shops

## Everybody can be talked to: people in the street, behind a counter, at home.
func meet(n: Node3D, who: int, role := "street", place: Node3D = null, bay := -1, shop := {}) -> Node3D:
	var p: Node3D = Passer.new()
	p.who = who
	p.role = role
	p.game = self
	p.place = place
	if role == "keeper":
		p.shop = shop_at(place, bay) if shop.is_empty() else shop
	n.add_child(p)
	return p


## What stands on the board over a shop: its real name (OpenStreetMap), or the invented board the facade shows there.
func shop_at(place: Node3D, bay: int) -> Dictionary:
	var b: Dictionary = place.rec
	var side: int = place.side
	var a: Vector2 = b.ring[side]
	var e: Vector2 = b.ring[(side + 1) % b.ring.size()]
	var at := a.lerp(e, (bay + 0.5) / maxf(floorf(a.distance_to(e) / 3.0), 1.0))
	for z in range(-1, 2):
		for x in range(-1, 2):
			for s: Array in Geo.signs.get(Vector2i(floori(at.x / 256.0) + x, floori(at.y / 256.0) + z), {}).get("signs", []):
				if Vector2(s[0], s[1]).distance_to(at) < 3.4:
					return {"name": s[5] if s[5] != "" else s[6], "real": true, "tab": "food"}
	var id: int = b.id + side * 101
	if Tile.rnd(id * 43 + bay) >= 0.80:
		return {"name": "", "real": false, "tab": "goods", "board": -1}
	var i := int(Tile.rnd(id * 47 + bay) * 47.99)
	return {"name": BOARDS[i], "real": false, "tab": "food" if i in FOOD else ("gear" if i in [23, 33] else "goods"), "board": i}


## From a talk with a shopkeeper to their goods: the market of the nearest simulated town.
func trade(p: Node3D) -> void:
	hud.menus.close()
	await get_tree().process_frame
	if not is_instance_valid(p):
		return
	var k: Node3D = Keeper.new()
	k.town = sims.nearest_town(p.global_position)
	p.add_child(k)
	hud.menus.trade.tab = p.shop.get("tab", "food")
	hud.menus.open_for(k)


## The family of the simulation that lives in this house: {id, name, who, items}, or {}.
func home_in(b: Dictionary) -> Dictionary:
	var c: Vector2 = b.box.get_center()
	for t in sims.spots:
		var T: Dictionary = sims.spots[t]
		if c.distance_to(Vector2(T.pos[0], T.pos[1])) > 700.0:
			continue
		for i in T.plots.size():
			var q := Vector2(T.plots[i][0], T.plots[i][1])
			if not b.box.has_point(q) or not Geometry2D.is_point_in_polygon(q, b.ring):
				continue
			for h: Dictionary in sims.sim.s.homes.values():
				if h.t == t and int(h.plot) == i:
					var who: Array = h.who.filter(func(w): return sims.sim.s.people.has(w))
					if who.is_empty():
						return {}
					return {"id": h.id, "name": String(sims.sim.s.people[who[0]].name).get_slice(" ", 1), "who": who.duplicate(), "items": h.items.map(func(it): return it[0])}
	return {}


## The front door of somebody's home (or the market of their town, if they rent a room).
func home_spot(id: int) -> Vector2:
	var p: Dictionary = sims.sim.person(id)
	if p.is_empty() or not sims.spots.has(p.town):
		return Vector2.INF
	var T: Dictionary = sims.spots[p.town]
	var h: Dictionary = Homes.home_of(sims.sim, p)
	if h.is_empty() or int(h.plot) < 0 or int(h.plot) >= T.plots.size():
		return Vector2(T.market[0], T.market[1])
	var q: Array = T.plots[int(h.plot)]
	return Vector2(q[0], q[1]) + Vector2(sin(q[2]), cos(q[2])) * 3.0


## pay, seconds: an errand, paid on arrival if you're in time
func set_mark(at: Vector2, name_: String, pay := 0, seconds := 0.0) -> void:
	mark = {"at": at, "name": name_}
	if pay > 0:
		mark["pay"] = pay
		mark["left"] = seconds


## the hero's clothes and hair
func dress_hero(d: Dictionary) -> void:
	Person.hero.merge(d, true)
	Person.dress(player._model, 1, "hero")


func paint_ride(c: Color) -> void:
	paints[ride.kind] = c.to_html(false)
	var k: String = ride.kind
	ride.kind = ""
	change_ride(k)


func taxi(to: Vector2) -> void:
	hud.menus.close()
	travel(to)


## An ordinary house near a property dealer that nobody of the simulation lives in.
func house_for_sale(at: Vector3, seed_: int) -> Dictionary:
	var p := Vector2(at.x, at.z)
	var l := Streets.buildings_near(world, p, 160.0).filter(func(e): return e[1].kind == 0 and e[1].box.get_area() > 45.0 and e[1].named == 0 and home_in(e[1]).is_empty())
	if l.is_empty():
		return {}
	var e: Array = l[seed_ % l.size()]
	var b: Dictionary = e[1]
	var a := 0.0
	for i in b.ring.size():
		a += b.ring[i].cross(b.ring[(i + 1) % b.ring.size()]) * 0.5
	var m: Vector2 = (b.ring[0] + b.ring[1]) * 0.5
	return {"id": b.id, "x": snappedf(m.x, 0.1), "z": snappedf(m.y, 0.1), "floors": b.floors, "area": int(absf(a)), "far": int(e[0] / 10.0) * 10 + 10, "price": 200 + int(absf(a)) * b.floors * 2}


## where to: the mark, or the home of the person you're looking for
func goal() -> Dictionary:
	if int(sims.tracked) != 0:
		var at := home_spot(int(sims.tracked))
		if at != Vector2.INF:
			return {"at": at, "name": sims.sim.karma_name(int(sims.tracked))}
	return mark


## what this place is called, for the corner of the screen
func inside_name() -> String:
	var n: Node3D = doors.inside
	if n.family != "":
		return "At the %s family's" % n.family
	if int(house.get("id", -1)) == int(n.rec.id):
		return "Your house"
	if n.rec.kind == 1:
		var best := 1e9
		var out := "A shop"
		for w in n.folk:
			for p in w.get_children():
				if p.get("shop") and p.shop.name != "" and p.global_position.distance_to(player.global_position) < best:
					best = p.global_position.distance_to(player.global_position)
					out = p.shop.name
		return out
	return ["A family's home", "", "A house being built", "A workshop", "A hall"][n.rec.kind]


func rest(hours: float) -> void:
	light.hour += hours
	player.rest()
	hud.blink()


## What F does: whoever or whatever is closest to where you look.
func _look_round() -> void:
	target = {}
	if player.riding:
		if absf(ride.speed) < 1.0:
			target = {"kind": "off", "label": "Get off"}
		return
	if not player.can_control or player.talking:
		return
	var p := player.global_position
	var f: Vector3 = -player.camera.global_basis.z
	f.y = 0.0
	f = f.normalized()
	var best := 1e9
	for n in get_tree().get_nodes_in_group("interactable"):
		var v: Vector3 = n.global_position - p
		var reach: float = (3.9 if n.get("role") == "keeper" else 2.7) + (n.radius if n.get("radius") != null else 0.0)      # across the counter
		if absf(v.y) > 2.2 or v.x * v.x + v.z * v.z > reach * reach or (n.has_method("can_interact") and not n.can_interact()):
			continue
		var room = n.get("place")
		if n.has_method("family"):
			room = n.get_parent()
		if room != doors.inside and not (n.get("role") == "keeper" and doors.inside == null):       # not through walls
			continue
		v.y = 0.0
		var s := v.length() + (1.0 - f.dot(v.normalized())) * LOOK + (1.2 if n.has_method("family") else 0.0) - (1.4 if n.get("role") == "keeper" else 0.0)
		if s < best:
			best = s
			target = {"kind": "talk", "node": n, "label": "Look round %s" % n.display_name if n.has_method("family") else ("Talk to %s" % n.display_name if not n.get("role") else ("Talk to the %s" % n._job if n.role == "keeper" else "Talk"))}
	if not doors.door.is_empty():
		var q := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), doors.door.w.a, doors.door.w.b)
		var v := Vector3(q.x - p.x, 0, q.y - p.z)
		if v.length() + (1.0 - f.dot(v.normalized())) * LOOK < best:
			best = v.length() + (1.0 - f.dot(v.normalized())) * LOOK
			target = {"kind": "door", "label": doors.label(doors.door)}
	if near_ride:
		var v: Vector3 = ride.global_position - p
		v.y = 0.0
		if v.length() * 0.8 + (1.0 - f.dot(v.normalized())) * LOOK < best:
			best = v.length() * 0.8 + (1.0 - f.dot(v.normalized())) * LOOK
			target = {"kind": "ride", "label": "%s        1-6  change vehicle" % Vehicle.KIND[ride.kind][7]}
	if doors.inside == null:
		var b: Dictionary = beasts.close(p)
		if not b.is_empty():
			var v: Vector3 = b.n.position - p
			v.y = 0.0
			if v.length() * 0.8 + (1.0 - f.dot(v.normalized())) * LOOK < best:
				best = 0.0
				target = {"kind": "pet", "beast": b, "label": beasts.label(b)}
		if target.is_empty() and player.is_on_floor():
			var a := Vector2(p.x + f.x * 0.9, p.z + f.z * 0.9)
			var h := Harvest.at(a)
			if not h.is_empty():
				target = {"kind": "gather", "what": h, "at": a, "label": h.label}


func _act() -> void:
	match target.get("kind", ""):
		"off":
			get_off()
		"door":
			doors.open(doors.door)
		"ride":
			get_on()
		"talk":
			if is_instance_valid(target.node):
				hud.menus.open_for(target.node)
		"pet":
			if is_instance_valid(target.beast.n):
				beasts.pet(target.beast)
		"gather":
			if _gather_t <= 0.0:
				_gather_t = 0.8
				Harvest.taken[Harvest.cell(target.at)] = true
				player.hero.use(target.what.tool)
				player.add_item(target.what.good, target.what.n)
	target = {}


## Go to a place: onto the nearest street, with your vehicle beside you.
func travel(to: Vector2, exact := false, yaw := INF) -> void:
	if _busy:
		return
	_busy = true
	if player.riding:
		get_off()
	hud.curtain(true)
	var s := Streets.near(world, to.x, to.y, 6, 4)
	var p := to
	var dir := Vector2(0, -1)
	var lane := 1.4
	if s.has("way") and (not exact or s.d < 40.0):
		dir = s.dir
		if yaw != INF and Vector2(-sin(yaw), -cos(yaw)).dot(dir) < 0.0:
			dir = -dir
		lane = maxf(s.way.w * 0.5 - 0.5, 0.0)
		p = s.p + Vector2(dir.y, -dir.x) * lane
	player.can_control = false
	player.global_position = Vector3(p.x, Geo.height(p.x, p.y) + 1.15, p.y)
	player.rotation.y = yaw if yaw != INF else atan2(-dir.x, -dir.y)
	player.velocity = Vector3.ZERO
	player.cam_pivot.rotation.y = player.rotation.y
	player.rig.snap()
	world.floor_at = Vector2i(1 << 20, 0)
	world._floor()
	traffic.clear()
	stalls.clear()
	beasts.clear()
	wild.clear()
	doors.clear()
	var q := p + dir * 4.2 - Vector2(dir.y, -dir.x) * minf(lane * 0.5, 0.9)
	ride.global_position = Vector3(q.x, 0, q.y)
	ride.rotation.y = atan2(-dir.x, -dir.y)
	ride._settle(1.0)
	_herd(true)
	player.spawn_point = player.global_position
	var t0 := Time.get_ticks_msec()
	for i in 4:
		await get_tree().process_frame
	while not world.ready_near and Time.get_ticks_msec() - t0 < 9000:
		await get_tree().process_frame
	_free_spot(s, dir, lane)
	player.can_control = true
	player.rig.snap()
	hud.curtain(false)
	_busy = false
	save()


## houses reach over the edge of narrow streets: step towards the middle until there is room for the hero and the camera behind
func _free_spot(s: Dictionary, dir: Vector2, lane: float) -> void:
	if not s.has("way"):
		return
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.9
	q.shape = ball
	q.collision_mask = 1
	var space := get_world_3d().direct_space_state
	for i in 7:
		var p: Vector2 = s.p + Vector2(dir.y, -dir.x) * lane * (1.0 - i / 6.0)
		var free := true
		for a: Array in [[0.0, 1.4], [0.0, 3.0], [-2.3, 2.4], [-4.4, 3.0]]:
			var b := p + dir * float(a[0])
			q.transform = Transform3D(Basis(), Vector3(b.x, Geo.height(b.x, b.y) + float(a[1]), b.y))
			if not space.intersect_shape(q, 1).is_empty():
				free = false
				break
		if free or i == 6:
			player.global_position = Vector3(p.x, Geo.height(p.x, p.y) + 1.15, p.y)
			return


func get_on() -> void:
	player.riding = ride
	player.get_node("CollisionShape3D").disabled = true
	player._model.visible = false
	_herd(false)
	ride.mount(1)
	player.spring_arm.spring_length = Vehicle.KIND[ride.kind][8]


func get_off() -> void:
	var side: Vector3 = ride.global_basis.x * (-1.0) * (Vehicle.KIND[ride.kind][4] + 0.75)
	player.riding = null
	ride.unmount()
	var p: Vector3 = ride.global_position + side
	player.global_position = Vector3(p.x, Geo.height(p.x, p.z) + 1.15, p.z)
	player.velocity = Vector3.ZERO
	player.get_node("CollisionShape3D").disabled = false
	player._model.visible = true
	player.spring_arm.spring_length = 4.6
	_herd(true)


## your creatures ride along out of sight and jump down beside you
func _herd(out: bool) -> void:
	var i := 0
	for c in player.party:
		if not is_instance_valid(c):
			continue
		c.visible = out
		c.process_mode = Node.PROCESS_MODE_INHERIT if out else Node.PROCESS_MODE_DISABLED
		if out:
			var p: Vector3 = player.global_position + player.global_basis * Vector3([-1.8, 1.8, -2.8][i % 3], 0, 0.6)
			c.global_position = Vector3(p.x, Geo.height(p.x, p.z) + 0.2, p.z)
			c.velocity = Vector3.ZERO
			c.reset_physics_interpolation()
		i += 1


func _paint(k: String) -> Color:
	if paints.has(k):
		return Color(paints[k])
	return {"scooter": Color(0.10, 0.22, 0.42), "bike": Color(0.05, 0.05, 0.06), "car": Color(0.72, 0.72, 0.70), "jeep": Color(0.12, 0.16, 0.13), "cycle": Color(0.35, 0.05, 0.05), "tractor": Color(0.60, 0.08, 0.05)}.get(k, Color(0.5, 0.5, 0.5))


## another vehicle (keys 1-6 beside your own)
func change_ride(k: String) -> void:
	if k == ride.kind:
		return
	var on: bool = player.riding != null
	if on:
		get_off()
	var n := Vehicle.new()
	n.kind = k
	n.paint = _paint(k)
	var at := ride.global_position
	var yaw := ride.rotation.y
	ride.queue_free()
	ride = n
	add_child(n)
	n.global_position = at
	n.rotation.y = yaw
	n._settle(1.0)
	if on:
		get_on()
	hud.say(Vehicle.KIND[k][7])


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("atlas") and not player.talking:
		map.toggle()
	elif e is InputEventKey and e.pressed and not e.echo and not map.visible and (near_ride or player.riding):
		var i: int = e.physical_keycode - KEY_1
		if i >= 0 and i < KIND_KEYS.size() and absf(ride.speed) < 1.0:
			change_ride(KIND_KEYS[i])


func _process(dt: float) -> void:
	if player == null or _busy:
		return
	near_ride = player.riding == null and ride.global_position.distance_to(player.global_position) < 3.2
	_gather_t -= dt
	_aim_t -= dt
	if _aim_t <= 0.0:
		_aim_t = 0.08
		_look_round()
	if player.can_control and not player.talking and Input.is_action_just_pressed("interact"):
		_look_round()
		_act()
	if player.riding == null and player.can_control and Input.is_action_just_pressed("cmd_call"):
		_call()
	traffic.hour = light.hour
	light.indoors = doors.inside != null
	# never fall through: the land is known everywhere
	var y := Geo.height(player.global_position.x, player.global_position.z)
	if player.riding == null and player.global_position.y < y - 2.0:
		player.global_position.y = y + 1.2
		player.velocity.y = 0.0
	_where_t -= dt
	if _where_t <= 0.0:
		_where_t = 0.6
		var at := Streets.where(world, player.global_position.x, player.global_position.z)
		hud.place(at)
		if at[1] != "" and doors.inside == null and player.riding == null and player.is_on_floor():
			player.spawn_point = player.global_position            # you wake up on the last street you walked on
		_note()
		var g := goal()
		if not g.is_empty() and int(sims.tracked) == 0 and g.at.distance_to(Vector2(player.global_position.x, player.global_position.z)) < 16.0:
			if mark.has("pay"):
				player.reward(mark.pay, mark.pay, "")
				sims.sim.deed("gift", sims.nearest_town(player.global_position), 0.08, "ran an errand")
				hud.say("%s   +%d coins" % [g.name, mark.pay])
			else:
				hud.say(g.name)
			mark = {}
	if mark.has("left") and not get_tree().paused:
		mark.left -= dt
		if mark.left <= 0.0:
			hud.say("Too late for %s" % mark.name)
			mark = {}


## whistle: your vehicle comes to the nearest bit of street
func _call() -> void:
	if doors.inside != null:
		hud.say("Not in here")
		return
	var p := player.global_position + player.global_basis.x * 1.6
	ride.global_position = Vector3(p.x, 0, p.z)
	ride.rotation.y = player.rotation.y
	ride._settle(1.0)


