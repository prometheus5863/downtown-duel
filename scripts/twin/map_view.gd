extends Control
## The whole map (M): drag to move, wheel to zoom, search, click to go there. Roads, houses and names: OpenStreetMap, Google Open Buildings.

const UI := preload("res://scripts/ui_style.gd")
const Geo := preload("res://scripts/twin/geo.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const SPOTS := [["Haldwani bazaar", 1443, 441], ["Haldwani railway station", 1982, 309], ["Nainital Road", 1704, -564], ["Gaula river", 2380, 700], ["Motahaldu", 662, 8640], ["Himmatpur Motahaldu", -593, 7279], ["Graphic Era Hill University", 540, 10395], ["Lalkuan Junction", 225, 16317]]
var game: Node3D
var tex: Texture2D
var area: Array
var centre := Vector2.ZERO
var zoom := 6.0                                     ## metres per pixel
var _drag := false
var _moved := 0.0
var _pick: Variant = null
var _find: LineEdit
var _list: VBoxContainer
var _go: Button
var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	tex = load("res://data/twin/map.png")
	area = Geo.meta.area
	clip_contents = true
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Segoe UI", "Nirmala UI", "Arial"])
	f.font_weight = 600
	_font = f
	var p := UI.panel(UI.TEAL)
	p.position = Vector2(24, 24)
	p.custom_minimum_size = Vector2(300, 0)
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	v.add_child(UI.label("Go to", 24))
	_find = LineEdit.new()
	_find.placeholder_text = "Search a place, shop, school..."
	_find.text_changed.connect(_search)
	v.add_child(_find)
	_list = VBoxContainer.new()
	v.add_child(_list)
	_go = UI.button("Travel here", UI.GOLD)
	_go.visible = false
	_go.pressed.connect(func(): _travel(_pick))
	add_child(_go)
	var c := UI.label("© OpenStreetMap contributors · Google Open Buildings · Microsoft · Copernicus · Meta/WRI", 13, Color(0.15, 0.15, 0.18))
	c.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	c.offset_left = -640
	c.offset_top = -26
	c.offset_right = -12
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(c)
	_search("")


func toggle() -> void:
	visible = not visible
	game.player.can_control = not visible
	if visible:
		centre = Vector2(game.player.global_position.x, game.player.global_position.z)
		_pick = null
		_go.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		queue_redraw()
	else:
		_find.release_focus()
		game.player._grab_mouse()


func _search(t: String) -> void:
	for c in _list.get_children():
		c.queue_free()
	var hits := []
	if t.strip_edges() == "":
		hits = SPOTS
	else:
		var q := t.strip_edges().to_lower()
		for a in Streets.places:
			if String(a[4]).to_lower().contains(q) or String(a[5]).contains(q):
				hits.append([a[4] if a[4] != "" else a[5], a[0], a[1]])
				if hits.size() >= 9:
					break
	for h in hits:
		var b := UI.button(h[0], UI.TEAL, "", 16)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.custom_minimum_size = Vector2(290, 34)
		b.pressed.connect(_show.bind(Vector2(h[1], h[2])))
		_list.add_child(b)


func _show(p: Vector2) -> void:
	centre = p
	zoom = minf(zoom, 2.5)
	_choose(p)


func _choose(p: Vector2) -> void:
	_pick = p
	_go.visible = true
	queue_redraw()


func _travel(p: Vector2) -> void:
	toggle()
	game.travel(p)


func _screen(p: Vector2) -> Vector2:
	return (p - centre) / zoom + size * 0.5


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and e.pressed:
			var at: Vector2 = centre + (e.position - size * 0.5) * zoom
			zoom = clampf(zoom * (0.82 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.22), 0.5, 40.0)
			centre = at - (e.position - size * 0.5) * zoom
			queue_redraw()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_drag = true
				_moved = 0.0
			else:
				_drag = false
				if _moved < 6.0:
					_choose(centre + (e.position - size * 0.5) * zoom)
		accept_event()
	elif e is InputEventMouseMotion and _drag:
		_moved += e.relative.length()
		centre -= e.relative * zoom
		queue_redraw()


func _unhandled_key_input(e: InputEvent) -> void:
	if visible and e.is_action_pressed("ui_cancel"):
		toggle()
		get_viewport().set_input_as_handled()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.86, 0.87, 0.84))
	draw_texture_rect(tex, Rect2(_screen(Vector2(area[0], area[1])), Vector2(area[2], area[3]) / zoom), false)
	var used: Array[Rect2] = []
	var view := Rect2(Vector2.ZERO, size).grow(60)
	for pass_ in 2:
		for a in Streets.places:
			var big: int = {"city": 26, "town": 20, "suburb": 17, "village": 15, "neighbourhood": 13, "hamlet": 13}.get(a[3], 0) if a[2] == "place" else 0
			if (pass_ == 0) != (big > 0):
				continue
			if big > 0 and zoom > {"city": 99.0, "town": 40.0, "suburb": 14.0, "village": 16.0}.get(a[3], 7.0):
				continue
			if big == 0 and zoom > (4.0 if a[3] in ["hospital", "college", "university", "fuel", "station", "bus_station", "police"] else 1.6):
				continue
			var s := _screen(Vector2(a[0], a[1]))
			if not view.has_point(s):
				continue
			var t: String = a[4] if a[4] != "" else a[5]
			var fs := big if big > 0 else 12
			var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var o := s + Vector2(-w.x * 0.5 if big > 0 else 7.0, fs * 0.35)
			var box := Rect2(o - Vector2(2, fs), w + Vector2(4, 2))
			var clash := false
			for u in used:
				if u.intersects(box):
					clash = true
					break
			if clash:
				continue
			used.append(box)
			if big == 0:
				draw_circle(s, 3.5, Color(0.55, 0.20, 0.15))
			draw_string_outline(_font, o, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(1, 1, 1, 0.85))
			draw_string(_font, o, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.13, 0.14, 0.18))
	var g: Dictionary = game.goal()
	if not g.is_empty():
		var m := _screen(g.at)
		draw_circle(m, 9, Color(0.05, 0.06, 0.08))
		draw_circle(m, 6.5, Color(1.0, 0.75, 0.2))
		draw_string_outline(_font, m + Vector2(13, 6), g.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color(1, 1, 1, 0.9))
		draw_string(_font, m + Vector2(13, 6), g.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.13, 0.14, 0.18))
	var p: Vector3 = game.player.global_position
	var me := _screen(Vector2(p.x, p.z))
	var yaw: float = game.player.rotation.y
	var f := Vector2(-sin(yaw), -cos(yaw))
	var n := Vector2(-f.y, f.x)
	draw_colored_polygon(PackedVector2Array([me + f * 16, me - f * 10 + n * 10, me - f * 5, me - f * 10 - n * 10]), Color(0.08, 0.35, 0.85))
	if _pick != null:
		var q := _screen(_pick)
		draw_circle(q, 9, Color.WHITE)
		draw_circle(q, 6, Color(0.85, 0.15, 0.1))
		_go.position = q + Vector2(14, -22)
	var bar := 1000.0 if zoom > 3.0 else 200.0
	draw_line(Vector2(size.x - 40 - bar / zoom, size.y - 40), Vector2(size.x - 40, size.y - 40), Color(0.1, 0.1, 0.12), 3)
	draw_string(_font, Vector2(size.x - 40 - bar / zoom, size.y - 46), "%d m" % bar, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.1, 0.1, 0.12))
