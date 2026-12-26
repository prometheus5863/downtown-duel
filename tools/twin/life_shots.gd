extends SceneTree
## The people: talks to somebody in the street, a shopkeeper (and buys), a family at home, somebody with a story; the almanac, the bag, saving.
## SHOTDIR=<dir> godot --path . -s tools/twin/life_shots.gd [-- street shop home crowd menus save]
const Geo := preload("res://scripts/twin/geo.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const Facade := preload("res://scripts/twin/facade.gd")
var g: Node
var file := "user://twin_test_%d.json" % OS.get_process_id()
var p: CharacterBody3D


func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("SHOTDIR"), n])


func wait(s: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < s * 1000.0:
		await process_frame


func ready_() -> void:
	await process_frame
	while g._busy:
		await process_frame


func _init() -> void:
	root.size = Vector2i(1280, 720)
	load("res://scripts/graphics.gd").forced_tier = 3
	load("res://scripts/twin/game.gd").save_path = file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	var t0 := Time.get_ticks_msec()
	g = load("res://scenes/twin.tscn").instantiate()
	root.add_child(g)
	await ready_()
	print("ready after ", Time.get_ticks_msec() - t0, " ms; ", g.sims.sim.date(), ", ", g.sims.sim.s.people.size(), " people")
	p = g.player
	g.hud._help_t = 0.0
	var arg := OS.get_cmdline_user_args()
	for k in ["street", "crowd", "shop", "services", "home", "beasts", "wild", "gather", "errand", "menus", "save"]:
		if arg.is_empty() or k in arg:
			await call(k)
	quit()


## stand in front of something, looking at it
func face(n: Vector3, from: Vector3, d := 1.7) -> void:
	var v := from
	v.y = 0.0
	v = v.normalized()
	var at := n + v * d
	p.global_position = Vector3(at.x, n.y + 1.1, at.z)
	var yaw := atan2(v.x, v.z)
	p.rotation.y = yaw
	p.cam_pivot.rotation.y = yaw
	p.rig.snap()


func talk(node: Node, name_: String, ask: Array) -> void:
	g._look_round()
	print("  F: ", g.target.get("label", "-"))
	g.hud.menus.open_for(node)
	await wait(1.0)
	print("  ", g.hud.menus._title.text, ": ", g.hud.menus._text.text, "  ", node.chips().map(func(c): return c[0]) if node.has_method("chips") else "")
	await snap(name_)
	for o: String in ask:
		if g.hud.menus.is_open:
			g.hud.menus._choose(o)
			print("  > ", o, "\n    ", g.hud.menus._text.text.replace("\n", "\n    "))
			await wait(0.15)


func street() -> void:
	await wait(4.0)
	var best: Dictionary = {}
	for w in g.traffic.walkers:
		if w.talk and (best.is_empty() or w.n.position.distance_to(p.global_position) < best.n.position.distance_to(p.global_position)):
			best = w
	if best.is_empty():
		print("nobody in the street")
		return
	print("STREET ", g.traffic.walkers.size(), " walkers")
	face(best.n.global_position, best.n.global_basis.z)
	await talk(best.talk, "street1", ["Where am I?", "What's near here?", "I'm looking for...", "A hospital", "Any news?", "What do things cost?", "Who are you?"])
	await wait(0.3)
	await snap("street2")
	g.hud.menus.close()
	await wait(0.8)
	await snap("street3")


func crowd() -> void:
	var T: Dictionary = g.sims.spot("haldwani")
	g.travel(Vector2(T.pos[0], T.pos[1]))
	await ready_()
	await wait(3.0)
	print("CROWD town ", g.crowd._town, " out ", g.crowd._out.size(), " graph points ", g._ways.values().map(func(a): return a.get_point_count()))
	await snap("crowd1")
	var pick: Node3D = null
	for c in g.crowd.others():
		if pick == null or (c._tag.text.begins_with("!") and not pick._tag.text.begins_with("!")):
			pick = c
	if pick == null:
		return
	var t0: Vector3 = pick.global_position
	await wait(2.0)
	print("  ", pick.display_name, " moved ", pick.global_position.distance_to(t0), " goal ", pick._goal, " way ", pick._path.size(), " job ", pick._p.job)
	face(pick.global_position, pick.global_basis.z)
	await talk(pick, "crowd2", ["What's going on?", "Who are you?", "Your family?", "What do you need?"])
	g.hud.menus.close()
	await wait(0.5)


func shop() -> void:
	var found := {}
	for r in range(0, 4):
		for z in range(-r, r + 1):
			for x in range(-r, r + 1):
				if maxi(absi(x), absi(z)) != r:
					continue
				for b: Dictionary in Streets.built(g.world, Vector2i(5 + x, 1 + z)):
					if b.kind != 1 or not found.is_empty():
						continue
					for q: Dictionary in g.doors.ways(b):
						if q.type == Facade.OPEN and q.side == 0 and found.is_empty() and b.floors >= 2:
							var out := Vector2(q.b.y - q.a.y, q.a.x - q.b.x).normalized() * -1.0
							if Streets.buildings_near(g.world, (q.a + q.b) * 0.5 + out * 2.6, 1.0).is_empty():
								found = {"b": b, "q": q, "out": out}
	var mid: Vector2 = (found.q.a + found.q.b) * 0.5
	var at: Vector2 = mid + found.out * 1.6
	g.travel(at, true)
	await ready_()
	p.global_position = Vector3(at.x, Geo.height(at.x, at.y) + 1.2, at.y)
	p.cam_pivot.rotation.y = atan2(found.out.x, found.out.y)
	p.rotation.y = p.cam_pivot.rotation.y
	p.rig.snap()
	await wait(1.6)
	var n: Node3D = g.doors.places[found.b.id].node
	print("SHOP ", found.b.id, " ", n.folk.size(), " keepers: ", n.folk.map(func(f): return f.get_child(f.get_child_count() - 1).shop), " inside ", g.doors.inside == n, " ", g.inside_name() if g.doors.inside else "")
	g._look_round()
	print("  F: ", g.target.get("label", "-"))
	await snap("shop1")
	if g.target.get("kind", "") == "talk":
		g._act()
		await wait(1.0)
		await snap("shop2")
		g.hud.menus._choose("Show me what you have")
		await wait(0.9)
		print("  market open ", g.hud.menus.trade.visible, " town ", g.hud.menus.trade.town, " tab ", g.hud.menus.trade.tab)
		p.coins = 200
		var good: String = g.sims.open_goods(g.hud.menus.trade.town)[0]
		print("  ", g.sims.buy(g.hud.menus.trade.town, good, 2))
		g.hud.menus.trade.show_tab(g.hud.menus.trade.tab)
		await wait(0.3)
		await snap("shop3")
		g.hud.menus.close()
	await wait(0.5)


## every kind of shop does its thing
func services() -> void:
	p.coins = 5000
	var n := Node3D.new()
	g.add_child(n)
	n.global_position = p.global_position + p.global_basis.x * 2.0
	var P: Node3D = load("res://scripts/twin/person.gd").make(4242, "man")
	n.add_child(P)
	var k: Node3D = g.meet(P, 4242)
	k.role = "keeper"
	var Trades = load("res://scripts/twin/trades.gd")
	print("SERVICES")
	p.hp = 20
	for t: Array in [[1, ["Something for the pain (12 coins)"]], [8, ["Something to eat (6 coins)"]], [11, ["Teach me something (20 coins)"]], [16, ["Cut my hair (15 coins)", "Parted, with a beard"]], [46, ["I need new clothes (35 coins)", "A saffron kurta"]],
			[27, ["Paint my scooter (40 coins)", "Mustard"]], [31, ["Is there a house for sale?", "BUY"]], [45, ["Take me somewhere", "GO"]]]:
		k.shop = {"name": g.BOARDS[t[0]], "real": false, "tab": "goods", "board": t[0]}
		var first: Array = k.talk_begin().options
		var before: int = p.coins
		for o: String in t[1]:
			if o == "BUY":
				o = "Buy it (%d coins)" % k.get_meta("house", {}).get("price", 0)
			if o == "GO":
				o = "Motahaldu (%d coins)" % Trades._fare(Vector2(k.global_position.x, k.global_position.z).distance_to(Vector2(662, 8640)))
			var a: Dictionary = k.talk_choose(o)
			print("  ", g.BOARDS[t[0]], " > ", o, " (offered ", o in first or o != t[1][0], "): ", a.text.replace("\n", " / "))
		print("     paid ", before - p.coins, ", hp ", p.hp, ", xp ", p.xp)
		if t[0] == 27:
			k.talk_end("")
			await wait(0.5)
			print("     ride ", g.ride.kind, " paint ", g.ride.paint.to_html(false), " kept ", g.paints)
			face(g.ride.global_position, g.ride.global_basis.x, 2.6)
			await wait(0.4)
			await snap("svc_look")
	await ready_()
	await wait(1.0)
	print("  taxi: now at ", Vector2(p.global_position.x, p.global_position.z).snapped(Vector2.ONE), " house ", g.house, " mark ", g.mark)
	g.travel(Vector2(g.house.x, g.house.z))
	await ready_()
	await wait(0.6)
	var b: Array = Streets.buildings_near(g.world, Vector2(g.house.x, g.house.z), 3.0).filter(func(e): return e[1].id == g.house.id)
	print("  my house exists: ", not b.is_empty())
	if not b.is_empty():
		var w: Dictionary = g.doors.ways(b[0][1])[0]
		for q: Dictionary in g.doors.ways(b[0][1]):
			if q.type == Facade.DOOR:
				w = q
		print("  its door says: ", g.doors.label({"b": b[0][1], "w": w}))
	if is_instance_valid(n):
		n.queue_free()


func beasts() -> void:
	g.travel(Vector2(1419, 443))
	await ready_()
	await wait(7.0)
	var kinds := {}
	for b in g.beasts.list:
		kinds[b.kind + " " + b["do"]] = kinds.get(b.kind + " " + b["do"], 0) + 1
	print("BEASTS in the bazaar ", kinds)
	var best := {}
	for b in g.beasts.list:
		if best.is_empty() or b.n.position.distance_to(p.global_position) < best.n.position.distance_to(p.global_position):
			best = b
	if not best.is_empty():
		face(best.n.global_position, best.n.global_basis.x, 1.9)
		await wait(0.5)
		g._look_round()
		print("  F: ", g.target.get("label", "-"))
		await snap("beast1")
		g._act()
		await wait(0.7)
		await snap("beast2")
	g.travel(Vector2(640, 8900))
	await ready_()
	await wait(9.0)
	kinds = {}
	for b in g.beasts.list:
		kinds[b.kind + " " + b["do"]] = kinds.get(b.kind + " " + b["do"], 0) + 1
	print("  round Motahaldu ", kinds)
	best = {}
	for b in g.beasts.list:
		if b.kind != "dog" and (best.is_empty() or b.n.position.distance_to(p.global_position) < best.n.position.distance_to(p.global_position)):
			best = b
	if not best.is_empty():
		face(best.n.global_position, best.n.global_basis.x + best.n.global_basis.z * 0.5, 3.6)
		await wait(0.5)
		await snap("beast3")


func wild() -> void:
	for at: Vector2 in [Vector2(3600, 6000), Vector2(2440, 120)]:
		g.travel(at)
		await ready_()
		p.global_position = Vector3(at.x, Geo.height(at.x, at.y) + 1.2, at.y)
		g.world._floor()
		p.rig.snap()
		await wait(14.0)
		print("WILD at ", at, " ground ", Geo.ground(at.x, at.y), " wildness ", snappedf(g.wild.wildness(at), 0.01), ": ", g.wild.list.map(func(e): return "%s L%d %s%dm" % [e.display_name, e.level, "! " if e.aggressive else "", e.global_position.distance_to(p.global_position)]))
		var best: Node3D = null
		for e in g.wild.list:
			if best == null or e.global_position.distance_to(p.global_position) < best.global_position.distance_to(p.global_position):
				best = e
		if best == null:
			continue
		best.aggressive = false
		best._state = "idle"
		face(best.global_position, Vector3(0.4, 0, 1), 2.4)
		await wait(0.8)
		g._look_round()
		print("  F: ", g.target.get("label", "-"), "  on the floor ", best.is_on_floor(), " height over ground ", snappedf(best.global_position.y - Geo.height(best.global_position.x, best.global_position.z), 0.01))
		await snap("wild_%d" % int(at.x))
		if p.party.is_empty():
			g.hud.menus.open_for(best)
			await wait(0.8)
			print("  ", g.hud.menus._title.text, ": ", g.hud.menus._text.text, " ", g.hud.menus._buttons.map(func(b): return b.text))
			await snap("wild_talk")
			g.hud.menus.close()
			await wait(0.3)
			p.befriend(best)
			await wait(1.2)
			print("  party ", p.party.map(func(c): return c.display_name))
			await snap("wild_friend")
	g.travel(Vector2(1419, 443))
	await ready_()
	await wait(1.0)
	print("  friend came along: ", p.party.map(func(c): return snappedf(c.global_position.distance_to(p.global_position), 0.1)))
	g.ride.global_position = p.global_position + Vector3(1.5, 0, 0)
	g.get_on()
	await wait(0.4)
	print("  while riding visible: ", p.party.map(func(c): return c.visible))
	g.get_off()
	await wait(0.5)
	print("  off again: ", p.party.map(func(c): return [c.visible, snappedf(c.global_position.distance_to(p.global_position), 0.1)]))


func gather() -> void:
	var Harvest = load("res://scripts/twin/harvest.gd")
	print("GATHER")
	for at: Vector2 in [Vector2(-250, 8700), Vector2(3600, 6000), Vector2(2400, 60), Vector2(-3200, -1800)]:
		var got := {}
		for i in 400:
			var h: Dictionary = Harvest.at(at + Vector2(i % 20, i / 20) * 6.0)
			var l: String = h.get("label", "-")
			got[l] = got.get(l, 0) + 1
		print("  ", at, " ground ", Geo.ground(at.x, at.y), " ", got)
	g.travel(Vector2(-250, 8700))
	await ready_()
	for i in 200:
		var q := Vector2(-250, 8700) + Vector2(i % 20, i / 20) * 5.0
		if not Harvest.at(q).is_empty():
			p.global_position = Vector3(q.x, Geo.height(q.x, q.y) + 1.1, q.y)
			g.world._floor()
			p.cam_pivot.rotation.y = 0.0
			p.rig.snap()
			break
	await wait(0.8)
	g._look_round()
	print("  F: ", g.target.get("label", "-"))
	var before: Dictionary = p.inventory.duplicate()
	g._act()
	await wait(0.35)
	await snap("gather")
	print("  bag ", before, " -> ", p.inventory)


func errand() -> void:
	g.travel(Vector2(1419, 443))
	await ready_()
	var n: Node3D = load("res://scripts/twin/person.gd").make(41, "woman")
	g.add_child(n)
	n.global_position = p.global_position + Vector3(1.2, 0, 0)
	var k: Node3D = g.meet(n, 41)
	var o: Array = k.talk_begin().options
	print("ERRAND offered ", "Can I help you?" in o)
	print("  ", k.talk_choose("Can I help you?").text)
	print("  ", k.talk_choose("I'll take it there").text.replace("\n", " / "), " ", g.mark)
	await wait(0.5)
	await snap("errand1")
	var c: int = p.coins
	var at: Vector2 = g.mark.at
	g.travel(at)
	await ready_()
	p.global_position = Vector3(at.x, Geo.height(at.x, at.y) + 1.2, at.y)
	await wait(1.2)
	print("  arrived: +", p.coins - c, " coins, mark ", g.mark)
	await snap("errand2")
	n.queue_free()


func home() -> void:
	var sim = g.sims.sim
	var pick := {}
	for h in sim.s.homes.values():
		if h.t == "haldwani" and int(h.plot) >= 0 and h.who.size() >= 3 and (pick.is_empty() or h.items.size() > pick.items.size()):
			pick = h
	if pick.is_empty():
		print("no family")
		return
	var q: Array = g.sims.spots.haldwani.plots[int(pick.plot)]
	var out := Vector2(sin(q[2]), cos(q[2]))
	var at := Vector2(q[0], q[1]) + out * 3.8
	g.travel(at, true)
	await ready_()
	p.global_position = Vector3(at.x, Geo.height(at.x, at.y) + 1.2, at.y)
	p.cam_pivot.rotation.y = atan2(out.x, out.y)
	p.rotation.y = p.cam_pivot.rotation.y
	p.rig.snap()
	await wait(0.6)
	g._look_round()
	print("HOME of ", pick.who.map(func(i): return sim.s.people[i].name), " items ", pick.items.map(func(i): return i[0]), "\n  F: ", g.target.get("label", "-"))
	await snap("home1")
	if g.doors.door.is_empty():
		print("  no door: ", Streets.buildings_near(g.world, at, 6.0).map(func(e): return [snappedf(e[0], 0.1), e[1].kind, e[1].box.has_point(Vector2(q[0], q[1]))]))
		return
	g.doors.open(g.doors.door)
	await wait(1.2)
	Input.action_press("move_forward")
	await wait(1.3)
	Input.action_release("move_forward")
	await wait(0.6)
	print("  inside ", g.doors.inside != null, " ", g.inside_name() if g.doors.inside else "", " at home: ", g.crowd.home.keys().map(func(i): return sim.s.people[i].name))
	await snap("home2")
	if g.doors.inside == null:
		return
	for c in g.crowd.home.values():
		face(c.global_position, c.global_basis.z, 1.3)
		await wait(0.3)
		await talk(c, "home3", ["Your family?", "What do you need?"])
		g.hud.menus.close()
		await wait(0.6)
		break
	for c in g.doors.inside.get_children():
		if c.has_method("family"):
			await talk(c, "home4", [])
			g.hud.menus.close()
	await wait(0.5)


func menus() -> void:
	for t in ["world", "people", "karma"]:
		g.hud.almanac.tab = t
		g.hud.almanac.open()
		await create_timer(0.5, true, false, true).timeout
		await snap("almanac_" + t)
		g.hud.almanac.close()
		await wait(0.1)
	g.hud.bag.open()
	await create_timer(0.6, true, false, true).timeout
	await snap("bag")
	g.hud.bag.close()
	await wait(0.2)


func save() -> void:
	p.coins = 321
	g.light.hour = 17.5
	g.change_ride("jeep")
	var t0 := Time.get_ticks_usec()
	var ok: bool = g.save()
	print("SAVE ", ok, " in ", (Time.get_ticks_usec() - t0) / 1000.0, " ms, ", FileAccess.get_file_as_string(file).length() / 1024, " KB")
	var at := p.global_position
	var month: int = g.sims.sim.s.month
	g.queue_free()
	await process_frame
	await process_frame
	g = load("res://scenes/twin.tscn").instantiate()
	root.add_child(g)
	await ready_()
	p = g.player
	print("  back: ", p.global_position.distance_to(at), " m from there, coins ", p.coins, " hour ", g.light.hour, " ride ", g.ride.kind, " month same ", g.sims.sim.s.month == month)
	await wait(1.0)
	await snap("saved")
	t0 = Time.get_ticks_usec()
	var worst := 0.0
	var last := Time.get_ticks_usec()
	g.sims.clock = 1e6                                      # a month passes: how long is the longest frame?
	for i in 90:
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
	print("  month passed: ", g.sims.sim.s.month != month, " worst frame ", worst, " ms")
