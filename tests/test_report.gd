extends SceneTree
## windowed: a small event from the plan to the report: the same people twice, what the report's files say, and that they agree with each other.
const Harness := preload("res://tests/harness.gd")
const Earth := preload("res://scripts/plan/earth.gd")
const HERE := Vector2(1575, -1425)
const DAYS := "5 days with the chance numbers 7, 8, 9, 10, 11"
var t: Harness
var app: Node3D


func _init() -> void:
	t = Harness.new(self, 170.0)
	await process_frame
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var App := load("res://scripts/plan/app.gd")
	App.tool = true
	App.base = OS.get_user_data_dir() + "/report-test-%d" % OS.get_process_id()
	app = load("res://scenes/planner.tscn").instantiate()
	root.add_child(app)
	app.open(_plan())
	await _run()
	var one: PackedByteArray = app.run.people.duplicate()
	var first: Dictionary = app.facts_of(app.run)
	t.ok(first.came == 600 and first.left == 0, "600 people come and go", str(first).left(200))
	app.seek(first.peak_at)                                        # the alarm goes at the time that is shown, and the film is playing
	app.evacuate()
	while app.drill == null or not app.drill.done:
		await process_frame
	var out_one: Dictionary = app.facts_of(app.drill)
	var lines: Array = [app.run.log, app.run.film, app.run.alerts, app.drill.log, app.drill.film, app.drill.alerts, app.drill.people]
	await _run()
	t.ok(app.run.people == one, "the same plan gives the same evening again, to the last person")
	t.ok(app.run.log == lines[0] and app.run.film == lines[1] and app.run.alerts == lines[2] and app.facts_of(app.run) == first, "every line, picture and number of it", "%d and %d lines" % [app.run.log.size(), lines[0].size()])
	await _days(first)
	app.seek(first.peak_at)
	var file: String = await load("res://scripts/plan/report.gd").new().make(app)
	t.ok(file != "" and FileAccess.file_exists(file), "the report is written", file)
	t.ok(app.drill.people == lines[6] and app.drill.log == lines[3] and app.drill.film == lines[4] and app.drill.alerts == lines[5] and app.facts_of(app.drill) == out_one, "and the same evacuation, after all the other days", "%d and %d lines" % [app.drill.log.size(), lines[3].size()])
	if file != "":
		_read(file.get_base_dir())
	app._forget()
	app.free()
	_sweep(App.base)
	await create_timer(0.3).timeout
	t.finish()


## a ground of 50 x 40 m on the open field of the inter college, 600 people for a quarter of an hour
func _plan() -> Dictionary:
	var P: Script = app.Plan
	var p: Dictionary = P.blank(HERE, "Test <of> \"signs\" & मेला")
	p.people.merge({"count": 600, "from": 17.0, "to": 17.2, "end": 17.35, "within": 3.0, "early": 0.0}, true)
	p.start = 17.0
	P.add(p, "area", [[1550, -1445], [1600, -1445], [1600, -1405], [1550, -1405]], {"name": "Ground, west"})
	P.add(p, "place", [[1555, -1440], [1595, -1440], [1595, -1420], [1555, -1420]], {"name": "Audience"})
	P.add(p, "gate", [[1570, -1405], [1576, -1405]], {"mode": "both", "name": "South gate"})
	P.add(p, "gate", [[1570, -1445], [1576, -1445]], {"mode": "out", "name": "North gate"})
	P.add(p, "home", [[1573, -1375]], {"name": "Road"})
	P.add(p, "service", [[1590, -1410]], {"kind": "firstaid", "n": 2})
	return p


## the same plan with other chance numbers: they don't touch the run that is shown, can be stopped, and end when the plan changes
func _days(first: Dictionary) -> void:
	var one: PackedByteArray = app.run.people
	var film: int = app.run.film.size()
	app.more()
	while app.others.size() < 1:
		await process_frame
	t.ok(app.running() and app.shown == app.run, "other days are worked out while this one can be looked at")
	app.stop()
	t.ok(not app.running() and app.trial == null and app.others.size() == 1, "and can be stopped")
	app.plan.title = "Another title"
	app.commit("Title")
	app.plan.people.count = 601
	app.commit("People")
	app.more()
	t.ok(not app.running(), "not for a plan that has changed since the run")
	app.undo()
	app.undo()
	app.seek(first.peak_at)
	app.evacuate()
	while app.running():
		await process_frame
	app.more()
	while app.running():
		await process_frame
	var o: Array = app.others
	t.ok(o.size() == app.MORE and o.map(func(q): return q.seed) == [8, 9, 10, 11] and o.all(func(q): return q.at == app.drill.alarm_at and q.out > 0.0 and q.peak > 500), "four of them, each with its evacuation", str(o))
	t.ok(o.any(func(q): return q.worst != first.worst) and app.run.people == one and app.run.film.size() == film, "they differ, and this run is as it was")
	var s: Dictionary = app.Results.swing(app.run.plan, first, app.facts_of(app.drill), o)
	t.ok(s.rows.size() == 4 and s.rows.all(func(r): return r.size() == 4) and s.text.contains(DAYS), "a table of what swings how far (nobody waits here, so there is no line for that)", str(s))
	var bad: Array = o.map(func(q): return q.merged({"worst": 6.2, "out": -1.0}, true))
	s = app.Results.swing(app.run.plan, first.merged({"worst": 3.0}, true), app.facts_of(app.drill), bad)
	t.ok(s.finds.size() == 2 and s.finds.all(func(q): return q.state == "bad") and s.rows[2][3] == "not all", "a lucky day is called one", str(s))
	app._show(app.run)                                             # the report makes its own evacuation
	app.drill.free_all()
	app.drill = null


func _run() -> void:
	app.start()
	while app.running() or app.run == null:
		await process_frame


func _table(path: String) -> Array:
	var f := FileAccess.open(path, FileAccess.READ)
	var out := []
	while f != null and not f.eof_reached():
		var l := f.get_csv_line()
		if l.size() > 1:
			out.append(l)
	return out


func _read(dir: String) -> void:
	var f: Dictionary = app.facts_of(app.run)
	var names := Array(DirAccess.get_files_at(dir))
	t.ok(["report.html", "minutes.csv", "evacuation.csv", "positions.csv", "plan.json", "plan.kml"].all(func(n): return n in names), "all its files are there", str(names))
	var html := FileAccess.get_file_as_string(dir + "/report.html")
	t.ok(not html.contains("{{") and html.contains("Test &lt;of&gt; &quot;signs&quot; &amp; मेला") and not html.contains("Test <of>"), "a title with special signs is written safely")
	var missing := []
	var e := RegEx.create_from_string("(?:src|href)=\"([^\"#:]+)\"")
	for m: RegExMatch in e.search_all(html):
		if not FileAccess.file_exists(dir.path_join(m.get_string(1).uri_decode())):
			missing.append(m.get_string(1))
	t.ok(missing.is_empty() and names.filter(func(n): return n.ends_with(".jpg")).size() >= 4, "every picture and file it names is there", str(missing))
	var words := RegEx.create_from_string("base64,[^\"]+").sub(html.get_slice("<body", 1).get_slice("<script", 0), "", true)      # without the pictures
	var odd := RegEx.create_from_string("(?i)[^a-z](nan|-?inf|null|undefined)[^a-z]").search(words)
	t.ok(odd == null, "no broken numbers in it", words.substr(words.find(odd.get_string()) - 60, 140) if odd != null else "")
	var x := XMLParser.new()
	t.eq(x.open(dir + "/plan.kml"), OK, "the plan for phones can be read")
	var marks := 0
	while x.read() == OK:
		if x.get_node_type() == XMLParser.NODE_ELEMENT and x.get_node_name() == "Placemark":
			marks += 1
	t.eq(marks, app.plan.items.size(), "with every thing of the plan")
	var pos := _table(dir + "/positions.csv")
	var at: Vector2 = Earth.from_position(float(pos[1][4]), float(pos[1][5]))
	t.ok(pos[1][1] == "Ground, west" and at.distance_to(Vector2(1550, -1445)) < 0.2, "positions for the tape measure, to the decimetre", "%s %s" % [pos[1], at])
	t.eq(app.Plan.text(app.Plan.read(dir + "/plan.json")), app.Plan.text(app.Plan.tidy(app.plan.duplicate(true))), "the plan itself lies beside it")
	var rows := _table(dir + "/minutes.csv")
	var wide := rows.filter(func(r): return r.size() != rows[0].size())
	t.ok(wide.is_empty() and rows.size() > 20, "a table with a row for every minute", "%d rows" % rows.size())
	var top := 0
	var most := 0.0
	for r: PackedStringArray in rows.slice(1):
		top = maxi(top, int(r[1]))
		most = maxf(most, float(r[3]))
	t.ok(top <= f.peak and top > f.peak * 0.97 and absf(most - f.worst) < 0.06, "it says the same as the results: %d people at most, %.1f per m2" % [f.peak, f.worst], "%d, %.2f" % [top, most])
	t.ok(html.contains(app.Look.num(f.peak)) and html.contains(DAYS), "and so does the page, with how far the numbers swing")
	var gone := _table(dir + "/evacuation.csv")
	t.ok(gone.size() > 3 and int(gone[-1][1]) == 0, "the table of the evacuation ends with an empty ground", str(gone[-1]) if gone.size() > 0 else "")


func _sweep(dir: String) -> void:
	for d in DirAccess.get_directories_at(dir):
		_sweep(dir.path_join(d))
	for n in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(n))
	DirAccess.remove_absolute(dir)
