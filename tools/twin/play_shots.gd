extends SceneTree
## Plays: walks, rides, opens the map. SHOTDIR=<dir> godot --path . -s tools/twin/play_shots.gd
const Geo := preload("res://scripts/twin/geo.gd")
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
	await wait(5.0)
	await snap("start")
	var p: Node3D = g.player
	var n_ := 0
	print("player at ", p.global_position, " land ", Geo.height(p.global_position.x, p.global_position.z), " floor ", p.is_on_floor(), " cars ", g.traffic.cars.size(), " people ", g.traffic.walkers.size(), " parked ", g.traffic.parked.size())
	Input.action_press("move_forward")
	await wait(2.5)
	await snap("walk")
	Input.action_release("move_forward")
	for w in g.traffic.walkers:
		if w.n.position.distance_to(p.global_position) < 40.0:
			var c := Camera3D.new(); root.add_child(c); var q: Vector3 = w.n.position + Vector3.UP * 1.1; var f: Vector3 = w.n.global_basis.z; c.look_at_from_position(q + f * 2.6 + Vector3(0.6, 0.3, 0), q); c.fov = 55; c.current = true
			await wait(0.1); await snap("person%d" % g.traffic.walkers.find(w)); c.queue_free(); n_ += 1
			if n_ > 3: break
	p.camera.current = true
	g._call()
	g.get_on()
	Input.action_press("move_forward")
	await wait(4.0)
	await snap("ride")
	print("speed ", g.ride.speed, " moved to ", p.global_position)
	Input.action_release("move_forward")
	await wait(1.5)
	g.get_off()
	g.change_ride("car")
	var t0 := Time.get_ticks_msec()
	g.travel(Vector2(662, 8640))
	await process_frame
	while g._busy:
		await process_frame
	print("travel took ", Time.get_ticks_msec() - t0, " ms")
	g.get_on()
	Input.action_press("move_forward")
	await wait(5.0)
	var n := 0
	var worst := 0.0
	var last := Time.get_ticks_usec()
	while n < 240:
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		n += 1
	await snap("drive")
	print("driving ", g.ride.speed * 3.6, " km/h, fps ", Engine.get_frames_per_second(), " worst frame ", worst, " ms, people ", g.traffic.walkers.size(), " cars ", g.traffic.cars.size())
	Input.action_release("move_forward")
	g.map.toggle()
	print("map ", g.map.visible, " ", g.map.is_visible_in_tree(), " ", g.map.size, " ", g.map.get_index())
	await wait(0.5)
	await snap("map")
	quit()
