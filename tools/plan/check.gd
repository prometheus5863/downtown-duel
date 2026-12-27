extends SceneTree
## Works plans out from beginning to end without the planner's screen and prints what comes out. Needs a (small) window: the crowd runs on the graphics card.
##   godot --path . -s tools/plan/check.gd -- res://data/plans/ramlila-evening.json [evac=<hour>] [where=x,z;x,z] [chance=1,2,3]
## chance: only a line for each of these chance numbers, to see how far the results swing from one evening to the next
const Plan := preload("res://scripts/plan/plan.gd")
const Land := preload("res://scripts/plan/land.gd")
const Engine_ := preload("res://scripts/plan/engine.gd")
const Run := preload("res://scripts/plan/run.gd")
const Results := preload("res://scripts/plan/results.gd")
const Look := preload("res://scripts/plan/look.gd")
const Streets := preload("res://scripts/twin/streets.gd")


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await process_frame
	var tw: Node = load("res://scenes/planner.tscn").instantiate()
	tw.set_script(null)
	root.add_child(tw)
	root.get_viewport().disable_3d = true
	await process_frame
	var world: Node3D = tw.get_node("World")
	Streets.setup()
	var evac := -1.0
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("evac="):
			evac = float(a.substr(5))
		elif a.begins_with("where="):
			for q: String in a.substr(6).split(";", false):
				var w: Array = Streets.where(world, float(q.split(",")[0]), float(q.split(",")[1]))
				print(q, "  ", w)
	var dice := PackedStringArray()
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("chance="):
			dice = a.substr(7).split(",", false)
	for a: String in OS.get_cmdline_user_args():
		if a.ends_with(".json"):
			if dice.is_empty():
				await _one(Plan.read(a), world, evac)
			for d in dice:
				var plan := Plan.read(a)
				plan.seed = int(d)
				await _one(plan, world, evac, true)
	quit()


func _one(plan: Dictionary, world: Node3D, evac: float, short := false) -> void:
	Plan.fit(plan)
	var cells := int(plan.size) * 2
	var land := Land.new(cells)
	root.add_child(land)
	await land.town(world, Plan.v(plan.at))
	await land.paint(plan)
	if not short:
		print("==== ", plan.title, "   ", int(plan.people.count), " people, ", cells, " cells")
	for c: Dictionary in ([] if short else Results.check(plan, land)):
		if c.state != "good" or OS.get_environment("ALL") == "1":
			print("  plan  ", c.state, " | ", c.title, " | ", c.text, "  " + str(c.at) if c.get("at") != null else "")
	var e: RefCounted = Engine_.new(cells)
	var run: RefCounted = Run.new()
	var t := Time.get_ticks_msec()
	if not run.begin(plan, land, e):
		print("  FAILED ", run.failed)
		return
	while not run.done:
		run.steps(100)
		await process_frame
	var ms := Time.get_ticks_msec() - t
	var line := "chance %d: " % int(plan.seed)
	if short:
		line += await _short(run, world)
	else:
		await _tell(run, world)
		print("  %.1f s for %.1f h, %.3f ms a step" % [ms / 1000.0, run.time() / 3600.0, ms / maxf(e.step, 1.0)])
	if evac > 0.0:
		var k: int = run.mark_before((evac - float(plan.start)) * 3600.0)
		var drill: RefCounted = run.evacuation(k)
		while not drill.done:
			drill.steps(100)
			await process_frame
		if short:
			line += "  | alarm at %s: %s" % [Look.clock(evac), await _short(drill, world)]
		else:
			await _tell(drill, world)
		drill.free_all()
	if short:
		print(line)
	run.free_all()
	e.free_all()
	land.queue_free()


func _short(run: RefCounted, world: Node3D) -> String:
	for i in 8:
		await process_frame
	var f: Dictionary = Results.facts(run, world)
	if run.alarm_at >= 0.0:
		return "%d people out after %s, %.1f per m2" % [f.here, Results.minutes(f.empty) if f.empty >= 0.0 else "never", f.worst]
	return "%.1f per m2 %s at %s, most %d, 19 of 20 wait at most %s, empty %s after the end" % [f.worst, f.spot, Look.clock(float(run.plan.start) + f.worst_at / 3600.0), f.peak, Results.minutes(f.wait95), Results.minutes(f.empty) if f.empty >= 0.0 else "never"]


func _tell(run: RefCounted, world: Node3D) -> void:
	for i in 8:
		await process_frame
	var f: Dictionary = Results.facts(run, world)
	var lost := 0
	for i: int in int(run.count):                          # who is still on the way at the end, and where
		var o: int = i * 128
		if run.people.decode_u32(o + 48) in [1, 3, 5] and lost < 8:
			lost += 1
			print("  still there: #%d state %d kind %d home %d at %s v %.2f waited %.0f s" % [i, run.people.decode_u32(o + 48), run.people.decode_u32(o + 92) >> 8, run.people.decode_u32(o + 84), Vector2(run.people.decode_float(o), run.people.decode_float(o + 4)) + run.corner, Vector2(run.people.decode_float(o + 8), run.people.decode_float(o + 12)).length(), run.people.decode_float(o + 96)])
	for k: String in f:
		print("    ", k, ": ", JSON.stringify(f[k]).left(400))
	for c: Dictionary in Results.findings(run, f, world):
		print("  ", c.state, " | ", c.title, " | ", c.text, "  " + str(c.at) if c.get("at") != null else "")
