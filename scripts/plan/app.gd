extends Node3D
## Haldwani Crowd Planner: the program itself. It holds the plan with its history and file, runs it, and shows the result on the real map.

const Geo := preload("res://scripts/twin/geo.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const Plan := preload("res://scripts/plan/plan.gd")
const Look := preload("res://scripts/plan/look.gd")
const View := preload("res://scripts/plan/view.gd")
const Land := preload("res://scripts/plan/land.gd")
const Engine_ := preload("res://scripts/plan/engine.gd")
const Run := preload("res://scripts/plan/run.gd")
const Crowd := preload("res://scripts/plan/crowd.gd")
const Props := preload("res://scripts/plan/props.gd")
const Sketch := preload("res://scripts/plan/sketch.gd")
const Names := preload("res://scripts/plan/names.gd")
const Ui := preload("res://scripts/plan/ui.gd")
const Results := preload("res://scripts/plan/results.gd")
const Report := preload("res://scripts/plan/report.gd")
const LAST := "user://planner-last.json"
const CFG := "user://planner.cfg"
const DAY := 11.2                              ## the light while you draw
const MORE := 4                                ## so many other days more() tries
const FIRST := "res://data/plans/ramlila-evening.json"
const ROOM := Vector2i(1240, 660)              ## the least room the panels need, in their own units
const TIERS := [{"reach": [230.0, 800.0, 2600.0], "verge": 40.0, "shadow": 220.0, "scale": 0.75, "far": Vector3(9, 26, 110)},
	{"reach": [280.0, 950.0, 3600.0], "verge": 60.0, "shadow": 420.0, "scale": 1.0, "far": Vector3(12, 34, 140)},
	{"reach": [330.0, 1150.0, 4600.0], "verge": 80.0, "shadow": 700.0, "scale": 1.0, "far": Vector3(14, 42, 170)}]
static var base := ""                          ## where plans and reports go, "" = Documents (tests set their own)
static var tool := false                       ## tests and photo tools: no last plan, no questions, no window settings
var locked := false                            ## the browser version (show.gd): one can look at everything, but change nothing

@onready var world: Node3D = $World
@onready var light: Node3D = $Env
var view := View.new()
var land: Node
var crowd: Node3D = _new_crowd()
var props := Props.new()
var sketch := Sketch.new()
var names := Names.new()
var ui: CanvasLayer = _new_ui()
var engine: RefCounted
var plan := {}
var path := ""                                 ## the file of the plan, "" = not saved yet
var run: RefCounted                            ## the event
var drill: RefCounted                          ## the evacuation test
var shown: RefCounted                          ## which of the two is on the screen
var others: Array = []                         ## the same plan on other days, see more(): [{seed, worst, spot, peak, wait95, at, out, out_worst}], at = the alarm (-1: none), out = seconds until everybody was out (-1: not all)
var trial: RefCounted                          ## the one that is being worked out for that
var stale := false                             ## the plan was changed after the run
var before := {}                               ## the numbers of the run before, to compare
var before_drill := {}
var time := 0.0                                ## seconds after the start of the plan
var playing := false
var rate := 30.0
var heat := 0
var mode := 0
var real_light := false
var photo := false                             ## the report takes its pictures: nobody else moves anything
var hurry := 1.0                               ## tools: so many times longer may a picture take while a run is worked out
var tier := 2
var ready_ := false
var _history: Array = []
var _at := -1
var _file_text := ""                           ## the plan as it is in its file
var _run_text := ""
var _checks = null
var _painting := false
var _again := false
var _busy := false
var _more := 0                                 ## other days still to be tried
var _due := 0.0                                ## seconds until the last plan is kept
var _touch_t := 0.0
var _slow := 0.0                               ## milliseconds of slow pictures
var _last := 0


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF      # everything here moves once per picture; smoothing would let the drawing lag behind the map


func _ready() -> void:
	name = "Planner"
	add_to_group("planner")
	Streets.setup()
	set_quality()
	view.name = "View"
	view.world = world
	add_child(view)
	land = _new_land(2048)
	add_child(land)
	add_child(crowd)
	add_child(props)
	for q: Array in [[names, 1], [sketch, 2]]:
		var l := CanvasLayer.new()
		l.layer = q[1]
		q[0].app = self
		q[0].view = view
		add_child(l)
		l.add_child(q[0])
	ui.app = self
	add_child(ui)
	if not tool:
		_begin()
	light.hour = DAY
	_last = Time.get_ticks_usec()
	ready_ = true


## what the browser version (show.gd) has a simpler one of
func _new_land(cells: int) -> Node:
	return Land.new(cells)


func _new_crowd() -> Node3D:
	return Crowd.new()


func _new_ui() -> CanvasLayer:
	return Ui.new()


## the window, and the plan of last time
func _begin() -> void:
	var check := ""                                          # the finished program tries itself: tools/build_windows.py planner
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("check="):
			check = a.substr(6)
	var w := get_window()
	w.title = Ui.NAME
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	w.min_size = Vector2i(900, 560)
	if w.mode == Window.MODE_WINDOWED and not OS.has_feature("editor"):
		w.mode = Window.MODE_MAXIMIZED
	w.size_changed.connect(_letters)
	_letters()
	get_tree().auto_accept_quit = false
	tool = check != ""
	var last := Plan.read(LAST) if not tool else {}
	if tool:
		base = check
		_check.call_deferred()
	elif last.is_empty():
		open(Plan.read(FIRST))
		ui.plans()
	else:
		open(last, String(last.get("_file", "")))
		plan.erase("_file")


## A short evening from the first arrival to the report, without touching anybody's plans; writes check.json into the folder it was given.
func _check() -> void:
	open(Plan.read(FIRST))
	plan.people.merge({"count": 400, "from": 17.5, "to": 17.75, "end": 17.9, "within": 4.0}, true)
	commit("Check")
	var out := {"card": RenderingServer.get_video_adapter_name(), "window": [get_window().size.x, get_window().size.y, get_window().mode], "letters": get_window().content_scale_factor, "ok": false}
	while _painting or not world.ready_near:
		await get_tree().process_frame
	out.ready_ms = Time.get_ticks_msec()
	start()
	while running():
		await get_tree().process_frame
	if run != null and run.failed == "":
		out.merge({"came": facts_of(run).came, "worst": facts_of(run).worst, "run_ms": Time.get_ticks_msec() - out.ready_ms})
		time = facts_of(run).peak_at
		evacuate()
		out.page = await Report.new().make(self)
		out.empty = facts_of(drill).empty if drill != null else -1.0
		out.ok = out.came == 400 and out.empty > 0.0 and FileAccess.file_exists(out.page)
	out.fps = Engine.get_frames_per_second()
	var f := FileAccess.open(base.path_join("check.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out, "\t"))
		f.close()
	_forget()
	engine.free_all()
	engine = null
	var t := get_tree()
	queue_free()
	t.create_timer(0.3).timeout.connect(t.quit.bind(0 if out.ok else 1))


## letters as large as Windows is set to, but never so large that the panels no longer fit into the window
func _letters() -> void:
	var w := get_window()
	var room := Vector2(w.size) / Vector2(ROOM)
	var s := minf(clampf(DisplayServer.screen_get_dpi(w.current_screen) / 96.0, 1.0, 3.0), minf(room.x, room.y))
	w.content_scale_factor = maxf(floorf(s * 20.0) / 20.0, 0.7)


## How fine the picture is: 0 fast, 1 medium, 2 fine. Without a number: as it was last time, or what suits the graphics card.
func set_quality(t := -1) -> void:
	var c := ConfigFile.new()
	var kept := not tool and c.load(CFG) == OK
	if t < 0:
		t = 2 if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU else 0
		if kept:
			t = clampi(int(c.get_value("picture", "tier", t)), 0, 2)
	elif not tool:
		c.set_value("picture", "tier", t)
		c.save(CFG)
	tier = t
	_slow = 0.0
	var o: Dictionary = TIERS[tier]
	world.reach = o.reach.duplicate()
	world.verge.reach = o.verge
	world.verge.mat.set_shader_parameter("reach", o.verge)
	world.verge.dense = tier > 0
	crowd.far = o.far
	light.sun.directional_shadow_max_distance = o.shadow
	light.env.ssao_enabled = tier > 0
	RenderingServer.directional_shadow_atlas_set_size([4096, 6144, 8192][tier], true)
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if o.scale < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = o.scale
	vp.msaa_3d = Viewport.MSAA_4X if tier == 2 else Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if tier > 0 else Viewport.SCREEN_SPACE_AA_FXAA
	if ready_:
		ui.set_view(heat, mode)


## too much for this computer? Then a simpler picture, and it says so
func _watch(ms: float) -> void:
	if tool or tier == 0 or running() or _painting or not world.ready_near or not world.busy.is_empty():
		return
	_slow = _slow + minf(ms, 200.0) if ms > 55.0 else maxf(_slow - ms * 2.0, 0.0)
	if _slow > 4000.0:
		set_quality(tier - 1)
		ui.say("The picture was slow on this computer, so it is simpler now. You can choose it yourself at the bottom left.", 8.0)


# ------------------------------------------------------------------ the plan, its history and its file

func open(p: Dictionary, file := "") -> void:
	if p.is_empty():
		ui.say("This file is not a plan.")
		return
	ui.close()
	_forget()
	before = {}
	before_drill = {}
	plan = Plan.tidy(p.duplicate(true))
	var lost := int(plan.get("lost", 0))
	plan.erase("lost")
	if lost > 0:
		ui.say("%s in this file could not be read and %s left out." % ["One thing" if lost == 1 else "%d things" % lost, "was" if lost == 1 else "were"], 8.0)
	path = file
	_history = [Plan.text(plan)]
	_at = 0
	_file_text = _history[0] if file != "" else ""
	time = 0.0
	sketch.sel = 0
	sketch.tool = "select"
	sketch.measured = PackedVector2Array()
	view.yaw = 0.0
	view.pitch = 0.95
	view.frame(bounds(), true)
	_changed()
	ui.inspect.open("event")


func fresh() -> void:
	open(Plan.blank(view.focus, "New plan"))
	view.go(Plan.v(plan.at), 240.0, true)
	ui.say("An empty plan. Draw the event area first.", 5.0)


func text() -> String:
	return Plan.text(plan)


## the plan was changed for good: one step back in the history
func commit(_what := "") -> void:
	var t := text()
	if _at >= 0 and t == _history[_at]:
		return
	_history = _history.slice(maxi(0, _at - 150), _at + 1)
	_history.append(t)
	_at = _history.size() - 1
	_changed()


## the plan is being changed, the mouse is still down
func touch() -> void:
	var now := Time.get_ticks_msec()
	if now - _touch_t > 45:
		_touch_t = now
		props.show_plan(plan)


func can_undo() -> bool:
	return _at > 0


func can_redo() -> bool:
	return _at < _history.size() - 1


func undo() -> void:
	_go(-1)


func redo() -> void:
	_go(1)


func _go(by: int) -> void:
	if _at + by < 0 or _at + by >= _history.size():
		return
	_at += by
	plan = Plan.from_text(_history[_at])
	if Plan.find(plan, sketch.sel).is_empty():
		sketch.sel = 0
	_changed()


func _changed() -> void:
	_checks = null
	_due = 1.5
	stale = run != null and _bare(text()) != _run_text
	if run != null and run.done and not stale:               # only names, notes or the date are new: the results use them too
		for r in [run, drill]:
			if r != null:
				r.plan = plan.duplicate(true)
				for k in ["facts", "ids"]:
					r.remove_meta(k)
	_fit()
	props.show_plan(plan)
	sketch.refresh()
	ui.title.text = plan.title
	ui.title.set_meta("v", plan.title)
	ui.inspect.renew()
	ui.timeline.renew()
	repaint()


## what counts for a run: names and notes don't
static func _bare(t: String) -> String:
	var p: Dictionary = JSON.parse_string(t)
	for k in ["title", "note", "date", "next", "at", "version", "hours"]:
		p.erase(k)
	p.items = p.items.filter(func(i): return i.type != "note")
	for i: Dictionary in p.items:
		i.erase("name")
	return JSON.stringify(p)


## everything drawn, as a rectangle
func bounds() -> Rect2:
	return Plan.bounds(plan)


## keeps the square that is worked out around everything that is drawn
func _fit() -> void:
	if not Plan.fit(plan):
		ui.say("The plan is larger than 2 km. What lies outside is not worked out.", 6.0)


## the ground of the plan for the crowd and the colours, in the background
func repaint() -> void:
	if _painting:
		_again = true
		return
	_painting = true
	while true:
		_again = false
		var c := Plan.v(plan.at)
		if land.n != int(plan.size) * 2:
			_forget()
			land.queue_free()
			land = _new_land(int(plan.size) * 2)
			add_child(land)
		if land.codes == null or land.at != ((c - Vector2.ONE * land.n * 0.25) / 8.0).round() * 8.0:
			if run != null:
				_forget()
			await land.town(world, c)
		await land.paint(plan)
		RenderingServer.global_shader_parameter_set("plan_marks", land.picture())
		RenderingServer.global_shader_parameter_set("plan_ways", land.picture("plan_c"))
		_tint()
		if shown == null:
			crowd.corner = land.at
			crowd.metres = land.n / 2
		crowd.refresh()
		_checks = null
		ui.inspect.renew()
		if not _again:
			break
	_painting = false


func checks() -> Array:
	if _checks == null:
		_checks = Results.check(plan, land)
	return _checks


## whoever only looks passes make = false: no folder in Documents before something is saved
static func folder(kind: String, make := true) -> String:
	var b := base if base != "" else OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join(Ui.NAME)
	var d := b.path_join(kind)
	if make:
		DirAccess.make_dir_recursive_absolute(d)
	return d


func dirty() -> bool:
	return text() != _file_text and _at > 0


func save() -> void:
	if path == "":
		var n := Plan.file_name(plan.title)
		path = folder("plans").path_join(n + ".json")
		var k := 2
		while FileAccess.file_exists(path):
			path = folder("plans").path_join("%s-%d.json" % [n, k])
			k += 1
	if Plan.save(plan, path):
		_file_text = text()
		ui.say("Saved: %s" % path)
	else:
		ui.say("Could not write %s" % path)


func save_as() -> void:
	DisplayServer.file_dialog_show("Save the plan", folder("plans"), Plan.file_name(plan.title) + ".json", false, DisplayServer.FILE_DIALOG_MODE_SAVE_FILE, PackedStringArray(["*.json;Plans"]), func(ok: bool, files: PackedStringArray, _f: int) -> void:
		if ok and files.size() > 0:
			path = files[0] if files[0].ends_with(".json") else files[0] + ".json"
			save()
			ui.close())


func open_file() -> void:
	var d := folder("plans", false)
	if not DirAccess.dir_exists_absolute(d):
		d = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	DisplayServer.file_dialog_show("Open a plan", d, "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, PackedStringArray(["*.json;Plans"]), func(ok: bool, files: PackedStringArray, _f: int) -> void:
		if ok and files.size() > 0:
			open(Plan.read(files[0]), files[0]))


## before another plan replaces this one
func ask_first(then: Callable) -> void:
	if tool or not dirty():
		then.call()
		return
	ui.ask("Save the changes to \"%s\"?" % plan.title, [["Save", func() -> void:
		save()
		then.call(), "primary"], ["Don't save", then, "plain"], ["Cancel", func() -> void: pass, "quiet"]])


func _keep() -> void:
	if tool or plan.is_empty():
		return
	var p := plan.duplicate(true)
	p["_file"] = path
	Plan.save(p, LAST)


# ------------------------------------------------------------------ running it

func running() -> bool:
	return (run != null and not run.done) or (drill != null and not drill.done) or _busy or _more > 0


func start() -> void:
	if running():
		stop()
		return
	for c: Dictionary in checks():
		if c.title in ["No place to be yet", "No arrival point yet"]:
			ui.say(c.text, 6.0)
			ui.inspect.open("event")
			return
	_busy = true
	ui.say("Preparing %s people …" % Look.num(plan.people.count), 20.0)
	while _painting:
		await get_tree().process_frame
	if run != null and run.done and run.failed == "":
		before = facts_of(run)
	if drill != null and drill.done:
		before_drill = facts_of(drill)
	_forget()
	await get_tree().process_frame
	await get_tree().process_frame
	if engine == null or engine.n != land.n:
		if engine != null:
			engine.free_all()
		engine = Engine_.new(land.n)
	if Engine_.error != "":
		_busy = false
		ui.say(Engine_.error, 12.0)
		return
	var r := Run.new()
	if not r.begin(plan, land, engine):
		_busy = false
		ui.say(r.failed, 8.0)
		return
	run = r
	_run_text = _bare(text())
	stale = false
	_show(run)
	time = 0.0
	playing = true
	rate = 30.0
	ui.timeline.set_speed(rate)
	if heat == 0:
		set_heat(1)
	_busy = false
	ui.inspect.open("results")
	ui.say("Everybody is on their way. Watch, or drag along the timeline.")


func stop() -> void:
	if _more > 0:
		_no_more()
	elif drill != null and not drill.done:
		drill.free_all()
		drill = null
		_show(run)
		time = run.t0
	elif run != null and not run.done:
		_forget()
	ui.inspect.renew()
	ui.say("Stopped.")


func _show(r: RefCounted) -> void:
	shown = r
	if r == null:
		crowd.attach(PackedByteArray(), land.at, land.n / 2)
		crowd.remember(RID())
		return
	crowd.limit = float(r.plan.limit)
	if crowd.count != r.count or crowd.corner != r.corner:
		crowd.attach(r.who, r.corner, r.engine.m)
	crowd.remember(r.memory())
	crowd.cut()
	sketch.refresh()


## throws the runs away
func _forget() -> void:
	playing = false
	if crowd.count > 0 or shown != null:
		crowd.remember(RID())
		_show(null)
	for r in [drill, run]:
		if r != null:
			r.free_all()
	drill = null
	run = null
	_no_more()
	others = []
	stale = false


## The alarm goes at the time that is shown (at the ten-minute mark next to it).
func evacuate() -> void:
	if run == null or not run.done or run.marks.is_empty() or running():
		return
	var k: int = run.mark_before(time)
	if k < 0:
		k = 0
	if Plan.areas(run.plan).is_empty():
		ui.say("Draw the event area first: the test looks at how fast everybody gets out of it.", 6.0)
		return
	if drill != null:
		before_drill = facts_of(drill)
		crowd.remember(RID())
		drill.free_all()
	drill = run.evacuation(k)
	_show(drill)
	time = drill.t0
	playing = true
	rate = 10.0
	ui.timeline.set_speed(rate)
	ui.inspect.open("results")
	ui.say("Alarm at %s. Everybody leaves by the nearest open way out." % Look.clock(float(run.plan.start) + time / 3600.0))


## The same plan on other days. Who comes when and who goes where is partly chance, so one run alone says little about a number that is
## close to a limit. They are worked out one after the other, without a film, and with the evacuation at the same moment if there was a test.
func more() -> void:
	if run == null or not run.done or run.failed != "" or running():
		return
	if stale:
		ui.say("The plan has changed since this run. Run it again first.", 6.0)
		return
	others = []
	_more = MORE
	ui.inspect.renew()


func _no_more() -> void:
	_more = 0
	if trial != null:
		trial.free_all()
		trial = null


func _try(frame: float) -> void:
	if trial == null:
		if _painting:
			return
		var p: Dictionary = run.plan.duplicate(true)
		p.seed = (int(p.seed) + others.size()) % 9999 + 1
		trial = Run.new()
		trial.light = true
		if stale or not trial.begin(p, land, engine):
			_no_more()
			ui.say("The plan has changed: no more days were tried.", 6.0)
			ui.inspect.renew()
		return
	trial.work(frame, (29.0 if playing else 36.0) * hurry)
	if not trial.done:
		return
	var f := Results.facts(trial, world)
	var old := trial
	trial = null
	if old.alarm_at < 0.0:
		others.append({"seed": int(old.plan.seed), "worst": f.worst, "spot": f.spot, "peak": f.peak, "wait95": f.wait95, "at": -1.0, "out": 0.0, "out_worst": 0.0})
		for k in old.marks.size():
			if drill != null and absf(old.marks[k].step * 0.1 - drill.alarm_at) < 1.0:
				trial = old.evacuation(k)
	else:
		others[-1].merge({"at": old.alarm_at, "out": f.empty, "out_worst": f.worst}, true)
	old.free_all()
	if trial == null:
		_more -= 1
		ui.inspect.renew()
		if _more == 0:
			ui.say("%d other days are worked out. The results show how far the numbers swing." % others.size(), 6.0)


## back to the event (false) or to the evacuation test (true)
func show_run(evac: bool) -> void:
	var r := drill if evac else run
	if r == null or r == shown:
		return
	if drill != null and not drill.done and not evac:
		drill.free_all()
		drill = null
	_show(r)
	time = r.t0 if evac else (drill.alarm_at if drill != null else time)
	playing = false
	rate = 10.0 if evac else 30.0
	ui.timeline.set_speed(rate)
	ui.inspect.renew()


func facts_of(r: RefCounted) -> Dictionary:
	if not r.done or r.failed != "":
		return {}
	if not r.has_meta("facts"):
		r.set_meta("facts", Results.facts(r, world))
	return r.get_meta("facts")


## numbers under the name of a thing, at the moment that is shown
func live(id: int) -> String:
	if shown == null or shown.log.is_empty():
		return ""
	if not shown.has_meta("ids"):
		var ids := {}
		var l := Plan.gates(shown.plan)
		for k in l.size():
			ids[int(l[k].id)] = [0, k, l[k].item.mode]
		l = Plan.places(shown.plan)
		for k in l.size():
			ids[int(l[k].id)] = [1, k]
		l = Plan.areas(shown.plan)
		for k in l.size():
			ids[int(l[k].id)] = [2, k + 1]
		shown.set_meta("ids", ids)
	var q: Array = shown.get_meta("ids").get(id, [])
	if q.is_empty():
		return ""
	var t := clampi(int((time - shown.t0) / 10.0) - 1, 0, shown.log.size() - 1)
	var a: PackedInt32Array = shown.log[t]
	if q[0] == 1:
		return "%s people here" % Look.num(a[Engine_.C_GOALS + q[1]])
	if q[0] == 2:
		return "%s people inside" % Look.num(a[Engine_.C_AREAS + q[1] * 2])
	var b: PackedInt32Array = shown.log[maxi(t - 6, 0)]
	var min_ := maxf(minf(t, 6) / 6.0, 0.17)
	var into := (a[Engine_.C_GATES + q[1] * 2] - b[Engine_.C_GATES + q[1] * 2]) / min_
	var out := (a[Engine_.C_GATES + q[1] * 2 + 1] - b[Engine_.C_GATES + q[1] * 2 + 1]) / min_
	var parts := []
	if q[2] in ["in", "both"] and shown.alarm_at < 0.0:
		parts.append("%s a minute in, %s waiting" % [Look.num(into), Look.num(a[Engine_.C_QUEUES + q[1]])])
	if q[2] != "in" and (q[2] != "both" or out > 0.0 or shown.alarm_at >= 0.0):
		parts.append("%s a minute out" % Look.num(out))
	return ", ".join(parts)


# ------------------------------------------------------------------ looking at it

func toggle_play() -> void:
	if shown == null:
		return
	if not playing and shown.done and time >= shown.time() - 1.0:
		time = shown.t0
	playing = not playing
	sketch.refresh()


func seek(t: float) -> void:
	if shown == null:
		return
	time = clampf(t, shown.t0, shown.time())
	sketch.refresh()


## shows a spot, and the moment if there is one
func fly(p: Vector2, d := -1.0, when := -1.0) -> void:
	view.go(p, d)
	if when >= 0.0 and shown != null:
		playing = false
		seek(when)


## down in the street the coloured ground is in the way
func _tint() -> void:
	crowd.walking = view.walking
	crowd.tint = 0.35 if view.walking else 1.0


func walk() -> void:
	view.walk(not view.walking)


func set_heat(v: int) -> void:
	heat = v
	crowd.heat = v
	ui.set_view(heat, mode)


func set_mode(v: int) -> void:
	mode = v
	crowd.hidden = v == 9
	if v < 9:
		crowd.mode = v
	ui.set_view(heat, mode)


## the piece of a street nearest to the middle of the screen; k = number of its name
func street_at(k: int) -> Variant:
	var d: PackedByteArray = world.data.lines
	var best := 1e12
	var out = null
	for i in world.tw * world.td:
		var tile := Vector2i(i % world.tw + int(Geo.meta.tx0), i / world.tw + int(Geo.meta.tz0))
		var s: Vector2i = world._span("lines", tile)
		var o := s.x
		while o < s.y:
			var cnt := d.decode_u16(o + 6)
			if d.decode_u16(o + 4) == k:
				var m := o + 12 + (cnt / 2) * 4
				var p := Vector2(tile) * 256.0 + Vector2(d.decode_s16(m), d.decode_s16(m + 2)) * 0.0625
				if p.distance_squared_to(view.focus) < best:
					best = p.distance_squared_to(view.focus)
					out = p
			o += 12 + cnt * 4
	return out


func report() -> void:
	if run == null or not run.done:
		ui.say("Run the plan first. The report is about what happens in it.")
		return
	var page: String = await Report.new().make(self)
	if page != "" and not tool:
		OS.shell_open(page)


## the point we look at belongs in the middle of the free part of the window
func _centre() -> void:
	var f: Rect2 = ui.room()
	var s: Vector2 = ui.root.size
	var k: float = view.scale_here()
	var off := Vector2.ZERO if view.walking or photo else Vector2(-(f.get_center().x - s.x * 0.5) / k, (f.get_center().y - s.y * 0.5) / k)
	if absf(off.x - view.cam.h_offset) + absf(off.y - view.cam.v_offset) > 0.001:
		view.cam.h_offset = off.x
		view.cam.v_offset = off.y
		view.moved.emit()


func _process(dt: float) -> void:
	var now := Time.get_ticks_usec()
	var frame := (now - _last) / 1000.0
	_last = now
	if not ready_ or plan.is_empty():
		return
	_watch(frame)
	world.focus = view.middle()
	if world.shade != null:
		world.shade.wide = clampf(view._d * 2.2, 260.0, 2400.0) if not view.walking else 260.0
		world.shade.look(light.to_light, view.middle(), dt)
	props.night = world.night
	if crowd.tint > 0.0 and crowd.walking != view.walking:
		_tint()
		crowd.refresh()
	_centre()
	for r in [run, drill]:
		if r != null and not r.done:
			r.work(frame, (29.0 if playing else 36.0) * hurry)
			if r.done:
				crowd.remember(r.memory())
				crowd.refresh()
				ui.inspect.renew()
				ui.say("Finished. The results are on the right." if r == run else "The evacuation test is finished.")
	if _more > 0:
		_try(frame)
	if shown != null:
		if playing:
			time += dt * rate
			if time >= shown.time():
				time = shown.time()
				if shown.done:
					playing = false
		crowd.show_people(view.cam, shown, time - shown.t0, dt if playing else 0.0)
	var h := DAY
	if real_light:
		h = float((plan if shown == null else shown.plan).start) + time / 3600.0
	if absf(light.hour - fposmod(h, 24.0)) > 0.012:
		light.hour = h
	if _due > 0.0:
		_due -= dt
		if _due <= 0.0:
			_keep()


func _unhandled_key_input(e: InputEvent) -> void:
	if not e.pressed or e.echo or photo:
		return
	var ctrl: bool = e.ctrl_pressed or e.meta_pressed
	match e.keycode:
		KEY_ESCAPE:
			if ui.window == null:
				return
			ui.close()
		KEY_F1: ui.help()
		KEY_F5: start()
		KEY_F11: get_window().mode = Window.MODE_WINDOWED if get_window().mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		KEY_Z when ctrl and e.shift_pressed: redo()
		KEY_Z when ctrl: undo()
		KEY_Y when ctrl: redo()
		KEY_S when ctrl: save()
		KEY_O when ctrl: ui.plans()
		KEY_D when ctrl: sketch.copy()
		KEY_T when not ctrl: view.top(not view.is_top())
		KEY_V when not ctrl: walk()
		KEY_F when not ctrl: view.frame(bounds())
		KEY_SPACE: toggle_play()
		_: return
	get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not tool:
		ask_first(leave)


func leave() -> void:
	_keep()
	_forget()
	if engine != null:
		engine.free_all()
		engine = null
	var t := get_tree()
	queue_free()
	t.create_timer(0.3).timeout.connect(t.quit)


func _exit_tree() -> void:
	if engine != null:
		_forget()
		engine.free_all()
		engine = null
