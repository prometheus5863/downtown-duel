extends SceneTree
## Walks into buildings of every kind: a plan from above and the view of the hero inside. SHOTDIR=<dir> ... -s tools/twin/house_shots.gd
const Geo := preload("res://scripts/twin/geo.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const Facade := preload("res://scripts/twin/facade.gd")
var g: Node
func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("SHOTDIR"), n])
func wait(s: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < s * 1000.0:
		await process_frame
func _init() -> void:
	root.size = Vector2i(1280, 720)
	load("res://scripts/graphics.gd").forced_tier = 3
	load("res://scripts/twin/game.gd").save_path = "user://twin_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://twin_test.json"))
	g = load("res://scenes/twin.tscn").instantiate()
	root.add_child(g)
	await process_frame
	while g._busy:
		await process_frame
	g.hud._help_t = 0.0
	await wait(0.4)
	var c := Camera3D.new()
	c.projection = Camera3D.PROJECTION_ORTHOGONAL
	root.add_child(c)
	var arg := OS.get_cmdline_user_args()
	for job: Array in [["shop", 1, 90.0, 400.0], ["house", 0, 70.0, 160.0], ["two", 0, 80.0, 150.0], ["flat", 0, 200.0, 420.0], ["shed", 3, 120.0, 900.0], ["hall", 4, 200.0, 1500.0], ["brick", 2, 50.0, 300.0]]:
		if arg.size() > 0 and not job[0] in arg:
			continue
		await visit(job, c)
	quit()
func visit(job: Array, c: Camera3D) -> void:
	var from := Vector2(1419, 443)
	var pick := {}
	var w := {}
	for r in range(0, 9):
		for z in range(-r, r + 1):
			for x in range(-r, r + 1):
				if maxi(absi(x), absi(z)) != r or not pick.is_empty():
					continue
				for b: Dictionary in Streets.built(g.world, Vector2i(floori(from.x / 256.0) + x, floori(from.y / 256.0) + z)):
					if b.kind != job[1]:
						continue
					var a := 0.0
					for i in b.ring.size():
						a += b.ring[i].cross(b.ring[(i + 1) % b.ring.size()]) * 0.5
					if absf(a) < job[2] or absf(a) > job[3] or (job[0] in ["two", "flat"] and b.floors < 2):
						continue
					for q: Dictionary in g.doors.ways(b):
						if (b.kind == 1) == (q.type == Facade.OPEN) and q.side == 0:
							var out := Vector2(q.b.y - q.a.y, q.a.x - q.b.x).normalized() * -1.0
							var free := true                 # no neighbour right in front
							for e in Streets.buildings_near(g.world, (q.a + q.b) * 0.5 + out * 2.6, 1.0):
								free = false
							if free:
								pick = b
								w = q
								break
					if not pick.is_empty():
						break
	if pick.is_empty():
		print(job[0], " none")
		return
	var mid: Vector2 = (w.a + w.b) * 0.5
	var out: Vector2 = Vector2(w.b.y - w.a.y, w.a.x - w.b.x).normalized() * -1.0
	g.travel(mid + out * 1.7, true)
	await process_frame
	while g._busy:
		await process_frame
	var p: CharacterBody3D = g.player
	var at := mid + out * 2.0
	p.global_position = Vector3(at.x, Geo.height(at.x, at.y) + 1.2, at.y)
	var yaw := atan2(out.x, out.y)
	p.rotation.y = yaw
	p.cam_pivot.rotation.y = yaw
	p.spring_arm.rotation.x = -0.12
	p.rig.snap()
	await wait(0.5)
	print(job[0], " id ", pick.id, " floors ", pick.floors, " corners ", pick.ring.size(), " size ", pick.box.size, " base over ground ", Streets.base_of(pick) - Geo.height(at.x, at.y), " places ", g.doors.places.size(), " door ", g.doors.label(g.doors.door) if not g.doors.door.is_empty() else "-")
	await snap(job[0] + "1_out")
	if not g.doors.door.is_empty() and w.type != Facade.OPEN:
		g.doors.open(g.doors.door)
	var t0 := Time.get_ticks_msec()
	while (not g.doors.places.has(pick.id) or g.doors.places[pick.id].state == "busy") and Time.get_ticks_msec() - t0 < 4000:
		await process_frame
	print("   built in ", Time.get_ticks_msec() - t0, " ms")
	await wait(0.9)
	await snap(job[0] + "2_open")
	if not g.doors.places.has(pick.id):
		return
	var n: Node3D = g.doors.places[pick.id].node
	if n == null:
		print("   NO ROOMS")
		return
	print("   rooms ", n.rooms.size(), " floors ", n._floors, " folk ", n.folk.size(), " triangles ", n.kit.v.size() / 3, " solid ", n.kit.solid.size() / 3, " seats ", n.seats.size())
	# walk in, and to the side round the counter in a shop
	Input.action_press("move_forward")
	await wait(1.1 if pick.kind == 1 else 1.7)
	Input.action_release("move_forward")
	print("   inside ", g.doors.inside == n, " indoors ", p.indoors == n, " local ", n.to_local(p.global_position))
	await wait(0.8)
	await snap(job[0] + "3_in")
	p.cam_pivot.rotation.y += PI * 0.75
	await wait(0.5)
	await snap(job[0] + "4_back")
	# the plan: an orthographic camera whose near plane cuts the ceiling off
	for f in mini(n._floors, 2):
		var m := n.to_global(Vector3(n.box.get_center().x, f * 3.1 + 2.4, n.box.get_center().y))
		c.size = maxf(n.box.size.y, n.box.size.x * 0.5625) * 1.15 + 1.0
		c.near = 0.05
		c.far = 6.0
		c.global_transform = Transform3D(Basis(n.global_basis.x, -n.global_basis.z, Vector3.UP).orthonormalized(), m)
		c.current = true
		await wait(0.2)
		await snap("%s5_plan%d" % [job[0], f])
	p.camera.current = true
	if n._floors > 1:                                        # up the stairs on foot
		var s: Rect2 = n._strip
		p.global_position = n.to_global(Vector3(s.get_center().x, 1.1, s.position.y - 0.5))
		var into: Vector3 = n.global_basis.z
		p.cam_pivot.rotation.y = atan2(-into.x, -into.z)
		p.rig.snap()
		await wait(0.2)
		Input.action_press("move_forward")
		for i in 9:
			await wait(0.2)
			if OS.has_environment("WHY"):
				var t := ""
				for j in p.get_slide_collision_count():
					var q := p.get_slide_collision(j)
					t += " %s n%s at %s" % [q.get_collider().get_parent().name, n.global_basis.inverse() * q.get_normal(), n.to_local(q.get_position())]
				print("      ", n.to_local(p.global_position), " v ", p.velocity.length(), " floor ", p.is_on_floor(), t)
		Input.action_release("move_forward")
		print("   upstairs ", n.to_local(p.global_position), " of ", n._floors, " floors, strip ", s)
		await wait(0.4)
		await snap(job[0] + "6_up")
