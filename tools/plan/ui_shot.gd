extends SceneTree
## Photographs the planner itself: opens a plan, does what the script DO says and takes pictures.
##   PLAN=res://data/plans/x.json  SIZE=1600x900  SHOT=<folder>  DO="shot a; run 18.2; shot b; tool gate; ..."  (see _do)
var app: Node3D


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var size := OS.get_environment("SIZE").split("x")
	await process_frame
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(Vector2i(int(size[0]), int(size[1])) if size.size() == 2 else Vector2i(1600, 900))
	var App := load("res://scripts/plan/app.gd")
	App.tool = true
	App.base = OS.get_environment("SHOT").path_join("out")
	app = load("res://scenes/planner.tscn").instantiate()
	root.add_child(app)
	app.open(app.Plan.read(OS.get_environment("PLAN") if OS.get_environment("PLAN") != "" else app.FIRST))
	await _calm()
	for l: String in OS.get_environment("DO").split(";", false):
		await _do(l.strip_edges())
	app._forget()
	app.free()
	await process_frame
	quit()


## until the town is there
func _calm() -> void:
	for i in 900:
		await process_frame
		if i > 12 and app.world.ready_near and app.world.busy.is_empty() and not app._painting:
			break
	for i in 8:
		await process_frame


func _do(l: String) -> void:
	var a := l.split(" ")
	match a[0]:
		"shot":
			await _calm()
			var t := Time.get_ticks_usec()
			for i in 20:
				await process_frame
			print(a[1], "  ", snappedf((Time.get_ticks_usec() - t) / 20000.0, 0.1), " ms a frame, ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " draws")
			root.get_texture().get_image().save_jpg(OS.get_environment("SHOT") + "/ui_%s.jpg" % a[1], 0.93)
		"run":                                             # until this hour, or to the end
			app.hurry = 1.0 if OS.get_environment("TELL") != "" else 4.0
			app.start()
			var t := Time.get_ticks_msec()
			RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
			var turn := 0
			var from := t
			while app._busy or (app.run != null and not app.run.done and (a.size() < 2 or app.run.time() < (float(a[1]) - float(app.plan.start)) * 3600.0)):
				await process_frame
				turn += 1
				if OS.get_environment("TELL") != "" and turn % 40 == 0 and app.run != null:
					print("  frame %.1f ms, view gpu %.1f cpu %.1f, steps %.0f, up to %.0f s" % [(Time.get_ticks_msec() - from) / 40.0, RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()), RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()), app.run._steps, app.run.time()])
					from = Time.get_ticks_msec()
			app.playing = false
			print("run ", Time.get_ticks_msec() - t, " ms, up to ", app.Look.clock(float(app.plan.start) + app.run.time() / 3600.0) if app.run else "", " ", app.run.count, " people")
		"evac":
			app.evacuate()
			var t := Time.get_ticks_msec()
			while app.drill != null and not app.drill.done:
				await process_frame
			app.playing = false
			print("evacuation ", Time.get_ticks_msec() - t, " ms")
		"more":                                            # other days; "more 2": photograph it while the second one is worked out
			var t := Time.get_ticks_msec()
			app.more()
			while app.running() and (a.size() < 2 or app.others.size() < int(a[1]) - 1 or app.trial == null or app.trial.progress() < 0.4):
				await process_frame
			print("other days ", Time.get_ticks_msec() - t, " ms")
		"at": app.seek((float(a[1]) - float(app.plan.start)) * 3600.0)
		"heat": app.set_heat(int(a[1]))
		"mode": app.set_mode(int(a[1]))
		"tab": app.ui.inspect.open(a[1])
		"sel": app.sketch.select(int(a[1]))
		"tool": app.sketch.tool = a[1]
		"top": app.view.top(a[1] == "1")
		"go": app.view.go(Vector2(float(a[1]), float(a[2])), float(a[3]), true)
		"turn":
			app.view.yaw = deg_to_rad(float(a[1]))
			app.view.pitch = deg_to_rad(float(a[2]))
			app.view.go(app.view.focus, -1.0, true)
		"walk": app.walk()
		"stand": app.view._eye = Vector2(float(a[1]), float(a[2]))       # on foot: where, and looking where to
		"look": app.view._look = Vector2(deg_to_rad(float(a[1])), deg_to_rad(float(a[2])))
		"hush": app.ui._toast_t = 0.01                 # no message in the picture
		"plans": app.ui.plans()
		"help": app.ui.help()
		"close": app.ui.close()
		"sun": app.real_light = a[1] == "1"
		"scroll":
			await process_frame
			app.ui.inspect._scroll.scroll_vertical = int(a[1])
		"report": await app.report()
		"text":
			for c: Dictionary in app.checks():
				print("  ", c.state, " | ", c.title, " | ", c.text)
			for r in [app.run, app.drill]:
				if r != null and r.done:
					var f: Dictionary = app.facts_of(r)
					print(JSON.stringify(f).left(3000))
					for c: Dictionary in app.Results.findings(r, f, app.world):
						print("  ", c.state, " | ", c.title, " | ", c.text)
		"hide":                                            # ui names sketch props crowd verge light: what is to blame?
			for k in a.slice(1):
				if k == "light":
					app.light.sun.shadow_enabled = false
				else:
					(app.world.verge if k == "verge" else app.get(k)).visible = false
		"wait":
			for i in int(a[1]):
				await process_frame
