extends RefCounted
## The report of a run: a folder with one page to read, print or send (pictures, charts, tables, the checklist of the national guide as far
## as a plan can answer it), the numbers minute by minute and the plan's positions for spreadsheets and phone maps.
## The page itself, its look and its charts are data/report/page.html; everything here only fills it.

const Plan := preload("res://scripts/plan/plan.gd")
const Look := preload("res://scripts/plan/look.gd")
const Results := preload("res://scripts/plan/results.gd")
const Engine_ := preload("res://scripts/plan/engine.gd")
const Earth := preload("res://scripts/plan/earth.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const PAGE := "res://data/report/page.html"
const WIDE := 1800                             ## most pixels across a picture
## the points of the NDMA guide's event application (its numbers, our words); the last word names what this plan can say about it
const LIST := [["The event and its place", [
		["1.1", "Where it takes place", "place"], ["1.2", "Short history of the event and the ground", ""], ["1.3", "Day, beginning and end", "time"], ["1.4", "How many people are expected", "people"],
		["1.5", "How people are admitted", "entry"], ["1.6", "Programme: what happens when and where", ""], ["1.7", "Who is in charge: event controller, safety officer, officer for health and sanitation", ""],
		["1.8", "Control room: where, who sits there, how it is reached", "control"], ["1.9", "Special arrangements, people who need help", ""], ["1.10", "Large equipment and temporary structures", "structures"], ["1.11", "Names and telephone numbers of the organiser and the owner of the ground", ""]]],
	["The site plan", [
		["2.1", "Railway stations, bus stands, taxis", "hubs"], ["2.2", "Places to stay", ""], ["2.3", "Information points", "info"], ["2.5", "Meeting points", "assembly"], ["2.6", "Ways in and out", "gates"], ["2.7", "Room for queues, routes people take", "queues"],
		["2.8", "Watch towers", "tower"], ["2.9", "Cameras", ""], ["2.10", "Where police stand, and their radio links", ""], ["2.11", "Police posts and stations", "police"], ["2.12", "Where lost things and missing persons are reported", "info"], ["2.13", "Car parks", "parking"],
		["2.14", "Health facilities", "hospital"], ["2.15", "Shops", "shop"], ["2.16", "Food", "food"], ["2.17", "Dangerous spots", "danger"], ["2.18", "Emergency exits", "exits"], ["2.19", "Assembly points", "assembly"], ["2.20", "First aid", "firstaid"], ["2.21", "Fire engines and ambulances", "emergency"]]],
	["Risks and safety", [
		["3", "Written assessment of the risks", ""], ["4.3", "Signs and loudspeakers", ""], ["4.4", "Barriers: where, which kind, what for", "barriers"], ["4.5", "How many police, home guards and volunteers, and what each of them does", ""], ["4.8", "Ways in and out, emergency routes", "route"],
		["4.9", "Fire: how many people the ground holds, ways out, extinguishers", "capacity"], ["4.10", "Who certifies the stage, tents and other structures", ""], ["4.11", "Electrical installation", ""], ["4.14", "First aid and ambulances: how many, where", "firstaid"], ["4.15", "Deliveries and vehicles on the ground", ""],
		["4.16", "Emergency power and light", "power"], ["4.17", "Permit for fireworks", ""], ["4.18", "Food stalls that use gas cylinders", "gas"], ["4.19", "Fire and electricity inspections, drills", ""], ["4.20", "How staff and public are informed, before and in an emergency", ""], ["4.22", "Screening of people and bags", "entry"], ["4.23", "Unattended things, places where something can be hidden", ""]]],
	["Services and health", [
		["5.7", "Access for ambulances and fire engines", "route"], ["5.10", "Traffic: closed streets, diversions", "streets"], ["6.1", "Approved food sellers", ""], ["6.2", "Drinking water", "water"], ["6.3", "Toilets", "toilet"], ["6.4", "Waste: bins and who empties them", ""], ["6.8", "Hospitals: telephone numbers, beds, how they are reached", "hospital"]]],
	["If something happens", [
		["7", "Evacuation of the ground", "evacuation"], ["7", "What to do in a fire, after a threat, in an accident; how the event is stopped", ""], ["7", "Telephone list for emergencies", ""], ["7", "Maps of routes, exits, assembly points, water and toilets", "maps"], ["8.1", "Everybody has been told what to do, and has seen the ground", ""]]]]

var app: Node3D
var plan := {}
var run: RefCounted
var drill: RefCounted
var f := {}                                    ## the numbers of the run
var g := {}                                    ## and of the evacuation test
var _was := {}
var _out := PackedStringArray()
var _layer: CanvasLayer
var _say: Label


## Makes the report of the app's run; returns the path of the page ("" = nothing was made).
func make(app_: Node3D) -> String:
	app = app_
	if app.stale:
		app.ui.say("The plan was changed after this run. Run it again, then make the report.", 8.0)
		return ""
	if app._more > 0:
		app.ui.say("The other days are still being worked out. Make the report when they are finished, or stop them.", 8.0)
		return ""
	run = app.run
	plan = run.plan
	f = app.facts_of(run)
	if f.is_empty():
		return ""
	app.ui.say("Making the report …", 90.0)
	if app.drill == null and not Plan.areas(plan).is_empty() and not run.marks.is_empty():      # the test belongs into every report
		app.time = f.peak_at
		app.evacuate()
	app.playing = false
	while app.drill != null and not app.drill.done:
		await app.get_tree().process_frame
	if app.run != run:                                       # another plan was opened meanwhile
		return ""
	drill = app.drill
	if drill != null:
		g = app.facts_of(drill)
	var dir: String = app.folder("reports").path_join("%s %s" % [Plan.file_name(plan.title), Time.get_datetime_string_from_system(false, true).left(16).replace(":", "-")])
	var k := 2
	while DirAccess.dir_exists_absolute(dir):
		dir = "%s (%d)" % [dir.trim_suffix(" (%d)" % (k - 1)), k]
		k += 1
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		app.ui.say("Could not write into %s" % dir, 8.0)
		return ""
	_veil()
	var pics := await _pictures()
	_note("Writing …")
	await app.get_tree().process_frame
	await app.get_tree().process_frame
	for q: String in pics:
		_write(dir.path_join(q + ".jpg"), pics[q].jpg)
	_body(pics)
	var page := FileAccess.get_file_as_string(PAGE).replace("{{title}}", esc(plan.title)).replace("{{body}}", "\n".join(_out))
	_write(dir.path_join("report.html"), page.to_utf8_buffer())
	_write(dir.path_join("minutes.csv"), ("\ufeff" + _csv(run, 60)).to_utf8_buffer())
	if drill != null:
		_write(dir.path_join("evacuation.csv"), ("\ufeff" + _csv(drill, 10)).to_utf8_buffer())
	_write(dir.path_join("positions.csv"), ("\ufeff" + _positions_csv()).to_utf8_buffer())
	_write(dir.path_join("plan.kml"), _kml().to_utf8_buffer())
	Plan.save(plan, dir.path_join("plan.json"))
	_layer.queue_free()
	app.ui.say("Report saved in %s" % dir, 8.0)
	return dir.path_join("report.html")


## While the pictures are taken a sheet covers the window; it is lifted for the moment of each picture.
func _veil() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 30
	var sheet := ColorRect.new()
	sheet.color = Look.SOFT
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mid := CenterContainer.new()
	mid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_say = Look.label("", 14, Look.DIM)
	_say.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(Look.col([Look.label("Making the report", 24, Look.INK, true), _say], 6))
	sheet.add_child(mid)
	_layer.add_child(sheet)
	app.add_child(_layer)


func _note(t: String) -> void:
	_say.text = t


static func _write(path: String, b: PackedByteArray) -> void:
	var o := FileAccess.open(path, FileAccess.WRITE)
	if o != null:
		o.store_buffer(b)


static func esc(t: String) -> String:
	return t.xml_escape(true)


func _clock(s: float) -> String:
	return Look.clock(float(plan.start) + s / 3600.0)


# ------------------------------------------------------------------ pictures

func _pictures() -> Dictionary:
	var view: Node3D = app.view
	_was = {"shown": app.shown, "time": app.time, "heat": app.heat, "mode": app.mode, "focus": view.focus, "dist": view.dist, "yaw": view.yaw, "pitch": view.pitch, "walking": view.walking, "eye": view._eye, "look": view._look,
		"names": app.names.on, "sel": app.sketch.sel, "real": app.real_light, "tint": app.crowd.tint, "off": view.hands_off}
	app.photo = true
	view.hands_off = true
	app.ui.visible = false
	app.real_light = false
	app.sketch.sel = 0
	app.sketch.bare = true
	var ground := Rect2()                                    # the event itself, without the way there
	for i: Dictionary in plan.items:
		if i.type in ["area", "place", "gate", "stage", "stall", "tent"]:
			for p in i.p:
				ground = Rect2(Plan.v(p), Vector2.ZERO) if ground.size == Vector2.ZERO and ground.position == Vector2.ZERO else ground.expand(Plan.v(p))
	var all := Plan.bounds(plan)
	if ground.size == Vector2.ZERO:
		ground = all
	var out := {}
	app.set_heat(0)
	app.set_mode(9)
	app._show(run)
	_note("Picture of the plan")
	var near := _frame(ground.grow(maxf(ground.size.x, ground.size.y) * 0.08 + 6.0))
	out.plan = await _top(near)
	if Plan.homes(plan).any(func(h): return not near.grow(-4.0).has_point(h.at)):
		out.around = await _top(all.grow(24.0))
	_note("Picture of the crowd at %s" % _clock(f.peak_at))
	app.sketch.quiet = true
	app.names.on = false
	app.set_mode(0)
	app.time = f.peak_at
	app.crowd.tint = 0.0
	out.scene = await _scene()
	app.crowd.tint = 1.0
	app.crowd.refresh()
	app.sketch.quiet = false
	app.names.on = true
	app.set_mode(9)
	app.set_heat(2)
	_note("Picture of the highest crowding")
	var pins := []
	var spots := ground
	for a: Dictionary in f.tight.slice(0, 12):
		pins.append(a.at)
		spots = spots.expand(a.at)
	out.fullest = await _top(spots.grow(22.0), pins)
	app.set_heat(4)
	out.ways = await _top(ground.grow(40.0))
	if drill != null:
		_note("Picture of the evacuation test")
		app._show(drill)
		app.set_heat(2)
		out.evacuation = await _top(ground.grow(22.0))
	_back()
	return out


func _back() -> void:
	var view: Node3D = app.view
	app.sketch.bare = false
	app.sketch.quiet = false
	app.sketch.big = 1.0
	app.names.big = 1.0
	app.sketch.within = Rect2()
	app.names.within = Rect2()
	app.sketch.sel = _was.sel
	app.names.on = _was.names
	app.real_light = _was.real
	app._show(_was.shown if _was.shown == run or _was.shown == drill else run)
	app.time = _was.time
	app.set_heat(_was.heat)
	app.set_mode(_was.mode)
	app.crowd.tint = _was.tint
	app.crowd.refresh()
	view.yaw = _was.yaw
	view.pitch = _was.pitch
	view.go(_was.focus, _was.dist, true)
	if _was.walking:
		view.walk(true)
		view._eye = _was.eye
		view._look = _was.look
	app.ui.visible = true
	app.photo = false
	view.hands_off = _was.off
	app.sketch.refresh()


## until the town in view is there and everything has been painted
func _calm() -> void:
	var t := Time.get_ticks_msec()
	var tree: SceneTree = app.get_tree()
	for i in 900:
		await tree.process_frame
		if i > 8 and (Time.get_ticks_msec() - t > 9000 or (app.world.ready_near and app.world.busy.is_empty() and not app._painting)):
			break
	_layer.visible = false
	for i in 3:
		await tree.process_frame
	await RenderingServer.frame_post_draw


func _shoot() -> Image:
	await _calm()
	var im: Image = app.get_viewport().get_texture().get_image()
	_layer.visible = true
	return im


## a rectangle around this one in a shape that suits the page
static func _frame(r: Rect2) -> Rect2:
	var w := maxf(maxf(r.size.x, r.size.y * 1.3), 40.0)
	var h := maxf(r.size.y, w / 2.0)
	return Rect2(r.get_center() - Vector2(w, h) * 0.5, Vector2(w, h))


## a piece of the ground straight from above. pins = points to number; {jpg, w, h, metres (how wide), pins: [percent across, percent down]}
func _top(r: Rect2, pins := []) -> Dictionary:
	var view: Node3D = app.view
	var win: Vector2 = app.get_viewport().get_visible_rect().size
	r = _frame(r)
	var w := r.size.x
	var h := r.size.y
	view.walking = false
	view.yaw = 0.0
	view.pitch = PI * 0.5
	view.go(r.get_center(), maxf(h / win.y, w / win.x) * win.y / (2.0 * tan(deg_to_rad(view.cam.fov * 0.5))) * 1.03, true)
	var big := clampf(w * view.scale_here() / 900.0, 1.0, 2.5)      # the page is about 900 wide
	app.sketch.big = big
	app.names.big = big
	var part := Rect2(view.to_screen(r.position), view.to_screen(r.end) - view.to_screen(r.position)).intersection(Rect2(Vector2.ZERO, win))      # what will be cut out
	app.sketch.within = part
	app.names.within = part
	app.sketch.refresh()
	app.names.queue_redraw()
	var im := await _shoot()
	var k := im.get_width() / win.x
	var a: Vector2 = view.to_screen(r.position) * k
	var b: Vector2 = view.to_screen(r.end) * k
	var cut := Rect2i(a.round(), (b - a).round()).intersection(Rect2i(Vector2i.ZERO, im.get_size()))
	var out := _jpg(im.get_region(cut))
	out.metres = w * cut.size.x / maxf(b.x - a.x, 1.0)
	out.pins = pins.map(func(p: Vector2) -> Vector2: return (view.to_screen(p) * k - Vector2(cut.position)) / Vector2(cut.size) * 100.0)
	return out


## the people at the fullest moment, from behind the audience
func _scene() -> Dictionary:
	var view: Node3D = app.view
	var at: Vector2 = Plan.v(plan.at)
	var way := Vector2(0.35, -1.0).normalized()
	var wide := 50.0
	var best := -1
	var places := Plan.places(plan)
	for k in f.places.size():
		if places[k].item.type == "place" and (best < 0 or f.places[k].most > f.places[best].most):
			best = k
	if best >= 0:
		var zone: PackedVector2Array = places[best].zone[0]
		at = Plan.centre(zone)
		if places[best].at.distance_to(at) > 4.0:
			way = (places[best].at - at).normalized()
		var r := Rect2(at, Vector2.ZERO)
		for p in zone:
			r = r.expand(p)
		wide = clampf(r.size.length(), 30.0, 130.0)
	# a roof between the camera and the crowd hides everything: of 16 directions the one with the least town in front, best from behind the audience
	var least := 9.0
	var look := way
	for k in 16:
		var w := way.rotated(k * TAU / 16.0)
		var s := w.orthogonal()
		var a := at - w * wide * 0.2
		var b := at - w * (wide * 0.35 + 45.0)
		var bad: float = app.land.in_town(PackedVector2Array([a + s * wide * 0.4, a - s * wide * 0.4, b - s * wide * 0.2, b + s * wide * 0.2])) + 0.22 * (1.0 - w.dot(way))
		if bad < least - 0.005:
			least = bad
			look = w
	view.yaw = atan2(-look.x, -look.y)
	view.pitch = 0.5
	view.go(at + look * wide * 0.10, wide * 0.95, true)
	var im := await _shoot()
	var h := mini(im.get_height(), roundi(im.get_width() / 2.1))
	return _jpg(im.get_region(Rect2i(0, (im.get_height() - h) * 3 / 5, im.get_width(), h)))


static func _jpg(im: Image) -> Dictionary:
	if im.get_width() > WIDE:
		im.resize(WIDE, maxi(im.get_height() * WIDE / im.get_width(), 1), Image.INTERPOLATE_LANCZOS)
	return {"jpg": im.save_jpg_to_buffer(0.86), "w": im.get_width(), "h": im.get_height()}


# ------------------------------------------------------------------ pieces of the page

func _add(t: String) -> void:
	_out.append(t)


func _p(t: String, more := "") -> void:
	_add("<p%s>%s</p>" % [" class=\"%s\"" % more if more != "" else "", esc(t)])


func _head(t: String, level := 2, more := "") -> void:
	_add("<h%d%s>%s</h%d>" % [level, " class=\"%s\"" % more if more != "" else "", esc(t), level])


## rows of texts; numbers = which columns are numbers; low = row to stress, -1 none
func _table(head: Array, rows: Array, numbers := [], low := -1) -> void:
	var t := "<div class=\"scroll%s\"><table><thead><tr>" % (" keep" if rows.size() < 13 else "")
	for k in head.size():
		t += "<th%s>%s</th>" % [" class=\"n\"" if k in numbers else "", esc(head[k])]
	t += "</tr></thead><tbody>"
	for r in rows.size():
		t += "<tr class=\"low\">" if r == low else "<tr>"
		for k in rows[r].size():
			var c: String = str(rows[r][k])
			t += "<td%s>%s</td>" % [" class=\"n\"" if k in numbers else "", c.trim_prefix("html:") if c.begins_with("html:") else esc(c)]
		t += "</tr>"
	_add(t + "</tbody></table></div>")


static func _sign(state: String) -> String:
	var say: String = {"good": "in order", "warn": "look at this", "bad": "serious"}.get(state, "open")
	var s := "<svg viewBox=\"0 0 20 20\" role=\"img\" aria-label=\"%s\">" % say
	match state:
		"good": s += "<circle cx=\"10\" cy=\"10\" r=\"9\" fill=\"#0aac23\"/><path d=\"M5.6 10.3l3 3 5.8-6.4\" fill=\"none\" stroke=\"#fff\" stroke-width=\"2.2\"/>"
		"warn": s += "<path d=\"M10 1.6L19.2 18H.8z\" fill=\"#fbb315\"/><path d=\"M10 7v5.4\" stroke=\"#191919\" stroke-width=\"2\"/><circle cx=\"10\" cy=\"15.2\" r=\"1.2\" fill=\"#191919\"/>"
		"bad": s += "<circle cx=\"10\" cy=\"10\" r=\"9\" fill=\"#dc3c3d\"/><path d=\"M10 4.6v6.8\" stroke=\"#fff\" stroke-width=\"2.4\"/><circle cx=\"10\" cy=\"14.8\" r=\"1.4\" fill=\"#fff\"/>"
		_: s += "<circle cx=\"10\" cy=\"10\" r=\"7.5\" fill=\"none\" stroke=\"#767b84\" stroke-width=\"1.6\"/><circle cx=\"10\" cy=\"10\" r=\"1.8\" fill=\"#767b84\"/>"
	return s + "</svg>"


func _finds(l: Array) -> void:
	var t := "<ul class=\"finds\">"
	for q: Dictionary in l:
		var from := ""
		if q.get("src", "") != "" and Results.SOURCES.has(q.src):
			from = " <a href=\"#src-%s\" class=\"say\">source</a>" % q.src
		t += "<li>%s<div><b>%s</b><br><span>%s</span>%s</div></li>" % [_sign(q.state), esc(q.title), esc(q.text), from]
	_add(t + "</ul>")


func _picture(pic: Dictionary, name_: String, caption: String, alt: String, inside := "") -> void:
	var over := ""
	if pic.has("metres"):
		var best := 5.0
		for m: float in [10, 20, 25, 50, 100, 200, 250, 500]:
			if m < pic.metres * 0.2:
				best = m
		over = "<svg class=\"north\" viewBox=\"0 0 30 30\"><circle cx=\"15\" cy=\"15\" r=\"15\" fill=\"#fff\" fill-opacity=\".9\"/><path d=\"M15 3l5 12H10z\" fill=\"#dc3c3d\"/><path d=\"M15 27l5-12H10z\" fill=\"#9aa3af\"/><text x=\"15\" y=\"14\" font-size=\"8\" text-anchor=\"middle\" fill=\"#fff\" font-weight=\"700\">N</text></svg>"
		over += "<div class=\"rule\" style=\"width:calc(%.2f%% + 14px)\">%d m<i></i></div>" % [best / pic.metres * 100.0, roundi(best)]
		for k in range(pic.pins.size() - 1, -1, -1):          # the first ones on top
			over += "<div class=\"pin\" style=\"left:%.2f%%;top:%.2f%%\">%d</div>" % [pic.pins[k].x, pic.pins[k].y, k + 1]
	_add("<figure class=\"" + name_ + "\"><div class=\"map\"><img alt=\"%s\" width=\"%d\" height=\"%d\" src=\"data:image/jpeg;base64,%s\">%s</div>%s<figcaption>%s</figcaption></figure>" % [esc(alt), pic.w, pic.h, Marshalls.raw_to_base64(pic.jpg), over, inside, esc(caption)])


static func _bands() -> String:
	var t := "<div class=\"key\"><span>People per square metre:</span>"
	for k in 6:
		t += "<span><i style=\"background:#%s\"></i>%s</span>" % [Look.BANDS[k].to_html(false), "up to %d" % (k + 1) if k < 5 else "more than 5"]
	return t + "</div>"


## series: [{name, c (colour 1..8), v (numbers)}]; from and step in minutes; lines: [[value, text]]; moments: [[minute, text]]; every = one row of the table for so many values
func _chart(title: String, under: String, spec: Dictionary, unit: String, every: int) -> void:
	_add("<div class=\"keep\">")                            # not torn apart by the end of a printed page
	_head(title, 3)
	if under != "":
		_p(under, "small")
	if spec.series.size() > 1:
		var t := "<div class=\"key\">"
		for s: Dictionary in spec.series:
			t += "<span><i class=\"line\" style=\"border-color:var(--s%d)\"></i>%s</span>" % [s.c, esc(s.name)]
		_add(t + "</div>")
	spec.title = "%s, %s" % [title, unit]
	_add("<div class=\"chart\"><script type=\"application/json\">%s</script><div class=\"tip\"></div></div>" % JSON.stringify(spec, "", false).replace("</", "<\\/"))
	var rows := []
	var n: int = spec.series[0].v.size()
	for k in range(0, n, every):
		var m: float = spec.from + k * spec.step
		var row := [Look.clock(m / 60.0) if spec.clock else Results.minutes(m * 60.0)]
		for s: Dictionary in spec.series:
			row.append(Look.num(s.v[k]) if spec.digits == 0 else "%.1f" % s.v[k])
		rows.append(row)
	_add("<details><summary>The same as a table</summary>")
	_table([("Time" if spec.clock else "After the alarm")] + spec.series.map(func(s): return "%s (%s)" % [s.name, unit]), rows, range(1, spec.series.size() + 1))
	if spec.get("lines", []).size() > 0:
		_p("Marked in the chart: %s." % ", ".join(spec.lines.map(func(l): return l[1])), "small")
	_add("</details></div>")


## one value per step seconds of a list with one value every ten seconds; top = the highest of each step, else the last
static func _thin(l, step: int, top := false, full := false) -> Array:
	var out := [l[0] if full and l.size() > 0 else 0]      # full: people are there from the start
	var by := maxi(step / 10, 1)
	for k in range(by - 1, l.size(), by):
		var v = l[k]
		if top:
			for j in by:
				v = maxf(v, l[k - j])
		out.append(snappedf(v, 0.01) if v is float else v)
	return out


## people a minute through some gates: s = 0 in, 1 out; the mean of three minutes
func _flow(r: RefCounted, step: int, s: int) -> Array:
	var sum := PackedInt32Array([0])
	var many := Plan.gates(r.plan).size()
	for l: PackedInt32Array in r.log:
		var n := 0
		for k in many:
			n += l[Engine_.C_GATES + k * 2 + s]
		sum.append(n)
	var out := []
	for k in range(0, sum.size(), step / 10):
		var a := maxi(k - 9, 0)
		var b := mini(k + 9, sum.size() - 1)
		out.append(roundi((sum[b] - sum[a]) / maxf((b - a) / 6.0, 0.1)))
	return out


# ------------------------------------------------------------------ the page

func _body(pics: Dictionary) -> void:
	_out.clear()
	var w: Dictionary = plan.people
	var at := Plan.v(plan.at)
	var now := Time.get_datetime_dict_from_system()
	var found := Results.findings(run, f, app.world)
	if not app.others.is_empty():
		found += Results.swing(plan, f, g, app.others).finds
	var found2: Array = Results.findings(drill, g, app.world) if drill != null else []
	_add("<button class=\"print\" type=\"button\">Print or save as PDF</button>")
	_add("<div class=\"over\">Crowd plan report, made with Haldwani Crowd Planner on %d %s %d, %02d:%02d</div>" % [now.day, ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"][now.month - 1], now.year, now.hour, now.minute])
	_head(plan.title, 1)
	_add("<p class=\"over\">%s, Haldwani, Uttarakhand. Middle of the plan: <a href=\"%s\">%s</a>. Day: %s. %s.</p>" % [esc(_where(at)), _link(at), Earth.text(at), esc(plan.date if String(plan.date).strip_edges() != "" else "not set yet"), esc(_times())])
	if String(plan.note).strip_edges() != "":
		_p(plan.note)
	# in short
	var bad := (found + found2).filter(func(q): return q.state == "bad").size()
	var warn := (found + found2).filter(func(q): return q.state == "warn").size()
	_head("In short")
	if bad > 0:
		_p("%s to be solved before the event%s." % [_many(bad, "serious point") + (" has" if bad == 1 else " have"), "; %s to look at" % ("one more is" if warn == 1 else "%s are" % _many(warn, "more point").to_lower()) if warn > 0 else ""], "lead")
	elif warn > 0:
		_p("No serious problem in this run, but %s to look at." % ("one point" if warn == 1 else "%d points" % warn), "lead")
	else:
		_p("This run shows no problem. That is not a permit: section 7 says what a calculation like this can't know.", "lead")
	_tiles()
	var list := found.duplicate()
	for q: Dictionary in found2:
		if q.state != "todo":
			list.append(q.merged({"title": "After an alarm: %s" % (q.title.left(1).to_lower() + q.title.substr(1))}, true))
	_finds(Results.sorted(list))
	_picture(pics.scene, "scene", "The fullest moment, %s: %s people on the ground. Every figure is one person of the calculation, where they stood at that time." % [_clock(f.peak_at), Look.num(f.peak)], "The event ground with the crowd at the fullest moment")
	_section_plan(pics)
	_section_day(pics)
	_section_swing()
	_section_out(pics, found2)
	_section_needs()
	_section_list()
	_section_things()
	_section_how()
	_section_from()


static func _many(n: int, what: String) -> String:
	return "%s %s%s" % [["No", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"][n] if n < 10 else str(n), what, "" if n == 1 else "s"]


static func _link(p: Vector2) -> String:
	var q := Earth.position(p)
	return "https://www.openstreetmap.org/?mlat=%.5f&amp;mlon=%.5f#map=19/%.5f/%.5f" % [q[0], q[1], q[0], q[1]]


func _where(p: Vector2) -> String:
	var q: Array = Streets.where(app.world, p.x, p.y)
	return ", ".join([q[1], q[0]].filter(func(t): return t != ""))


func _times() -> String:
	var w: Dictionary = plan.people
	if float(w.inside) >= 0.999:
		return "Everybody is there from %s on%s" % [Look.clock(plan.start), ", the event ends at %s" % Look.clock(w.end) if w.leave == "end" else ""]
	if w.leave == "end":
		return "People come from %s to %s, the event ends at %s" % [Look.clock(w.from), Look.clock(w.to), Look.clock(w.end)]
	return "People come from %s to %s and stay %d to %d minutes" % [Look.clock(w.from), Look.clock(w.to), int(w.stay[0]), int(w.stay[1])]


func _tiles() -> void:
	var l := [["People in this plan", Look.num(plan.people.count), "as you set it"], ["Most at the same time", Look.num(f.peak), "at %s" % _clock(f.peak_at)]]
	if f.gates.any(func(q): return q["in"] > 0):
		l.append(["Wait at the ways in", Results.minutes(f.wait95), "nineteen of twenty people wait less"])
	l.append(["Fullest spot", "%.1f per m²" % f.worst, "%s, at %s" % [f.spot, _clock(f.worst_at)]])
	if plan.people.leave == "end" and f.empty >= 0.0:
		l.append(["Ground empty", Results.minutes(f.empty), "after the end"])
	if drill != null:
		l.append(["Everybody out", Results.minutes(g.empty) if g.empty >= 0.0 else "not all", "after an alarm at %s" % _clock(drill.alarm_at)])
	var c := Results.capacity(plan, run.reach)
	if not c.is_empty():
		l.append(["The ground can take", Look.num(c.n), "the %s set the limit" % String(c.by).to_lower() if c.by != "Room" else "the room sets the limit"])
	var t := "<div class=\"tiles\">"
	for q: Array in l:
		t += "<div class=\"tile\"><div class=\"k\">%s</div><div class=\"v\">%s</div><div class=\"u\">%s</div></div>" % [esc(q[0]), esc(q[1]), esc(q[2])]
	_add(t + "</div>")


func _section_plan(pics: Dictionary) -> void:
	_head("1  The plan")
	var key := "<div class=\"key\">"
	var had := {}
	for i: Dictionary in plan.items:
		if i.type == "service" and not had.has(i.kind):
			had[i.kind] = true
			var s: Dictionary = Plan.SERVICES[i.kind]
			key += "<span><b class=\"dot\" style=\"background:#%s\">%s</b>%s</span>" % [Color(s.c).darkened(0.12).to_html(false), esc(s.mark), esc(s.name)]
	_picture(pics.plan, "plan", "The plan on the real map. Arrows at the gates show which way people may walk.", "Map of the plan from above", key + "</div>")
	var there := float(plan.people.inside) >= 1.0              # everybody is on the ground from the start
	if pics.has("around"):
		_picture(pics.around, "around", "Where people %s." % ("go" if there else "come from and go back to"), "Map of the plan with the ways there")
	var hs := Plan.homes(plan)
	var all := 0.0
	for h: Dictionary in hs:
		all += h.share
	_p("%s. They %s: %s." % [_times(), "go to" if there else "come from", "; ".join(hs.map(func(h): return "%s (%d %%)" % [h.name, roundi(100.0 * h.share / maxf(all, 0.001))]))])
	_head("Ways in and out", 3)
	var rows := []
	for q: Dictionary in Plan.gates(plan):
		rows.append([q.name, {"in": "in", "out": "out", "both": "in and out", "alarm": "only in an emergency"}[q.item.mode], "%.1f m" % q.w, str(q.lanes) if q.service > 0.0 else "–", Plan.CHECK_NAMES[q.item.get("check", "none")].get_slice(" (", 0) if q.flags & 1 else "–", Look.num(Plan.most(q)) if q.flags & 1 else "–", Look.num(q.w * Results.FLOW) if q.flags & 4 else "–"])
	if rows.is_empty():
		_p("The ground is open on all sides: no gates are drawn.")
	else:
		_table(["Gate", "Used for", "Width", "Lanes", "Check", "In a minute, at most", "Out a minute, at most"], rows, [2, 3, 5, 6])
	var c := Results.capacity(plan, run.reach)
	if not c.is_empty():
		_head("How many people the ground can take", 3)
		_p("The Green Guide takes the lowest of these numbers, because each of them alone can stop an event.", "small")
		var low := 0
		for k in c.rows.size():
			if c.rows[k].name == c.by:
				low = k
		_table(["What limits it", "People", "Worked out from"], c.rows.map(func(r): return [r.name, Look.num(r.n), r.text]), [1], low)
	_head("What the plan's own numbers say", 3)
	_finds(Results.sorted(Results.check(plan, app.land)))


func _section_day(pics: Dictionary) -> void:
	_head("2  What happens", 2, "new")
	var from := float(plan.start) * 60.0
	var end := []
	if plan.people.leave == "end":
		end = [[float(plan.people.end) * 60.0, "end of the event"]]
	var long: int = run.log.size()
	var step := 60 if long < 3000 else 120
	var every := maxi(600 / step, 1)
	var c := Results.capacity(plan, run.reach)
	var lines := []
	if not c.is_empty() and c.n < f.peak * 1.7:
		lines.append([roundi(c.n), "what the ground can take: %s" % Look.num(c.n)])
	_chart("People on the event ground", "", {"from": from, "step": step / 60.0, "clock": true, "digits": 0, "series": [{"name": "on the event ground", "c": 1, "top": "%s at %s" % [Look.num(f.peak), _clock(f.peak_at)], "v": _thin(run.inside, step, true, float(plan.people.inside) > 0.0)}], "lines": lines, "moments": end}, "people", every)
	if f.gates.any(func(q): return q["in"] + q.out > 0):
		_chart("Coming and going", "People through all gates together, a minute.", {"from": from, "step": step / 60.0, "clock": true, "digits": 0, "series": [{"name": "in", "c": 1, "v": _flow(run, step, 0)}, {"name": "out", "c": 2, "v": _flow(run, step, 1)}], "moments": end}, "people a minute", every)
	var into: Array = []
	for k in f.gates.size():
		if f.gates[k].mode in ["in", "both"] and f.gates[k].queue > 0:
			into.append(k)
	into.sort_custom(func(a, b): return f.gates[a].queue > f.gates[b].queue)
	into = into.slice(0, 6)
	into.sort()
	if not into.is_empty():
		var s := []
		for k: int in into:
			var v := PackedInt32Array()
			for l: PackedInt32Array in run.log:
				v.append(l[Engine_.C_QUEUES + k])
			s.append({"name": f.gates[k].name, "c": s.size() + 1, "top": "%s at %s" % [Look.num(f.gates[k].queue), _clock(f.gates[k].queue_at)], "v": _thin(v, step, true)})
		_chart("People waiting at the ways in" if s.size() > 1 else "People waiting at %s" % s[0].name, "", {"from": from, "step": step / 60.0, "clock": true, "digits": 0, "series": s}, "people", every)
	_chart("The fullest spot", "People per square metre at the fullest spot anywhere, the highest value of each minute.", {"from": from, "step": step / 60.0, "clock": true, "digits": 1, "least": 5.5, "series": [{"name": "at the fullest spot", "c": 1, "top": "%.1f at %s" % [f.worst, _clock(f.worst_at)], "v": _thin(run.dense, step, true)}],
		"lines": [[5, "5: can't move by themselves"]] + ([[float(plan.limit), "your limit: %.1f" % float(plan.limit)]] if absf(float(plan.limit) - 5.0) > 0.4 else [])}, "people per m²", every)
	var ins := []
	var outs := []
	for q: Dictionary in f.gates:
		if q.mode in ["in", "both"]:
			ins.append([q.name, Look.num(q["in"]), Look.num(q.best_in), ("%.1f" % q.most).trim_suffix(".0") if q.lanes > 0 else "–", Look.num(q.queue), _clock(q.queue_at) if q.queue > 0 else "–", Results.minutes(q.wait), Results.minutes(q.wait95), Results.minutes(q.wait_most)])
		if q.mode in ["out", "both", "alarm"]:
			outs.append([q.name, Look.num(q.out), Look.num(q.best_out), _clock(q.best_out_at) if q.out > 0 else "–"])
	if not ins.is_empty():
		_head("Ways in", 3)
		_table(["Gate", "People in", "Most in a minute", "Lanes take, on average", "Longest queue", "at", "Half wait less than", "19 of 20 less than", "Longest wait"], ins, [1, 2, 3, 4, 5, 6, 7, 8])
	if not outs.is_empty():
		_head("Ways out", 3)
		_table(["Gate", "People out", "Most in a minute", "at"], outs, [1, 2, 3])
	if not ins.is_empty() or not outs.is_empty():
		_p("Most in a minute: on average over the best five minutes.", "small")
	_head("Places", 3)
	_table(["Place", "Most people at the same time", "at", "Size", "People per m²"], f.places.map(func(q): return [q.name, Look.num(q.most), _clock(q.at), "%s m²" % Look.num(q.m2), "%.1f" % (q.most / maxf(q.m2, 1.0))]), [1, 2, 3, 4])
	_head("Where it gets too full", 3)
	_picture(pics.fullest, "fullest", "The highest crowding of the whole time, for every square metre%s." % (". The numbers belong to the table below" if not f.tight.is_empty() else ""), "Map of the highest crowding", _bands())
	if f.tight.is_empty():
		_p("Nowhere more than your limit of %.1f people per m²." % float(plan.limit))
	else:
		var rows := []
		for k in mini(f.tight.size(), 12):
			var q: Dictionary = f.tight[k]
			rows.append([str(k + 1), q.name, "%.1f" % q.worst, _clock(q.when), ("%s to %s" % [_clock(q.from), _clock(q.to)] if _clock(q.from) != _clock(q.to) else _clock(q.from)) + (", %d times" % q.times if q.times > 1 else ""), "html:<a href=\"%s\">%s</a>" % [_link(q.at), Earth.text(q.at)]])
		_table(["", "Where", "People per m²", "at", "Too full", "Position"], rows, [2, 3])
		if f.tight.size() > 12:
			_p("%d more spots are less full than these." % (f.tight.size() - 12), "small")
	_picture(pics.ways, "ways", "Where people walked: the darker, the more people.", "Map of the most used ways")


func _section_swing() -> void:
	_head("On other days", 3)
	if app.others.is_empty():
		_p("These are the numbers of one day. When people come and where they go is partly chance: another day with the same plan turns out a little different. It was not tried how far the numbers swing.")
		return
	var s := Results.swing(plan, f, g, app.others)
	_table(["", "This run", "Lowest", "Highest"], range(s.rows.size()).map(func(k): return [s.names[k]] + s.rows[k].slice(1)), [1, 2, 3])
	_p(s.text)


func _section_out(pics: Dictionary, found: Array) -> void:
	_head("3  If everybody has to leave", 2, "new")
	if drill == null:
		_p("No evacuation was tested: %s" % ("draw the event area first, the test looks at how fast everybody gets out of it." if Plan.areas(plan).is_empty() else "the run is too short for it."))
		return
	_p("The same people, at %s, when %s of them are on the ground. An alarm goes; a few seconds later everybody walks to the nearest open way out, emergency exits are open, and nobody comes in any more." % [_clock(drill.alarm_at), Look.num(g.here)])
	_finds(found)
	_chart("People still on the ground", "", {"from": 0.0, "step": 1.0 / 6.0, "clock": false, "digits": 0, "series": [{"name": "still on the ground", "c": 1, "v": _thin(drill.inside, 10, false, true)}], "moments": [[8.0, "8 min: the most the guide allows"]]}, "people", 3)
	var rows := []
	for q: Dictionary in g.gates:
		if q.mode != "in" or q.out > 0:
			rows.append([q.name, "%.1f m" % q.w, Look.num(q.out), "%d %%" % roundi(100.0 * q.out / maxf(g.here, 1.0)), Look.num(q.best_out)])
	if not rows.is_empty():
		_head("Ways out that were used", 3)
		_table(["Gate", "Width", "People", "Share", "People a minute"], rows, [1, 2, 3, 4])
		_p("People a minute: on average until the last one is through, or over the best five minutes if it takes longer.", "small")
	_picture(pics.evacuation, "evacuation", "The highest crowding while everybody leaves.", "Map of the highest crowding in the evacuation test", _bands())


func _section_needs() -> void:
	_head("4  What this many people need")
	var l := Results.needs(plan)
	var rows := l.map(func(q): return [q.name, str(q.have), str(q.want), q.text])
	_table(["", "On the plan", "Needed at least", "Worked out from"], rows, [1, 2])
	_p("The numbers come from the event safety guide of the British Health and Safety Executive, which is written for music events. For a whole day in the heat, for pilgrims or for many old people plan more.", "small")
	_head("The nearest help", 3)
	_table(["", "Name on the map", "As the crow flies", "Position"], Results.help(Plan.v(plan.at)).map(func(q): return [q[0], q[1], Look.metres(q[2]), "html:<a href=\"%s\">%s</a>" % [_link(q[3]), Earth.text(q[3])]]), [2])
	_p("Names from OpenStreetMap. Whether they take emergencies, and their telephone numbers, have to be asked.", "small")


func _section_list() -> void:
	_head("5  Checklist for the permit", 2, "new")
	_p("The points an organiser has to answer according to the guide of the National Disaster Management Authority (2014), with the guide's numbers. What the plan knows is filled in; the rest is for you.")
	var t := "<div class=\"scroll\"><table><thead><tr><th></th><th>Point</th><th>Answer</th></tr></thead><tbody>"
	for part: Array in LIST:
		t += "<tr class=\"head\"><td colspan=\"3\">%s</td></tr>" % esc(part[0])
		for q: Array in part[1]:
			var a := _answer(q[2]) if q[2] != "" else ""
			t += "<tr><td class=\"no\">%s</td><td>%s</td>%s</tr>" % [q[0], esc(q[1]), "<td>%s</td>" % esc(a) if a != "" else "<td class=\"fill\">to be filled in by the organiser</td>"]
	_add(t + "</tbody></table></div>")
	_head("Seen and agreed", 3)
	t = "<div class=\"scroll\"><table class=\"sign\"><thead><tr><th>For</th><th>Name</th><th>Date</th><th>Signature</th></tr></thead><tbody>"
	for q in ["The organiser", "The owner of the ground", "The police", "The fire service", "The health department or hospital", "The municipal corporation"]:
		t += "<tr><td>%s</td><td></td><td></td><td></td></tr>" % q
	_add(t + "</tbody></table></div>")


func _items(types: Array, kinds := []) -> Array:
	return plan.items.filter(func(i): return i.type in types and (kinds.is_empty() or i.get("kind", i.get("sell", "")) in kinds))


## "Gate 1 (29.2145, 79.5303); Gate 2 ..."
func _spots(l: Array) -> String:
	return "; ".join(l.map(func(i): return "%s at %s" % [Plan.title_of(i), Earth.text(Plan.centre(Plan.line(i)))]))


## real places of the map near the plan: "Haldwani Railway Station (310 m)"
func _near(kinds: Array, most := 3, reach := 1500.0) -> String:
	var c := Plan.v(plan.at)
	var l := []
	for q: Array in Streets.places:
		var n: String = q[4] if q[4] != "" else q[5]
		if q[3] in kinds and n != "" and c.distance_to(Vector2(q[0], q[1])) < reach:
			l.append([c.distance_to(Vector2(q[0], q[1])), n])
	l.sort_custom(func(a, b): return a[0] < b[0])
	return "; ".join(l.slice(0, most).map(func(q): return "%s (%s)" % [q[1], Look.metres(q[0])]))


## what the plan can say about a point of the checklist, "" = nothing
func _answer(what: String) -> String:
	var need := {}
	for q: Dictionary in Results.needs(plan):
		need[q.kind] = "%d on the plan, %d needed at least" % [q.have, q.want]
	match what:
		"place": return "%s. Middle of the plan: %s" % [_where(Plan.v(plan.at)), Earth.text(Plan.v(plan.at))]
		"time": return "%s%s" % ["%s. " % plan.date if String(plan.date).strip_edges() != "" else "Day not set. ", _times()]
		"people": return "%s in all, %s at the same time (worked out)" % [Look.num(plan.people.count), Look.num(f.peak)]
		"entry":
			var l: Array = Plan.gates(plan).filter(func(q): return q.flags & 1)
			return "; ".join(l.map(func(q): return "%s: %s%s" % [q.name, Plan.CHECK_NAMES[q.item.get("check", "none")].get_slice(" (", 0).to_lower(), " on %d lanes" % q.lanes if q.service > 0.0 else ""]))
		"control": return _spots(_items(["service"], ["control"]))
		"info": return _spots(_items(["service"], ["info"]))
		"tower": return _spots(_items(["service"], ["tower"]))
		"assembly": return _spots(_items(["service"], ["assembly"]))
		"structures":
			var l := []
			for i: Dictionary in _items(["stage", "tent"]):
				l.append("%s %.0f × %.0f m" % [Plan.title_of(i), float(i.w), float(i.d)])
			var n := _items(["stall"]).size()
			if n > 0:
				l.append(_many(n, "row") + " of stalls")
			n = _items(["service"], ["tower"]).size()
			if n > 0:
				l.append(_many(n, "watch tower"))
			return "; ".join(l)
		"hubs": return _near(["station", "bus_station", "taxi"], 4, 3000.0)
		"gates": return "; ".join(Plan.gates(plan).map(func(q): return "%s, %.1f m, %s" % [q.name, q.w, {"in": "in", "out": "out", "both": "in and out", "alarm": "emergency only"}[q.item.mode]]))
		"exits":
			var l: Array = Plan.gates(plan).filter(func(q): return q.flags & 4)
			var wide := 0.0
			for q: Dictionary in l:
				wide += q.w
			return "%s, %.1f m wide in all: %s" % [_many(l.size(), "way") + " out", wide, ", ".join(l.map(func(q): return q.name))] if not l.is_empty() else ""
		"queues":
			var l: Array = f.gates.filter(func(q): return q.queue > 0)
			return "; ".join(l.map(func(q): return "up to %s people wait at %s (%s)" % [Look.num(q.queue), q.name, _clock(q.queue_at)])) + ". Rope the queues, and keep them off the road" if not l.is_empty() else ""
		"police":
			var t := _near(["police"], 2, 6000.0)
			var l := _items(["service"], ["police"])
			return ("%s. " % _spots(l) if not l.is_empty() else "") + ("Nearest on the map: %s" % t if t != "" else "")
		"parking":
			var t := _near(["parking"], 3, 2500.0)
			return "Nearest on the map: %s" % t if t != "" else ""
		"hospital":
			var t := _near(["hospital"], 3, 6000.0)
			return "Nearest on the map: %s. Beds and telephone numbers to be asked" % t if t != "" else ""
		"shop", "food":
			var l := _items(["stall"], [what])
			var n := 0
			for i: Dictionary in l:
				for r: PackedVector2Array in Plan.stalls(i):
					n += roundi(r[0].distance_to(r[1]) / 3.0)
			var areas := _items(["place"], [what])
			var parts := []
			if n > 0:
				parts.append("%s in %s, with a gap of 3.5 m after every fifth one" % [_many(n, "stall"), _many(l.size(), "row").to_lower()])
			if not areas.is_empty():
				parts.append(", ".join(areas.map(func(i): return Plan.title_of(i))))
			return "; ".join(parts)
		"gas":
			return "Food is sold on this plan. Which stalls use cylinders, and where the spare ones are kept, has to be filled in" if not _items(["stall", "place"], ["food"]).is_empty() else ""
		"danger":
			return "Too full according to the calculation: %s. Open drains, wires, water, steps and slopes have to be looked for on the ground" % ", ".join(_first(f.tight.map(func(q): return q.name), 4)) if not f.tight.is_empty() else "None by the calculation. Open drains, wires, water, steps and slopes have to be looked for on the ground"
		"firstaid":
			var l := _items(["service"], ["firstaid"])
			return "%s, first aiders: %s. %s" % [_many(l.size(), "post"), need.get("firstaid", ""), _spots(l)] if not l.is_empty() else ""
		"emergency": return _spots(_items(["service"], ["fire", "ambulance"]))
		"barriers":
			var s := 0.0
			for q: Dictionary in Plan.fences(plan):
				s += Results.length(q.line)
			var l := _items(["fence"])
			return "%s of barriers%s" % [Look.metres(s), ": around the event ground%s" % (" and %s" % ", ".join(l.map(func(i): return Plan.title_of(i))) if not l.is_empty() else "")] if s > 0.0 else ""
		"route":
			var l := []
			for i: Dictionary in _items(["route"]):
				if i.p.size() > 1:
					l.append("%s: %s long, %.1f m wide, %s" % [Plan.title_of(i), Look.metres(Results.length(Plan.line(i))), float(i.w), "free" if Results.blocked(i, app.land).is_empty() else "blocked"])
			return "; ".join(l)
		"capacity":
			var c := Results.capacity(plan, run.reach)
			return "%s people; %s. Extinguishers have to be filled in" % [Look.num(c.n), "the room sets the limit" if c.by == "Room" else "the %s set the limit" % String(c.by).to_lower()] if not c.is_empty() else ""
		"power":
			var a := _items(["service"], ["power"]).size()
			var b := _items(["service"], ["light"]).size()
			return ", ".join(([_many(a, "generator")] if a > 0 else []) + ([_many(b, "flood light").to_lower() if a > 0 else _many(b, "flood light")] if b > 0 else []))
		"streets":
			return "; ".join(_items(["street"]).map(func(i): return "%s closed to traffic for %s" % [Plan.title_of(i), Look.metres(Results.length(Plan.line(i)))]))
		"water", "toilet":
			var l := _items(["service"], [what])
			return "%s: %s. %s" % ["Taps" if what == "water" else "Cabins", need.get(what, ""), _spots(l)] if not l.is_empty() else ""
		"evacuation":
			return ("Tested by calculation at %s: %s people, everybody out after %s" % [_clock(drill.alarm_at), Look.num(g.here), Results.minutes(g.empty)] if g.empty >= 0.0 else "Tested by calculation at %s: not everybody gets out, see section 3" % _clock(drill.alarm_at)) if drill != null else ""
		"maps": return "In this report, and in the file plan.kml for phones and Google Earth"
	return ""


## the first few different ones
static func _first(l: Array, most: int) -> Array:
	var out := []
	for q in l:
		if not out.has(q) and out.size() < most:
			out.append(q)
	return out


## what a thing on the plan is made of, in a few words
func _about(i: Dictionary) -> String:
	match i.type:
		"area", "place":
			return "%s m²" % Look.num(absf(Plan.size_of(Plan.line(i))))
		"fence", "route", "street", "oneway":
			return Look.metres(Results.length(Plan.line(i))) + (", %.1f m wide" % float(i.w) if i.has("w") else "")
		"gate":
			return "%.1f m wide" % Plan.v(i.p[0]).distance_to(Plan.v(i.p[-1]))
		"stage", "tent":
			return "%.0f × %.0f m" % [float(i.w), float(i.d)]
		"stall":
			var n := 0
			for r: PackedVector2Array in Plan.stalls(i):
				n += roundi(r[0].distance_to(r[1]) / 3.0)
			return "%d stalls" % n
		"service":
			var u: Array = Plan.UNITS.get(i.kind, ["", 0])
			return "%s: %d" % [String(u[0]).to_lower(), Plan.units(i)] if u[0] != "" else ""
	return ""


func _section_things() -> void:
	_head("6  Everything on the plan", 2, "new")
	_p("With positions to find each thing with a phone. The same list is in positions.csv, and as a map in plan.kml.")
	var rows := []
	for i: Dictionary in plan.items:
		if i.type != "note" and i.p.size() > 0:
			var p := Plan.centre(Plan.line(i))
			rows.append([Plan.SERVICES[i.kind].name if i.type == "service" else Plan.TYPES[i.type].name, i.name, _about(i), "html:<a href=\"%s\">%s</a>" % [_link(p), Earth.text(p)]])
	_table(["What", "Name", "", "Latitude, longitude"], rows)


## what the crowd model does in simple situations people have measured; tests/test_crowd.gd keeps watch over it: [what, the model, should be]
const TESTED := [["One person walks 40 m along a corridor", "31 s", "26 to 34 s (RiMEA test 1)"],
	["Through an opening, 1 to 5 m wide", "77 to 82 people per metre and minute", "at most 82 (Green Guide)"],
	["Out through a gate after an alarm, 3 and 5 m wide", "72 to 76 people per metre and minute", "at most 82 (Green Guide)"],
	["Walking in a crowd of 1.8 per m²", "0.74 m/s", "0.70 m/s (Weidmann)"],
	["Walking in a crowd of 2.4 per m²", "0.47 m/s", "0.48 m/s (Weidmann)"],
	["Walking in a crowd of 3.4 per m²", "0.20 m/s", "0.25 m/s (Weidmann)"],
	["1,000 people leave a room by two doors instead of four", "takes 1.8 times as long", "about twice as long (RiMEA test 9)"],
	["Ten people with reaction times of 10 to 100 s", "each starts at their own time", "the same (RiMEA test 5)"],
	["Twenty people round a corner of a corridor", "nobody goes through a wall", "the same (RiMEA test 6)"],
	["150 people through a corridor 1 m wide", "the jam is before it (4.2 per m²), not behind it", "the same (RiMEA test 12)"],
	["170 people round a corner of a corridor 6 m wide", "96 s", "80 to 96 s, the ways along its two walls (RiMEA test 15)"],
	["Three check lanes, 8 seconds a person", "21 people a minute", "at most 22.5"],
	["200 people from each side through a lane 4 m wide, 14 different crowds", "98 of 100 are through after 150 to 196 s", "they must not lock up"]]


func _section_how() -> void:
	_head("7  How this was worked out, and what it can't tell", 2, "new")
	_p("Every person is worked out one by one, ten times a second: where they want to go, how fast they walk, whom they come with, and how much room the others leave them. They look for the quickest way around walls, barriers and buildings of the real town, many of them also around a jam they can see. At a gate they queue; every check takes a few seconds. Families stay together and walk as fast as the slowest of them. Healthy adults walk about 1.27 m a second, as measured in India; children and old people walk more slowly. When somebody comes and which way they turn is partly chance; the same plan with the same chance number gives the same result again.")
	_head("Checked against measurements", 3)
	_table(["Situation", "This model", "Should be"], TESTED)
	_head("What it can't know", 3)
	_add("<ul>")
	for t in ["Your numbers are the beginning of everything. If half as many people again could come, run the plan with them too, and once with the widest gate closed.",
			"People push, stop, turn back for a child, climb over a barrier, follow a rumour. In a real crush pressure runs through the crowd in waves; the model doesn't show that. Treat every spot above 5 people per m² as dangerous.",
			"The ground is made from open map data and satellite pictures. Buildings can be missing or some metres off; steps, open drains, poles, wires and parked vehicles are mostly not in it. Walk and measure every gate and every lane.",
			"Traffic, rain, heat, fire and smoke are not in the calculation.",
			"This report helps with planning. It is not a certificate, and it does not replace the police, the fire service, a safety officer or an engineer who checks the structures."]:
		_add("<li>%s</li>" % esc(t))
	_add("</ul>")


func _section_from() -> void:
	_head("8  Sources")
	_add("<ul>")
	for k: String in Results.SOURCES:
		_add("<li id=\"src-%s\"><a href=\"%s\">%s</a></li>" % [k, esc(Results.SOURCES[k][1]), esc(Results.SOURCES[k][0])])
	_add("</ul>")
	_p("Map: %s" % app.ui.CREDITS, "small")


# ------------------------------------------------------------------ files beside the page

static func _cell(t: String) -> String:
	return "\"%s\"" % t.replace("\"", "\"\"") if t.contains(",") or t.contains("\"") or t.contains("\n") else t


## the counters of a run, one line for so many seconds
func _csv(r: RefCounted, step: int) -> String:
	var gates := Plan.gates(plan)
	var places := Plan.places(plan)
	var head := ["Time", "On the event ground", "Waiting at the ways in", "Highest crowding (people per m2)"]
	for q: Dictionary in gates:
		head += ["%s: in, total" % q.name, "%s: out, total" % q.name, "%s: waiting" % q.name]
	for q: Dictionary in places:
		head.append("%s: people" % q.name)
	var out := PackedStringArray([",".join(head.map(_cell))])
	var by := maxi(step / 10, 1)
	for t in range(by - 1, r.log.size(), by):
		var l: PackedInt32Array = r.log[t]
		var top := 0.0
		for j in by:
			top = maxf(top, r.dense[t - j])
		var s: float = float(plan.start) * 3600.0 + r.t0 + (t + 1) * 10.0
		var row := ["%02d:%02d:%02d" % [int(s / 3600.0) % 24, int(s / 60.0) % 60, int(s) % 60], str(r.inside[t]), str(r.queue[t]), "%.2f" % top]
		for k in gates.size():
			row += [str(l[Engine_.C_GATES + k * 2]), str(l[Engine_.C_GATES + k * 2 + 1]), str(l[Engine_.C_QUEUES + k])]
		for k in places.size():
			row.append(str(l[Engine_.C_GOALS + k]))
		out.append(",".join(row))
	return "\r\n".join(out) + "\r\n"


func _positions_csv() -> String:
	var out := PackedStringArray(["What,Name,About,Point,Latitude,Longitude"])
	for i: Dictionary in plan.items:
		var l := Plan.line(i)
		for k in l.size():
			var q := Earth.position(l[k])
			out.append(",".join([Plan.SERVICES[i.kind].name if i.type == "service" else Plan.TYPES[i.type].name, i.name, _about(i), str(k + 1), "%.6f" % q[0], "%.6f" % q[1]].map(_cell)))
	return "\r\n".join(out) + "\r\n"


## the plan for phones and Google Earth
func _kml() -> String:
	var out := PackedStringArray(["<?xml version=\"1.0\" encoding=\"UTF-8\"?>", "<kml xmlns=\"http://www.opengis.net/kml/2.2\"><Document><name>%s</name>" % esc(plan.title)])
	var say := func(p: Vector2) -> String:
		var q := Earth.position(p)
		return "%.7f,%.7f,0" % [q[1], q[0]]
	for i: Dictionary in plan.items:
		if i.p.size() == 0:
			continue
		var c: Color = Color(Plan.SERVICES[i.kind].c) if i.type == "service" else Look.TYPE_COLOR[i.type]
		if i.type == "gate":
			c = {"in": Look.TYPE_COLOR.gate, "out": Color("0b7a35"), "both": Color("6a4ce2"), "alarm": Look.BAD}[i.mode]
		var k := "%02x%02x%02x" % [c.b8, c.g8, c.r8]
		var l := Plan.line(i)
		if i.type in ["stage", "tent"]:
			l = Plan.rect(l[0], i.a, i.w, i.d)
		var ring: bool = i.type in ["area", "place", "stage", "tent"] and l.size() > 2
		var pts := Array(l).map(say)
		out.append("<Placemark><name>%s</name><description>%s</description><Style><LineStyle><color>ff%s</color><width>%d</width></LineStyle><PolyStyle><color>30%s</color></PolyStyle><IconStyle><color>ff%s</color></IconStyle></Style>" % [esc(Plan.title_of(i)), esc(", ".join([Plan.TYPES[i.type].name, _about(i)].filter(func(t): return t != ""))), k, 6 if i.type == "gate" else 3, k, k])
		if ring:
			out.append("<Polygon><outerBoundaryIs><LinearRing><coordinates>%s</coordinates></LinearRing></outerBoundaryIs></Polygon>" % " ".join(pts + [pts[0]]))
		elif l.size() > 1:
			out.append("<LineString><tessellate>1</tessellate><coordinates>%s</coordinates></LineString>" % " ".join(pts))
		else:
			out.append("<Point><coordinates>%s</coordinates></Point>" % pts[0])
		out.append("</Placemark>")
	out.append("</Document></kml>")
	return "\n".join(out) + "\n"
