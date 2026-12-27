extends SceneTree
## Works an example out with the evacuation test and four other days and writes everything down raw, for the browser version (it can only replay).
## tools/build_site.py starts it and makes small files of what comes out. Needs a window, the crowd runs on the graphics card.
##   godot --path . -s tools/plan/record.gd -- plan=res://data/plans/x.json alarm=20.0 out=<folder>      (report = the report folder too)
const Plan := preload("res://scripts/plan/plan.gd")
const App := preload("res://scripts/plan/app.gd")
const Results := preload("res://scripts/plan/results.gd")
const Engine_ := preload("res://scripts/plan/engine.gd")

var app: Node3D
var out := ""


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	App.tool = true
	var file := App.FIRST
	var alarm := 0.0
	var days := true
	var paper := false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("plan="): file = a.substr(5)
		elif a.begins_with("alarm="): alarm = float(a.substr(6))
		elif a.begins_with("out="): out = a.substr(4)
		elif a == "short": days = false                     # without the other days, to try things out
		elif a == "report": paper = true
	DirAccess.make_dir_recursive_absolute(out)
	App.base = out
	if paper:
		await process_frame
		DisplayServer.window_set_size(Vector2i(1600, 900))
	app = load("res://scenes/planner.tscn").instantiate()
	root.add_child(app)
	root.get_viewport().disable_3d = true
	app.hurry = 3.0
	app.open(Plan.read(file))
	while app._painting or app.land.marks == null:
		await process_frame
	var checks: Array = app.checks().duplicate(true)
	var marks: Image = app.land.marks.duplicate()
	var ways: Image = app.land.codes.duplicate()
	app.start()
	await process_frame
	while app.running():
		app.playing = false
		await process_frame
	app.time = (alarm - float(app.plan.start)) * 3600.0
	app.evacuate()
	while app.running():
		app.playing = false
		await process_frame
	if days:
		app.more()
		while app.running():
			await process_frame
	var head := {"plan": app.plan, "checks": checks, "others": app.others, "n": app.land.n, "at": app.land.at, "run": _run(app.run, "a"), "drill": _run(app.drill, "b")}
	_put("marks.raw", marks.get_data())
	_put("ways.raw", ways.get_data())
	_put("who.raw", _who(app.run.who, app.run.count))
	_put("head.raw", var_to_bytes(head))
	var f: Dictionary = app.facts_of(app.run)
	var g: Dictionary = app.facts_of(app.drill)
	print("recorded ", file.get_file(), ": ", app.run.count, " people, ", app.run.film.size(), " + ", app.drill.film.size(), " pictures, worst ", snappedf(f.worst, 0.01), ", out after ", g.empty, " s, ", app.others.size(), " other days")
	if paper:
		root.get_viewport().disable_3d = false
		for k in 900:
			await process_frame
			if k > 30 and app.world.ready_near and app.world.busy.is_empty():
				break
		print("report: ", await App.Report.new().make(app))
	app._forget()
	app.engine.free_all()
	app.engine = null
	app.free()
	await create_timer(0.3).timeout
	quit()


func _put(name_: String, d: PackedByteArray) -> void:
	var f := FileAccess.open(out.path_join(name_), FileAccess.WRITE)
	f.store_buffer(d)
	f.close()


## what results.gd and the timeline need of a run; the film and the memory of the ground go into files of their own
func _run(r: RefCounted, letter: String) -> Dictionary:
	var f := FileAccess.open(out.path_join("film_%s.raw" % letter), FileAccess.WRITE)
	for k in r.film.size():
		f.store_buffer(r.picture(k))
	f.close()
	_put("ground_%s.raw" % letter, r.totals.to_byte_array())
	var log := PackedByteArray()                            # as signed 32 bit numbers, line after line
	for l: PackedInt32Array in r.log:
		log.append_array(l.to_byte_array())
	return {"count": r.count, "corner": r.corner, "every": r.every, "pictures": r.film.size(), "m": r.engine.m, "lines": r.log.size(), "log": log, "inside": r.inside, "queue": r.queue, "dense": r.dense, "alerts": r.alerts,
		"shut": r.shut, "reach": r.reach, "alarm_at": r.alarm_at, "t0": r.t0, "facts": app.facts_of(r)}


## what never changes about somebody, worked out with the same dice as shaders/plan/draw.txt: two points of four half floats each
##   how tall, which motion they like, how fast they move on the spot, where they begin    their clothes, sort of person, length of a step, outfit
func _who(b: PackedByteArray, n: int) -> PackedByteArray:
	var o := PackedByteArray()
	o.resize(n * 16)
	for i in n:
		var seed_ := b.decode_u32(i * 16)
		var w := b.decode_u32(i * 16 + 4)
		var sort_ := w & 15
		var r := _rnd(seed_, 40)
		var size: float = [lerpf(0.92, 1.01, r), lerpf(0.88, 0.96, r), lerpf(0.60, 0.80, r)][sort_] if sort_ < 3 else lerpf(0.87, 0.94, r)
		var q := [size, _rnd(seed_, 41), 0.8 + 0.4 * _rnd(seed_, 43), _rnd(seed_, 44), _rnd(seed_, 45), float(sort_), 0.62 + 0.62 * b.decode_float(i * 16 + 8), float(w >> 12 & 15)]
		for k in 8:
			o.encode_half(i * 16 + k * 2, q[k])
	return o


static func _pcg(v: int) -> int:
	var s := (v * 747796405 + 2891336453) & 0xffffffff
	var w := (((s >> ((s >> 28) + 4)) ^ s) * 277803737) & 0xffffffff
	return (w >> 22) ^ w


static func _rnd(seed_: int, k: int) -> float:
	return float(_pcg(seed_ ^ _pcg(k)) >> 8) / 16777216.0
