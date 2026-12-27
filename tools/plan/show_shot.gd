extends SceneTree
## Photographs the browser version (scenes/show.tscn) without a browser: the same scene, the same renderer, files from export/site/app.
##   python tools/quiet.py <godot> --rendering-method gl_compatibility --path . -s tools/plan/show_shot.gd
##   SIZE=1600x900  DOTS=1 (points per CSS pixel, 3 on a phone)  SHOT=<folder>  DO="event 1; at 19.0; heat 1; evac; walk; sheet results; shot a; ..."
var app: Node3D


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await process_frame
	var size := (OS.get_environment("SIZE") if OS.get_environment("SIZE") != "" else "1600x900").split("x")
	DisplayServer.window_set_size(Vector2i(int(size[0]), int(size[1])))
	await process_frame
	app = load("res://scenes/show.tscn").instantiate()
	if OS.get_environment("DOTS") != "":
		app.dots = float(OS.get_environment("DOTS"))
	if OS.get_environment("TIER") != "":
		app.wish = int(OS.get_environment("TIER"))
	var t := Time.get_ticks_msec()
	root.add_child(app)
	await _calm()
	print("ready after ", Time.get_ticks_msec() - t, " ms, ", app.world.tiles.size(), " tiles")
	for l: String in OS.get_environment("DO").split(";", false):
		await _do(l.strip_edges())
	app._forget()
	app.free()
	await process_frame
	quit()


func _draws(kind: int) -> int:
	return RenderingServer.viewport_get_render_info(root.get_viewport_rid(), kind, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)


func _calm() -> void:
	for i in 1500:
		await process_frame
		if i > 12 and app.settled and app.shown != null and app.world.ready_near and app.world.busy.is_empty() and not app.crowd.waiting:
			break
	for i in 6:
		await process_frame


func _do(l: String) -> void:
	var a := l.split(" ")
	match a[0]:
		"shot":
			await _calm()
			var t := Time.get_ticks_usec()
			for i in 30:
				await process_frame
			print(a[1], "  ", snappedf((Time.get_ticks_usec() - t) / 30000.0, 0.1), " ms a frame, ", _draws(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE), " draws + ", _draws(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS), " flat, ",
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000, " thousand triangles, people ", app.crowd.drawn(), ", clock ", app.ui.timeline.clock.text)
			root.get_texture().get_image().save_jpg(OS.get_environment("SHOT") + "/ui_%s.jpg" % a[1], 0.93)
		"event":
			app.open_event(int(a[1]))
			await _calm()
		"at":
			app.seek((float(a[1]) - float(app.plan.start)) * 3600.0)
			app.playing = false
		"play": app.playing = a[1] == "1"
		"evac": app.evacuate()
		"back": app.show_run(false)
		"heat": app.set_heat(int(a[1]))
		"mode": app.set_mode(int(a[1]))
		"walk": app.walk()
		"top": app.view.top(not app.view.is_top())
		"go": app.view.go(Vector2(float(a[1]), float(a[2])), float(a[3]), true)
		"turn":
			app.view.yaw = deg_to_rad(float(a[1]))
			app.view.pitch = deg_to_rad(float(a[2]))
			app.view.go(app.view.focus, app.view.dist, true)
		"look":
			app.view._look = Vector2(deg_to_rad(float(a[1])), deg_to_rad(float(a[2])))
		"stand": app.view._eye = Vector2(float(a[1]), float(a[2]))
		"sheet": app.ui.open_sheet(a[1])
		"tab": app.ui.inspect.open(a[1])
		"pick": app.sketch.select(int(a[1]))
		"open": app.ui.call(a[1])
		"close": app.ui.close()
		"hide":                                                 # what costs how much: hide ui names sketch props crowd trees roads tiles
			for n: String in a.slice(1):
				match n:
					"ui": app.ui.visible = false
					"names": app.names.visible = false
					"sketch": app.sketch.visible = false
					"tiles": app.world.visible = false
					"trees":
						for t in app.world.tiles.values():
							for c in t.node.get_children():
								if c is MultiMeshInstance3D and c.multimesh.use_custom_data:
									c.visible = false
					_: app.get(n).visible = false
		"size":
			var s := a[1].split("x")
			DisplayServer.window_set_size(Vector2i(int(s[0]), int(s[1])))
			for i in 5:
				await process_frame
		"wait":
			for i in int(a[1]):
				await process_frame
		_: print("? ", l)
