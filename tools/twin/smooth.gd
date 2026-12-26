extends SceneTree
## How smooth is it? Walks down the bazaar, rides through the town and along the highway, and lists the slow frames.
## SHOTDIR=<dir> [HOUR=20] godot --path . -s tools/twin/smooth.gd [-- walk ride highway]
const Geo := preload("res://scripts/twin/geo.gd")
var g: Node


func _init() -> void:
	root.size = Vector2i(1920, 1080)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	load("res://scripts/graphics.gd").forced_tier = 3
	load("res://scripts/twin/game.gd").save_path = "user://twin_test_%d.json" % OS.get_process_id()
	g = load("res://scenes/twin.tscn").instantiate()
	root.add_child(g)
	await process_frame
	while g._busy:
		await process_frame
	if OS.has_environment("HOUR"):
		g.light.hour = float(OS.get_environment("HOUR"))
	var arg := OS.get_cmdline_user_args()
	for j: Array in [["walk", 1580, 508, 75, "", 16.0], ["ride", 1300, 380, 61, "bike", 16.0], ["highway", 560, 10480, 0, "car", 16.0]]:
		if arg.is_empty() or j[0] in arg:
			await drive(j)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(load("res://scripts/twin/game.gd").save_path))
	quit()


func drive(j: Array) -> void:
	g.travel(Vector2(j[1], j[2]), true, deg_to_rad(j[3]))
	await process_frame
	while g._busy:
		await process_frame
	if j[4] != "":
		g.change_ride(j[4])
		g.get_on()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1200:
		await process_frame
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var from: Vector3 = g.player.global_position
	var all := []
	var last := Time.get_ticks_usec()
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < j[5] * 1000.0:
		await process_frame
		var now := Time.get_ticks_usec()
		all.append([(now - last) / 1000.0, (Time.get_ticks_msec() - t0) / 1000.0, g.doors.places.size(), g.world.done.size()])
		last = now
	Input.action_release("move_forward")
	Input.action_release("sprint")
	var at: Vector3 = g.player.global_position if g.player.riding == null else g.ride.global_position
	var ms := all.map(func(a): return a[0])
	ms.sort()
	var n := ms.size()
	all.sort_custom(func(a, b): return a[0] > b[0])
	print("%s: %d frames, %.0f m; middle %.1f ms, 95%% under %.1f, 99%% under %.1f, worst %s; over 33 ms: %d" % [j[0], n, from.distance_to(at), ms[n / 2], ms[n * 95 / 100], ms[n * 99 / 100],
		", ".join(all.slice(0, 6).map(func(a): return "%.0f ms at %.1f s" % [a[0], a[1]])), ms.filter(func(m): return m > 33.0).size()])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("SHOTDIR"), j[0]])
	if g.player.riding:
		g.ride.speed = 0.0
		g.get_off()
