extends CanvasLayer
## Where you are, the time, a round map, your speed, what F does, and what's new in the world. Talk, trade, the bag and the almanac are the
## menus of the first map (menus.gd, character_menu.gd, atlas_menu.gd).

const UI := preload("res://scripts/ui_style.gd")
const Menus := preload("res://scripts/menus.gd")
const CharacterMenu := preload("res://scripts/character_menu.gd")
const Almanac := preload("res://scripts/atlas_menu.gd")
var game: Node3D
var menus: CanvasLayer
var bag: CanvasLayer
var almanac: CanvasLayer
var _root: Control
var _place: Label
var _street: Label
var _goal: Label
var _hint: Label
var _speed: Label
var _clock: Label
var _say: Label
var _mini: Control
var _fade: ColorRect
var _help: PanelContainer
var _news: VBoxContainer
var _hp: Control
var _last := []
var _help_t := 18.0
var _talked := false


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_place = _label(30, Control.PRESET_TOP_LEFT, Vector2(28, 18), HORIZONTAL_ALIGNMENT_LEFT)
	_street = _label(18, Control.PRESET_TOP_LEFT, Vector2(29, 56), HORIZONTAL_ALIGNMENT_LEFT)
	_street.modulate = Color(0.9, 0.92, 0.95, 0.9)
	_goal = _label(17, Control.PRESET_TOP_LEFT, Vector2(29, 84), HORIZONTAL_ALIGNMENT_LEFT)
	_goal.modulate = Color(1.0, 0.82, 0.38)
	_hint = _label(20, Control.PRESET_CENTER_BOTTOM, Vector2(-300, -96), HORIZONTAL_ALIGNMENT_CENTER)
	_say = _label(26, Control.PRESET_CENTER_TOP, Vector2(-300, 120), HORIZONTAL_ALIGNMENT_CENTER)
	_say.modulate.a = 0.0
	_speed = _label(40, Control.PRESET_BOTTOM_RIGHT, Vector2(-630, -84), HORIZONTAL_ALIGNMENT_RIGHT)
	_mini = Control.new()
	_mini.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_mini.offset_left = -212
	_mini.offset_top = 20
	_mini.offset_right = -22
	_mini.offset_bottom = 210
	_mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mini.draw.connect(_draw_mini)
	_root.add_child(_mini)
	_clock = _label(16, Control.PRESET_TOP_RIGHT, Vector2(-417, 216), HORIZONTAL_ALIGNMENT_CENTER)
	_clock.offset_left = -217
	_clock.offset_right = -17
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color(0.04, 0.05, 0.07, 0.5)
	pill.set_corner_radius_all(12)
	pill.set_content_margin_all(3)
	_clock.add_theme_stylebox_override("normal", pill)
	_news = VBoxContainer.new()
	_news.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_news.offset_left = -326
	_news.offset_top = 272
	_news.offset_right = -20
	_news.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_news.add_theme_constant_override("separation", 4)
	_root.add_child(_news)
	_hp = UI.bar(1, 1, Color(0.80, 0.22, 0.20), 260, 14)
	_hp.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hp.offset_left = 28
	_hp.offset_top = -40
	_hp.offset_right = 288
	_hp.offset_bottom = -26
	_hp.modulate.a = 0.0
	_root.add_child(_hp)
	_fade = ColorRect.new()
	_fade.color = Color(0.02, 0.025, 0.03, 1)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	_help = UI.panel(UI.TEAL)
	_help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_help.offset_left = 24
	_help.offset_top = -24
	_help.offset_bottom = -24
	_help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_help.add_child(UI.label("WASD  walk or drive      Shift  faster\nMouse  look      Wheel  camera distance\nF  talk, open a door, get on or off\nV  call your vehicle      1-6  change it beside you\nM  map: click a place to go there\nN  almanac: the people, their stories, the world\nC  your bag      Space  dodge, or brake\nH  hide this      Esc  pause, picture, sound, quit", 16))
	_root.add_child(_help)
	menus = Menus.new()
	menus.player = game.player
	add_child(menus)
	menus.cam.far = 60000.0
	menus.cam.near = 0.1
	bag = CharacterMenu.new()
	bag.player = game.player
	add_child(bag)
	almanac = Almanac.new()
	almanac.player = game.player
	almanac.action = "almanac"
	almanac.key = "N"
	almanac.tab = "world"
	almanac.hidden = ["map", "time"]
	add_child(almanac)
	game.sims.news_added.connect(_on_news)
	game.player.leveled_up.connect(func(lv: int) -> void: say("Level %d" % lv))
	game.player.hp_changed.connect(_on_hp)
	game.session.saved.connect(func() -> void: pass)


func _label(size: int, preset: int, at: Vector2, al: int) -> Label:
	var l := UI.label("", size, UI.TEXT, true)
	l.set_anchors_preset(preset)
	l.offset_left = at.x
	l.offset_top = at.y
	l.offset_right = at.x + 600
	l.horizontal_alignment = al
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(l)
	return l


func curtain(on: bool) -> void:
	if on:
		_fade.color.a = 1.0
	else:
		create_tween().tween_property(_fade, "color:a", 0.0, 0.7)


## time goes by with closed eyes
func blink() -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.35)
	tw.tween_interval(0.4)
	tw.tween_property(_fade, "color:a", 0.0, 0.8)


func say(t: String) -> void:
	_say.text = t
	_say.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(_say, "modulate:a", 0.0, 0.6)


func place(a: Array) -> void:
	if a == _last:
		return
	if _last.is_empty() or a[0] != _last[0]:
		_place.modulate.a = 0.0
		create_tween().tween_property(_place, "modulate:a", 1.0, 0.5)
	_last = a
	_place.text = a[0]


func _on_hp(hp: int, most: int) -> void:
	_hp.max_value = most
	_hp.value = hp
	create_tween().tween_property(_hp, "modulate:a", 1.0 if hp < most else 0.0, 0.4)


## News of the town you're in as small cards; the big ones from everywhere.
func _on_news(n: Dictionary) -> void:
	if not n.k in ["age", "world"] and n.town != "" and n.town != game.sims.town_at(game.player.global_position, 150.0):
		return
	if _news.get_child_count() > 2:
		return                                              # enough to read; the almanac keeps them all
	var col: Color = {"age": UI.GOLD, "love": Color(1.0, 0.55, 0.75), "sad": Color(0.6, 0.65, 0.75), "story": UI.TEAL}.get(n.k, Color(0.75, 0.8, 0.85))
	var card := PanelContainer.new()
	var sb := UI.card_box(col, n.k == "age")
	sb.bg_color = Color(0.04, 0.05, 0.07, 0.72)
	sb.set_content_margin_all(7)
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UI.label(n.t, 14)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 284
	card.add_child(l)
	_news.add_child(card)
	card.modulate.a = 0.0
	var tw := card.create_tween()
	tw.tween_property(card, "modulate:a", 1.0, 0.3)
	tw.tween_interval(8.0)
	tw.tween_property(card, "modulate:a", 0.0, 0.8)
	tw.tween_callback(card.queue_free)


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("help"):
		_help.visible = not _help.visible
		_help_t = INF


func _process(dt: float) -> void:
	if game == null or game.player == null or game.ride == null:
		return
	if _help.visible and _fade.color.a < 0.5 and _help_t < 1000.0:           # shown at the start, then only with H
		_help_t -= dt
		_help.modulate.a = clampf(_help_t, 0.0, 1.0)
		if _help_t <= 0.0:
			_help.visible = false
			_help.modulate.a = 1.0
	if menus.is_open != _talked:                                              # conversations are framed like cut-scenes
		_talked = menus.is_open
		_root.visible = not _talked
		if not _talked:
			game.player._grab_mouse()
	if _talked:
		return
	var h: float = game.light.hour
	_clock.text = "%02d:%02d\n%s · %d coins" % [int(h), int(fmod(h, 1.0) * 60.0), game.sims.sim.date(), game.player.coins]
	_speed.text = "%d km/h" % int(absf(game.ride.speed) * 3.6) if game.player.riding else ""
	_hint.text = "F  " + game.target.label if not game.target.is_empty() else ""
	_street.text = game.inside_name() if game.doors.inside else (_last[1] if not _last.is_empty() else "")
	var g: Dictionary = game.goal()
	if g.is_empty():
		_goal.text = ""
	else:
		var d: float = Vector2(game.player.global_position.x, game.player.global_position.z).distance_to(g.at)
		_goal.text = "◆ %s   %s%s" % [g.name, "%d m" % int(d) if d < 1000.0 else "%.1f km" % (d / 1000.0), "   %d:%02d" % [int(g.left) / 60, int(g.left) % 60] if g.has("left") else ""]
	_mini.queue_redraw()


func _draw_mini() -> void:
	if game == null or game.player == null or game.map == null:
		return
	var r := 95.0
	var c := Vector2(r, r)
	var p: Vector3 = game.player.global_position
	var a: Array = game.map.area
	var zoom: float = 1.1 if game.player.riding == null else 1.9                 # metres per pixel
	var pts := PackedVector2Array()
	var uv := PackedVector2Array()
	for i in 48:
		var d := Vector2(cos(TAU * i / 48.0), sin(TAU * i / 48.0)) * r
		pts.append(c + d)
		uv.append((Vector2(p.x - a[0], p.z - a[1]) + d * zoom) / Vector2(a[2], a[3]))
	_mini.draw_colored_polygon(pts, Color.WHITE, uv, game.map.tex)
	_mini.draw_arc(c, r, 0, TAU, 64, Color(0.05, 0.06, 0.08, 0.85), 5.0, true)
	_mini.draw_arc(c, r - 3, 0, TAU, 64, Color(1, 1, 1, 0.55), 1.2, true)
	for n: Node3D in game.crowd.others():                                        # people of the simulation; gold = has a story to tell
		var q := Vector2(n.global_position.x - p.x, n.global_position.z - p.z) / zoom
		if q.length() < r - 6:
			_mini.draw_circle(c + q, 3.4, Color(0.05, 0.06, 0.08))
			_mini.draw_circle(c + q, 2.4, Color(1.0, 0.82, 0.38) if n._tag.text.begins_with("!") else Color(0.95, 0.96, 1.0))
	if game.player.riding == null:
		_dot(c, r, Vector2(game.ride.global_position.x - p.x, game.ride.global_position.z - p.z) / zoom, Color(1.0, 0.75, 0.2), false)
	var g: Dictionary = game.goal()
	if not g.is_empty():
		_dot(c, r, (g.at - Vector2(p.x, p.z)) / zoom, Color(0.85, 0.15, 0.1), true)
	var yaw: float = game.player.cam_pivot.rotation.y
	var f := Vector2(-sin(yaw), -cos(yaw))
	var s := Vector2(-f.y, f.x)
	_mini.draw_colored_polygon(PackedVector2Array([c + f * 12, c - f * 8 + s * 8, c - f * 4, c - f * 8 - s * 8]), Color(0.08, 0.35, 0.85))
	_mini.draw_polyline(PackedVector2Array([c + f * 12, c - f * 8 + s * 8, c - f * 4, c - f * 8 - s * 8, c + f * 12]), Color.WHITE, 1.6, true)
	_mini.draw_string(ThemeDB.fallback_font, Vector2(r - 5, 16), "N", HORIZONTAL_ALIGNMENT_CENTER, -1, 14, Color(0.1, 0.1, 0.12))


## a dot on the round map; `rim` keeps it on the edge when it lies further out
func _dot(c: Vector2, r: float, q: Vector2, col: Color, rim: bool) -> void:
	if q.length() > r - 8.0:
		if not rim:
			return
		q = q.normalized() * (r - 6.0)
	_mini.draw_circle(c + q, 6.5 if rim else 5.0, Color(0.05, 0.06, 0.08))
	_mini.draw_circle(c + q, 4.8 if rim else 3.6, col)
