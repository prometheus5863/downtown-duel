extends PanelContainer
## The bar at the bottom: the time of day, play and speed, how many people are on the ground and wait at the gates, where it was too
## tight, and the evacuation test. Before a run it shows what the plan's own numbers lead to.

const Plan := preload("res://scripts/plan/plan.gd")
const Look := preload("res://scripts/plan/look.gd")
const Results := preload("res://scripts/plan/results.gd")
const SPEEDS := [1, 5, 10, 30, 60, 120]
const PAD := Vector4(44, 27, 14, 18)           ## left, top, right, bottom of the chart

var app: Node3D
var chart := Control.new()                     ## the curves: painted only when they change
var hand := Control.new()                      ## the moment that is shown and what the mouse points at: painted all the time
var clock: Label
var state: Label
var play: Button
var speed: OptionButton
var drill: Button
var back: Button
var _over := -1.0
var _drag := false
var _plan := {}                                ## the expected numbers of the plan
var _seen := []                                ## what is drawn: redraw only when it changes
var _parts := {}                               ## left, right, the buttons, the small words: see arrange()
var _next := 0                                 ## while a run is being worked out the curves grow four times a second, not more often


func _ready() -> void:
	add_theme_stylebox_override("panel", Look.box(Look.PANEL, 8, 10, 1, Look.LINE, 6))
	clock = Look.label("17:00", 26, Look.INK, true)
	state = Look.label("", 12, Look.DIM)
	play = Look.button("Play", func() -> void: app.toggle_play(), "plain", "Space")
	play.custom_minimum_size.x = 64
	speed = Look.pick(SPEEDS.map(func(s): return [str(s), "%d×" % s]), "30", func(s: String) -> void: app.rate = float(s))
	speed.tooltip_text = "How fast the time runs"
	_parts.play = Look.row([play, speed])
	_parts.left = Look.col([clock, state, _parts.play], 2)
	_parts.left.custom_minimum_size.x = 164
	chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart.custom_minimum_size.y = 108
	chart.draw.connect(_draw_chart)
	chart.gui_input.connect(_on_input)
	chart.mouse_exited.connect(func() -> void:
		_over = -1.0
		hand.queue_redraw())
	hand.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hand.draw.connect(_draw_hand)
	chart.add_child(hand)
	drill = Look.button("Evacuation test", func() -> void: app.evacuate(), "plain", "What if everybody had to get out at the time that is shown?")
	back = Look.button("Back to the event", func() -> void: app.show_run(false), "plain")
	_parts.note = Look.label("Alarm at the time shown: everybody leaves by the nearest open way out.", 11, Look.DIM, false, true)
	_parts.right = Look.col([drill, back, _parts.note], 5)
	_parts.right.custom_minimum_size.x = 168
	_parts.row = Look.row([_parts.left, chart, _parts.right], 12)
	add_child(_parts.row)


## small = on a phone: everything lower; high = and the buttons above the chart instead of beside it
func arrange(small: bool, high: bool) -> void:
	for c: Control in [_parts.left, _parts.right, chart, _parts.get("top"), _parts.row, clock, state, _parts.play, drill, back, _parts.note]:
		if c != null and c.get_parent() != null:
			c.get_parent().remove_child(c)
	for k in ["row", "top"]:
		if _parts.get(k) != null:
			_parts[k].queue_free()
			_parts[k] = null
	clock.add_theme_font_size_override("font_size", 26 if not small else 19)
	state.visible = not small
	_parts.note.visible = not small
	chart.custom_minimum_size.y = 108 if not small else 58
	_parts.left.custom_minimum_size.x = 164 if not small else 0
	_parts.right.custom_minimum_size.x = 168 if not small else 0
	add_theme_stylebox_override("panel", Look.box(Look.PANEL, 8, 10 if not small else 6, 1, Look.LINE, 6))
	for c: Control in ([clock, state, _parts.play] if not high else [state]):
		_parts.left.add_child(c)
	for c: Control in ([drill, back, _parts.note] if not high else [_parts.note]):
		_parts.right.add_child(c)
	if high:
		_parts.top = Look.row([_parts.play, clock, Look.space(), drill, back], 8)
		_parts.row = Look.col([_parts.top, chart], 2)
		chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		_parts.row = Look.row([_parts.left, chart, _parts.right], 12 if not small else 8)
	add_child(_parts.row)
	chart.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:                      # in the small layout two boxes stand empty beside the tree
		for k in ["left", "right"]:
			if is_instance_valid(_parts.get(k)) and _parts[k].get_parent() == null:
				_parts[k].free()


func set_speed(s: float) -> void:
	for k in speed.item_count:
		if float(speed.get_item_metadata(k)) == s:
			speed.select(k)


## the browser version knows one alarm only, at the hour it was worked out for
func fixed(at: String) -> void:
	drill.tooltip_text = "What if everybody had to get out at %s?" % at
	_parts.note.text = "Alarm at %s: everybody leaves by the nearest open way out." % at


## the plan was changed
func renew() -> void:
	_plan = Results.expected(app.plan)
	chart.queue_redraw()


func _process(_dt: float) -> void:
	var run: RefCounted = app.shown
	clock.text = Look.clock(float(app.plan.get("start", 0.0)) + app.time / 3600.0) if run == null else Look.clock(float(run.plan.start) + app.time / 3600.0)
	play.disabled = run == null
	play.text = "Pause" if app.playing else "Play"
	drill.visible = run == null or run.alarm_at < 0.0
	back.visible = run != null and run.alarm_at >= 0.0
	drill.disabled = run == null or not run.done or run.marks.is_empty() or app.running()
	state.text = "not worked out yet" if run == null else ("%s since the alarm" % Look.span(app.time - run.alarm_at) if run.alarm_at >= 0.0 else ("working … up to %s" % Look.clock(float(run.plan.start) + run.time() / 3600.0) if not run.done else ("before your last change" if app.stale else "finished")))
	if app.locked and run != null and run.alarm_at < 0.0:
		state.text = "%s on the ground" % Look.num(run.inside[clampi(int((app.time - run.t0) / 10.0) - 1, 0, run.inside.size() - 1)])
	var now := [run, run.log.size() if run != null else 0, run != null and run.done, app.stale]
	if now != _seen and (run == null or run.done or _seen.is_empty() or _seen[0] != run or Time.get_ticks_msec() > _next):
		_seen = now
		_next = Time.get_ticks_msec() + 250
		chart.queue_redraw()
	hand.queue_redraw()


## first and last second of the time axis
func span() -> Vector2:
	var run: RefCounted = app.shown
	if run != null and run.alarm_at >= 0.0:
		return Vector2(run.t0, maxf(run.time(), run.t0 + 300.0))
	var p: Dictionary = app.plan if run == null else run.plan
	var w: Dictionary = p.people
	var end := (float(w.end) * 3600.0 + float(w.within) * 60.0) if w.leave == "end" else float(w.to) * 3600.0 + float(w.stay[1]) * 60.0
	end = end - float(p.start) * 3600.0 + 1200.0
	return Vector2(0.0, maxf(run.time(), 600.0) if run != null and run.done else maxf(end, run.time() if run != null else 0.0))


func _box() -> Rect2:
	return Rect2(PAD.x, PAD.y, maxf(chart.size.x - PAD.x - PAD.z, 10.0), maxf(chart.size.y - PAD.y - PAD.w, 10.0))


func _on_input(e: InputEvent) -> void:
	var b := _box()
	var s := span()
	if e is InputEventMouse:
		_over = lerpf(s.x, s.y, clampf((e.position.x - b.position.x) / b.size.x, 0.0, 1.0))
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_drag = e.pressed
		if e.pressed:
			app.seek(_over)
	elif e is InputEventMouseMotion and _drag:
		app.seek(_over)


static func nice(v: float) -> float:
	var e := pow(10.0, floorf(log(maxf(v, 1.0)) / log(10.0)))
	for k: float in [1.0, 2.0, 2.5, 5.0, 10.0]:
		if e * k >= v:
			return e * k
	return e * 10.0


func _draw_chart() -> void:
	var c := chart
	var f := Look.font()
	var run: RefCounted = app.shown
	var b := _box()
	var s := span()
	var p: Dictionary = app.plan if run == null else run.plan
	var alarm: bool = run != null and run.alarm_at >= 0.0
	var top := 10.0
	if run != null:
		for v in run.inside:
			top = maxf(top, v)
		for v in run.queue:
			top = maxf(top, v)
		if not alarm:
			for v in _expected_of(run):
				top = maxf(top, v)
	elif _plan.has("top"):
		top = maxf(top, _plan.top)
	top = nice(top * 1.04)
	var X := func(t: float) -> float: return b.position.x + (t - s.x) / maxf(s.y - s.x, 1.0) * b.size.x
	var Y := func(v: float) -> float: return b.end.y - v / top * b.size.y
	for k in 3:                                              # recessive grid
		var y: float = Y.call(top * k * 0.5)
		c.draw_line(Vector2(b.position.x, y), Vector2(b.end.x, y), Look.LINE, 1.0)
		var t := Look.num(top * k * 0.5)
		c.draw_string(f, Vector2(b.position.x - 6 - f.get_string_size(t, 0, -1, 10).x, y + 4), t, 0, -1, 10, Look.DIM)
	var hours := (s.y - s.x) / 3600.0
	var tick := 60.0 if alarm else (900.0 if hours < 2.5 else (1800.0 if hours < 6.0 else 3600.0))
	if alarm and s.y - s.x > 900.0:
		tick = 300.0
	var base := float(p.start) * 3600.0
	var t0 := 0.0 if alarm else ceilf((base + s.x) / tick) * tick - base
	if alarm:
		t0 = s.x
	while t0 <= s.y + 1.0:
		var x: float = X.call(t0)
		c.draw_line(Vector2(x, b.end.y), Vector2(x, b.end.y + 4), Look.FAINT, 1.0)
		var t := Look.clock((base + t0) / 3600.0) if not alarm else "%d min" % roundi((t0 - s.x) / 60.0)
		var w := f.get_string_size(t, 0, -1, 10).x
		if x - w * 0.5 > b.position.x - 24 and x + w * 0.5 < c.size.x + 2:
			c.draw_string(f, Vector2(x - w * 0.5, b.end.y + 14), t, 0, -1, 10, Look.DIM)
		t0 += tick
	var line := func(vals, step: float, at: float, col: Color, wash: bool) -> Vector2:
		var pts := PackedVector2Array()
		var n: int = vals.size()
		var skip := maxi(n / int(maxf(b.size.x, 1.0)), 1)
		for k in range(0, n, skip):
			var x: float = X.call(at + (k + 1) * step)
			if x > b.end.x + 1.0:
				break
			pts.append(Vector2(x, Y.call(vals[k])))
		if pts.size() < 2:
			return Vector2(-1, -1)
		if wash:                                             # one strip of triangles down to the axis
			var strip := PackedVector2Array()
			var corners := PackedInt32Array()
			for q in pts:
				strip.append_array([Vector2(q.x, b.end.y), q])
			for k in pts.size() - 1:
				corners.append_array([k * 2, k * 2 + 1, k * 2 + 3, k * 2, k * 2 + 3, k * 2 + 2])
			RenderingServer.canvas_item_add_triangle_array(c.get_canvas_item(), corners, strip, PackedColorArray([Color(col, 0.12)]))
		c.draw_polyline(pts, col, 2.0, true)
		return pts[-1]
	var legend := []
	if run == null:
		if _plan.has("present"):
			line.call(_plan.present, 60.0, (float(_plan.t0) - float(p.start)) * 3600.0, Look.FAINT, true)
			legend = [[Look.FAINT, "Expected on the event ground, from your numbers. Press Run to see what really happens."]]
	else:
		if not alarm:
			line.call(_expected_of(run), 60.0, (float(run.get_meta("expected").t0) - float(p.start)) * 3600.0, Color(Look.FAINT, 0.8), false)
		line.call(run.inside, 10.0, run.t0, Look.SERIES[0], true)
		legend = [[Look.SERIES[0], "still inside" if alarm else "on the event ground"]]
		if not alarm:
			line.call(run.queue, 10.0, run.t0, Look.SERIES[1], false)
			legend += [[Look.SERIES[1], "waiting at the ways in"], [Look.FAINT, "expected"]]
		if not run.done:
			var x: float = X.call(run.time())
			c.draw_rect(Rect2(x, b.position.y, maxf(b.end.x - x, 0.0), b.size.y), Color(Look.SOFT, 0.85))
		var any := false
		for a: Dictionary in run.alerts:
			var x0: float = X.call(a.from - 5.0)
			var x1: float = maxf(X.call(a.to + 5.0), x0 + 3.0)
			c.draw_rect(Rect2(x0, b.position.y - 6.0, x1 - x0, 5.0), Look.BAD)
			any = true
		if any:
			legend.append([Look.BAD, "too tight somewhere"])
	var x := b.position.x
	for l: Array in legend:
		if x + 13 + f.get_string_size(l[1], 0, -1, 11).x > c.size.x and x > b.position.x:
			break                                             # a phone has no room for the last one
		c.draw_rect(Rect2(x, 3, 9, 9), l[0])
		c.draw_string(f, Vector2(x + 13, 12), l[1], 0, -1, 11, Look.DIM)
		x += 13 + f.get_string_size(l[1], 0, -1, 11).x + 16
	if not alarm and p.people.leave == "end":
		var e: float = X.call((float(p.people.end) - float(p.start)) * 3600.0)
		if e > b.position.x and e < b.end.x:
			_dashed(c, Vector2(e, b.position.y), Vector2(e, b.end.y), Look.DIM)
			c.draw_string(f, Vector2(e + 4, b.position.y + 10), "end", 0, -1, 10, Look.DIM)


func _draw_hand() -> void:
	var run: RefCounted = app.shown
	var b := _box()
	var s := span()
	var X := func(t: float) -> float: return b.position.x + (t - s.x) / maxf(s.y - s.x, 1.0) * b.size.x
	if run != null:
		var h: float = X.call(clampf(app.time, s.x, s.y))
		hand.draw_line(Vector2(h, b.position.y - 6), Vector2(h, b.end.y + 3), Look.INK, 2.0)
		hand.draw_circle(Vector2(h, b.position.y - 6), 4.5, Look.INK, true, -1.0, true)
	if _over >= 0.0:
		_tip(hand, Look.font(), run, b, s, X, float((app.plan if run == null else run.plan).start) * 3600.0)


func _expected_of(run: RefCounted) -> PackedFloat32Array:
	if not run.has_meta("expected"):
		run.set_meta("expected", Results.expected(run.plan))
	return run.get_meta("expected").present


func _dashed(c: Control, a: Vector2, z: Vector2, col: Color) -> void:
	var d := a.distance_to(z)
	var at := 0.0
	while at < d:
		c.draw_line(a.lerp(z, at / d), a.lerp(z, minf(at + 6.0, d) / d), col, 1.5)
		at += 10.0


func _tip(c: Control, f: Font, run: RefCounted, b: Rect2, _s: Vector2, X: Callable, base: float) -> void:
	var x: float = X.call(_over)
	c.draw_line(Vector2(x, b.position.y), Vector2(x, b.end.y), Color(Look.INK, 0.35), 1.0)
	var rows := [Look.clock((base + _over) / 3600.0)]
	if run == null:
		var k := int((_over - (float(_plan.t0) * 3600.0 - base)) / 60.0)
		if k >= 0 and k < _plan.present.size():
			rows.append("%s expected, %s arrive a minute" % [Look.num(_plan.present[k]), Look.num(_plan.arrive[k])])
	else:
		var k := int((_over - run.t0) / 10.0) - 1
		if k >= 0 and k < run.inside.size():
			rows.append("%s on the event ground" % Look.num(run.inside[k]))
			if run.alarm_at < 0.0:
				rows.append("%s waiting at the ways in" % Look.num(run.queue[k]))
			rows.append("fullest spot: %.1f per m²" % run.dense[k])
		elif k >= run.inside.size():
			rows.append("not worked out yet")
	var w := 0.0
	for r: String in rows:
		w = maxf(w, f.get_string_size(r, 0, -1, 11).x)
	var r := Rect2(minf(x + 10.0, c.size.x - w - 18.0), b.position.y - 4.0, w + 14.0, rows.size() * 15.0 + 8.0)
	if r.position.x < x + 10.0:
		r.position.x = x - w - 24.0
	c.draw_style_box(Look.box(Color(0.12, 0.15, 0.20, 0.93), 4, 0), r)
	for k in rows.size():
		c.draw_string(Look.font(k == 0), r.position + Vector2(7, 15 + k * 15), rows[k], 0, -1, 11, Color.WHITE)
