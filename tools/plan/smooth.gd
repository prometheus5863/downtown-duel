extends SceneTree
## How smooth is the planner? Moves the map, runs a plan, plays it back from above and from within, changes it; lists the time between pictures.
##   PLAN=res://data/plans/x.json  SIZE=1600x900 godot --path . -s tools/plan/smooth.gd [-- move run play walk change]      (about a minute, needs a window)
var app: Node3D
var want: PackedStringArray


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	want = OS.get_cmdline_user_args()
	var size := OS.get_environment("SIZE").split("x")
	await process_frame
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(Vector2i(int(size[0]), int(size[1])) if size.size() == 2 else Vector2i(1600, 900))
	var App := load("res://scripts/plan/app.gd")
	App.tool = true
	app = load("res://scenes/planner.tscn").instantiate()
	root.add_child(app)
	app.open(app.Plan.read(OS.get_environment("PLAN") if OS.get_environment("PLAN") != "" else app.FIRST))
	for i in 900:
		await process_frame
		if i > 60 and app.world.ready_near and app.world.busy.is_empty() and not app._painting:
			break
	print("%s, %d people, %s, picture quality %d" % [app.plan.title, app.plan.people.count, root.size, app.tier])
	var home: Vector2 = app.view.focus
	await _time("standing still", 3.0, func(_t: float) -> void: pass)
	await _time("moving the map, 300 m above", 4.0, func(t: float) -> void: app.view.go(home + Vector2(cos(t * 0.7), sin(t * 0.7)) * 400.0 - Vector2(400, 0), 300.0, true))
	await _time("turning, 120 m above", 4.0, func(t: float) -> void:
		app.view.yaw += 0.004
		app.view.go(home, 120.0, true))
	app.view.go(home, 220.0, true)
	app.start()
	while app._busy:
		await process_frame
	await _time("while it is worked out", 8.0, func(_t: float) -> void: pass, func() -> bool: return app.run.done)
	app.hurry = 4.0
	while not app.run.done:
		await process_frame
	app.hurry = 1.0
	var f: Dictionary = app.facts_of(app.run)
	for i in 30:
		await process_frame
	app.seek(f.peak_at - 100.0)
	app.playing = true
	await _time("playing 30x at the busiest time, 220 m above", 4.0, func(_t: float) -> void: pass)
	app.view.go(f.where, 45.0, true)
	await _time("the same, 45 m above the fullest spot", 4.0, func(_t: float) -> void: pass)
	app.view.go(f.where, 12.0, true)
	app.ui.timeline.set_speed(1.0)
	app.rate = 1.0
	await _time("real time, 12 m above it", 4.0, func(_t: float) -> void: pass)
	app.playing = false
	app.view.go(home, 220.0, true)
	var first: Dictionary = app.plan.items[0]
	var p: Array = first.p.duplicate(true)
	await _time("changing the plan twice a second", 4.0, func(t: float) -> void:
		first.p[0] = [p[0][0] + floorf(t * 2.0) * 0.1, p[0][1]]
		app.commit("Move"))
	app._forget()
	app.free()
	await process_frame
	quit()


## milliseconds from picture to picture, for so many seconds
func _time(what: String, seconds: float, each: Callable, over := Callable()) -> void:
	if not want.is_empty() and not Array(want).any(func(w): return what.contains(w)):
		return
	for i in 12:
		each.call(0.0)
		await process_frame
	var l := PackedFloat32Array()
	var from := Time.get_ticks_usec()
	var last := from
	while (last - from) / 1e6 < seconds and not (over.is_valid() and over.call()):
		each.call((last - from) / 1e6)
		await process_frame
		var now := Time.get_ticks_usec()
		l.append((now - last) / 1000.0)
		last = now
	if OS.get_environment("SECONDS") != "":                  # how it goes on, second by second
		var o := []
		var sum := 0.0
		var k := 0
		for v in l:
			sum += v
			k += 1
			if sum >= 500.0:
				o.append(snappedf(sum / k, 0.1))
				sum = 0.0
				k = 0
		print("      ", o)
	l.sort()
	var n := l.size()
	print("  %-46s %5.1f ms (%3.0f a second), 95 %% below %5.1f, longest %5.1f %5.1f %5.1f, %d of %d over 33" % [what, l[n / 2], 1000.0 / l[n / 2], l[int(n * 0.95)], l[n - 1], l[maxi(n - 2, 0)], l[maxi(n - 3, 0)], Array(l).filter(func(v): return v > 33.0).size(), n])
