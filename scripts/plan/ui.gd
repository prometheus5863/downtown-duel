extends CanvasLayer
## Everything around the map: the bar at the top, tools on the left, legend, hints, windows for plans and help.

const Plan := preload("res://scripts/plan/plan.gd")
const Look := preload("res://scripts/plan/look.gd")
const Results := preload("res://scripts/plan/results.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const Geo := preload("res://scripts/twin/geo.gd")
const Earth := preload("res://scripts/plan/earth.gd")
const Inspect := preload("res://scripts/plan/inspect.gd")
const Timeline := preload("res://scripts/plan/timeline.gd")
const NAME := "Haldwani Crowd Planner"
const TOOLS := [["", [["select", "Select and move"]]],
	["Ground", [["area", "Event area"], ["place", "Place to be"], ["home", "Arrival point"], ["fence", "Barrier"], ["gate", "Gate"]]],
	["Streets", [["street", "Closed to traffic"], ["oneway", "One way"], ["route", "Emergency route"]]],
	["Things", [["stage", "Stage"], ["stall", "Row of stalls"], ["tent", "Tent roof"], ["service", "Service"], ["note", "Note"]]],
	["", [["measure", "Measure"]]]]
const HEATS := [["1", "Crowding now"], ["2", "Highest crowding"], ["3", "How long too tight"], ["4", "Most used ways"], ["0", "Nothing"]]
const MODES := [["0", "in their clothes"], ["2", "by crowding"], ["1", "by what they do"], ["9", "hidden"]]
const CREDITS := "Streets, names and places: © OpenStreetMap contributors (ODbL). Buildings: Google Open Buildings (CC BY 4.0), Microsoft building footprints (ODbL). Land: Copernicus DEM (DLR / Airbus, ESA). Trees: Meta and WRI canopy heights (CC BY 4.0). Colours: contains modified Copernicus Sentinel-2 data 2026. Figures: Quaternius (CC0). The people are invented."

var app: Node3D
var root := Control.new()
var title: LineEdit
var run_button: Button
var undo_: Button
var redo_: Button
var top_: Button
var walk_: Button
var inspect: PanelContainer
var timeline: PanelContainer
var legend: PanelContainer
var find: LineEdit
var hits: PanelContainer
var window: Control                            ## the window in the middle, if one is open
var _tools := {}
var _hint: Label
var _hint_box: PanelContainer
var _toast: PanelContainer
var _toast_t := 0.0
var _kinds: VBoxContainer
var _heat: OptionButton
var _mode: OptionButton
var _sun: CheckBox
var _fine: OptionButton
var _key := Control.new()
var _scale := Control.new()
var _bar: Control
var _left: Control
var _list: VBoxContainer                       ## the tools, in a frame that scrolls where the window is low
var _frame: ScrollContainer


func _ready() -> void:
	layer = 5
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Look.theme()
	add_child(root)
	_bar = _top_bar()
	_left = _tool_bar()
	inspect = Inspect.new()
	inspect.app = app
	root.add_child(inspect)
	timeline = Timeline.new()
	timeline.app = app
	root.add_child(timeline)
	_legend()
	_scale.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scale.draw.connect(_draw_scale)
	root.add_child(_scale)
	_hint_box = PanelContainer.new()
	_hint_box.add_theme_stylebox_override("panel", Look.box(Color(0.12, 0.15, 0.20, 0.86), 5, 7))
	_hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint = Look.label("", 12, Color.WHITE)
	_hint_box.add_child(_hint)
	root.add_child(_hint_box)
	_toast = PanelContainer.new()
	_toast.add_theme_stylebox_override("panel", Look.box(Color(0.10, 0.13, 0.18, 0.94), 6, 10))
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_child(Look.label("", 13, Color.WHITE))
	_toast.visible = false
	root.add_child(_toast)
	root.resized.connect(_arrange)
	app.sketch.tool_changed.connect(_tool)
	app.sketch.picked.connect(func() -> void:
		if app.sketch.sel > 0:
			inspect.open("thing")
		elif inspect.tab == "thing":
			inspect.renew())
	app.view.moved.connect(func() -> void: _scale.queue_redraw())
	_arrange()
	_tool()


## the part of the window that shows the map
func room() -> Rect2:
	var s := root.size
	return Rect2(_left.position.x + _left.size.x + 8, 56, s.x - _left.size.x - inspect.size.x - 32, s.y - 56 - timeline.size.y - 16)


func _arrange() -> void:
	var s := root.size
	_bar.position = Vector2(8, 8)
	_bar.size = Vector2(s.x - 16, 40)
	_left.position = Vector2(8, 56)
	_frame.custom_minimum_size.y = minf(_list.get_combined_minimum_size().y, s.y - 56 - 156 - 14)
	_left.reset_size()
	timeline.position = Vector2(8, s.y - 148)
	timeline.size = Vector2(s.x - 16, 140)
	inspect.position = Vector2(s.x - 338, 56)
	inspect.size = Vector2(330, s.y - 56 - 156)
	inspect.custom_minimum_size.x = 330
	legend.reset_size()
	legend.position = Vector2(8, s.y - 156 - legend.size.y)
	if legend.position.y < _left.position.y + _left.size.y + 8:      # no room below the tools: beside them
		legend.position.x += _left.size.x + 8
	_scale.position = Vector2(s.x - 338 - 230, s.y - 156 - 40)
	_scale.size = Vector2(222, 40)
	_place_hint()
	if hits:
		hits.position = Vector2(find.global_position.x, 50)
	if window:
		window.size = s


func _place_hint() -> void:
	_hint_box.reset_size()
	var f := room()
	_hint_box.position = Vector2(f.position.x + (f.size.x - _hint_box.size.x) * 0.5, 62)


# ------------------------------------------------------------------ bars

func _top_bar() -> Control:
	var p := PanelContainer.new()
	var s := Look.box(Look.PANEL, 8, 0, 1, Look.LINE, 6)
	s.content_margin_left = 10
	s.content_margin_right = 6
	s.content_margin_top = 5
	s.content_margin_bottom = 5
	p.add_theme_stylebox_override("panel", s)
	title = Look.text("", func(t: String) -> void:
		app.plan.title = t if t.strip_edges() != "" else "Plan"
		app.commit("Title"), "Name of the plan")
	title.add_theme_font_override("font", Look.font(true))
	title.add_theme_font_size_override("font_size", 14)
	title.custom_minimum_size.x = 200
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_stretch_ratio = 1.2
	find = LineEdit.new()
	find.placeholder_text = "Go to a street or place"
	find.tooltip_text = "A name, or a position from a phone such as 29.2146, 79.5303"
	find.custom_minimum_size.x = 130
	find.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	find.text_changed.connect(_search)
	find.text_submitted.connect(func(_t: String) -> void:
		if hits and hits.has_meta("first"):
			_pick(hits.get_meta("first")))
	find.focus_exited.connect(func() -> void: get_tree().create_timer(0.2).timeout.connect(func() -> void:
		if not find.has_focus():
			_no_hits()))
	undo_ = Look.button("Undo", func() -> void: app.undo(), "quiet", "Ctrl+Z")
	redo_ = Look.button("Redo", func() -> void: app.redo(), "quiet", "Ctrl+Y")
	top_ = Look.button("From above", func() -> void: app.view.top(not app.view.is_top()), "plain", "T")
	walk_ = Look.button("Walk", func() -> void: app.walk(), "plain", "V: go down to the street. W A S D or arrows, right button to look round")
	run_button = Look.button("Run", func() -> void: app.start(), "primary", "Works out what happens with this plan (F5)")
	p.add_child(Look.row([title, Look.button("Plans", func() -> void: plans(), "quiet", "Examples, your own plans, a new one"), Look.button("Save", func() -> void: app.save(), "quiet", "Ctrl+S"), undo_, redo_, _line(), find, top_, walk_, _line(),
		Look.button("Report", func() -> void: app.report(), "quiet", "A page to read, print or send, with pictures and tables"), Look.button("Help", func() -> void: help(), "quiet", "F1"), run_button], 5))
	root.add_child(p)
	return p


func _line() -> Control:
	var c := ColorRect.new()
	c.color = Look.LINE
	c.custom_minimum_size = Vector2(1, 20)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return c


func _tool_bar() -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Look.box(Look.PANEL, 8, 6, 1, Look.LINE, 6))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.custom_minimum_size.x = 150
	for g: Array in TOOLS:
		if g[0] != "":
			var h := Look.label(g[0], 11, Look.FAINT, true)
			h.custom_minimum_size.y = 20
			h.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			v.add_child(h)
		for t: Array in g[1]:
			var b := Look.button(t[1], func() -> void: app.sketch.tool = t[0], "quiet", Plan.TYPES[t[0]].tip if Plan.TYPES.has(t[0]) else "")
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.toggle_mode = true
			b.icon = _chip(Look.TYPE_COLOR.get(t[0], Color("8b93a0")))
			b.add_theme_constant_override("h_separation", 8)
			v.add_child(b)
			_tools[t[0]] = b
			if t[0] == "service":
				_kinds = VBoxContainer.new()
				_kinds.add_theme_constant_override("separation", 0)
				_kinds.visible = false
				v.add_child(_kinds)
	_list = v
	_frame = ScrollContainer.new()
	_frame.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_frame.add_child(v)
	p.add_child(_frame)
	root.add_child(p)
	return p


static func _chip(c: Color) -> ImageTexture:
	var im := Image.create(9, 9, false, Image.FORMAT_RGBA8)
	im.fill(c)
	return ImageTexture.create_from_image(im)


func _tool() -> void:
	for t: String in _tools:
		_tools[t].set_pressed_no_signal(t == app.sketch.tool)
	var had := _kinds.visible
	_kinds.visible = app.sketch.tool == "service"
	if _kinds.visible and not had:                          # and the list where one can see it
		get_tree().create_timer(0.05).timeout.connect(func() -> void: _frame.scroll_vertical = int(_tools.service.position.y))
	for c in _kinds.get_children():
		c.queue_free()
	if _kinds.visible:
		for k: String in Plan.SERVICES:
			var b := Look.button("      " + Plan.SERVICES[k].name, func() -> void:
				app.sketch.kinds.service = k
				_tool(), "quiet")
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_font_size_override("font_size", 12)
			b.toggle_mode = true
			b.clip_text = true
			b.set_pressed_no_signal(app.sketch.kinds.service == k)
			_kinds.add_child(b)
	_left.reset_size.call_deferred()
	_arrange.call_deferred()


func _legend() -> void:
	legend = PanelContainer.new()
	legend.add_theme_stylebox_override("panel", Look.box(Look.PANEL, 8, 9, 1, Look.LINE, 6))
	_heat = Look.pick(HEATS, "0", func(v: String) -> void: app.set_heat(int(v)))
	_mode = Look.pick(MODES, "0", func(v: String) -> void: app.set_mode(int(v)))
	_key.custom_minimum_size = Vector2(216, 0)
	_key.draw.connect(_draw_key)
	var names := Look.check("Street names", true, func(v: bool) -> void: app.names.on = v)
	_sun = Look.check("Real daylight", false, func(v: bool) -> void: app.real_light = v)
	_sun.tooltip_text = "As light or dark as it is at the time shown; otherwise it is always day."
	_fine = Look.pick([["2", "fine"], ["1", "medium"], ["0", "fast"]], str(app.tier), func(v: String) -> void: app.set_quality(int(v)))
	legend.add_child(Look.col([Look.field("Ground", _heat, 156), _key, Look.field("People", _mode, 156), Look.field("Picture", _fine, 156, "Fine needs a good graphics card. Choose fast if the map moves jerkily. The numbers are the same with each of them."), Look.row([names, _sun], 10)], 5))
	root.add_child(legend)


func set_view(heat: int, mode: int) -> void:
	for q: Array in [[_heat, heat], [_mode, mode], [_fine, app.tier]]:
		for k in q[0].item_count:
			if q[0].get_item_metadata(k) == str(q[1]):
				q[0].select(k)
	_key.custom_minimum_size.y = 0.0 if heat == 0 and mode != 1 else (34.0 if heat == 0 or mode != 1 else 52.0)
	_key.queue_redraw()
	_arrange.call_deferred()


func _draw_key() -> void:
	var f := Look.font()
	var y := 0.0
	var w := _key.size.x
	var bands := func(cols: Array, texts: Array, note: String) -> void:
		var n := cols.size()
		for k in n:
			_key.draw_rect(Rect2(w * k / n, y + 13, w / n - 2.0, 9), cols[k])
			var s := f.get_string_size(texts[k], 0, -1, 10).x
			_key.draw_string(f, Vector2(w * (k + 0.5) / n - s * 0.5 - 1.0, y + 33), texts[k], 0, -1, 10, Look.DIM)
		_key.draw_string(f, Vector2(0, y + 9), note, 0, -1, 10, Look.DIM)
	match app.heat:
		1: bands.call(Look.BANDS, ["to 1", "2", "3", "4", "5", "more"], "People per square metre, at this moment")
		2: bands.call(Look.BANDS, ["to 1", "2", "3", "4", "5", "more"], "People per square metre, the most there ever was")
		3: bands.call(Look.BANDS.slice(2), ["under 1 min", "5 min", "15 min", "longer"], "How long above %.1f people per m²" % float(app.plan.get("limit", 4.0)))
		4:
			for k in 24:
				_key.draw_rect(Rect2(w * k / 24.0, y + 13, w / 24.0 + 0.5, 9), Color(0.60, 0.80, 0.93).lerp(Color(0.01, 0.06, 0.25), k / 23.0).linear_to_srgb())
			_key.draw_string(f, Vector2(0, y + 9), "Where people walked and stood", 0, -1, 10, Look.DIM)
			_key.draw_string(f, Vector2(0, y + 33), "a few", 0, -1, 10, Look.DIM)
			_key.draw_string(f, Vector2(w - 30, y + 33), "many", 0, -1, 10, Look.DIM)
	if app.heat > 0:
		y += 38.0
	if app.mode == 1:
		var x := 0.0
		for q: Array in [[Color("2b7de9"), "arriving"], [Color("2ea84f"), "there"], [Color("f08a24"), "leaving"], [Color("d62f27"), "fleeing"]]:
			_key.draw_rect(Rect2(x, y + 2, 8, 8), q[0])
			_key.draw_string(f, Vector2(x + 11, y + 10), q[1], 0, -1, 10, Look.DIM)
			x += 54.0


## how long 50 m are here, and where north is
func _draw_scale() -> void:
	if app.view.walking:
		return
	var k: float = app.view.scale_here()
	var best := 1.0
	for m: float in [2, 5, 10, 20, 50, 100, 200, 500, 1000]:
		if m * k < 130.0:
			best = m
	var f := Look.font(true)
	var w := best * k
	var o := Vector2(_scale.size.x - 44.0 - w, 26)
	for q: Array in [[Color(1, 1, 1, 0.85), 5.0], [Look.INK, 2.0]]:
		_scale.draw_line(o, o + Vector2(w, 0), q[0], q[1])
		_scale.draw_line(o + Vector2(0, -5), o + Vector2(0, 1), q[0], q[1])
		_scale.draw_line(o + Vector2(w, -5), o + Vector2(w, 1), q[0], q[1])
	var t := Look.metres(best).replace(".0", "")
	_scale.draw_string_outline(f, o + Vector2(w * 0.5 - f.get_string_size(t, 0, -1, 11).x * 0.5, -5), t, 0, -1, 11, 5, Color(1, 1, 1, 0.9))
	_scale.draw_string(f, o + Vector2(w * 0.5 - f.get_string_size(t, 0, -1, 11).x * 0.5, -5), t, 0, -1, 11, Look.INK)
	var c := Vector2(_scale.size.x - 18.0, 20)
	var n := Vector2(0, -1).rotated(app.view._y)
	var s := n.orthogonal()
	_scale.draw_circle(c, 15, Color(1, 1, 1, 0.9), true, -1.0, true)
	_scale.draw_colored_polygon(PackedVector2Array([c + n * 12, c + s * 4.5, c - s * 4.5]), Look.BAD)
	_scale.draw_colored_polygon(PackedVector2Array([c - n * 12, c - s * 4.5, c + s * 4.5]), Color("9aa3af"))
	_scale.draw_string(f, c + n * 6 - Vector2(3.5, -4), "N", 0, -1, 9, Color.WHITE)


func _process(dt: float) -> void:
	undo_.disabled = not app.can_undo()
	redo_.disabled = not app.can_redo()
	top_.text = "3D view" if app.view.is_top() else "From above"
	walk_.text = "Back up" if app.view.walking else "Walk"
	run_button.text = "Stop" if app.running() else ("Run again" if app.stale and app.run != null else "Run")
	var h: String = app.sketch.hint() if not app.view.walking else "W A S D or the arrows walk, Shift runs, drag to look round, V goes back up."
	if h != _hint.text:
		_hint.text = h
		_place_hint()
	if _toast_t > 0.0:
		_toast_t -= dt
		_toast.modulate.a = clampf(_toast_t / 0.4, 0.0, 1.0)
		_toast.visible = _toast_t > 0.0


## what is said just now
func note() -> String:
	return (_toast.get_child(0) as Label).text if _toast.visible else ""


func say(text: String, seconds := 4.0) -> void:
	(_toast.get_child(0) as Label).text = text
	_toast.visible = true
	_toast_t = seconds
	_toast.reset_size()
	var f := room()
	_toast.position = Vector2(f.position.x + (f.size.x - _toast.size.x) * 0.5, 104)


# ------------------------------------------------------------------ search

func _no_hits() -> void:
	if hits:
		hits.queue_free()
		hits = null


func _search(t: String) -> void:
	_no_hits()
	var q := t.strip_edges().to_lower()
	if q.length() < 2:
		return
	var out := []
	var pin = Earth.read(t)                                  # a position copied from a phone
	if pin != null and Geo.inside(pin.x, pin.y):
		out.append([-1.0, t.strip_edges(), "position", pin])
	for a: Array in Streets.places:
		var n: String = a[4] if a[4] != "" else a[5]
		var at := n.to_lower().find(q)
		if at < 0 and a[5] != "":
			at = String(a[5]).find(t.strip_edges())
		if at >= 0:
			out.append([(0 if at == 0 else 1) + (0 if a[2] == "place" else 0.5), n, String(a[3]).replace("_", " "), Vector2(a[0], a[1])])
	for k in Streets.names.size():
		var n := String(Streets.names[k])
		if n != "" and n.to_lower().contains(q):
			out.append([0.8, n, "street", k])
	out.sort_custom(func(a, b): return a[0] < b[0])
	if out.is_empty():
		return
	hits = PanelContainer.new()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.custom_minimum_size.x = maxf(find.size.x, 280.0)
	hits.set_meta("first", out[0][3])
	for o: Array in out.slice(0, 9):
		var b := Look.button(o[1], _pick.bind(o[3]), "quiet")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(Look.row([b, Look.label(o[2], 11, Look.FAINT)]))
	hits.add_child(v)
	hits.position = Vector2(find.global_position.x, 50)
	root.add_child(hits)


func _pick(to: Variant) -> void:
	_no_hits()
	find.text = ""
	find.release_focus()
	if to is Vector2:
		app.fly(to, 260.0)
		return
	var at = app.street_at(int(to))
	if at != null:
		app.fly(at, 320.0)


# ------------------------------------------------------------------ windows

func close() -> void:
	if window:
		window.queue_free()
		window = null
		app.view.hands_off = false


## a window in the middle; returns the box to fill
func _open(head: String, wide: float, high: float) -> VBoxContainer:
	close()
	window = Control.new()
	window.size = root.size
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.08, 0.12, 0.42)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			close())
	window.add_child(dim)
	var mid := CenterContainer.new()
	mid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_child(mid)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Look.box(Look.PANEL, 10, 18, 0, Look.LINE, 24))
	mid.add_child(p)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.custom_minimum_size = Vector2(minf(wide, root.size.x - 80), minf(high, root.size.y - 130))
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_right", 12)
	m.add_child(body)
	s.add_child(m)
	p.add_child(Look.col([Look.row([Look.label(head, 18, Look.INK, true), Look.space(), Look.button("Close", close, "quiet", "Esc")]), s], 10))
	root.add_child(window)
	app.view.hands_off = true
	return body


func plans() -> void:
	var b := _open("Plans", 780, 560)
	b.add_child(Look.label("Plan an event on the real map of Haldwani, 28 by 19 kilometres from Kathgodam to Lalkuan. Start with an example or with an empty plan at the place you are looking at.", 13, Look.DIM, false, true))
	b.add_child(Look.row([Look.button("New plan here", func() -> void: app.ask_first(func() -> void: app.fresh()), "primary"), Look.button("Open a file …", func() -> void: app.ask_first(func() -> void: app.open_file())), Look.button("Save under another name …", func() -> void: app.save_as()), Look.space(), Look.button("Folder with my plans", func() -> void: OS.shell_open(app.folder("plans")), "quiet")]))
	b.add_child(Look.head("Examples"))
	b.add_child(Look.label("Real places, invented events: none of these is an official plan.", 12, Look.DIM))
	for f: String in _files(Plan.EXAMPLES):
		b.add_child(_card(Plan.read(f), f, false))
	b.add_child(Look.head("My plans"))
	var own := _files(app.folder("plans", false))
	if own.is_empty():
		b.add_child(Look.label("Nothing saved yet.", 12, Look.DIM))
	for f: String in own:
		b.add_child(_card(Plan.read(f), f, true))


static func _files(dir: String) -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".json"):
			out.append(dir.path_join(f))
	out.sort()
	return out


func _card(p: Dictionary, path: String, own: bool) -> Control:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", Look.box(Look.SOFT, 6, 10))
	if p.is_empty():
		c.add_child(Look.label("%s can't be read." % path.get_file(), 12, Look.DIM))
		return c
	var v := Look.col([Look.label(p.title, 14, Look.INK, true), Look.label("%s people, %s to %s. %s" % [Look.num(p.people.count), Look.clock(p.people.from), Look.clock(p.people.end if p.people.leave == "end" else p.people.to), _short(p.note, 420)], 12, Look.DIM, false, true)], 2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var open_ := Look.button("Open", func() -> void: app.ask_first(func() -> void: app.open(Plan.read(path), path if own else "")), "primary")
	open_.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row := [v, open_]
	if own:
		var bin := Look.button("Delete", func() -> void: ask("Delete the plan \"%s\"? It goes to the recycle bin." % p.title, [["Delete", func() -> void:
			OS.move_to_trash(ProjectSettings.globalize_path(path))
			plans(), "danger"], ["Keep it", func() -> void: plans(), "plain"]]), "quiet")
		bin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.append(bin)
	c.add_child(Look.row(row, 8))
	return c


## at most so many letters, whole words
static func _short(t: String, most: int) -> String:
	return t if t.length() <= most else t.left(t.rfind(" ", most - 1)).rstrip(",;:.–- ") + " …"


## a question with buttons: [[text, call, kind], ...]
func ask(text: String, answers: Array) -> void:
	var b := _open("", 420, 110)
	b.add_child(Look.label(text, 14, Look.INK, false, true))
	var l := []
	for a: Array in answers:
		l.append(Look.button(a[0], func() -> void:
			close()
			a[1].call(), a[2]))
	b.add_child(Look.row(l, 8))


func help() -> void:
	var b := _open("Help", 820, 600)
	var part := func(h: String, lines: Array) -> void:
		b.add_child(Look.head(h))
		for l: String in lines:
			b.add_child(Look.label(l, 13, Look.INK, false, true))
	part.call("In five steps", [
		"1.  Go to the place: search it at the top, or drag the map. Then Plans, New plan here.",
		"2.  Draw the event area, the place where people want to be (audience, food, prayer …), at least one gate, and the points where people arrive.",
		"3.  On the right, under Event, say how many people come and when. The quick check tells you at once what can't work.",
		"4.  Press Run. Thousands of people now walk through your plan. Watch them, or drag along the timeline.",
		"5.  Read the results, change the plan, run it again: the numbers of the run before stay beside the new ones. Then make an evacuation test, try the same plan on other days, and save the report."])
	b.add_child(Look.head("Mouse and keys"))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 3)
	for k: Array in [["Left button", "pick, draw, move the map"], ["Right button", "turn the view, end a line"], ["Wheel", "zoom"], ["W A S D, arrows", "move the map"], ["Q E", "turn the map"], ["T", "from above and back"], ["V", "walk through the plan"], ["F", "show the whole plan"], ["Space", "play and pause"],
		["F5", "run"], ["Enter, double-click", "finish a line or area"], ["Esc", "stop drawing, let go"], ["Del", "delete the selected thing"], ["Ctrl+D", "copy it"], ["R", "turn it"], ["Shift", "right angles; keep the tool"], ["Ctrl+Z, Ctrl+Y", "undo, redo"], ["Ctrl+S", "save"]]:
		g.add_child(Look.label(k[0], 12, Look.INK, true))
		g.add_child(Look.label(k[1], 12, Look.DIM))
	b.add_child(g)
	part.call("How people behave here", [
		"Every person has their own speed (healthy adults about 1.3 m/s, children and older people slower), their own patience and, if they come with others, a group that stays together. They see walls, barriers and other people, choose the way that takes the least time, slow down when it gets full and queue at a check.",
		"How fast they walk at which density follows published measurements (Weidmann 1993), openings let through no more than the 82 people per metre and minute of the Green Guide. Several of the tests that the RiMEA guideline asks of crowd models are part of this program's own tests; the report lists the results.",
		"When people come and which way they turn is partly chance. The same plan with the same chance number gives the same day again; another number gives another day. So a number close to a limit says little after one run: Try other days, in the results, shows how far it swings."])
	part.call("What it can't tell you", [
		"This is a planning aid, not a certified safety check and not a permission. It doesn't know rumours, rain, heat, fire and smoke, fights, or what a loudspeaker says. Real crowds can behave worse than calculated ones.",
		"The map comes from satellite data and OpenStreetMap: walls, steps, drains, parked vehicles and slopes may be missing or different. Walk the ground and measure gates before you rely on a plan, and work the plan out with police, fire service, hospital and the event's safety officer."])
	b.add_child(Look.head("Where the limits come from"))
	for k: String in Results.SOURCES:
		var s: Array = Results.SOURCES[k]
		var l := Look.button(s[0], func() -> void: OS.shell_open(s[1]), "quiet", s[1])
		l.alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.clip_text = true
		b.add_child(l)
	part.call("Map and figures", [CREDITS])
