extends PanelContainer
## The panel on the right: the numbers of the event, the selected thing, the results.

const Plan := preload("res://scripts/plan/plan.gd")
const Look := preload("res://scripts/plan/look.gd")
const Results := preload("res://scripts/plan/results.gd")
const Land := preload("res://scripts/plan/land.gd")
const Earth := preload("res://scripts/plan/earth.gd")

signal shut                                    ## its own Close was pressed, see closable()

var app: Node3D
var tab := "event"
var _tabs := {}
var _body := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _live := {}                                ## labels that change while a plan is being worked out
var _late := false
var _close: Button


func _ready() -> void:
	add_theme_stylebox_override("panel", Look.box(Look.PANEL, 8, 0, 1, Look.LINE, 6))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	for t: Array in [["event", "Event"], ["thing", "Things"], ["results", "Results"]]:
		var b := Button.new()
		b.text = t[1]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(open.bind(t[0]))
		row.add_child(b)
		_tabs[t[0]] = b
	_close = Look.button("Close", func() -> void: shut.emit(), "quiet")
	_close.visible = false
	row.add_child(_close)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 7)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k: Array in [["left", 14], ["right", 14], ["top", 8], ["bottom", 14]]:
		m.add_theme_constant_override("margin_" + k[0], k[1])
	m.add_child(_body)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(m)
	add_child(Look.col([row, _scroll], 0))
	open("event")


func open(t: String) -> void:
	var other := t != tab
	tab = t
	for k: String in _tabs:
		var on := k == tab
		var b: Button = _tabs[k]
		var s := Look.box(Look.PANEL if on else Look.SOFT, 0, 9, 0)
		s.corner_radius_top_left = 8 if k == "event" else 0
		s.corner_radius_top_right = 8 if k == "results" else 0
		s.border_width_bottom = 2
		s.border_color = Look.ACCENT if on else Look.LINE
		for q in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(q, s)
		b.add_theme_font_override("font", Look.font(on))
		b.add_theme_color_override("font_color", Look.INK if on else Look.DIM)
	renew()
	if other:
		_scroll.scroll_vertical = 0


## builds the panel again, once, when nobody is in the middle of something
func renew() -> void:
	if _late:
		return
	_late = true
	(func() -> void:
		_late = false
		_build()).call_deferred()


func _build() -> void:
	if app.plan.is_empty():
		return
	var at := _scroll.scroll_vertical
	_live.clear()
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	match tab:
		"event": _event()
		"thing": _thing()
		"results": _results()
	if app.locked:
		_lock(_body)
	(func() -> void: _scroll.scroll_vertical = at).call_deferred()


## where it lies over the map (phones)
func closable(on: bool) -> void:
	_close.visible = on


## the browser version: every number can be read, none can be changed
func _lock(c: Control) -> void:
	for q in c.get_children():
		if q is LineEdit or q is TextEdit:
			q.editable = false
			q.focus_mode = Control.FOCUS_NONE
			q.selecting_enabled = false
			q.add_theme_color_override("font_uneditable_color" if q is LineEdit else "font_readonly_color", Look.INK)
		elif q is OptionButton or q is CheckBox:
			q.disabled = true
		elif q is HSlider:
			q.editable = false
		if q is Control:
			_lock(q)


func _add(c: Control) -> void:
	_body.add_child(c)


func _head(t: String) -> void:
	if _body.get_child_count() > 0:
		var g := Control.new()
		g.custom_minimum_size.y = 4
		_add(g)
	_add(Look.head(t))


func _text(t: String, c := Look.DIM, size_ := 12) -> void:
	_add(Look.label(t, size_, c, false, true))


# ------------------------------------------------------------------ the event

func _event() -> void:
	var p: Dictionary = app.plan
	var w: Dictionary = p.people
	var put := func(d: Dictionary, k: String, what: String) -> Callable:
		return func(v) -> void:
			d[k] = v
			app.commit(what)
	var part := func(v: float) -> String: return "%d %%" % roundi(v * 100.0)
	_head("How many people, and when")
	_add(Look.field("People expected", Look.number(w.count, 0, 100000, 1, func(v: float) -> void:
		w.count = int(v)
		app.commit("People")), 110, "Everybody who comes in the course of the event. Up to 100,000."))
	_add(Look.field("Date", Look.text(String(p.get("date", "")), put.call(p, "date", "Date"), "for the report"), 150))
	_add(Look.field("Arrive between", Look.row([_time(w, "from"), Look.label("and", 13, Look.DIM), _time(w, "to")]), 150))
	_add(Look.field("Most of them", Look.slider(w.rush, 0.05, 0.95, 0.05, func(v: float) -> String: return "early" if v < 0.3 else ("late" if v > 0.7 else "halfway"), put.call(w, "rush", "Arrivals")), 150, "When the most people arrive: soon after the first ones, halfway or shortly before the last."))
	_add(Look.field("Already there", Look.slider(w.inside, 0.0, 1.0, 0.05, part, put.call(w, "inside", "Already there")), 150, "The share of people who are on the ground when the calculation starts."))
	_add(Look.field("They leave", Look.pick([["end", "at the end"], ["stay", "after a while"]], w.leave, func(v: String) -> void:
		w.leave = v
		app.commit("Leaving")), 150))
	if w.leave == "end":
		_add(Look.field("The event ends at", _time(w, "end"), 72))
		_add(Look.field("They set off within", Look.number(w.within, 1, 240, 1, put.call(w, "within", "Leaving"), " min"), 90, "How long it takes until everybody has decided to go. Not how long the way out takes: that is worked out."))
		_add(Look.field("Leave earlier", Look.slider(w.early, 0.0, 0.8, 0.05, part, put.call(w, "early", "Leaving early")), 150))
	else:
		_add(Look.field("They stay", Look.row([Look.number(w.stay[0], 1, 1000, 1, func(v: float) -> void:
			w.stay = [v, maxf(v, float(w.stay[1]))]
			app.commit("Stay")), Look.label("to", 13, Look.DIM), Look.number(w.stay[1], 1, 1000, 1, func(v: float) -> void:
			w.stay = [minf(v, float(w.stay[0])), v]
			app.commit("Stay"), " min")]), 150))
	_head("Who comes")
	_add(Look.field("In families and groups", Look.slider(w.families, 0.0, 1.0, 0.05, part, put.call(w, "families", "Groups")), 150, "They walk together, no faster than their slowest."))
	_add(Look.field("Children", Look.slider(w.kids, 0.0, 0.6, 0.02, part, put.call(w, "kids", "Children")), 150))
	_add(Look.field("Older people", Look.slider(w.old, 0.0, 0.8, 0.02, part, put.call(w, "old", "Older people")), 150))
	_head("How it is worked out")
	_add(Look.field("Starts at", _time(p, "start"), 72, "The first minute of the calculation."))
	_add(Look.field("Too tight above", Look.number(p.limit, 1.0, 7.0, 0.1, put.call(p, "limit", "Limit"), " per m²"), 110, "Spots with more people per square metre than this are reported. 4 is a usual limit for people who move."))
	_add(Look.field("People know about jams", Look.slider(p.aware, 0.0, 1.0, 0.1, part, put.call(p, "aware", "Signs")), 150, "Signs, stewards and announcements lead people around jams. 0 % = everybody takes the shortest way."))
	_add(Look.field("Chance", Look.number(p.seed, 1, 9999, 1, func(v: float) -> void:
		p.seed = int(v)
		app.commit("Chance"), ""), 72, "Another number gives another day with the same plan. The same number always gives the same result."))
	_head("Quick check before a run")
	var l: Array = app.checks()
	if l.is_empty():
		_text("Nothing to check yet.")
	for f: Dictionary in Results.sorted(l):
		_add(_finding(f))
	var room := Results.capacity(app.plan, app.land.reach)
	if not room.is_empty():
		_head("How many people it can take")
		_text("About %s at the same time. The lowest number counts, as the Green Guide says:" % Look.num(floorf(room.n / 10.0) * 10.0), Look.INK, 13)
		for q: Dictionary in room.rows:
			_info(q.name, Look.num(q.n))
			_text(q.text, Look.FAINT, 11)
	_head("Nearest real help")
	for h: Array in Results.help(Plan.v(p.at)):
		var b := Look.button("%s: %s" % [h[0], h[1]], func() -> void: app.fly(h[3], 220.0), "quiet", "Show it on the map")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_add(Look.row([b, Look.label(Look.metres(h[2]), 12, Look.DIM)]))
	_text("As the crow flies, from the map data (OpenStreetMap).", Look.FAINT, 11)
	_head("Notes for the report")
	var e := TextEdit.new()
	e.text = p.note
	e.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	e.custom_minimum_size.y = 84
	e.add_theme_font_size_override("font_size", 12)
	e.focus_exited.connect(func() -> void:
		if e.text != p.note:
			p.note = e.text
			app.commit("Note"))
	_add(e)


func _time(d: Dictionary, k: String) -> LineEdit:
	var e := Look.time(d[k], func(v: float) -> void:
		if k != "start" and v < float(app.plan.start) - 6.0:        # after midnight
			v += 24.0
		d[k] = v
		app.commit("Time"))
	e.custom_minimum_size.x = 58
	return e


## a sign, a title, a sentence. A click shows the place and the moment
func _finding(f: Dictionary) -> Control:
	var p := PanelContainer.new()
	var has: bool = f.get("at") != null
	var s := Look.box(Look.SOFT, 6, 8)
	p.add_theme_stylebox_override("panel", s)
	var m := Look.mark(f.state, 16)
	m.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var body := Look.col([Look.label(f.title, 13, Look.INK, true, true), Look.label(f.text, 12, Look.DIM, false, true)], 1)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if has:
		body.add_child(Look.label("Show it", 12, Look.ACCENT, true))
		p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		p.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				app.fly(f.at, 70.0, f.get("when", -1.0)))
		p.mouse_entered.connect(func() -> void: s.bg_color = Color("e6ecf5"))
		p.mouse_exited.connect(func() -> void: s.bg_color = Look.SOFT)
	p.add_child(Look.row([m, body], 8))
	return p


# ------------------------------------------------------------------ things

func _thing() -> void:
	var i := Plan.find(app.plan, app.sketch.sel)
	if i.is_empty():
		_head("Everything on the map")
		if app.plan.items.is_empty():
			_text("Nothing yet. Pick a tool on the left and draw: first the event area, a place to be, a gate and an arrival point.")
			return
		for t: String in ["area", "place", "gate", "home", "stage", "stall", "tent", "fence", "street", "oneway", "route", "service", "note"]:
			for q: Dictionary in app.plan.items:
				if q.type != t:
					continue
				var b := Look.button(Plan.title_of(q), func() -> void:
					app.sketch.select(int(q.id))
					app.fly(Plan.centre(Plan.line(q)), -1.0), "quiet")
				b.alignment = HORIZONTAL_ALIGNMENT_LEFT
				b.clip_text = true
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var c := ColorRect.new()
				c.color = Look.TYPE_COLOR[t]
				c.custom_minimum_size = Vector2(9, 9)
				c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				_add(Look.row([c, b, Look.label(Plan.TYPES[t].name if Plan.title_of(q) != Plan.TYPES[t].name else "", 11, Look.FAINT)]))
		return
	var set_ := func(k: String) -> Callable:
		return func(v) -> void:
			i[k] = v
			app.commit("Changed: %s" % Plan.title_of(i))
	_head(Plan.TYPES[i.type].name)
	_text(Plan.TYPES[i.type].tip)
	_add(Look.field("Name", Look.text(i.name, set_.call("name"), Plan.title_of(i)), 200))
	var l := Plan.line(i)
	match i.type:
		"area":
			_add(Look.field("Border", Look.pick([["fence", "Barrier all around"], ["walls", "Walls that are there"], ["open", "Open on all sides"]], "open" if not i.get("fenced", true) else ("walls" if i.get("walls", false) else "fence"), func(v: String) -> void:
				i.fenced = v != "open"
				i.walls = v == "walls"
				app.commit("Border")), 190, "Barrier: people get in and out only at gates. Walls that are there: the same, but the real walls and houses close it off, no barrier is put up. Open: people come from everywhere."))
			if i.get("fenced", true) and i.get("walls", false):
				_text("No barrier is put up here. Check on site that the walls really are closed; where they aren't, people get in.")
			_info("Size", "%s m²" % Look.num(absf(Plan.size_of(l))))
			_info("Border", Look.metres(Results.length(l) + l[-1].distance_to(l[0])))
		"fence":
			_info("Length", Look.metres(Results.length(l)))
		"gate":
			_add(Look.field("Use", Look.pick([["in", "Way in"], ["out", "Way out"], ["both", "In and out"], ["alarm", "Emergency only"]], i.mode, func(v: String) -> void:
				i.mode = v
				app.sketch.kinds.gate = v
				app.commit("Gate")), 170))
			if i.mode in ["in", "both"]:
				_add(Look.field("Check", Look.pick([["none", "None, open"], ["ticket", "Ticket"], ["bag", "Metal detector, bags"], ["search", "Search by hand"]], i.get("check", "none"), set_.call("check")), 170))
				if i.get("check", "none") != "none":
					_add(Look.field("Lanes", Look.number(i.get("lanes", 1), 1, 60, 1, func(v: float) -> void:
						i.lanes = int(v)
						app.commit("Lanes")), 70, "People who are checked at the same time, side by side."))
					_add(Look.field("Seconds per person", Look.number(float(i.get("secs", Plan.CHECKS[i.check])), 1.0, 120.0, 0.5, set_.call("secs")), 70))
			var a := l[0]
			var b := l[-1]
			_add(Look.field("Width", Look.number(snappedf(a.distance_to(b), 0.1), 0.8, 80.0, 0.1, func(v: float) -> void:
				var m := (a + b) * 0.5
				var x := (b - a).normalized() * v * 0.5
				i.p = [[snappedf(m.x - x.x, 0.01), snappedf(m.y - x.y, 0.01)], [snappedf(m.x + x.x, 0.01), snappedf(m.y + x.y, 0.01)]]
				app.commit("Width"), " m"), 80))
			for g: Dictionary in Plan.gates(app.plan):
				if int(g.id) == int(i.id):
					_info("Lets through at most", "%s a minute" % Look.num(Plan.most(g)))
					if g.service > 0.0 and g.w / g.lanes < 0.75:
						_text("Each lane is only %.2f m wide. Fewer lanes or a wider gate would be better: 0.75 m is the least." % (g.w / g.lanes), Look.BAD)
			_add(Look.check("Turned round (in and out swapped)", i.get("flip", false), set_.call("flip")))
		"place":
			var opts := []
			for k: String in Plan.PLACES:
				opts.append([k, Plan.PLACES[k].name])
			_add(Look.field("What for", Look.pick(opts, i.kind, func(v: String) -> void:
				i.kind = v
				app.sketch.kinds.place = v
				for k in ["stay", "comfort", "pull"]:
					var q = Plan.PLACES[v][k]
					i[k] = q.duplicate() if q is Array else q
				app.commit("Place")), 170))
			var m2 := absf(Plan.size_of(l))
			_add(Look.field("People like it up to", Look.number(i.comfort, 0.3, 6.0, 0.1, set_.call("comfort"), " per m²"), 110, "When it gets fuller than this, people stop at the edge or go somewhere else."))
			_add(Look.field("How many it attracts", Look.number(i.pull, 0.1, 50.0, 0.1, set_.call("pull")), 70, "Compared with the other places: twice the number attracts twice as many people."))
			if i.kind != "show":
				_add(Look.field("They stay", Look.row([Look.number(i.stay[0], 1, 600, 1, func(v: float) -> void:
					i.stay = [v, maxf(v, float(i.stay[1]))]
					app.commit("Stay")), Look.label("to", 13, Look.DIM), Look.number(i.stay[1], 1, 600, 1, func(v: float) -> void:
					i.stay = [minf(v, float(i.stay[0])), v]
					app.commit("Stay"), " min")]), 150))
			else:
				_text("The audience stays until the end, or until it's time for them to go.")
			_info("Size", "%s m²" % Look.num(m2))
			_info("Room for", "%s people at %.1f per m²" % [Look.num(m2 * float(i.comfort)), i.comfort])
			_info("At most (4.7 per m²)", "%s people" % Look.num(m2 * Results.STAND))
		"home":
			var all := 0.0
			for q: Dictionary in Plan.homes(app.plan):
				all += q.share
			_add(Look.field("Share", Look.number(i.share, 0.0, 100.0, 0.1, set_.call("share")), 70, "Compared with the other arrival points: twice the number brings twice as many people."))
			_info("People from here", "%d %%, about %s" % [roundi(100.0 * float(i.share) / maxf(all, 0.001)), Look.num(float(app.plan.people.count) * float(i.share) / maxf(all, 0.001))])
			_add(Look.field("Size", Look.number(i.r, 1.0, 40.0, 0.5, set_.call("r"), " m"), 70, "Radius of the spot where they appear. Bigger lets more arrive at once."))
		"street", "route", "oneway":
			_add(Look.field("Width", Look.number(i.get("w", 6.0), 1.0, 40.0, 0.5, set_.call("w"), " m"), 80))
			_info("Length", Look.metres(Results.length(l)))
			if i.type == "oneway":
				_add(Look.button("Turn the direction round", func() -> void:
					i.p.reverse()
					app.commit("Turned round")))
			if i.type == "route":
				var bl: Array = Results.blocked(i, app.land) if app.land.codes != null else []
				if bl.is_empty():
					_add(_finding({"state": "good", "title": "Free all the way", "text": "Nothing stands in it."}))
				for q: Vector2 in bl.slice(0, 5):
					_add(_finding({"state": "bad", "title": "Something stands in the way", "text": "It is %s." % Results.name_of(app.plan, q, app.world), "at": q}))
		"stage", "tent":
			_add(Look.field("Width", Look.number(i.w, 2.0, 200.0, 0.5, set_.call("w"), " m"), 80))
			_add(Look.field("Depth", Look.number(i.d, 2.0, 200.0, 0.5, set_.call("d"), " m"), 80))
			_angle(i)
			if i.type == "tent":
				_info("Covers", "%s m²" % Look.num(float(i.w) * float(i.d)))
		"stall":
			_add(Look.field("They sell", Look.pick([["food", "Food"], ["shop", "Goods"], ["", "Nothing, it only stands there"]], i.get("sell", ""), func(v: String) -> void:
				i.sell = v
				app.sketch.kinds.stall = v
				app.commit("Stalls")), 170))
			_add(Look.field("Depth", Look.number(i.d, 1.0, 12.0, 0.5, set_.call("d"), " m"), 80))
			var n := 0
			for r: PackedVector2Array in Plan.stalls(i):
				n += roundi(r[0].distance_to(r[1]) / 3.0)
			_info("Stalls", "%d, 3 m wide" % n)
			_text("After every five there is a gap of 3.5 m to walk through, as the NDMA guide asks for.")
			_add(Look.button("Customers on the other side", func() -> void:
				i.side = -int(i.side)
				app.commit("Side")))
		"service":
			var opts := []
			for k: String in Plan.SERVICES:
				opts.append([k, Plan.SERVICES[k].name])
			_add(Look.field("What", Look.pick(opts, i.kind, func(v: String) -> void:
				i.kind = v
				app.sketch.kinds.service = v
				i.erase("n")
				app.commit("Service")), 200))
			if Plan.units(i) > 0:
				_add(Look.field(Plan.UNITS[i.kind][0], Look.number(Plan.units(i), 1, 200, 1, func(v: float) -> void:
					i.n = int(v)
					app.commit("Number")), 80))
				for q: Dictionary in Results.needs(app.plan):
					if q.kind == i.kind:
						_text("All of these together: %d on the plan, %d needed (%s)." % [q.have, q.want, q.text])
			_angle(i)
	var where := Earth.text(Plan.centre(l))
	_add(Look.row([Look.label("Position", 13, Look.DIM), Look.space(), Look.button(where, func() -> void:
		DisplayServer.clipboard_set(where)
		app.ui.say("Copied: %s. Paste it into the map of any phone." % where), "quiet", "Latitude and longitude. A click copies them")]))
	var g := Control.new()
	g.custom_minimum_size.y = 6
	_add(g)
	if app.locked:
		_add(Look.row([Look.button("Show", func() -> void: app.fly(Plan.centre(l), 80.0)), Look.button("Back to the list", func() -> void: app.sketch.select(0), "quiet")]))
		return
	_add(Look.row([Look.button("Copy", func() -> void: app.sketch.copy(), "plain", "Ctrl+D"), Look.button("Show", func() -> void: app.fly(Plan.centre(l), 80.0)), Look.space(), Look.button("Delete", func() -> void: app.sketch.remove(), "danger", "Del")]))


func _angle(i: Dictionary) -> void:
	_add(Look.field("Turned", Look.number(roundf(rad_to_deg(float(i.a))), -180, 180, 1, func(v: float) -> void:
		i.a = deg_to_rad(v)
		app.commit("Turned"), "°"), 70, "R turns it by 15°, Shift+R back."))


func _info(k: String, v: String) -> void:
	var l := Look.label(k, 13, Look.DIM)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add(Look.row([l, Look.label(v, 13)]))


# ------------------------------------------------------------------ results

func _tile(k: String, v: String, under: String, before := "") -> Control:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", Look.box(Look.SOFT, 6, 9))
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var l := Look.col([Look.label(k, 11, Look.DIM), Look.label(v, 20, Look.INK, true), Look.label(under, 11, Look.DIM, false, true)], 0)
	if before != "":
		l.add_child(Look.label("before: " + before, 11, Look.ACCENT))
	c.add_child(l)
	return c


func _grid(rows: Array) -> void:
	var g := GridContainer.new()
	g.columns = rows[0].size()
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 4)
	for r in rows.size():
		for c in rows[r].size():
			var l := Look.label(rows[r][c], 11 if r == 0 else 12, Look.DIM if r == 0 else Look.INK, false)
			if c == 0:
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				l.clip_text = true
				l.tooltip_text = rows[r][c]
				l.mouse_filter = Control.MOUSE_FILTER_PASS
			else:
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			g.add_child(l)
	_add(g)


func _results() -> void:
	var run: RefCounted = app.shown
	if run == null:
		_head("No results yet")
		_text("Press Run. The computer then sends everybody through your plan, faster than in real life, and writes down where it gets tight, how long people wait and how fast they get out.")
		_add(Look.button("Run", func() -> void: app.start(), "primary"))
		return
	var evac: bool = run.alarm_at >= 0.0
	if app.stale and not evac:
		_add(_finding({"state": "warn", "title": "The plan has changed since this run", "text": "Run it again to see what your change does."}))
	if not run.done:
		_head("Working it out")
		for k in ["now", "worst"]:
			var l := Look.label("", 13, Look.INK, false, true)
			_live[k] = l
			_add(l)
		_text("You can already watch: press Play or drag along the timeline. The results come when it is finished.")
		_add(Look.button("Stop", func() -> void: app.stop()))
		return
	var f: Dictionary = app.facts_of(run)
	var plan: Dictionary = run.plan
	var clock := func(s: float) -> String: return Look.clock(float(plan.start) + s / 3600.0)
	var b: Dictionary = app.before if not evac else app.before_drill
	var has := not b.is_empty()
	if evac:
		_head("Evacuation test, alarm at %s" % clock.call(run.alarm_at))
		_add(Look.row([_tile("Everybody out after", Results.minutes(f.empty), "%s people inside" % Look.num(f.here), Results.minutes(b.empty) if has else ""), _tile("Fullest spot", "%.1f per m²" % f.worst, f.spot, "%.1f" % b.worst if has else "")]))
	else:
		_head("Results for %s people" % Look.num(run.count))
		_add(Look.row([_tile("Most at the same time", Look.num(f.peak), "on the ground, at %s" % clock.call(f.peak_at), Look.num(b.peak) if has else ""), _tile("Fullest spot", "%.1f per m²" % f.worst, "%s, %s" % [f.spot, clock.call(f.worst_at)], "%.1f" % b.worst if has else "")]))
		_add(Look.row([_tile("Longest queues", Look.num(f.queue), "people waiting at %s" % clock.call(f.queue_at), Look.num(b.queue) if has else ""), _tile("Waiting time", Results.minutes(f.wait95), "one in twenty waits longer", Results.minutes(b.wait95) if has else "")]))
	var swing := {}
	if not app.others.is_empty() and app._more == 0:
		swing = Results.swing(app.run.plan, app.facts_of(app.run), app.facts_of(app.drill) if app.drill != null else {}, app.others)
	_head("What this means")
	for q: Dictionary in Results.sorted(Results.findings(run, f, app.world) + swing.get("finds", []).filter(func(v): return v.evac == evac)):
		_add(_finding(q))
	_days(swing)
	if not evac:
		var into: Array = f.gates.filter(func(g): return g.mode in ["in", "both"])
		var out: Array = f.gates.filter(func(g): return g.mode in ["out", "both"])
		if into.size() > 0:
			_head("Ways in")
			var rows := [["", "people", "a minute", "queue", "wait"]]
			for g: Dictionary in into:
				rows.append([g.name, Look.num(g.in), Look.num(g.best_in), Look.num(g.queue), Results.minutes(g.wait95)])
			_grid(rows)
			_text("A minute: the best five minutes. Wait: one in twenty waits longer.", Look.FAINT, 11)
		if out.size() > 0:
			_head("Ways out")
			var rows := [["", "people", "a minute", "per metre"]]
			for g: Dictionary in out:
				rows.append([g.name, Look.num(g.out), Look.num(g.best_out), "%.0f" % (g.best_out / maxf(g.w, 0.1))])
			_grid(rows)
			_text("Per metre of width and minute; 82 is the most a way out can carry (Green Guide).", Look.FAINT, 11)
		if f.places.size() > 0:
			_head("Places")
			var rows := [["", "most people", "per m²", "at"]]
			for g: Dictionary in f.places:
				rows.append([g.name, Look.num(g.most), "%.1f" % (g.most / maxf(g.m2, 1.0)), clock.call(g.at)])
			_grid(rows)
	else:
		_head("Ways out")
		var rows := [["", "people", "a minute"]]
		for g: Dictionary in f.gates:
			if g.mode in ["out", "both", "alarm"]:
				rows.append([g.name, Look.num(g.out), Look.num(g.best_out)])
		_grid(rows)
	if f.tight.size() > 0:
		_head("Tight spots (above %.1f per m²)" % float(plan.limit))
		for a: Dictionary in f.tight.slice(0, 8):
			_add(_finding({"state": "bad" if a.worst > Results.DANGER else "warn", "title": "%.1f per m² %s" % [a.worst, a.name], "text": "%s to %s%s" % [clock.call(a.from), clock.call(a.to), ", %d times" % a.times if a.times > 1 else ""] if a.to > a.from + 30.0 else "at %s, only for a moment" % clock.call(a.when), "at": a.at, "when": a.when}))
	_add(Look.row([Look.button("Report …" if not app.locked else "Open the report", func() -> void: app.report(), "primary", "Saves everything as a page to read, print or send, with pictures and tables"), Look.space()]))
	_text("Worked out in %s on this computer. A planning aid, not a certified safety check: see Help." % (Look.span(run.spent) if run.spent >= 1.0 else "under a second") if not app.locked else
		"Worked out beforehand with the Windows program. A planning aid, not a certified safety check.", Look.FAINT, 11)


## how far the numbers swing from one day to the next
func _days(swing: Dictionary) -> void:
	_head("On other days")
	if app._more > 0:
		_live.day = Look.label("", 13, Look.INK, false, true)
		_add(_live.day)
		_add(Look.button("Stop", func() -> void: app.stop()))
		return
	var again := false
	if swing.is_empty():
		_text("When people come and where they go is partly chance, so every day turns out a little different. Before you rely on a number, see how far it swings.")
	else:
		_grid([["", "this run", "lowest", "highest"]] + swing.rows)
		_text(swing.text, Look.FAINT, 11)
		again = app.drill != null and app.drill.done and app.others.any(func(q): return absf(q.at - app.drill.alarm_at) > 1.0)      # the evacuation was tested later, or at another time
	if swing.is_empty() or again:
		_add(Look.row([Look.button("Try %d other days" % app.MORE if not again else "With the evacuation test too", func() -> void: app.more(), "", "The same plan with other chance numbers, one after the other%s" % (". Takes about %s" % Look.span(app.run.spent * app.MORE) if app.run.spent > 2.0 else "")), Look.space()]))


func _process(_dt: float) -> void:
	if tab != "results" or _live.is_empty() or app.shown == null:
		return
	if _live.has("day"):
		var n: int = app.MORE - app._more + 1
		_live.day.text = "Working out day %d of %d%s …" % [mini(n, app.MORE), app.MORE, "" if app.trial == null else (", the evacuation" if app.trial.alarm_at >= 0.0 else ", %d %% done" % roundi(app.trial.progress() * 100.0))]
		return
	var run: RefCounted = app.shown
	if run.done:
		renew()
		return
	_live.now.text = "Up to %s, %d %% done. %s people are on the ground, %s wait at the ways in." % [Look.clock(float(run.plan.start) + run.time() / 3600.0), roundi(run.progress() * 100.0), Look.num(run.inside[-1] if run.inside.size() > 0 else 0), Look.num(run.queue[-1] if run.queue.size() > 0 else 0)]
	var top := 0.0
	for v in run.dense:
		top = maxf(top, v)
	_live.worst.text = "Fullest spot so far: %.1f per m²" % top
