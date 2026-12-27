extends SceneTree
## windowed: every example plan from the first to the last minute and after an alarm. What their notes and the documents say about them has to stay true.
## parts: ramlila-evening | gaula-flood | stadium-final | stadium-exit | bazaar-diwali
const Harness := preload("res://tests/harness.gd")
const Plan := preload("res://scripts/plan/plan.gd")
const Land := preload("res://scripts/plan/land.gd")
const Engine_ := preload("res://scripts/plan/engine.gd")
const Run := preload("res://scripts/plan/run.gd")
const Results := preload("res://scripts/plan/results.gd")
var t: Harness
var f: Dictionary                              ## what came out of the run
var g: Dictionary                              ## and of the evacuation
var wedged := 0.0                              ## share of walking people who push against a wall although nobody stands before them


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	t = Harness.new(self, 330.0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await process_frame
	var world: Node3D = load("res://scripts/twin/world.gd").new()
	root.add_child(world)
	root.get_viewport().disable_3d = true
	await process_frame
	var hours := {"ramlila-evening": 20.0, "gaula-flood": 5.25, "stadium-final": 17.0, "stadium-exit": 17.0, "bazaar-diwali": 19.0}
	var want := OS.get_cmdline_user_args()
	for n: String in hours:
		if want.is_empty() or n in want:
			var plan := Plan.read(Plan.EXAMPLES + n.replace("exit", "final") + ".json")
			if n == "stadium-exit":
				Plan.add(plan, "gate", [[1371.5, 137.4], [1375.5, 131.6]], {"mode": "alarm", "name": "West exit"})
			await _work_out(plan, world, hours[n])
			t.ok(f.came >= f.people * 0.99 and f.turned <= f.people * 0.002 and f.left <= f.people * 0.002, "%s: everybody comes in and gets home again" % n, "%d of %d came, %d found no way in, %d are left" % [f.came, f.people, f.turned, f.left])
			t.ok(wedged < 0.005, "%s: hardly anybody is wedged behind a corner" % n, "%.2f %%" % (wedged * 100.0))
			t.ok(g.empty > 0.0, "%s: after an alarm everybody gets out" % n)
			call("_" + n.replace("-", "_"))
	world.free()
	await create_timer(0.3).timeout
	t.finish()


func _work_out(plan: Dictionary, world: Node3D, alarm: float) -> void:
	Plan.fit(plan)
	var land := Land.new(int(plan.size) * 2)
	root.add_child(land)
	await land.town(world, Plan.v(plan.at))
	await land.paint(plan)
	var e: RefCounted = Engine_.new(int(plan.size) * 2)
	var run: RefCounted = Run.new()
	t.ok(run.begin(plan, land, e), "%s can be worked out" % plan.title, run.failed)
	var walking := 0
	var stuck := 0
	var turn := 0
	while not run.done:
		run.steps(100)
		await process_frame
		turn += 1
		if turn % 12 == 0:
			var u: PackedInt32Array = e.read_people().to_int32_array()
			for i in range(0, run.count, 5):
				if u[i * 32 + 12] == 1 or u[i * 32 + 12] == 3:
					walking += 1
					stuck += int(u[i * 32 + 29] > 20)
	wedged = float(stuck) / maxf(walking, 1.0)
	for i in 8:
		await process_frame
	f = Results.facts(run, world)
	var drill: RefCounted = run.evacuation(run.mark_before((alarm - float(plan.start)) * 3600.0))
	while not drill.done:
		drill.steps(100)
		await process_frame
	for i in 8:
		await process_frame
	g = Results.facts(drill, world)
	print("     worst %.1f, %.0f s wait (19 of 20), empty %.1f min after the end; alarm: out after %.0f s, worst %.1f" % [f.worst, f.wait95, f.empty / 60.0, g.empty, g.worst])
	drill.free_all()
	run.free_all()
	e.free_all()
	land.queue_free()


## "The ways in are a little too slow for them"
func _ramlila_evening() -> void:
	t.ok(f.queue > 80 and f.wait95 > 120.0 and f.wait95 < 420.0, "Ramlila: there are queues at the ways in, but not for ever", "%d people, %.0f s" % [f.queue, f.wait95])
	t.ok(f.worst < 4.7 and g.empty < 300.0, "Ramlila: nowhere dangerously full in the evening, and out within 5 minutes", "%.1f, %.0f s" % [f.worst, g.empty])


## "how long it takes until everybody is behind the line"
func _gaula_flood() -> void:
	t.ok(f.worst < 4.0, "Gaula: nowhere too tight", "%.1f" % f.worst)
	t.ok(g.empty > 150.0 and g.empty < 420.0, "Gaula: the lanes are empty some minutes after the siren", "%.0f s" % g.empty)


## "The evacuation test takes about eight minutes, the most the guide allows"
func _stadium_final() -> void:
	t.ok(f.wait95 < 60.0, "Stadium: short waits at the ways in", "%.0f s" % f.wait95)
	t.ok(g.empty > 435.0 and g.empty < 540.0 and g.worst > 5.0, "Stadium: the evacuation takes about eight minutes and it gets dangerously tight", "%.0f s, %.1f" % [g.empty, g.worst])


## "Draw an emergency exit in the west wall, towards Badripura Road, and compare"
func _stadium_exit() -> void:
	var out: int = g.gates.filter(func(q): return q.name == "West exit")[0].out
	t.ok(g.empty < 455.0 and out > 800, "Stadium: with an exit in the west wall it takes almost a minute less", "%.0f s, %d people through it" % [g.empty, out])


## "Where does it get too full?"
func _bazaar_diwali() -> void:
	t.ok(f.worst > 5.0 and f.peak > 3400, "Bazaar: it gets dangerously full on the Bazaar road", "%.1f, %d people" % [f.worst, f.peak])
