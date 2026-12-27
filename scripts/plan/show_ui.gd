extends "res://scripts/plan/ui.gd"
## The panels of the browser version (show.gd): the look and the results of the program, but nothing to draw with. In a small window or on a phone
## only the timeline stays open; results and colours lie over the map when they are asked for.

const PAGE := "https://prometheus5863.github.io/haldwani-crowd-planner/"
const SOURCE := "https://github.com/prometheus5863/downtown-duel"
const LOOKS := [["2", "fine"], ["1", "medium"], ["0", "simple"]]

var compact := false                           ## a phone or a small window
var tall := false                              ## higher than wide
var sheet := ""                                ## compact: what lies over the map: "", results, colours
var picker: OptionButton
var _bars := {}                                ## compact or not -> the bar at the top
var _chips: PanelContainer                     ## compact: the second row
var _knob := {}
var _pad := Control.new()                      ## on a phone, on foot: where the thumb walks
var _thumb := -1
var _first := true
var _again := 0                                ## pictures in which the panels are still put in order: they know their least size a little later


func _ready() -> void:
	super()
	_hint_box.visible = false
	inspect.shut.connect(func() -> void: open_sheet(""))
	_pad.custom_minimum_size = Vector2(132, 132)
	_pad.size = Vector2(132, 132)
	_pad.draw.connect(_draw_pad)
	_pad.gui_input.connect(_on_pad)
	root.add_child(_pad)
	_dress()


func _top_bar() -> Control:
	title = LineEdit.new()                                  # app.gd writes the title of the plan into it
	title.visible = false
	root.add_child(title)
	picker = Look.pick([], "", func(v: String) -> void: app.open_event(int(v)))
	for k in app.EVENTS.size():
		picker.add_item(app.EVENTS[k][1])
		picker.set_item_metadata(k, str(k))
	picker.tooltip_text = "Four invented events at real places"
	picker.add_theme_font_override("font", Look.font(true))
	picker.clip_text = true
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	find = LineEdit.new()
	find.placeholder_text = "Go to a street or place"
	find.custom_minimum_size.x = 150
	find.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	find.text_changed.connect(_search)
	find.text_submitted.connect(func(_t: String) -> void:
		if hits and hits.has_meta("first"):
			_pick(hits.get_meta("first")))
	find.focus_exited.connect(func() -> void: get_tree().create_timer(0.2).timeout.connect(func() -> void:
		if not find.has_focus():
			_no_hits()))
	top_ = Look.button("From above", func() -> void: app.view.top(not app.view.is_top()), "plain", "T")
	walk_ = Look.button("Walk", func() -> void: app.walk(), "plain", "V: go down to the street. W A S D or arrows, right button to look round")
	var name_ := Look.label(NAME, 14, Look.INK, true)
	var wide := _bar_of([name_, _line(), picker, find, top_, walk_, Look.button("Report", func() -> void: app.report(), "quiet", "The page the program writes about this event, with pictures and tables"),
		Look.button("About", func() -> void: help(), "quiet", "What is real here, and what is worked out"), Look.button("Plan your own", func() -> void: program(), "primary", "With the free program for Windows")])
	_bars[false] = wide
	return wide


func _bar_of(l: Array) -> PanelContainer:
	var p := PanelContainer.new()
	var s := Look.box(Look.PANEL, 8, 0, 1, Look.LINE, 6)
	s.content_margin_left = 10
	s.content_margin_right = 6
	s.content_margin_top = 5
	s.content_margin_bottom = 5
	p.add_theme_stylebox_override("panel", s)
	p.add_child(Look.row(l, 5))
	root.add_child(p)
	return p


## no tools here; the second row of the small layout is made in their place
func _tool_bar() -> Control:
	_kinds = VBoxContainer.new()
	_list = _kinds
	_frame = ScrollContainer.new()
	_frame.add_child(_kinds)
	_frame.visible = false
	root.add_child(_frame)
	_chips = PanelContainer.new()
	_chips.add_theme_stylebox_override("panel", Look.box(Look.PANEL, 8, 4, 1, Look.LINE, 6))
	var h := Look.row([], 4)
	for q: Array in [["top", "Above", func() -> void: app.view.top(not app.view.is_top())], ["walk", "Walk", func() -> void: app.walk()], ["colours", "Colours", func() -> void: open_sheet("colours")],
			["results", "Results", func() -> void: open_sheet("results")], ["more", "More", func() -> void: menu()]]:
		var b := Look.button(q[1], q[2], "quiet")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 32
		h.add_child(b)
		_knob[q[0]] = b
	_chips.add_child(h)
	root.add_child(_chips)
	return _frame


func _tool() -> void:
	pass


func _legend() -> void:
	super()
	_sun.visible = false                                    # there is no lamplight in the browser version, so it is always day
	_fine.clear()
	for k in LOOKS.size():
		_fine.add_item(LOOKS[k][1])
		_fine.set_item_metadata(k, LOOKS[k][0])
	for c: Dictionary in _fine.item_selected.get_connections():
		_fine.item_selected.disconnect(c.callable)
	_fine.item_selected.connect(func(k: int) -> void: app.choose_quality(int(_fine.get_item_metadata(k))))


## the window has another size or was turned
func shape(small: bool, high: bool) -> void:
	if small == compact and high == tall and not _first:
		return
	_first = false
	compact = small
	tall = high
	if is_inside_tree():
		_dress()


func _dress() -> void:
	timeline.arrange(compact, compact and tall)
	picker.reparent(_bars[false].get_child(0))
	if compact:
		if not _bars.has(true):
			_bars[true] = _bar_of([])
		picker.reparent(_bars[true].get_child(0))
	else:
		_bars[false].get_child(0).move_child(picker, 2)
		sheet = ""
	_bars[false].visible = not compact
	if _bars.has(true):
		_bars[true].visible = compact
	_bar = _bars[compact]
	_chips.visible = compact
	inspect.closable(compact)
	_arrange()
	_again = 4


func open_sheet(s: String) -> void:
	sheet = "" if s == sheet else s
	if s == "results" and sheet != "":
		inspect.open("results")
	_arrange()


## the part of the window that shows the map
func room() -> Rect2:
	var s := root.size
	if not compact:
		return Rect2(8, 56, s.x - inspect.size.x - 24, s.y - 56 - timeline.size.y - 16)
	var low := timeline.position.y - 8.0
	if tall:
		return Rect2(8, 92, s.x - 16, (inspect.position.y if inspect.visible else low) - 96.0)
	return Rect2(8, 50, (inspect.position.x if inspect.visible else s.x) - 16.0, low - 50.0)


func _arrange() -> void:
	var s := root.size
	if _bar == null or legend == null or _chips == null:
		return
	if not compact:
		_bar.position = Vector2(8, 8)
		_bar.size = Vector2(s.x - 16, 40)
		timeline.position = Vector2(8, s.y - 148)
		timeline.size = Vector2(s.x - 16, 140)
		inspect.visible = true
		inspect.position = Vector2(s.x - 338, 56)
		inspect.size = Vector2(330, s.y - 56 - 156)
		inspect.custom_minimum_size.x = 330
		legend.visible = true
		legend.reset_size()
		legend.position = Vector2(8, s.y - 156 - legend.size.y)
		_scale.visible = true
		_scale.position = Vector2(s.x - 338 - 230, s.y - 156 - 40)
	else:
		var t := 126.0 if tall else 92.0
		inspect.custom_minimum_size.x = 0
		if tall:
			_bar.position = Vector2(6, 6)
			_bar.size = Vector2(s.x - 12, 38)
			_chips.position = Vector2(6, 45)
			_chips.size = Vector2(s.x - 12, 40)
		else:
			_bar.position = Vector2(6, 6)
			_bar.size = Vector2(s.x * 0.42, 38)
			_chips.position = Vector2(s.x * 0.42 + 12, 6)
			_chips.size = Vector2(s.x * 0.58 - 18, 38)
		timeline.reset_size()
		timeline.position = Vector2(6, s.y - t - 6)
		timeline.size = Vector2(s.x - 12, t)
		inspect.visible = sheet == "results"
		legend.visible = sheet == "colours"
		legend.reset_size()
		if tall:
			var high := s.y * 0.44
			inspect.position = Vector2(6, s.y - t - 12 - high)
			inspect.size = Vector2(s.x - 12, high)
			legend.position = Vector2(6, s.y - t - 12 - legend.size.y)
		else:
			inspect.position = Vector2(s.x - minf(330, s.x * 0.45) - 6, 50)
			inspect.size = Vector2(minf(330, s.x * 0.45), s.y - 50 - t - 12)
			legend.position = Vector2(s.x - legend.size.x - 6, 50)
		_scale.visible = sheet == "" and not app.view.walking
		_scale.position = Vector2(s.x - 226, s.y - t - 50)
	_scale.size = Vector2(222, 40)
	_pad.position = Vector2(14, timeline.position.y - 146)
	if hits:
		hits.position = Vector2(find.global_position.x, 50)
	if window:
		window.size = s
	for k: String in _knob:
		_knob[k].add_theme_color_override("font_color", Look.ACCENT if k == sheet else Look.INK)


func _place_hint() -> void:
	pass


func _pick(to: Variant) -> void:
	_no_hits()
	find.text = ""
	find.release_focus()
	app.travel(to)


func chosen(k: int) -> void:
	picker.select(k)


func _process(dt: float) -> void:
	var above: String = "3D view" if app.view.is_top() else "From above"
	var foot: String = "Back up" if app.view.walking else "Walk"
	top_.text = above
	walk_.text = foot
	_knob.top.text = "3D" if app.view.is_top() else "Above"
	_knob.walk.text = foot
	if _again > 0:
		_again -= 1
		_arrange()
	var on_foot: bool = app.view.walking and (compact or DisplayServer.is_touchscreen_available())
	if _pad.visible != on_foot:
		_pad.visible = on_foot
		_arrange()
	if _toast_t > 0.0:
		_toast_t -= dt
		_toast.modulate.a = clampf(_toast_t / 0.4, 0.0, 1.0)
		_toast.visible = _toast_t > 0.0


func say(text: String, seconds := 4.0) -> void:
	var l: Label = _toast.get_child(0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if compact else TextServer.AUTOWRAP_OFF
	l.custom_minimum_size.x = minf(room().size.x - 40.0, 330.0) if compact else 0.0
	super(text, seconds)
	_toast.visible = text != ""
	if compact:
		_toast.position = Vector2(room().get_center().x - _toast.size.x * 0.5, room().position.y + 8.0)


## the first words, when the town stands
func welcome() -> void:
	if DisplayServer.is_touchscreen_available() and compact:
		say("One finger moves the map, two fingers zoom, turn and tilt it.", 9.0)
	else:
		say("Drag to move the map, wheel to zoom, right button to turn. The time runs ten times as fast as in reality.", 9.0)


func on_foot(yes: bool) -> void:
	if not yes:
		say("", 0.0)
	elif DisplayServer.is_touchscreen_available() and compact:
		say("The round pad walks, a finger on the picture turns your head.", 7.0)
	else:
		say("W A S D or the arrow keys walk, drag to look round, V goes back up.", 7.0)


# ------------------------------------------------------------------ on foot with the thumb

func _draw_pad() -> void:
	var o := Vector2(66, 66)
	_pad.draw_circle(o, 62, Color(1, 1, 1, 0.42), true, -1.0, true)
	_pad.draw_arc(o, 62, 0, TAU, 48, Color(0.12, 0.15, 0.20, 0.5), 1.5, true)
	_pad.draw_circle(o + app.view.stick * 38.0, 24, Color(0.12, 0.15, 0.20, 0.72), true, -1.0, true)


func _on_pad(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		app.view.stick = ((e.position - Vector2(66, 66)) / 44.0).limit_length(1.0) if e.pressed else Vector2.ZERO
	elif e is InputEventMouseMotion and app.view.stick != Vector2.ZERO:
		app.view.stick = ((e.position - Vector2(66, 66)) / 44.0).limit_length(1.0)
	_pad.queue_redraw()
	_pad.accept_event()


# ------------------------------------------------------------------ windows

## compact: what doesn't fit into the bar
func menu() -> void:
	var b := _open("Haldwani Crowd Planner", 420, 300)
	for q: Array in [["The report of this event", func() -> void: app.report()], ["About this page", func() -> void: help()], ["Plan your own event", func() -> void: program()]]:
		var c := Look.button(q[0], func() -> void:
			close()
			q[1].call(), "plain")
		c.custom_minimum_size.y = 40
		b.add_child(c)
	b.add_child(Look.label("Real places, invented events. A planning aid, not a certified safety check.", 12, Look.DIM, false, true))


## why nothing can be changed here
func program() -> void:
	var b := _open("Plan your own event", 520, 300)
	for t: String in ["Here you see four examples that were worked out beforehand. To draw a plan of your own, change these ones and send thousands of people through them, take the free program for Windows: the calculation needs a graphics card, a browser can't do it.",
			"Unpack the zip (87 MB) and start the program in it. It needs no installation and no internet. Windows asks once whether you trust it, because it isn't signed: More info, Run anyway."]:
		b.add_child(Look.label(t, 13, Look.INK, false, true))
	var g := Control.new()
	g.custom_minimum_size.y = 4
	b.add_child(g)
	b.add_child(Look.row([Look.button("Download for Windows", func() -> void: OS.shell_open(app.PROGRAM), "primary"), Look.button("Not now", close, "quiet")], 8))


func plans() -> void:
	pass


func help() -> void:
	var b := _open("About this page", 760, 560)
	var part := func(h: String, lines: Array) -> void:
		b.add_child(Look.head(h))
		for l: String in lines:
			b.add_child(Look.label(l, 13, Look.INK, false, true))
	part.call("What you see", ["The real Haldwani, built from open map data: streets, houses, trees and the ground are where they are in reality. The events are invented, none of them is an official plan.",
		"Every person was worked out on their own: how fast they walk, whom they avoid, which gate they take, how long they wait. The colours on the ground show how full it gets. The results on the right are what the program found out."])
	part.call("What to try", ["Drag along the timeline to any moment. Press Evacuation test: the alarm goes, and you see how long it takes until everybody is out. Press Walk to stand among the people. Under Ground, bottom left, choose Highest crowding to see where it was tightest." if not compact else
		"Drag along the timeline to any moment. Press Evacuation test: the alarm goes, and you see how long it takes until everybody is out. Press Walk to stand among the people. Under Colours, choose Highest crowding to see where it was tightest."])
	part.call("Moving", ["Mouse: left button moves the map, right button turns it, wheel zooms. Fingers: one moves the map, two zoom, turn and tilt it. Keys: W A S D or arrows, Q E turn, T from above, V walk, Space stops the time."])
	part.call("How far you can trust it", ["The calculation follows published measurements of how people walk (Weidmann 1993, Green Guide, RiMEA tests). Still, this is a planning aid, not a certified safety check and not a permission. Heights of houses, their colours and many walls are estimated."])
	part.call("Map and figures", [CREDITS])
	b.add_child(Look.row([Look.button("Program and source code", func() -> void: OS.shell_open(SOURCE), "quiet"), Look.space()]))
