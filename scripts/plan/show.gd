extends "res://scripts/plan/app.gd"
## The browser version of the planner: the four examples on the real map, worked out beforehand (tools/plan/record.gd, tools/build_site.py).
## Everything can be looked at, from every side and at every moment, but no plan can be changed: a browser can't do the calculation.

const CrowdGl := preload("res://scripts/plan/crowd_gl.gd")
const Fetch := preload("res://scripts/plan/fetch.gd")
const Replay := preload("res://scripts/plan/replay.gd")
const ShowUi := preload("res://scripts/plan/show_ui.gd")
const World := preload("res://scripts/twin/world.gd")
const Jobs := preload("res://scripts/twin/jobs.gd")
const PROGRAM := "https://github.com/prometheus5863/haldwani-crowd-planner/releases/latest/download/haldwani-crowd-planner-windows.zip"
const EVERYTHING := "all.town"                 ## the whole map, for whoever travels out of the middle of the town
## name of the files, name in the list, hour to begin at, ground to look at (x, z, distance), turned, tilted, a good spot to stand among the people
## (x, z, turned in degrees)
const EVENTS := [["ramlila-evening", "Festival evening, Ramlila Ground", 18.9, Vector3(1672, 424, 210), 0.35, 0.80, Vector3(1654, 446, -80)],
	["bazaar-diwali", "Diwali shopping in the bazaar", 18.4, Vector3(1590, 492, 330), 0.0, 0.95, Vector3(1520, 484, -110)],
	["stadium-final", "Football final at the stadium", 16.7, Vector3(1450, 204, 330), 0.2, 0.90, Vector3(1508, 176, 60)],
	["gaula-flood", "Flood exercise beside the Gaula", 5.1, Vector3(2240, -10, 420), 0.0, 0.95, Vector3(2270, 38, -25)]]
const FRAMED := ["area", "gate", "place", "stall", "stage", "street"]   ## what has to be in the picture when an event opens
## how fine: reach of the town's levels, grass, points of the picture per point of the screen, where people get simpler, side of the shadow picture
const FINE := [{"reach": [120.0, 400.0, 1300.0], "verge": 0.0, "sharp": 1.0, "far": Vector4(4, 11, 38, 95), "side": 1024, "smooth": false},
	{"reach": [180.0, 600.0, 2000.0], "verge": 26.0, "sharp": 1.35, "far": Vector4(6, 18, 70, 170), "side": 2048, "smooth": false},
	{"reach": [260.0, 900.0, 3000.0], "verge": 50.0, "sharp": 2.0, "far": Vector4(9, 26, 110, 300), "side": 2048, "smooth": true}]

var fetch := Fetch.new()
var event := -1                                ## number in EVENTS
var recorded := {}                             ## what replay.gd read of it
var settled := false                           ## the town around the event stands
var _files := {}                               ## events that have been read: number -> recorded
var _wait_t := 0.0
var _wide := 0                                 ## the whole map: 0 not needed yet, 1 on its way, 2 there
var _then := Callable()                        ## what somebody wanted to see there
var _chosen := false                           ## the picture was set by hand
var times := false
var dots := 0.0                                ## points of the screen per CSS pixel, 0 = ask the browser (tools set it)
var wish := -1                                 ## how fine the picture is to begin with, -1 = what suits the device


## in place of land.gd: nothing is painted here
class Ground extends Node:
	var n := 2048
	var at := Vector2.ZERO
	var codes = null
	var marks = null
	var reach := {}


func _init() -> void:
	super()
	tool = true
	locked = true
	Geo.web = true
	World.solid = false
	plan = Plan.blank(Vector2(1678, 432), "")                  # until the first event has come


func _new_land(_cells: int) -> Node:
	return Ground.new()


func _new_crowd() -> Node3D:
	return CrowdGl.new()


func _new_ui() -> CanvasLayer:
	return ShowUi.new()


func _ready() -> void:
	times = _address().contains("times")
	clocked("the town has its materials")
	add_child(fetch)
	super()
	clocked("the panels stand")
	ready_ = false
	var w := get_window()
	w.title = Ui.NAME
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	w.size_changed.connect(_letters)
	_letters()
	var first := 0
	var q := _address()
	for k in EVENTS.size():
		if q.contains(EVENTS[k][0].get_slice("-", 0)):
			first = k
	Jobs.spare = 120.0
	view.limits = Geo.area().grow(-450.0)
	open_event(first)
	ready_ = true


## what stands behind the ? of the page's address
func _address() -> String:
	if OS.has_feature("web"):
		return String(JavaScriptBridge.eval("location.search"))
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("event="):
			return a
	return ""


## "times" in the address: what takes how long, on the console of the browser
func clocked(what: String) -> void:
	if times:
		print("%7.2f s  %s" % [Time.get_ticks_msec() / 1000.0, what])


## tells the page how far the start is (its own script shows that, site/app.html)
func tell(part: float, what: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.plannerStart && plannerStart(%f, '%s')" % [part, what])


# ------------------------------------------------------------------ events

func open_event(k: int) -> void:
	event = k
	playing = false
	_look_at(k)
	ui.chosen(k)
	if _files.has(k):
		_open_recorded(k, _files[k])
		return
	if settled:
		ui.say("Loading %s …" % EVENTS[k][1], 30.0)
	fetch.ask("runs/%s.run" % EVENTS[k][0], func(b: PackedByteArray) -> void:
		var d := Replay.read(b, EVENTS[k][0], fetch)
		if d.is_empty():
			tell(1.0, "")
			ui.say("The event could not be loaded. Check the connection and choose it again.", 12.0)
			return
		_files[k] = d
		clocked("the event is read")
		if event == k:
			_open_recorded(k, d), true)


func _look_at(k: int) -> void:
	var v: Vector3 = EVENTS[k][3]
	view.yaw = EVENTS[k][4]
	view.pitch = EVENTS[k][5]
	view.go(Vector2(v.x, v.y), v.z, true)
	world.focus = view.middle()


## the event fills the part of the window that no panel covers; on a phone held upright it may turn round for that
func _frame() -> void:
	var l := PackedVector2Array()
	for i: Dictionary in plan.items:
		if i.type in FRAMED:
			l.append_array(Plan.line(i))
	var room: Rect2 = ui.room()                                 # names stand around their things, and the panel with the colours is on the left
	room = room.grow_individual(-34, -44 if ui.tall else -22, -34, -22) if ui.compact else room.grow_individual(-120, -44, -40, -36)
	if l.is_empty() or room.size.x < 60.0 or room.size.y < 60.0:
		return
	var best := [1e9, 0.0, Vector2.ZERO]
	for turned: float in ([0.0, PI * 0.5, -PI * 0.5] if room.size.y > room.size.x * 1.15 else [0.0]):
		view.yaw = EVENTS[event][4] + turned
		view.dist = EVENTS[event][3].z
		for i in 12:
			view._now()
			_centre()
			var box := Rect2(view.to_screen(l[0]), Vector2.ZERO)
			for p in l:
				box = box.expand(view.to_screen(p))
			view.pan(room.get_center() - box.get_center())
			view.dist = clampf(view.dist * maxf(box.size.x / room.size.x, box.size.y / room.size.y), 90.0, 1200.0)
		if view.dist < best[0] * 0.9:
			best = [view.dist, view.yaw, view.focus]
	view.dist = best[0]
	view.yaw = best[1]
	view.focus = best[2]
	view._now()
	_centre()
	world.focus = view.middle()


func _open_recorded(k: int, d: Dictionary) -> void:
	recorded = d
	land.n = int(d.n)
	land.at = d.at
	land.reach = d.run.reach
	open(d.plan)
	_look_at(k)
	_frame()
	run = d.run
	others = d.others
	_run_text = _bare(text())
	_show(run)
	time = (float(EVENTS[k][2]) - float(plan.start)) * 3600.0
	playing = true
	rate = 10.0
	ui.timeline.set_speed(rate)
	ui.timeline.fixed(Look.clock(float(plan.start) + float(d.drill.alarm_at) / 3600.0) if d.has("drill") else "")
	if heat == 0 and not ui.compact:
		set_heat(1)
	ui.inspect.open("results")
	ui.say("", 0.0)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("history.replaceState(null, '', '?' + '%s')" % EVENTS[k][0])


func checks() -> Array:
	return recorded.get("checks", [])


func repaint() -> void:
	RenderingServer.global_shader_parameter_set("plan_marks", recorded.marks)
	RenderingServer.global_shader_parameter_set("plan_ways", recorded.ways)
	_tint()
	crowd.corner = land.at
	crowd.metres = land.n / 2
	crowd.refresh()


## The alarm goes at the hour it was recorded for
func evacuate() -> void:
	if run == null or not recorded.has("drill"):
		return
	drill = recorded.drill
	_show(drill)
	time = drill.t0
	playing = true
	rate = 5.0
	ui.timeline.set_speed(rate)
	ui.inspect.open("results")
	ui.say("Alarm at %s. Everybody leaves by the nearest open way out." % Look.clock(float(run.plan.start) + time / 3600.0))


## down to the people. Who looks at the event from high up gets a spot from which they are seen well, who has come close the place in the middle
func walk() -> void:
	var v: Vector3 = EVENTS[event][6]
	var at := Vector2(v.x, v.y)
	var all: bool = view.dist > 70.0 and view.seen(at) and ui.room().has_point(view.to_screen(at))
	super()
	if view.walking and all:
		view.stand(at, deg_to_rad(v.z))
	ui.on_foot(view.walking)


func start() -> void:
	ui.program()


func more() -> void:
	ui.program()


func report() -> void:
	OS.shell_open(Fetch.base + "../report/%s/report.html" % EVENTS[event][0])


# ------------------------------------------------------------------ the picture

func _letters() -> void:
	var w := get_window()
	var s := Vector2(w.size) / _dots()
	var small := minf(s.x, s.y) < 560.0 or s.x < 860.0
	ui.shape(small, s.y > s.x)
	var by := clampf(minf(s.x / 1180.0, s.y / 640.0), 0.72, 1.25) if not small else clampf(minf(s.x, s.y) / 390.0, 0.85, 1.5)
	w.content_scale_factor = by * _dots()
	_sharp()


func _dots() -> float:
	return dots if dots > 0.0 else (maxf(DisplayServer.screen_get_dpi() / 96.0, 1.0) if OS.has_feature("web") else 1.0)


func _sharp() -> void:
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = clampf(float(FINE[tier].sharp) / _dots(), 0.3, 1.0)


func set_quality(t := -1) -> void:
	if t < 0 and wish >= 0:
		t = wish
	elif t < 0:
		t = 0 if small() else 2
	tier = clampi(t, 0, 2)
	_slow = 0.0
	var o: Dictionary = FINE[tier]
	world.reach = o.reach.duplicate()
	world.verge.reach = o.verge
	world.verge.mat.set_shader_parameter("reach", maxf(o.verge, 1.0))
	world.verge.dense = tier > 1
	world.shade.side = o.side
	crowd.far = o.far
	get_viewport().msaa_3d = Viewport.MSAA_4X if o.smooth else Viewport.MSAA_DISABLED
	_sharp()
	if ready_:
		ui.set_view(heat, mode)


## too much for this computer or phone? Then simpler, step by step
func _watch(ms: float) -> void:
	if not settled or _chosen or not world.busy.is_empty() or crowd.waiting:
		return
	_slow = maxf(_slow + clampf(ms - 36.0, -40.0, 60.0), 0.0)
	if _slow > 1800.0 and tier > 0:
		set_quality(tier - 1)


func choose_quality(t: int) -> void:
	_chosen = true
	set_quality(t)


func _process(dt: float) -> void:
	if times:
		var ms := (Time.get_ticks_usec() - _last) / 1000.0
		if ms > 150.0 or Engine.get_process_frames() % 120 == 0:
			clocked("picture %d, %d ms, %d tiles, %d busy" % [Engine.get_process_frames(), ms, world.tiles.size(), world.busy.size()])
	super(0.0 if crowd.waiting and playing else dt)               # the film waits for its next piece
	if not settled:
		_settle(dt)
	elif _wide == 0 and view.dist < 3000.0 and not Geo.area().grow(-1100.0).has_point(view.focus):
		_fetch_rest()


## a phone stays in the middle of the town: the whole map is too much for its memory
func small() -> bool:
	return OS.has_feature("web_android") or OS.has_feature("web_ios")


func _fetch_rest(then := Callable()) -> void:
	_then = then
	if _wide != 0 or small():
		if small():
			_wide = 2
		return
	_wide = 1
	ui.say("Loading the rest of the map (16 MB) …", 60.0)
	var got := func(b: PackedByteArray) -> void:
		if b.is_empty():
			_wide = 0
			ui.say("The rest of the map could not be loaded.", 5.0)
			return
		world.widen(b)
		_wide = 2
		view.limits = Geo.area().grow(-500.0)
		names._roads.clear()
		names._at = Vector2(1e9, 0)
		ui.say("", 0.0)
		if _then.is_valid():
			_then.call()
	if world.builder != null:
		world.builder.whole(EVERYTHING, get_tree(), got)
	else:
		fetch.ask(EVERYTHING, got, true)


## to a place, or to a street by its number
func travel(to: Variant) -> void:
	var at = to if to is Vector2 else street_at(int(to))
	if at == null or not view.limits.has_point(at):
		if _wide < 2:
			_fetch_rest(travel.bind(to))
		elif at != null:
			fly(at.clamp(view.limits.position, view.limits.end), 320.0)
		return
	fly(at, 260.0 if to is Vector2 else 320.0)


func _settle(dt: float) -> void:
	_wait_t += dt
	var built: bool = world.ready_near and world.busy.is_empty() and shown != null and not crowd.waiting
	tell(0.0 if built else clampf(world.tiles.size() / 60.0, 0.0, 0.98), "Building the town")
	if built or (_wait_t > 25.0 and shown != null):
		settled = true
		Jobs.spare = 5.0
		tell(1.0, "")
		ui.welcome()


func _unhandled_key_input(e: InputEvent) -> void:
	if not e.pressed or e.echo or e.ctrl_pressed or e.meta_pressed or e.alt_pressed:
		return
	match e.keycode:
		KEY_ESCAPE:
			if ui.window == null:
				return
			ui.close()
		KEY_F1: ui.help()
		KEY_T: view.top(not view.is_top())
		KEY_V: walk()
		KEY_F: view.frame(bounds())
		KEY_SPACE: toggle_play()
		_: return
	get_viewport().set_input_as_handled()


func leave() -> void:
	pass
