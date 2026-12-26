extends SceneTree
## Screenshots and frame times of the running world, for checking looks and performance (needs a window):
## CROWD=1 puts creatures around the hero (one right in the camera's way) to check that they don't hide the view.
##   SHOTDIR=<dir> TIER=3 VIEWS=plaza,lake godot --path . -s tools/shots.gd [--rendering-method gl_compatibility]
## Each view puts the player somewhere and points the gameplay camera (yaw, pitch, arm length).

const VIEWS := {
	"plaza": [Vector3(3, 1.1, 14), 0.5, -0.12, 6.0], "street": [Vector3(18, 1.1, 30), 0.0, -0.1, 6.0],
	"uptown": [Vector3(0, 1.1, -205), -1.4, -0.12, 6.0], "lake": [Vector3(-180, 1.15, 76), 1.4, -0.12, 6.0],
	"village": [Vector3(-114, 1.1, -14), 1.2, -0.15, 6.0], "hollow": [Vector3(-206, 1.1, -112), 0.3, -0.12, 6.0],
	"reactor": [Vector3(202, 1.1, 118), -0.9, -0.1, 6.0], "stones": [Vector3(-35, 1.1, 196), 3.14, -0.1, 6.0],
	"grove": [Vector3(112, 1.1, 18), -1.5, -0.1, 6.0], "house": [Vector3(-130, 1.1, -36.5), 0.4, -0.25, 3.2],
	"loft": [Vector3(-36.0, 1.1, -31.5), 0.2, -0.15, 4.0], "start": [Vector3(0, 1.1, 0), 0.0, -0.35, 6.0], "face": [Vector3(3, 1.1, 14), 2.6, 0.0, 3.0],
	"hall": [Vector3(212, 1.1, 88), 0.4, -0.15, 5.0], "air": [Vector3(0, 60, 90), 0.0, -0.5, 6.0],
	"nainital": [Vector3(-215, 39.2, -430), 0.5, -0.15, 6.0], "hillroad": [Vector3(-150, 21.0, -350), 0.9, -0.05, 6.0], "bhimtal": [Vector3(100, 23.2, -346), 0.1, -0.15, 6.0],
	"kaladhungi": [Vector3(-338, 1.1, -88), 0.4, -0.08, 6.0], "farm": [Vector3(-70, 1.1, 304), 2.9, -0.2, 6.0], "farmhouse": [Vector3(-60, 1.1, 312), 0.5, -0.12, 6.0], "highway": [Vector3(-12, 1.1, 330), 0.1, -0.08, 6.0], "campus": [Vector3(-100, 1.1, 312), 1.0, -0.08, 6.0],
	"lalkuan": [Vector3(-20, 1.1, 480), 0.4, -0.06, 6.0], "pantnagar": [Vector3(-205, 1.1, 515), 0.6, -0.08, 6.0], "chorgalia": [Vector3(440, 1.1, 164), -0.3, -0.08, 6.0], "gaula": [Vector3(148, 1.1, 330), 0.3, -0.08, 6.0], "gorge": [Vector3(240, 1.1, -245), -1.0, 0.0, 6.0],
	"wilds2": [Vector3(-300, 1.1, 230), 0.5, -0.05, 6.0], "airsouth": [Vector3(0, 90, 420), 0.0, -0.45, 6.0], "airnorth": [Vector3(0, 110, -180), 0.0, -0.4, 6.0], "airtown": [Vector3(-60, 45, 380), 0.0, -0.55, 6.0],
	"wilds": [Vector3(-70, 1.1, -160), 0.8, -0.1, 6.0],
}


func _init() -> void:
	var dir := OS.get_environment("SHOTDIR")
	var gfx := preload("res://scripts/graphics.gd")
	gfx.forced_tier = int(OS.get_environment("TIER")) if OS.get_environment("TIER") != "" else 3
	var game := preload("res://scripts/game.gd")
	game.override_path = "user://shots_save.json"
	game.load_on_start = false
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var t0 := Time.get_ticks_msec()
	var arena: Node = load("res://scenes/arena.tscn").instantiate()
	root.add_child(arena)
	print("load+ready ms ", Time.get_ticks_msec() - t0)
	await process_frame
	arena.get_node("HUD").hide_title()
	if arena.has_node("IntroCamera"):                  # a key press in the window may have skipped it already
		arena.get_node("IntroCamera")._finish()
	arena.get_node("Game").flags["seen_controls"] = true
	arena.get_node("HUD").visible = OS.get_environment("HUD") != ""
	print("tier: ", arena.get_node("Graphics").label(), "  renderer: ", RenderingServer.get_current_rendering_method())
	var p: Node = arena.get_node("Player")
	for i in 60:
		await process_frame
	var names := OS.get_environment("VIEWS")
	for v in (names.split(",") if names != "" else VIEWS.keys()):
		var d: Array = VIEWS[v]
		p.global_position = d[0]
		p.velocity = Vector3.ZERO
		p.set_physics_process(d[0].y < 20.0)
		p.cam_pivot.global_position = d[0] + Vector3.UP
		p.cam_pivot.rotation = Vector3(0, d[1], 0)
		p.spring_arm.rotation.x = d[2]
		p.spring_arm.spring_length = d[3]
		p.regen_rate = 9999.0
		if OS.get_environment("CROWD") != "":
			_crowd(p, d)
		for i in 45:
			await process_frame
		var t := Time.get_ticks_usec()
		for i in 40:
			await process_frame
		var ms := (Time.get_ticks_usec() - t) / 40000.0
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [dir, v])
		print("%-8s %6.2f ms  %4d fps   draws %d  tris %dk" % [v, ms, int(1000.0 / ms),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	quit()


## Frozen creatures: between camera and hero, right at the lens, to the sides and in front.
func _crowd(p: Node, d: Array) -> void:
	var at := [Vector3(0.3, 0, 2.6), Vector3(-0.9, 0, 5.0), Vector3(2.6, 0, 0.5), Vector3(-2.2, 0, -3.0), Vector3(1.6, 0, -4.5)]
	var i := 0
	for e in get_nodes_in_group("enemy"):
		if i < at.size() and e.alive and not e.is_boss and not e.is_dummy() and e.height > 1.2:
			e.set_physics_process(false)
			e.global_position = d[0] + at[i].rotated(Vector3.UP, d[1]) - Vector3.UP * 1.0
			e.reset_physics_interpolation()
			i += 1
