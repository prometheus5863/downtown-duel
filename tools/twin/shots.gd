extends SceneTree
## Pictures of the real-size map: SHOTDIR=<dir> VIEWS="name:x,z,up,look_yaw,look_pitch;..." godot --path . -s tools/twin/shots.gd
const Geo := preload("res://scripts/twin/geo.gd")
func _init() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var t0 := Time.get_ticks_msec()
	load("res://scripts/graphics.gd").forced_tier = 3
	load("res://scripts/twin/game.gd").save_path = "user://twin_shots_%d.json" % OS.get_process_id()
	var sc: Node = load("res://scenes/twin.tscn").instantiate()
	root.add_child(sc)
	print("start ", Time.get_ticks_msec() - t0, " ms")
	await process_frame
	print("ready ", Time.get_ticks_msec() - t0, " ms")
	var w: Node = sc.get_node("World")
	if not sc.has_node("Env"):
		var env := WorldEnvironment.new()
		var e := Environment.new()
		e.background_mode = Environment.BG_SKY
		e.sky = Sky.new()
		e.sky.sky_material = ProceduralSkyMaterial.new()
		e.tonemap_mode = Environment.TONE_MAPPER_AGX
		e.ssao_enabled = true
		e.fog_enabled = true
		e.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		e.fog_density = 0.00006
		e.fog_light_color = Color(0.66, 0.70, 0.76)
		e.fog_aerial_perspective = 0.4
		env.environment = e
		sc.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-42, 35, 0)
		sun.light_color = Color(1.0, 0.94, 0.84)
		sun.light_energy = 1.3
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 500.0
		sc.add_child(sun)
	var cam := Camera3D.new()
	cam.far = 60000.0
	cam.near = 0.1
	cam.fov = 65.0
	sc.add_child(cam)
	cam.current = true
	for c in sc.find_children("*", "CanvasLayer", true, false):
		c.visible = OS.has_environment("HUD")
	if OS.has_environment("HOUR"):
		sc.get_node("Env").hour = float(OS.get_environment("HOUR"))
	for v in OS.get_environment("VIEWS").split(";"):
		var a := v.split(":")
		var f := a[1].split_floats(",")
		cam.position = Vector3(f[0], Geo.height(f[0], f[1]) + f[2], f[1])
		cam.rotation_degrees = Vector3(f[4], -f[3], 0)            # yaw as a compass: 0 north, 90 east
		t0 = Time.get_ticks_msec()
		await process_frame
		await process_frame
		while (not w.busy.is_empty() or not w.done.is_empty()) and Time.get_ticks_msec() - t0 < 25000:
			await process_frame
		var load_ms := Time.get_ticks_msec() - t0
		for i in 12:
			await process_frame
		var t1 := Time.get_ticks_usec()
		for i in 40:
			await process_frame
		var ms := (Time.get_ticks_usec() - t1) / 40000.0
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("SHOTDIR"), a[0]])
		print("%s: filled in %d ms, %.1f ms a frame, %d draws, %.2f M triangles, tiles %d, ground %.0f m" % [a[0], load_ms, ms, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, w.tiles.size(), Geo.height(f[0], f[1])])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(load("res://scripts/twin/game.gd").save_path))
	quit()
