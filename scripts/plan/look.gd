extends RefCounted
## How the planner looks: quiet white panels, one blue, plain words. Every control is made here.

const INK := Color("191919")
const DIM := Color("666666")
const FAINT := Color("9a9ea5")
const LINE := Color("e2e5ea")
const PANEL := Color("ffffff")
const SOFT := Color("f3f5f8")
const ACCENT := Color("1b64be")
const SERIES := [Color("257de0"), Color("f47230"), Color("00b894"), Color("f2a600"), Color("ee7fac"), Color("008a17"), Color("6a4ce2"), Color("ec4647")]
const GOOD := Color("0aac23")
const WARN := Color("fbb315")
const SERIOUS := Color("f18a59")
const BAD := Color("dc3c3d")
## people per square metre: below 1, 2, 3, 4, 5 and more (the same in shaders/plan/heat.gdshaderinc)
const BANDS := [Color("b6d5f8"), Color("6aabf1"), Color("f2c744"), Color("f18a1f"), Color("d62f27"), Color("6b0a5e")]
const BAND_NAMES := ["free", "easy", "full", "dense", "tight", "danger"]
const TYPE_COLOR := {"area": Color("a8741a"), "fence": Color("8a6a00"), "gate": Color("1b64be"), "place": Color("2b6fb5"), "home": Color("6a4ce2"), "street": Color("5b6675"), "oneway": Color("00836f"),
	"route": Color("c0342f"), "stage": Color("8d2f3f"), "stall": Color("b35a12"), "tent": Color("8d4a86"), "service": Color("0b7a35"), "note": Color("444444")}
static var _font: SystemFont
static var _bold: SystemFont
static var _web: Font
static var _web_bold: FontVariation


static func font(bold := false) -> Font:
	if _web == null and OS.has_feature("web"):               # a browser has no fonts for us: the one that is built into Godot, and a bolder one made of it
		_web = ThemeDB.fallback_font
		_web_bold = FontVariation.new()
		_web_bold.base_font = _web
		_web_bold.variation_embolden = 0.55
	if _web != null:
		return _web_bold if bold else _web
	if _font == null:
		_font = SystemFont.new()
		_font.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "Arial", "sans-serif"])
		_bold = SystemFont.new()
		_bold.font_names = _font.font_names
		_bold.font_weight = 600
	return _bold if bold else _font


static func box(c: Color, radius := 6, pad := 8, border := 0, bc := LINE, shadow := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	s.set_border_width_all(border)
	s.border_color = bc
	if shadow > 0:
		s.shadow_color = Color(0.05, 0.08, 0.14, 0.16)
		s.shadow_size = shadow
		s.shadow_offset = Vector2(0, 2)
	s.anti_aliasing_size = 0.6
	return s


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 13
	for c in ["Label", "Button", "LineEdit", "CheckBox", "OptionButton", "SpinBox", "TextEdit", "TooltipLabel", "PopupMenu", "MenuButton", "RichTextLabel", "ItemList"]:
		t.set_color("font_color", c, INK)
	for c in ["Button", "OptionButton", "CheckBox", "MenuButton"]:
		for k in ["font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(k, c, INK)
		t.set_color("font_disabled_color", c, FAINT)
	for c in ["Button", "OptionButton", "MenuButton"]:
		var n := box(PANEL, 5, 0, 1)
		n.content_margin_left = 10
		n.content_margin_right = 10
		n.content_margin_top = 4
		n.content_margin_bottom = 4
		t.set_stylebox("normal", c, n)
		var h: StyleBoxFlat = n.duplicate()
		h.bg_color = SOFT
		h.border_color = Color("c9ced6")
		t.set_stylebox("hover", c, h)
		var p: StyleBoxFlat = n.duplicate()
		p.bg_color = Color("dfe8f5")
		p.border_color = ACCENT
		t.set_stylebox("pressed", c, p)
		t.set_stylebox("hover_pressed", c, p)
		var d: StyleBoxFlat = n.duplicate()
		d.bg_color = SOFT
		t.set_stylebox("disabled", c, d)
		var f := box(Color(0, 0, 0, 0), 5, 0, 1, ACCENT)
		f.draw_center = false
		t.set_stylebox("focus", c, f)
	t.set_color("font_color", "OptionButton", INK)
	var e := box(PANEL, 5, 6, 1, Color("cfd4dc"))
	e.content_margin_top = 3
	e.content_margin_bottom = 3
	t.set_stylebox("normal", "LineEdit", e)
	t.set_stylebox("normal", "TextEdit", e)
	var ef: StyleBoxFlat = e.duplicate()
	ef.border_color = ACCENT
	t.set_stylebox("focus", "LineEdit", ef)
	t.set_stylebox("focus", "TextEdit", ef)
	var er: StyleBoxFlat = e.duplicate()
	er.bg_color = SOFT
	t.set_stylebox("read_only", "LineEdit", er)
	t.set_color("caret_color", "LineEdit", INK)
	t.set_color("caret_color", "TextEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", FAINT)
	t.set_color("selection_color", "LineEdit", Color("bcd5f7"))
	t.set_color("selection_color", "TextEdit", Color("bcd5f7"))
	t.set_color("font_selected_color", "LineEdit", INK)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 8, 10, 1, LINE, 6))
	t.set_stylebox("panel", "PopupMenu", box(PANEL, 6, 6, 1, LINE, 8))
	t.set_stylebox("hover", "PopupMenu", box(Color("e4edfc"), 4, 2))
	t.set_color("font_hover_color", "PopupMenu", INK)
	t.set_color("font_disabled_color", "PopupMenu", FAINT)
	t.set_constant("v_separation", "PopupMenu", 6)
	t.set_stylebox("panel", "TooltipPanel", box(Color("26303d"), 5, 7))
	t.set_color("font_color", "TooltipLabel", Color.WHITE)
	var track := box(Color("d9dee6"), 2, 0)
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	t.set_stylebox("slider", "HSlider", track)
	var fill: StyleBoxFlat = track.duplicate()
	fill.bg_color = ACCENT
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	for k in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(k, "HSlider", dot(14, ACCENT if k != "grabber_disabled" else FAINT))
	for s: Array in [["checked", true], ["unchecked", false]]:
		t.set_icon(s[0], "CheckBox", tick(s[1]))
	t.set_stylebox("normal", "CheckBox", box(Color(0, 0, 0, 0), 4, 2))
	t.set_stylebox("hover", "CheckBox", box(SOFT, 4, 2))
	t.set_stylebox("pressed", "CheckBox", box(Color(0, 0, 0, 0), 4, 2))
	t.set_stylebox("hover_pressed", "CheckBox", box(SOFT, 4, 2))
	t.set_stylebox("focus", "CheckBox", StyleBoxEmpty.new())
	for w in ["VScrollBar", "HScrollBar"]:
		var g := box(Color("c3c9d2"), 4, 3)
		t.set_stylebox("scroll", w, box(Color(0, 0, 0, 0), 4, 2))
		for k in ["grabber", "grabber_highlight", "grabber_pressed"]:
			t.set_stylebox(k, w, g)
	t.set_constant("separation", "HBoxContainer", 6)
	t.set_constant("separation", "VBoxContainer", 6)
	var sep := StyleBoxLine.new()
	sep.color = LINE
	t.set_stylebox("separator", "HSeparator", sep)
	return t


## a filled circle with a white rim
static func dot(d: int, c: Color) -> ImageTexture:
	var im := Image.create(d, d, false, Image.FORMAT_RGBA8)
	for y in d:
		for x in d:
			var l := Vector2(x + 0.5 - d * 0.5, y + 0.5 - d * 0.5).length()
			im.set_pixel(x, y, Color(1, 1, 1, clampf(d * 0.5 - l + 0.5, 0, 1)).blend(Color(c, clampf(d * 0.5 - 2.0 - l + 0.5, 0, 1))))
	return ImageTexture.create_from_image(im)


static func tick(on: bool) -> ImageTexture:
	var im := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var q := Vector2(absf(x - 7.5), absf(y - 7.5))
			var edge := maxf(q.x, q.y)
			var c := Color(0, 0, 0, 0)
			if edge <= 7.5 and q.length() < 9.6:
				c = ACCENT if on else (Color("9aa3af") if edge > 6.4 else Color.WHITE)
			if on:
				var a := absf((x - 4.0) - (y - 8.0)) if x <= 6 else absf((x - 6.0) + (y - 10.0))
				if (x >= 3 and x <= 6 and a < 1.2) or (x >= 6 and x <= 12 and a < 1.2):
					c = Color.WHITE
			im.set_pixel(x, y, c)
	return ImageTexture.create_from_image(im)


static func label(text: String, size := 13, c := INK, bold := false, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	if bold:
		l.add_theme_font_override("font", font(true))
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## kind: plain, primary, quiet, danger
static func button(text: String, call: Callable, kind := "plain", tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	if call.is_valid():
		b.pressed.connect(call)
	if kind == "primary":
		for q: Array in [["normal", ACCENT], ["hover", ACCENT.lightened(0.10)], ["pressed", ACCENT.darkened(0.12)], ["hover_pressed", ACCENT.darkened(0.12)], ["disabled", Color("b7c4d6")]]:
			var s := box(q[1], 5, 0)
			s.content_margin_left = 14
			s.content_margin_right = 14
			s.content_margin_top = 5
			s.content_margin_bottom = 5
			b.add_theme_stylebox_override(q[0], s)
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color", "font_focus_color"]:
			b.add_theme_color_override(k, Color.WHITE)
		b.add_theme_font_override("font", font(true))
	elif kind == "quiet":
		for q: Array in [["normal", Color(0, 0, 0, 0)], ["hover", SOFT], ["pressed", Color("dfe8f5")], ["hover_pressed", Color("dfe8f5")], ["disabled", Color(0, 0, 0, 0)]]:
			var s := box(q[1], 5, 0)
			s.content_margin_left = 8
			s.content_margin_right = 8
			s.content_margin_top = 4
			s.content_margin_bottom = 4
			b.add_theme_stylebox_override(q[0], s)
	elif kind == "danger":
		b.add_theme_color_override("font_color", BAD.darkened(0.15))
		b.add_theme_color_override("font_hover_color", BAD.darkened(0.15))
	return b


static func row(children: Array, gap := 6) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	for c: Control in children:
		h.add_child(c)
	return h


static func col(children: Array, gap := 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	for c: Control in children:
		v.add_child(c)
	return v


static func space() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## name on the left, control on the right
static func field(name_: String, c: Control, wide := 150.0, tip := "") -> HBoxContainer:
	var l := label(name_, 13, DIM)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	c.custom_minimum_size.x = wide
	c.tooltip_text = tip
	return row([l, c])


static func head(text: String) -> Label:
	return label(text, 13, INK, true)


## a number you can type or change with the wheel. call(value) when it is final
static func number(value: float, low: float, high: float, step: float, call: Callable, suffix := "") -> LineEdit:
	var e := LineEdit.new()
	var show_ := func(v: float) -> String: return (num(v) if step >= 1.0 else ("%.2f" % v).trim_suffix("0").trim_suffix("0").trim_suffix(".")) + suffix
	e.text = show_.call(value)
	e.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	e.select_all_on_focus = true
	e.set_meta("v", value)
	var take := func(t: String) -> void:
		var v: float = e.get_meta("v")
		var clean := t.replace(suffix, "").replace(",", "").replace(" ", "")
		if clean.is_valid_float():
			v = clampf(snappedf(clean.to_float(), step), low, high)
		e.text = show_.call(v)
		if v != e.get_meta("v"):
			e.set_meta("v", v)
			call.call(v)
	e.text_submitted.connect(func(t: String) -> void:
		take.call(t)
		e.release_focus())
	e.focus_exited.connect(func() -> void: take.call(e.text))
	e.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and e.has_focus() and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			take.call(str(float(e.get_meta("v")) + (step if ev.button_index == MOUSE_BUTTON_WHEEL_UP else -step)))
			e.accept_event())
	return e


## a time of day as 17:30
static func time(hour: float, call: Callable) -> LineEdit:
	var e := LineEdit.new()
	e.text = clock(hour)
	e.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	e.select_all_on_focus = true
	e.set_meta("v", hour)
	var take := func(t: String) -> void:
		var v: float = e.get_meta("v")
		var p := t.replace(".", ":").replace(" ", "").split(":")
		if p[0].is_valid_int():
			var h := p[0].to_int()
			var m := p[1].to_int() if p.size() > 1 and p[1].is_valid_int() else 0
			if p.size() == 1 and h > 99:                          # 1730
				m = h % 100
				h = h / 100
			if h >= 0 and h <= 30 and m >= 0 and m < 60:
				v = h + m / 60.0
		e.text = clock(v)
		if absf(v - float(e.get_meta("v"))) > 0.001:
			e.set_meta("v", v)
			call.call(v)
	e.text_submitted.connect(func(t: String) -> void:
		take.call(t)
		e.release_focus())
	e.focus_exited.connect(func() -> void: take.call(e.text))
	return e


static func text(value: String, call: Callable, hint := "") -> LineEdit:
	var e := LineEdit.new()
	e.text = value
	e.placeholder_text = hint
	e.set_meta("v", value)
	var take := func(t: String) -> void:
		if t != e.get_meta("v"):
			e.set_meta("v", t)
			call.call(t)
	e.text_submitted.connect(func(t: String) -> void:
		take.call(t)
		e.release_focus())
	e.focus_exited.connect(func() -> void: take.call(e.text))
	return e


## slider with its value in words beside it. show(value) -> text
static func slider(value: float, low: float, high: float, step: float, show_: Callable, call: Callable) -> HBoxContainer:
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	s.scrollable = false
	var l := label(show_.call(value), 12, DIM)
	l.custom_minimum_size.x = 46
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(v: float) -> void: l.text = show_.call(v))
	s.drag_ended.connect(func(changed_: bool) -> void:
		if changed_:
			call.call(s.value))
	return row([s, l])


## options = [[id, name], ...]
static func pick(options: Array, current: String, call: Callable) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	for k in options.size():
		o.add_item(options[k][1])
		o.set_item_metadata(k, options[k][0])
		if options[k][0] == current:
			o.select(k)
	o.item_selected.connect(func(k: int) -> void: call.call(o.get_item_metadata(k)))
	return o


static func check(text_: String, on: bool, call: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text_
	c.button_pressed = on
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(call)
	return c


static func clock(hour: float) -> String:
	var m := int(round(fposmod(hour, 24.0) * 60.0)) % 1440
	return "%02d:%02d" % [m / 60, m % 60]


static func span(seconds: float) -> String:
	if seconds < 90.0:
		return "%d s" % roundi(seconds)
	var m := seconds / 60.0
	return "%d min" % roundi(m) if m < 90.0 else "%d h %02d min" % [int(m) / 60, int(m) % 60]


static func num(v: float) -> String:
	var t := str(absi(roundi(v)))
	var out := ""
	while t.length() > 3:
		out = "," + t.right(3) + out
		t = t.left(-3)
	return ("-" if v < -0.5 else "") + t + out


static func metres(v: float) -> String:
	return "%.1f m" % v if v < 100.0 else ("%d m" % roundi(v) if v < 1000.0 else "%.2f km" % (v / 1000.0))


static func band(d: float) -> Color:
	return BANDS[clampi(int(d), 0, 5)]


## the sign in front of a finding: never colour alone
static func mark(state: String, size := 18) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(size, size)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void: draw_mark(c, Vector2(size, size) * 0.5, size * 0.5, state))
	return c


static func draw_mark(c: CanvasItem, o: Vector2, r: float, state: String) -> void:
	match state:
		"good":
			c.draw_circle(o, r, GOOD, true, -1.0, true)
			c.draw_polyline(PackedVector2Array([o + Vector2(-0.45, 0.02) * r, o + Vector2(-0.12, 0.36) * r, o + Vector2(0.48, -0.34) * r]), Color.WHITE, maxf(r * 0.24, 1.5), true)
		"warn":
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(0, -0.95) * r, o + Vector2(1.0, 0.85) * r, o + Vector2(-1.0, 0.85) * r]), WARN)
			c.draw_line(o + Vector2(0, -0.35) * r, o + Vector2(0, 0.28) * r, INK, maxf(r * 0.22, 1.5), true)
			c.draw_circle(o + Vector2(0, 0.56) * r, r * 0.13, INK)
		"bad":
			c.draw_circle(o, r, BAD, true, -1.0, true)
			c.draw_line(o + Vector2(0, -0.55) * r, o + Vector2(0, 0.12) * r, Color.WHITE, maxf(r * 0.26, 1.6), true)
			c.draw_circle(o + Vector2(0, 0.50) * r, r * 0.16, Color.WHITE)
		_:
			c.draw_arc(o, r * 0.8, 0, TAU, 24, FAINT, 1.5, true)
			c.draw_circle(o, r * 0.18, FAINT)
