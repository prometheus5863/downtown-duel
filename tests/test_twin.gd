extends SceneTree
## The real-size Haldwani (scenes/twin.tscn): is the map whole and in the right place, can you walk, ride, go into houses, trade,
## travel across it, and is everything still there after saving?

const Harness := preload("res://tests/harness.gd")
const Geo := preload("res://scripts/twin/geo.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const Facade := preload("res://scripts/twin/facade.gd")
const Inside := preload("res://scripts/twin/inside.gd")
const Harvest := preload("res://scripts/twin/harvest.gd")
const Trades := preload("res://scripts/twin/trades.gd")
const Person := preload("res://scripts/twin/person.gd")
const Tile := preload("res://scripts/twin/tile.gd")
const Data := preload("res://scripts/data.gd")
const TwinGame := preload("res://scripts/twin/game.gd")
var plain := Person.hero.duplicate()                  # what the hero wears before visiting a tailor
var t: Harness
var g: Node
var p: CharacterBody3D


func _init() -> void:
	t = Harness.new(self, 200.0)
	await process_frame
	_map()
	TwinGame.save_path = Harness.TEST_SAVE
	await _start()
	_places()
	await _walk()
	await _houses()
	await _ride()
	_shops()
	await _errands()
	await _options()
	await _saving()
	g.queue_free()
	await create_timer(0.3).timeout                      # let the sounds end
	t.finish()


func _start() -> void:
	g = load("res://scenes/twin.tscn").instantiate()
	root.add_child(g)
	await _settled()
	p = g.player


func _settled() -> void:
	await process_frame
	while g._busy:
		await process_frame


## the packed files: complete, and every record makes sense
func _map() -> void:
	Geo.setup()
	Streets.setup()
	var m: Dictionary = Geo.meta
	var tiles := int(m.tw) * int(m.td)
	t.ok(m.area[2] > 19000.0 and m.area[3] > 27000.0, "the map is 20 by 29 km", str(m.area))
	var raw := {}
	for f in ["buildings", "lines", "trees", "walls"]:
		raw[f] = Geo.read(f)
		var last := 0
		var bad := 0
		for i in tiles + 1:
			var v: int = raw[f].decode_u32(i * 4)
			bad += int(v < last)
			last = v
		t.ok(bad == 0 and last == raw[f].size() - (tiles + 1) * 4, "%s: the index fits the file" % f, "%d, %d of %d" % [bad, last, raw[f].size()])
	# buildings
	var head := (tiles + 1) * 4
	var d: PackedByteArray = raw.buildings
	var seen := PackedByteArray()
	seen.resize(Geo.roofs.size() / 2)
	var n := 0
	var wrong := 0
	var kinds := [0, 0, 0, 0, 0]
	var at := head
	while at < d.size():
		var c := d.decode_u8(at + 2)
		var id := d.decode_u32(at + 8)
		if id >= seen.size() or seen[id] == 1 or c < 3 or d.decode_u8(at) > 4 or (d.decode_u8(at + 1) & 15) < 1:
			wrong += 1
		else:
			seen[id] = 1
			kinds[d.decode_u8(at)] += 1
		n += 1
		at += 12 + c * 4
	t.ok(n > 200000 and wrong == 0, "over 200,000 buildings, each with an outline, storeys and a roof colour", "%d, %d wrong" % [n, wrong])
	t.ok(kinds.min() > 500, "houses, shops, unplastered houses, sheds and halls", str(kinds))
	# streets
	d = raw.lines
	at = head
	n = 0
	wrong = 0
	var km := {}
	var street := [0, 0]                    # wide streets: points looked at, and how many of them the ground map calls built-up
	var tile := 0
	while at < d.size():
		var c := d.decode_u16(at + 6)
		var k := d.decode_u8(at)
		while tile + 1 < tiles and int(d.decode_u32((tile + 1) * 4)) + head <= at:
			tile += 1
		if k < 4:
			var p := Vector2((tile % int(m.tw) + int(m.tx0)) * 256.0, (tile / int(m.tw) + int(m.tz0)) * 256.0) + Vector2(d.decode_s16(at + 12), d.decode_s16(at + 14)) / 16.0
			street[0] += 1
			street[1] += int(Geo.ground(p.x, p.y) == 9)
		wrong += int(c < 2 or k > 19 or d.decode_u16(at + 4) >= Streets.names.size())
		var l := 0.0
		for i in c - 1:
			l += Vector2(d.decode_s16(at + 12 + i * 4), d.decode_s16(at + 14 + i * 4)).distance_to(Vector2(d.decode_s16(at + 16 + i * 4), d.decode_s16(at + 18 + i * 4))) / 16000.0
		km[k] = km.get(k, 0.0) + l
		n += 1
		at += 12 + c * 4
	var road: float = range(0, 7).reduce(func(a, k): return a + km.get(k, 0.0), 0.0)
	t.ok(wrong == 0 and road > 1000.0, "more than 1,000 km of streets", "%d lines, %d wrong, %.0f km" % [n, wrong, road])
	t.ok(street[0] > 1000 and street[1] > street[0] * 0.8, "streets lie where the ground map has streets", "%d of %d" % [street[1], street[0]])
	t.ok(km.get(9, 0.0) > 25.0 and km.get(10, 0.0) > 40.0, "dividers on the main roads, and the railway", str(km))
	wrong = 0
	for i in range(head + 3, raw.trees.size(), 4000):
		wrong += int(raw.trees[i] > 4)
	t.ok((raw.trees.size() - head) / 4 > 1000000 and wrong == 0, "more than a million trees", str((raw.trees.size() - head) / 4))
	# names stand on buildings that exist
	wrong = 0
	n = 0
	for k in Geo.signs:
		for s in Geo.signs[k].signs:
			n += 1
			wrong += int(seen[int(s[11])] == 0)
	t.ok(n > 500 and wrong == 0, "every real name stands on a building", "%d of %d don't" % [wrong, n])


## are things where they are in the world?
func _places() -> void:
	var at := {}
	for a in Streets.places:
		if a[3] == "station":
			at[a[4]] = Vector2(a[0], a[1])
	var hld: Vector2 = at.get("Haldwani", at.get("Haldwani Railway Station", Vector2(1982, 309)))
	var kgm: Vector2 = at.get("Kathgodam", Vector2(3336, -5317))
	var lku: Vector2 = at.get("Lalkuan Junction", at.get("Lalkuan", Vector2(225, 16317)))
	t.ok(absf(hld.distance_to(kgm) - 5800.0) < 300.0 and absf(hld.distance_to(lku) - 16100.0) < 400.0, "true distances between the three railway stations", "%.0f, %.0f m" % [hld.distance_to(kgm), hld.distance_to(lku)])
	var h := [kgm, hld, Vector2(662, 8640), lku].map(func(q): return Geo.height(q.x, q.y))
	var dem := [515.0, 437.3, 336.8, 259.0]              # Copernicus DEM at these places
	t.ok(range(4).all(func(i): return absf(h[i] - dem[i]) < 5.0), "the land falls from Kathgodam to Lalkuan as it does", str(h))
	t.eq(Streets.where(g.world, 662, 8640)[0], "Motahaldu", "Motahaldu is Motahaldu")
	t.eq(Streets.where(g.world, 2440, 120)[0], "Gaula river bed", "the bed of the Gaula")
	t.ok(String(Streets.where(g.world, 3600, 6000)[0]).begins_with("Forest"), "the sal forest across the river", Streets.where(g.world, 3600, 6000)[0])
	var s := Streets.near(g.world, 1419, 443)
	t.eq(Streets.names[s.way.name], "Kaladhungi Road", "Kaladhungi Road runs through the bazaar")
	var good := Data.table("goods")
	var odd := 0
	var got := {}
	for q: Vector2 in [Vector2(-250, 8700), Vector2(3600, 6000), Vector2(2400, 60)]:
		for i in 400:
			var x := Harvest.at(q + Vector2(i % 20, i / 20) * 6.0)
			if not x.is_empty():
				odd += int(not good.has(x.good) and not Data.table("materials").has(x.good) and not Data.table("resources").has(x.good) and p.icon_for(x.good) == null)
				got[x.good] = true
	t.ok(odd == 0 and got.size() >= 6, "fields, forest and river bed give real goods", "%d odd, %s" % [odd, got.keys()])


func _walk() -> void:
	var under := func() -> float: return p.global_position.y - Geo.height(p.global_position.x, p.global_position.z)
	await t.frames(30)
	t.ok(p.is_on_floor() and under.call() > 0.8 and under.call() < 1.6, "the hero stands on the street", "%.2f" % under.call())
	var me := Vector2(p.global_position.x, p.global_position.z)      # every tile within the range of full detail, wherever the game starts
	var c := Vector2i(floori(me.x / 256.0), floori(me.y / 256.0))
	var due := 0
	var there := 0
	for z in range(-2, 3):
		for x in range(-2, 3):
			var k := c + Vector2i(x, z)
			var a := Vector2(k) * 256.0
			if me.distance_to(me.clamp(a, a + Vector2(256, 256))) < g.world.reach[0] - 15.0:
				due += 1
				there += int(g.world.tiles.has(k) and g.world.tiles[k].level == 0)
	t.ok(due >= 4 and there == due, "the town around is there", "%d of %d tiles" % [there, due])
	var from := p.global_position
	Input.action_press("move_forward")
	await t.frames(80)
	Input.action_release("move_forward")
	t.ok(from.distance_to(p.global_position) > 3.0 and under.call() > 0.6 and under.call() < 2.0, "walking", "%.1f m, %.2f up" % [from.distance_to(p.global_position), under.call()])
	# the walking floor is the same land as the one you see, on a slope too
	g.travel(Vector2(3336, -5317))
	await _settled()
	await t.frames(20)
	t.ok(under.call() > 0.7 and under.call() < 1.7, "Kathgodam: on the ground", "%.2f" % under.call())
	t.ok(p.global_position.distance_to(Vector3(3336, p.global_position.y, -5317)) < 150.0, "travel by map arrives", str(p.global_position))


## Go into houses of every kind.
func _houses() -> void:
	g.travel(Vector2(1395, 430), true)
	await _settled()
	var tried := 0
	var none := []
	var ways_in := 0
	for k in [Vector2i(5, 1), Vector2i(5, 2), Vector2i(2, 34), Vector2i(1, 66)]:
		var all: Array = Streets.built(g.world, k)
		for i in range(0, all.size(), maxi(all.size() / 28, 1)):
			var b: Dictionary = all[i]
			Streets.base_of(b)
			var w: Array = g.doors.ways(b)
			tried += 1
			if w.is_empty():
				none.append([k, b.id, b.kind])
				continue
			var n := Inside.new()
			if n.build(b, w[0].side, w[0].bay if w[0].type == Facade.SHUT else -1):
				ways_in += 1
				if n.rooms.is_empty():
					none.append([k, b.id, "no room"])
			else:
				none.append([k, b.id, b.kind, b.box.size])
			n.free()
	t.ok(tried > 80 and ways_in >= tried * 0.97, "every kind of building can be entered", "%d of %d; %s" % [ways_in, tried, none])
	# the way a player does it
	var here := Vector2(p.global_position.x, p.global_position.z)
	var door := {}
	var best := 1e9
	for e in Streets.buildings_near(g.world, here, 60.0):
		for w: Dictionary in g.doors.ways(e[1]):
			if w.type == Facade.DOOR and e[1].kind == 0 and ((w.a + w.b) * 0.5).distance_to(here) < best:
				best = ((w.a + w.b) * 0.5).distance_to(here)
				door = {"b": e[1], "w": w}
	t.ok(not door.is_empty(), "a front door in this street")
	if door.is_empty():
		return
	var mid: Vector2 = (door.w.a + door.w.b) * 0.5
	var out: Vector2 = -Vector2(door.w.b.y - door.w.a.y, door.w.a.x - door.w.b.x).normalized()
	var stand := func(q: Vector2, up: float) -> void:
		p.global_position = Vector3(q.x, up, q.y)
		p.velocity = Vector3.ZERO
		p.cam_pivot.rotation.y = atan2(out.x, out.y)
		p.rig.snap()
	stand.call(mid + out * 1.3, Streets.base_of(door.b) + 1.1)
	g.doors.open(door)
	for i in 200:
		await process_frame
		if g.doors.places.get(door.b.id, {}).get("state", "") == "ready":
			break
	var room: Node3D = g.doors.places.get(door.b.id, {}).get("node")
	t.ok(room != null and not room.rooms.is_empty(), "F opens the door and there are rooms behind it")
	if room == null:
		return
	stand.call(mid - out * 0.9, Streets.base_of(door.b) + 1.1)
	await t.frames(25)
	t.ok(g.doors.inside == room and p.is_on_floor(), "the hero stands inside", "%s, floor %s" % [g.doors.inside, p.is_on_floor()])
	t.ok(g.inside_name() != "", "the corner of the screen says where", g.inside_name())
	stand.call(mid + out * 2.4, Streets.base_of(door.b) + 1.1)
	await t.frames(10)
	t.ok(g.doors.inside == null and p.get_collision_mask_value(1), "and outside again")


func _ride() -> void:
	g.travel(Vector2(560, 10480), true, 0.0)
	await _settled()
	g.change_ride("bike")
	g.get_on()
	t.ok(p.riding == g.ride and not p._model.visible, "on the motorcycle")
	var from: Vector3 = g.ride.global_position
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await t.frames(300)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	var v: float = g.ride.speed
	t.ok(v > 12.0 and from.distance_to(g.ride.global_position) > 30.0, "it gets going on the highway", "%.0f km/h, %.0f m" % [v * 3.6, from.distance_to(g.ride.global_position)])
	t.ok(absf(g.ride.global_position.y - Geo.height(g.ride.global_position.x, g.ride.global_position.z)) < 0.3, "its wheels are on the road")
	g.ride.speed = 0.0
	g.get_off()
	t.ok(p.riding == null and p._model.visible, "off again")
	g.change_ride("scooter")


func _shops() -> void:
	var open := {}
	for s: int in [6, 24, 40, 46]:                       # 3:00, 12:00, 20:00, 23:00
		var n := 0
		for i in 1000:
			n += int(Facade.open_at(i / 1000.0, s))
		open[s] = n / 10
	t.ok(open[24] > 50 and open[6] < 8 and open[46] < 10 and open[40] > open[46], "shops open in the morning and close at night", str(open))
	var P: Node3D = Person.make(4242, "man")
	g.add_child(P)
	P.global_position = Vector3(1395, Geo.height(1395, 430), 430)
	var k: Node3D = g.meet(P, 4242)
	k.role = "keeper"
	k.shop = {"name": "Tea Stall", "real": false, "tab": "food", "board": 8}
	p.coins = 1000
	p.hp = 40
	t.ok("Something to eat (6 coins)" in k.talk_begin().options, "a tea stall sells something to eat")
	k.talk_choose("Something to eat (6 coins)")
	t.ok(p.coins == 994 and p.hp > 40, "which costs 6 coins and does you good", "%d coins, %d hp" % [p.coins, p.hp])
	k.talk_choose("I'm looking for...")
	k.talk_choose("Something to eat")
	t.ok(p.coins == 994 and not g.mark.is_empty(), "asking the way to a restaurant is free", "%d coins, %s" % [p.coins, g.mark])
	k.shop.board = 27
	k.talk_choose("Paint my scooter (40 coins)")
	k.talk_choose("Mustard")
	k.shop.board = 46
	k.talk_choose("I need new clothes (35 coins)")
	k.talk_choose("A saffron kurta")
	k.shop.board = 11
	k.talk_choose("Teach me something (20 coins)")
	k.shop.board = 31
	k.talk_choose("Is there a house for sale?")
	var h: Dictionary = k.get_meta("house", {})
	t.ok(not h.is_empty(), "a property dealer finds you a house")
	p.coins = 5000
	k.talk_choose("Buy it (%d coins)" % h.get("price", 0))
	t.ok(g.paints.has("scooter") and Person.hero.wear == "kurta" and g.learned == 1 and int(g.house.get("id", -1)) == int(h.get("id", -2)), "paint, clothes, a lesson and a house", "%s %s %d %s" % [g.paints, Person.hero, g.learned, g.house])
	k.talk_end("")
	P.queue_free()


func _errands() -> void:
	g.mark = {}
	var P: Node3D = Person.make(41, "woman")
	g.add_child(P)
	P.global_position = Vector3(1395, Geo.height(1395, 430), 430)
	var k: Node3D = g.meet(P, 41)
	t.ok("Can I help you?" in k.talk_begin().options, "somebody has an errand")
	k.talk_choose("Can I help you?")
	k.talk_choose("I'll take it there")
	t.ok(g.mark.has("pay") and g.mark.left > 60.0, "it is marked, with pay and time", str(g.mark))
	k.talk_end("")
	var coins: int = p.coins
	var pay: int = g.mark.get("pay", 0)
	var to: Vector2 = g.mark.get("at", Vector2.ZERO)
	P.queue_free()
	g.travel(to)
	await _settled()
	p.global_position = Vector3(to.x, Geo.height(to.x, to.y) + 1.1, to.y)
	for i in 120:
		await process_frame
		if g.mark.is_empty():
			break
		await create_timer(0.02).timeout
	t.ok(g.mark.is_empty() and p.coins == coins + pay and pay > 0, "and paid on arrival", "%d -> %d, pay %d" % [coins, p.coins, pay])


func _options() -> void:
	var key := func(k: int) -> void:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = true
		root.push_input(e)
	key.call(KEY_ESCAPE)
	await process_frame
	t.ok(g.options.visible and paused, "Esc pauses and shows the options")
	key.call(KEY_ESCAPE)
	await process_frame
	t.ok(not g.options.visible and not paused, "Esc again goes on")
	var far := []
	for q in 3:
		g.options.tier = q
		g.options.apply()
		far.append(g.world.reach[2])
	t.ok(far[0] < far[1] and far[1] < far[2], "three picture qualities see different distances", str(far))
	g.options.tier = 0
	g.options.apply()
	# ears: people and engines by day, crickets by night, water where there is water
	var ears: Node = get_first_node_in_group("twin_sounds")
	var at := func(p_: Vector2, h: float) -> Dictionary:
		p.global_position = Vector3(p_.x, Geo.height(p_.x, p_.y) + 1.1, p_.y)
		g.light.hour = h
		ears._listen()
		return ears.want.duplicate()
	var wet := Vector2.INF
	for i in 60000:
		var q := Vector2(-9000 + (i % 200) * 97, -10000 + (i / 200) * 94)
		if Geo.ground(q.x, q.y) == Geo.CLASS.WATER:
			wet = q
			break
	var day: Dictionary = at.call(Vector2(1395, 430), 11.0)
	var night: Dictionary = at.call(Vector2(1395, 430), 1.0)
	var river: Dictionary = at.call(wet, 11.0)
	t.ok(day.town > 0.8 and day.birds > 0.1 and day.crickets < 0.01 and night.town < 0.2 and night.crickets > 0.2, "the town sounds different by day and by night", "%s %s" % [day, night])
	t.ok(river.river > 0.8, "you hear water beside water", "%s at %s" % [river, wet])


func _saving() -> void:
	g.travel(Vector2(662, 8640))
	await _settled()
	g.light.hour = 17.5
	p.add_item("rice", 3)
	var was := {"house": int(g.house.id), "paint": g.paints.scooter, "learned": g.learned, "coins": p.coins, "at": p.global_position, "rice": p.item_count("rice"), "month": g.sims.sim.s.m if g.sims.sim.s.has("m") else 0}
	t.ok(g.save(), "saved")
	g.queue_free()
	for i in 4:
		await process_frame
	Person.hero = plain
	await _start()
	t.ok(int(g.house.get("id", -1)) == was.house and g.paints.get("scooter", "") == was.paint and g.learned == was.learned, "house, paint and lessons are still there", "%s %s %d" % [g.house, g.paints, g.learned])
	t.ok(Person.hero.wear == "kurta", "and the clothes", str(Person.hero))
	t.ok(p.coins == was.coins and p.item_count("rice") == was.rice, "and the money and the bag", "%d coins, %d rice" % [p.coins, p.item_count("rice")])
	t.ok(p.global_position.distance_to(was.at) < 25.0 and absf(g.light.hour - 17.5) < 0.5, "you wake up where you left, at the same time of day", "%.0f m, %.1f h" % [p.global_position.distance_to(was.at), g.light.hour])
	t.ok(g.ride.kind == "scooter" and g.ride.paint.to_html(false) == was.paint, "with your scooter in its new colour")
