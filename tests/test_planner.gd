extends SceneTree
## windowed: the planner as a person uses it. Draws a plan with the mouse, changes it, runs it, tests an evacuation, saves and opens it.
## With SHOT=<folder> it also takes pictures on the way.

const Harness := preload("res://tests/harness.gd")
const HERE := Vector2(1575, -1425)                    # the open ground of the inter college
var t: Harness
var app: Node3D
var mouse := Vector2.ZERO


func _init() -> void:
	t = Harness.new(self, 380.0)
	await process_frame
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var App := load("res://scripts/plan/app.gd")
	App.tool = true
	App.base = OS.get_user_data_dir() + "/planner-test-%d" % OS.get_process_id()
	app = load("res://scenes/planner.tscn").instantiate()
	root.add_child(app)
	app.open(app.Plan.read(app.FIRST))
	while app._painting or app.land.marks == null:
		await process_frame
	_painted("the first painting")
	app.plan.items[0].p[0][0] += 0.5
	app.commit("Change")
	while app._painting:
		await process_frame
	_painted("the painting after a change")
	app.view.go(HERE, 150.0, true)
	app.fresh()
	await _calm()
	await _draw()
	await _change()
	await _look()
	await _run_it()
	await _files()
	app._forget()
	app.free()
	await create_timer(0.3).timeout
	t.finish()


## do the maps for the crowd show what the plan says?
func _painted(when: String) -> void:
	var size := func(r: PackedVector2Array) -> float:
		var a := 0.0
		for k in r.size():
			a += r[k].cross(r[(k + 1) % r.size()])
		return absf(a) * 0.5
	var want := [0.0, 0.0]
	for q: Array in [[0, app.Plan.places(app.plan)], [1, app.Plan.areas(app.plan)]]:
		for i: Dictionary in q[1]:
			for r: PackedVector2Array in i.zone:
				want[q[0]] += size.call(r) * 4.0
	var have := [0, 0]
	var d: PackedByteArray = app.land.marks.get_data()
	for k in range(0, d.size(), 4):
		have[0] += int(d[k] > 0)
		have[1] += int(d[k + 2] > 0)
	t.ok(absf(have[0] / want[0] - 1.0) < 0.02 and have[1] / want[1] > 0.95 and have[1] / want[1] < 1.02, "%s has the places and the area at their size (%d of %d and %d of %d cells)" % [when, have[0], want[0], have[1], want[1]])
	var open := 0
	for g: Dictionary in app.Plan.gates(app.plan):
		var c := Vector2i((((g.a + g.b) * 0.5 - app.land.at) * 2.0).floor())
		open += int(app.land.codes.get_pixelv(c).g8 == g.no and app.land.solid.get_pixelv(c).r < 0.1) if g.has("no") else int(app.land.codes.get_pixelv(c).g8 > 0 and app.land.solid.get_pixelv(c).r < 0.1)
	t.ok(open == app.Plan.gates(app.plan).size(), "%s has all %d gates open" % [when, app.Plan.gates(app.plan).size()])


# ------------------------------------------------------------------ hands

func _calm() -> void:
	for i in 1500:
		await process_frame
		if i > 12 and app.world.ready_near and app.world.busy.is_empty() and not app._painting:
			break
	for i in 6:
		await process_frame


func _shot(name_: String) -> void:
	if OS.get_environment("SHOT") != "":
		await _calm()
		root.get_texture().get_image().save_jpg(OS.get_environment("SHOT") + "/t_%s.jpg" % name_, 0.92)


func _on(x: float, z: float) -> Vector2:
	return app.view.to_screen(Vector2(x, z))


func _move(p: Vector2, held := 0) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.relative = p - mouse
	e.button_mask = held
	mouse = p
	root.push_input(e, true)
	await process_frame


func _button(p: Vector2, down: bool, which := MOUSE_BUTTON_LEFT, twice := false) -> void:
	var e := InputEventMouseButton.new()
	e.position = p
	e.global_position = p
	e.button_index = which
	e.pressed = down
	e.double_click = twice
	e.button_mask = (1 << (which - 1)) if down else 0
	mouse = p
	root.push_input(e, true)
	await process_frame


func _click(p: Vector2, which := MOUSE_BUTTON_LEFT, twice := false) -> void:
	await _move(p)
	await _button(p, true, which, twice)
	await _button(p, false, which)


func _drag(a: Vector2, b: Vector2, which := MOUSE_BUTTON_LEFT) -> void:
	await _move(a)
	await _button(a, true, which)
	for k in 6:
		await _move(a.lerp(b, (k + 1) / 6.0), 1 << (which - 1))
	await _button(b, false, which)


func _key(code: Key, ctrl := false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.ctrl_pressed = ctrl
		e.pressed = down
		root.push_input(e, true)
		await process_frame


func _type(text: String) -> void:
	for c in text:
		var e := InputEventKey.new()
		e.unicode = c.unicode_at(0)
		e.pressed = true
		root.push_input(e, true)
		await process_frame


## a button by its text
func _press(text: String, within: Node = null) -> bool:
	for b: Node in (app.ui.root if within == null else within).find_children("*", "Button", true, false):
		if b.text.strip_edges() == text and b.is_visible_in_tree() and not b.disabled:
			await _click(b.get_global_rect().get_center())
			await process_frame
			return true
	return false


## the results are longer than the panel: scrolls until the button can be seen
func _show_button(text: String) -> void:
	await _calm()
	for b: Node in app.ui.inspect.find_children("*", "Button", true, false):
		if b.text.strip_edges() == text:
			app.ui.inspect._scroll.ensure_control_visible(b)
	await process_frame
	await process_frame


func _last() -> Dictionary:
	return app.plan.items[-1] if app.plan.items.size() > 0 else {}


func _close(a: Vector2, b: Vector2, most := 0.6) -> bool:
	return a.distance_to(b) < most


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	var P: Script = app.Plan
	t.eq(app.plan.items.size(), 0, "a new plan is empty")
	t.ok(await _press("Event area"), "the tool for the event area can be picked")
	for q: Array in [[1540, -1455], [1610, -1455], [1610, -1395]]:
		await _click(_on(q[0], q[1]))
	await _shot("a1")
	await _click(_on(1540, -1395))
	await _key(KEY_ENTER)
	var a := _last()
	t.ok(a.get("type", "") == "area" and a.p.size() == 4, "four clicks and Enter make an area", str(a))
	t.ok(absf(absf(P.size_of(P.line(a))) - 4200.0) < 60.0, "it is as large as it was drawn", str(P.size_of(P.line(a))))
	t.eq(app.sketch.tool, "select", "afterwards the mouse picks things again")
	await _press("Place to be")
	await _drag(_on(1552, -1446), _on(1592, -1416))
	t.ok(_last().type == "place" and absf(absf(P.size_of(P.line(_last()))) - 1200.0) < 40.0, "dragging makes a rectangle", str(_last()))
	await _press("Gate")
	await _move(_on(1576, -1394.2))
	await _shot("a2")
	await _click(_on(1576, -1394.2))
	var g := _last()
	t.ok(g.type == "gate" and _close(P.v(g.p[0]).lerp(P.v(g.p[1]), 0.5), Vector2(1576, -1395)) and absf(P.v(g.p[0]).distance_to(P.v(g.p[1])) - 4.0) < 0.05, "a click near the border puts a gate of 4 m into it", str(g))
	t.ok(P.gates(app.plan)[0].n.dot(Vector2(0, -1)) > 0.99, "the gate knows which side is inside")
	await _press("Gate")
	await _drag(_on(1540.6, -1432), _on(1539.6, -1424))
	g = _last()
	t.ok(g.type == "gate" and absf(P.v(g.p[0]).x - 1540.0) < 0.1 and absf(P.v(g.p[1]).x - 1540.0) < 0.1 and absf(P.v(g.p[0]).distance_to(P.v(g.p[1])) - 8.0) < 0.6, "dragging along the border makes a gate as wide as the drag", str(g))
	g.mode = "both"
	app.commit("Gate")
	for q: Array in [[1578, -1372], [1522, -1440]]:
		await _press("Arrival point")
		await _click(_on(q[0], q[1]))
	t.eq(P.homes(app.plan).size(), 2, "two arrival points")
	await _press("Stage")
	await _button(_on(1572, -1450), true)
	await _move(_on(1572, -1440), 1)
	await _button(_on(1572, -1440), false)
	t.ok(_last().type == "stage" and _close(P.v(_last().p[0]), Vector2(1572, -1450)) and absf(float(_last().a)) < 0.06, "a stage turns its front to where the mouse is dragged", str(_last()))
	await _press("Service")
	await create_timer(0.15).timeout                               # the list moves into view first
	await _press("Drinking water")
	await _click(_on(1602, -1404))
	t.ok(_last().type == "service" and _last().kind == "water", "a service of the kind that was picked", str(_last()))
	await _press("Row of stalls")
	await _drag(_on(1600, -1446), _on(1600, -1428))
	t.ok(_last().type == "stall" and P.stalls(_last()).size() == 1, "a row of stalls", str(_last()))
	await _press("Barrier")
	await _click(_on(1546, -1410))
	await _click(_on(1546, -1400))
	await _click(_on(1556, -1400))
	await _click(_on(1556, -1400), MOUSE_BUTTON_LEFT, true)
	t.ok(_last().type == "fence" and _last().p.size() == 3, "a double-click ends a barrier", str(_last()))
	var many: int = app.plan.items.size()
	await _press("Emergency route")
	await _click(_on(1560, -1380))
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	t.ok(app.plan.items.size() == many and app.sketch.tool == "select", "Esc stops drawing")
	await _press("Measure")
	await _click(_on(1540, -1395))
	await _click(_on(1610, -1395))
	await _key(KEY_ENTER)
	t.ok(app.sketch.measured.size() == 2 and absf(app.sketch.measured[0].distance_to(app.sketch.measured[1]) - 70.0) < 1.0, "measuring", str(app.sketch.measured))
	await _key(KEY_ESCAPE)
	await _shot("a3")


func _change() -> void:
	var P: Script = app.Plan
	var stage: Dictionary = app.plan.items.filter(func(i): return i.type == "stage")[0]
	await _click(_on(1572, -1450))
	t.eq(app.sketch.sel, int(stage.id), "a click picks a thing")
	await _drag(_on(1572, -1450), _on(1575, -1451))
	stage = P.find(app.plan, app.sketch.sel)
	t.ok(_close(P.v(stage.p[0]), Vector2(1575, -1451), 0.8), "dragging moves it", str(stage))
	await _key(KEY_Z, true)
	stage = P.find(app.plan, int(stage.id))
	t.ok(_close(P.v(stage.p[0]), Vector2(1572, -1450), 0.8), "Ctrl+Z puts it back", str(stage))
	await _key(KEY_Y, true)
	stage = P.find(app.plan, int(stage.id))
	t.ok(_close(P.v(stage.p[0]), Vector2(1575, -1451), 0.8), "Ctrl+Y does it again", str(stage))
	await _key(KEY_D, true)
	var many: int = app.plan.items.size()
	t.ok(_last().type == "stage" and _last().id != stage.id, "Ctrl+D copies it")
	await _key(KEY_DELETE)
	t.eq(app.plan.items.size(), many - 1, "Del takes the copy away")
	var area: Dictionary = app.plan.items[0]
	app.sketch.select(int(area.id))                      # a corner: the gate in the border comes along
	await process_frame
	await _drag(_on(1610, -1395), _on(1614, -1391))
	area = app.plan.items[0]
	t.ok(_close(P.v(area.p[2]), Vector2(1614, -1391), 0.8), "a corner of an area can be moved", str(area.p))
	var g: Dictionary = P.gates(app.plan)[0]
	var m: Vector2 = (g.a + g.b) * 0.5
	t.ok(Geometry2D.get_closest_point_to_segment(m, P.v(area.p[2]), P.v(area.p[3])).distance_to(m) < 0.1 and absf(g.w - 4.0) < 0.05, "its gate stays in the border", str(g))
	await _drag(_on(1575, -1455), _on(1575, -1459))      # the dot in the middle of a side
	t.eq(app.plan.items[0].p.size(), 5, "pulling the middle of a side makes a new corner")
	await _key(KEY_Z, true)
	t.eq(app.plan.items[0].p.size(), 4, "and it can be undone")
	await _calm()
	var fence: Array = P.fences(app.plan).filter(func(f): return f.item.type == "area")
	t.ok(fence.size() == 3, "the barrier around it is open at both gates", str(fence.size()))
	t.eq(app.land.cost_at(Vector2(1576, -1394)) > 0.0, true, "one can walk through the gate")
	t.eq(app.land.cost_at(Vector2(1560, P.v(app.plan.items[0].p[3]).lerp(P.v(app.plan.items[0].p[2]), 20.0 / 74.0).y)), 0.0, "and not through the barrier")
	await _click(_on(1595, -1385))                       # empty ground: nothing picked
	t.eq(app.sketch.sel, 0, "a click on empty ground lets go")
	await _shot("b1")


# ------------------------------------------------------------------ looking round, the panels

func _look() -> void:
	var was: Vector2 = app.view.focus
	await _drag(_on(1595, -1385), _on(1595, -1385) + Vector2(80, 40))
	t.ok(app.view.focus.distance_to(was) > 5.0, "dragging the ground moves the map", str(app.view.focus - was))
	var d: float = app.view.dist
	await _button(_on(1575, -1425), true, MOUSE_BUTTON_WHEEL_UP)
	t.ok(app.view.dist < d * 0.9, "the wheel zooms")
	await _drag(_on(1575, -1425), _on(1575, -1425) + Vector2(100, 0), MOUSE_BUTTON_RIGHT)
	t.ok(absf(app.view.yaw) > 0.3, "the right button turns the view", str(app.view.yaw))
	await _key(KEY_T)
	t.ok(app.view.is_top(), "T looks from above")
	await _key(KEY_T)
	app.view.yaw = 0.0
	await _key(KEY_F)
	for i in 40:
		await process_frame
	t.ok(Rect2(Vector2.ZERO, app.ui.root.size).has_point(_on(1540, -1455)) and Rect2(Vector2.ZERO, app.ui.root.size).has_point(_on(1614, -1391)), "F shows the whole plan")
	app.ui.find.grab_focus()
	await _type("ramlila")
	t.ok(app.ui.hits != null and app.ui.hits.has_meta("first"), "the search finds places")
	await _shot("c1")
	await _key(KEY_ENTER)
	t.ok(app.view.focus.distance_to(Vector2(1685, 420)) < 120.0, "and goes there", str(app.view.focus))
	app.view.go(HERE, 170.0, true)
	await _calm()
	for tab: String in ["Things", "Results", "Event"]:
		t.ok(await _press(tab), "the tab %s opens" % tab)
		await process_frame
		await process_frame
		t.ok(app.ui.inspect._body.get_child_count() > 0, "with something in it")
	var states := {}
	for c: Dictionary in app.checks():
		states[c.title] = c.state
	t.ok(states.get("Enough room", states.get("Room for standing people only", states.get("Not enough room", ""))) != "", "the quick check looks at the room", str(states))
	t.ok(states.get("Services not on the plan yet", "") == "todo", "and at the services", str(states))
	await _key(KEY_V)
	for i in 30:
		await process_frame
	t.ok(app.view.walking and app.view.height_above() < 2.5, "V goes down to the street", str(app.view.height_above()))
	await _shot("c2")
	var as_it_was := JSON.stringify(app.plan.items)
	var yaw: float = app.view._look.x
	for q: Vector2 in [Vector2(0.42, 0.62), Vector2(0.55, 0.7), Vector2(0.65, 0.58)]:      # wherever the mouse goes down
		var a := Vector2(root.size) * q
		await _drag(a, a + Vector2(90, 12))
	t.ok(absf(app.view._look.x - yaw) > 0.5, "down there dragging turns the head", str(app.view._look.x - yaw))
	t.ok(JSON.stringify(app.plan.items) == as_it_was, "and moves nothing of the plan")
	await _key(KEY_V)
	app.view.go(HERE, 170.0, true)
	await _calm()


# ------------------------------------------------------------------ running it

func _run_it() -> void:
	var w: Dictionary = app.plan.people
	w.count = 800
	w.from = 17.0
	w.to = 17.4
	w.end = 17.8
	w.within = 4.0
	app.plan.start = 17.0
	app.commit("People")
	t.ok(await _press("Run"), "Run can be pressed")
	var from := Time.get_ticks_msec()
	while app._busy or (app.run != null and not app.run.done):
		await process_frame
		if Time.get_ticks_msec() - from > 200000:             # 10 s alone, a minute and a half when other runs share the graphics card
			break
	t.ok(app.run != null and app.run.done, "the run comes to an end")
	if app.run == null:
		return
	print("     worked out in %d ms, up to %s" % [Time.get_ticks_msec() - from, app.Look.clock(17.0 + app.run.time() / 3600.0)])
	var f: Dictionary = app.facts_of(app.run)
	t.ok(f.came >= 780 and f.turned == 0 and f.left == 0, "everybody comes in and gets home", str(f).left(300))
	t.ok(f.peak > 600, "most of them are there at the same time", str(f.peak))
	t.ok(app.ui.inspect.tab == "results", "the results open by themselves")
	app.seek(f.peak_at)
	app.playing = false
	await _calm()
	await _shot("d1")
	var many: int = app.crowd.drawn().slice(0, 4).reduce(func(a, b): return a + b, 0)
	t.ok(many > 200, "the people are on the screen", str(many))
	t.ok(await _press("Evacuation test"), "an evacuation can be tested")
	from = Time.get_ticks_msec()
	while app.drill != null and not app.drill.done and Time.get_ticks_msec() - from < 60000:
		await process_frame
	f = app.facts_of(app.drill)
	t.ok(f.empty > 20.0 and f.empty < 400.0, "everybody gets out in a few minutes", str(f.empty))
	await _shot("d2")
	t.ok(await _press("Back to the event"), "back to the event")
	t.ok(app.shown == app.run, "it is on the screen again")
	await _show_button("Try 4 other days")
	t.ok(await _press("Try 4 other days") and app.running() and app.shown == app.run, "other days can be tried")
	from = Time.get_ticks_msec()
	while app.others.is_empty() and Time.get_ticks_msec() - from < 60000:
		await process_frame
	await _show_button("Stop")
	t.ok(await _press("Stop", app.ui.inspect) and not app.running() and app.others.size() == 1, "and stopped", "%d days" % app.others.size())
	app.plan.people.count = 900
	app.commit("People")
	t.ok(app.stale, "after a change the results are marked as old")


# ------------------------------------------------------------------ files

func _files() -> void:
	app.ui.plans()
	await process_frame
	t.ok(app.ui.window != null and not DirAccess.dir_exists_absolute(app.base), "looking at my plans makes no folder before something is saved")
	app.ui.close()
	app.plan.title = "Test: evening at the college"
	app.commit("Title")
	await _key(KEY_S, true)
	t.ok(app.path.ends_with("test-evening-at-the-college.json") and FileAccess.file_exists(app.path), "Ctrl+S saves the plan", app.path)
	t.ok(not app.dirty(), "then there is nothing left to save")
	var was: String = app.text()
	var file: String = app.path
	app.fresh()
	t.eq(app.plan.items.size(), 0, "a new plan again")
	app.open(app.Plan.read(file), file)
	t.ok(app.text() == was, "the file gives back the same plan")
	app.open(app.Plan.from_text('{"at": [1575, -1425], "items": [{"type": "home", "p": [[1600, -1450]]}, {"type": "stage", "p": [[1590, -1440]], "w": null}, {"type": "area", "p": [[1, 2]]}]}'))
	await process_frame
	t.ok(app.plan.items.size() == 2 and not app.plan.has("lost") and app.ui.note().contains("could not be read"), "a file with mistakes opens, and it says what was left out", app.ui.note())
	app.ui.plans()
	await _shot("e1")
	var cards: Array = app.ui.window.find_children("*", "Button", true, false).filter(func(b): return b.text == "Open")
	t.eq(cards.size(), 5, "four examples and the plan of my own")
	await _key(KEY_ESCAPE)
	t.ok(app.ui.window == null, "Esc closes the window")
	DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(file.get_base_dir())
	DirAccess.remove_absolute(app.base)
