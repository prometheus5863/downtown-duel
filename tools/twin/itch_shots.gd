extends SceneTree
## Pictures for the itch.io page, 1920 x 1080: SHOTDIR=<dir> godot --path . -s tools/twin/itch_shots.gd [-- bazaar ride village river home market night map forest over]
## No "check" save, no HUD unless the picture is about it. docs/itch2/PAGE.md says which file is which.
const Geo := preload("res://scripts/twin/geo.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const Facade := preload("res://scripts/twin/facade.gd")
const Tile := preload("res://scripts/twin/tile.gd")
var g: Node
var p: CharacterBody3D
var cam: Camera3D
var file := "user://twin_itch_%d.json" % OS.get_process_id()


func _init() -> void:
	root.size = Vector2i(1920, 1080)
	load("res://scripts/graphics.gd").forced_tier = 3
	load("res://scripts/twin/game.gd").save_path = file
	g = load("res://scenes/twin.tscn").instantiate()
	root.add_child(g)
	cam = Camera3D.new()
	cam.far = 60000.0
	cam.near = 0.1
	root.add_child(cam)
	await settled()
	p = g.player
	g.hud._help_t = 0.0
	var arg := OS.get_cmdline_user_args()
	for k in ["bazaar", "ride", "village", "river", "home", "market", "night", "map", "forest", "over"]:
		if arg.is_empty() or k in arg:
			g.hud.visible = k in ["ride", "market", "map"]
			await call(k)
			p.camera.current = true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	quit()


func snap(n: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("SHOTDIR"), n])
	print(n, " at ", Vector2(p.global_position.x, p.global_position.z).snapped(Vector2.ONE), " people ", g.traffic.walkers.size(), " + ", g.crowd._out.size(), " vehicles ", g.traffic.cars.size(), " animals ", g.beasts.list.size())


func wait(s: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < s * 1000.0:
		await process_frame


func settled() -> void:
	await process_frame
	while g._busy:
		await process_frame


## put the hero there, looking along yaw (degrees, 0 = north, 90 = west)
func stand(at: Vector2, yaw: float, hour: float, s := 6.0) -> void:
	g.light.hour = hour
	g.travel(at, true)
	await settled()
	p.global_position = Vector3(at.x, Geo.height(at.x, at.y) + 1.05, at.y)
	turn(yaw)
	await wait(s)


func turn(yaw: float) -> void:
	p.rotation.y = deg_to_rad(yaw)
	p.cam_pivot.rotation.y = deg_to_rad(yaw)
	p.rig.snap()


## a camera of its own: from there, looking there, both relative to the hero (x right, y up, z back)
func look(from: Vector3, to: Vector3, fov := 55.0) -> void:
	var b := Basis(Vector3.UP, p.rotation.y)
	cam.fov = fov
	cam.look_at_from_position(p.global_position + b * from, p.global_position + b * to)
	cam.current = true


func bazaar() -> void:
	await stand(Vector2(1395, 430), 61, 10.2, 9.0)
	look(Vector3(1.5, 1.1, 3.6), Vector3(-0.6, 0.7, -10.0), 62)
	await snap("bazaar_a")
	await stand(Vector2(1330, 392), 300, 16.4, 9.0)
	look(Vector3(-1.3, 0.9, 3.4), Vector3(0.6, 0.9, -10.0), 60)
	await snap("bazaar_b")


func ride() -> void:
	await stand(Vector2(560, 10480), 340, 9.0, 3.0)
	g.change_ride("bike")
	g._call()
	g.get_on()
	Input.action_press("move_forward")
	await wait(5.0)
	await snap("ride_a")
	await wait(3.0)
	await snap("ride_b")
	Input.action_release("move_forward")
	await wait(1.5)
	g.get_off()


func village() -> void:
	await stand(Vector2(-560, 7262), 20, 16.6, 8.0)
	look(Vector3(1.4, 1.0, 3.6), Vector3(-1.0, 0.7, -10.0), 58)
	await snap("village_a")
	await stand(Vector2(640, 8900), 30, 16.8, 9.0)
	var best := {}
	for b in g.beasts.list:
		if b.kind != "dog" and (best.is_empty() or b.n.position.distance_to(p.global_position) < best.n.position.distance_to(p.global_position)):
			best = b
	if not best.is_empty():
		var a: Vector3 = best.n.global_position
		cam.fov = 50
		cam.look_at_from_position(a + best.n.global_basis.x * 2.6 + best.n.global_basis.z * 3.0 + Vector3.UP * 1.5, a + Vector3.UP * 0.9)
		cam.current = true
		await wait(0.2)
	await snap("village_b")


func river() -> void:
	await stand(Vector2(2440, 120), 5, 8.4, 6.0)
	look(Vector3(1.6, 1.6, 4.2), Vector3(-0.5, 1.6, -10.0), 58)
	await snap("river_a")
	await stand(Vector2(2350, -600), 10, 17.0, 4.0)
	look(Vector3(1.6, 1.6, 4.2), Vector3(-0.5, 1.6, -10.0), 58)
	await snap("river_b")


func home() -> void:
	var sim = g.sims.sim
	var pick := {}
	for h in sim.s.homes.values():
		if h.t == "haldwani" and int(h.plot) >= 0 and h.who.size() >= 3 and (pick.is_empty() or h.items.size() > pick.items.size()):
			pick = h
	var q: Array = g.sims.spots.haldwani.plots[int(pick.plot)]
	var out := Vector2(sin(q[2]), cos(q[2]))
	var at := Vector2(q[0], q[1]) + out * 3.8
	await stand(at, rad_to_deg(atan2(out.x, out.y)), 11.0, 1.0)
	g._look_round()
	g.doors.open(g.doors.door)
	await wait(1.2)
	Input.action_press("move_forward")
	await wait(1.2)
	Input.action_release("move_forward")
	await wait(1.0)
	await snap("home_a")
	for c in g.crowd.home.values():
		var f: Vector3 = c.global_basis.z
		cam.fov = 62
		cam.look_at_from_position(c.global_position + f * 2.2 + c.global_basis.x * 0.7 + Vector3.UP * 1.5, c.global_position + Vector3.UP * 1.1)
		cam.current = true
		await snap("home_b")
		break


func market() -> void:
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
						var board := int(Tile.rnd((b.id + q.side * 101) * 47 + q.bay) * 47.99) if Tile.rnd((b.id + q.side * 101) * 43 + q.bay) < 0.80 else -1
						if q.type == Facade.OPEN and q.side == 0 and found.is_empty() and b.floors >= 2 and board in [0, 6, 18, 41]:
							var out := Vector2(q.b.y - q.a.y, q.a.x - q.b.x).normalized() * -1.0
							if Streets.buildings_near(g.world, (q.a + q.b) * 0.5 + out * 2.6, 1.0).is_empty():
								found = {"b": b, "q": q, "out": out}
	var mid: Vector2 = (found.q.a + found.q.b) * 0.5
	await stand(mid + found.out * 1.6, rad_to_deg(atan2(found.out.x, found.out.y)), 11.5, 1.6)
	g._look_round()
	g._act()
	await wait(1.0)
	await snap("market_a")
	g.hud.menus._choose("Show me what you have")
	await wait(1.0)
	await snap("market_b")
	g.hud.menus.close()
	await wait(0.6)


func night() -> void:
	await stand(Vector2(1395, 430), 61, 19.4, 9.0)
	look(Vector3(1.5, 1.1, 3.6), Vector3(-0.6, 0.7, -10.0), 62)
	await snap("night_a")
	await stand(Vector2(1330, 392), 300, 19.8, 8.0)
	look(Vector3(-1.3, 0.9, 3.4), Vector3(0.6, 0.9, -10.0), 60)
	await snap("night_b")


func map() -> void:
	await stand(Vector2(1395, 430), 61, 10.0, 1.0)
	g.map.toggle()
	await wait(0.8)
	await snap("map_a")
	g.map.toggle()


func forest() -> void:
	await stand(Vector2(3600, 6000), 250, 9.5, 12.0)
	var best: Node3D = null
	for e in g.wild.list:
		if best == null or e.global_position.distance_to(p.global_position) < best.global_position.distance_to(p.global_position):
			best = e
	if best:
		best.aggressive = false
		p.befriend(best)
		await wait(1.5)
	look(Vector3(1.6, 1.0, 3.8), Vector3(-0.4, 0.8, -10.0), 58)
	await snap("forest_a")


func over() -> void:
	for v: Array in [["over_a", 1500.0, 2600.0, 260.0, -10.0, -11.0, 9.0], ["over_b", 300.0, 9000.0, 70.0, 20.0, -12.0, 16.6], ["over_c", 2900.0, -3600.0, 140.0, -14.0, -9.0, 8.5]]:
		await stand(Vector2(v[1], v[2]), v[4], v[6], 1.0)
		p.visible = false
		cam.fov = 60
		cam.global_position = Vector3(v[1], Geo.height(v[1], v[2]) + v[3], v[2])
		cam.global_basis = Basis.from_euler(Vector3(deg_to_rad(v[5]), deg_to_rad(v[4]), 0))
		cam.current = true
		await wait(6.0)
		await snap(v[0])
		p.visible = true
