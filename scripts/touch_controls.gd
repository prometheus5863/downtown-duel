extends CanvasLayer
## On-screen controls for phones/tablets (multi-touch):
##   left 40% of screen  -> floating joystick (move)
##   rest of screen      -> drag to turn the camera (also when the drag starts on a button), pinch to zoom,
##                          double tap to look ahead; a flick glides on
##   buttons             -> Strike / Ember / Lock (TouchScreenButton = true multi-touch)
## Also: portrait warning overlay, lighter graphics for mobile GPUs, and a bigger UI on small screens
## (root content_scale_factor, from the screen's real size) so menus stay readable and tappable on phones.

var player: Node

const JOY_R := 110.0
const KNOB_R := 46.0
const CAM_TURN := 3.0              # rad for a slow drag as long as the screen is tall
const CAM_FAST := 0.9              # quick drags turn up to this much further (+90 %)
const TAP_TIME := 0.28

var _joy_id := -1
var _joy_origin := Vector2.ZERO
var _cam_id := -1
var _cam_last := Vector2.ZERO
var _cam_from := Vector2.ZERO
var _cam_ms := 0
var _cam_free := false             # the drag left its button / passed the dead zone
var _cam_button := false           # started on a button: only counts as a drag once it moves
var _cam_v := Vector2.ZERO         # smoothed drag speed, rad/s
var _cam_t := 0                    # time of the last drag event, us
var _pinch_id := -1
var _pinch_pos := Vector2.ZERO
var _tap_ms := -10000
var _tap_pos := Vector2.ZERO
var _joy_base: Sprite2D
var _joy_knob: Sprite2D
var _buttons: Array = []           # [TouchScreenButton, radius, anchor_fn]
var _k := 1.0                      # pad scale: canvas height / 720 (the pads were designed for a 720 px canvas)
var _portrait: Control


func _ready() -> void:
	layer = 5
	player.touch_mode = true
	player.rig.touch_defaults()
	_joy_base = _sprite(JOY_R, Color(1, 1, 1, 0.16))
	_joy_knob = _sprite(KNOB_R, Color(1, 1, 1, 0.5))
	_add_button("attack_strike", "STRIKE", 72, Color(1.0, 0.85, 0.3), func(s): return Vector2(s.x - 140, s.y - 150))
	_add_button("attack_ember", "EMBER", 58, Color(1.0, 0.5, 0.15), func(s): return Vector2(s.x - 300, s.y - 105))
	_add_button("dodge", "DODGE", 54, Color(0.4, 1.0, 0.7), func(s): return Vector2(s.x - 270, s.y - 250))
	_add_button("lock_on", "LOCK", 46, Color(0.5, 0.8, 1.0), func(s): return Vector2(s.x - 115, s.y - 315))
	_add_button("interact", "TALK", 50, Color(0.6, 1.0, 0.6), func(s): return Vector2(s.x - 260, s.y - 390))
	# Party orders: a row of small buttons above the joystick, only while you have companions.
	_add_button("character_menu", "ME", 34, Color(1.0, 0.85, 0.45), func(s): return Vector2(s.x - 60, 330))
	_add_button("atlas", "MAP", 34, Color(0.4, 0.95, 0.85), func(s): return Vector2(s.x - 338, 44))
	_add_button("eat", "EAT", 32, Color(0.55, 1.0, 0.6), func(s): return Vector2(s.x - 338, 122))
	_add_button("help", "?", 30, Color(0.4, 0.95, 0.85), func(s): return Vector2(s.x - 140, 330))
	_add_button("use_tool", "TOOL", 46, Color(0.95, 0.8, 0.5), func(s): return Vector2(s.x - 420, s.y - 210))
	_add_button("place_block", "PLACE", 40, Color(0.8, 0.8, 0.8), func(s): return Vector2(s.x - 420, s.y - 320))
	var orders := [["cmd_attack", "ATK"], ["cmd_follow", "FLW"], ["cmd_hold", "HLD"], ["cmd_return", "RET"], ["cmd_work", "WRK"]]
	for i in orders.size():
		_add_button(orders[i][0], orders[i][1], 40, Color(0.45, 0.85, 1.0), func(s): return Vector2(60 + i * 90, s.y - 330))

	_portrait = ColorRect.new()
	_portrait.color = Color(0, 0, 0, 0.85)
	_portrait.set_anchors_preset(Control.PRESET_FULL_RECT)
	var msg := Label.new()
	msg.text = "Rotate your phone to landscape to play"
	msg.add_theme_font_size_override("font_size", 44)
	msg.set_anchors_preset(Control.PRESET_FULL_RECT)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD
	_portrait.add_child(msg)
	add_child(_portrait)

	apply_ui_scale(get_tree())
	get_viewport().size_changed.connect(_on_resize)
	_layout()
	_lighten_graphics()


func _on_resize() -> void:
	apply_ui_scale(get_tree())
	_layout()


## Scale the whole 2D UI so one design pixel is at least ~0.8 CSS px on screen. The project is designed for a
## 720 px tall canvas; an iPhone in landscape is ~390 CSS px tall, which would shrink a 50 px button to 27 px.
## Phones get ~1.5x, tablets and desktops stay at 1x.
static func ui_scale_for(window_height_px: float, screen_scale: float) -> float:
	var css_h := window_height_px / maxf(screen_scale, 1.0)
	return clampf(576.0 / maxf(css_h, 1.0), 1.0, 1.8)


static func apply_ui_scale(tree: SceneTree) -> void:
	var w := tree.root
	var f := ui_scale_for(float(w.size.y), DisplayServer.screen_get_scale())
	if not is_equal_approx(w.content_scale_factor, f):
		w.content_scale_factor = f


func _layout() -> void:
	var s := get_viewport().get_visible_rect().size
	_k = clampf(s.y / 720.0, 0.5, 1.0)
	var design := s / _k                      # lay out in 720-tall design space, then scale down
	for b in _buttons:
		var c: Vector2 = b[2].call(design) * _k
		b[0].scale = Vector2.ONE * _k
		b[0].position = c - Vector2(b[1], b[1]) * _k
		b[0].set_meta("center", c)
	_joy_base.scale = Vector2.ONE * _k
	_joy_knob.scale = Vector2.ONE * _k
	_reset_joystick()
	_portrait.visible = s.y > s.x


func _process(_delta: float) -> void:
	# Menus open: hide pads so taps reach the dialogue buttons. TALK only when something is near.
	var menu_open: bool = player.talking
	for b in _buttons:
		if b[0].action == "interact":
			b[0].visible = not menu_open and player.can_control and player.nearest_interactable() != null
		elif b[0].action == "use_tool" or b[0].action == "place_block":
			var tt: Dictionary = player.tool_target() if Engine.get_process_frames() % 8 == 0 else b[0].get_meta("tt", {})
			b[0].set_meta("tt", tt)
			b[0].visible = not menu_open and not tt.is_empty() and (b[0].action == "use_tool" or tt.get("type", "") == "block")
		elif String(b[0].action).begins_with("cmd_"):
			b[0].visible = not menu_open and not player.party.is_empty()
		else:
			b[0].visible = not menu_open
	_joy_base.visible = not menu_open
	_joy_knob.visible = not menu_open


func _input(event: InputEvent) -> void:
	if player.talking:
		if _joy_id != -1:
			_joy_id = -1
			_set_move(Vector2.ZERO)
		_cam_id = -1
		_pinch_id = -1
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			var on_button := _hits_button(event.position)      # the button itself is handled by TouchScreenButton
			var s := get_viewport().get_visible_rect().size
			if event.position.x < s.x * 0.4 and on_button:
				return
			if event.position.x < s.x * 0.4 and _joy_id == -1:
				_joy_id = event.index
				_joy_origin = event.position
				_joy_base.position = _joy_origin
				_joy_knob.position = _joy_origin
			elif _cam_id == -1:
				_cam_id = event.index
				_cam_last = event.position
				_cam_from = event.position
				_cam_button = on_button
				_cam_free = false
				_cam_ms = Time.get_ticks_msec()
				_cam_v = Vector2.ZERO
				player.rig.hold()
			elif _pinch_id == -1 and not on_button:
				_pinch_id = event.index
				_pinch_pos = event.position
		else:
			if event.index == _joy_id:
				_joy_id = -1
				_set_move(Vector2.ZERO)
				_reset_joystick()
			elif event.index == _cam_id:
				_end_drag(event.position)
			elif event.index == _pinch_id:
				_pinch_id = -1
	elif event is InputEventScreenDrag:
		if event.index == _joy_id:
			var v: Vector2 = (event.position - _joy_origin).limit_length(JOY_R * _k)
			_joy_knob.position = _joy_origin + v
			_set_move(v / (JOY_R * _k))
		elif event.index == _cam_id:
			_drag(event.position)
		elif event.index == _pinch_id:
			_pinch(_cam_last, _cam_last, _pinch_pos, event.position)
			_pinch_pos = event.position


func _drag(at: Vector2) -> void:
	if not _cam_free:                                        # thumbs wobble: ignore the first few pixels
		if at.distance_to(_cam_from) < (22.0 if _cam_button else 5.0) * _k:
			return
		_cam_free = true
		_cam_last = at
		_cam_t = Time.get_ticks_usec()
		return
	if _pinch_id != -1:
		_pinch(_cam_last, at, _pinch_pos, _pinch_pos)
		_cam_last = at
		return
	var now := Time.get_ticks_usec()
	var dt := clampf((now - _cam_t) / 1000000.0, 0.004, 0.1)
	_cam_t = now
	# measured in screen heights, so it feels the same on every phone; quick drags turn further than slow ones
	var d := (at - _cam_last) / get_viewport().get_visible_rect().size.y
	_cam_last = at
	var turn := d * CAM_TURN * (1.0 + CAM_FAST * smoothstep(0.6, 3.0, d.length() / dt))
	turn.y *= 0.75
	player.rotate_camera(turn, true)
	_cam_v = _cam_v.lerp(turn / dt, 0.4)


func _end_drag(at: Vector2) -> void:
	_cam_id = -1
	if _cam_free:
		if Time.get_ticks_usec() - _cam_t < 60000:           # let go while still moving
			player.rig.fling(_cam_v)
	elif not _cam_button and Time.get_ticks_msec() - _cam_ms < TAP_TIME * 1000.0:
		var ms := Time.get_ticks_msec()
		if ms - _tap_ms < TAP_TIME * 1500.0 and at.distance_to(_tap_pos) < 60.0 * _k:
			player.rig.recentre()
			ms = -10000
		_tap_ms = ms
		_tap_pos = at


func _pinch(a0: Vector2, a1: Vector2, b0: Vector2, b1: Vector2) -> void:
	var grow := a1.distance_to(b1) - a0.distance_to(b0)
	player.zoom_camera(-grow / get_viewport().get_visible_rect().size.y * 12.0)


func _set_move(v: Vector2) -> void:
	_axis("move_right", "move_left", v.x)
	_axis("move_back", "move_forward", v.y)


func _axis(pos_action: String, neg_action: String, value: float) -> void:
	if value > 0.05:
		Input.action_press(pos_action, value)
		Input.action_release(neg_action)
	elif value < -0.05:
		Input.action_press(neg_action, -value)
		Input.action_release(pos_action)
	else:
		Input.action_release(pos_action)
		Input.action_release(neg_action)


func _hits_button(p: Vector2) -> bool:
	for b in _buttons:
		if not b[0].visible:
			continue
		if p.distance_to(b[0].get_meta("center")) <= b[1] * _k * 1.1:
			return true
	return false


func _reset_joystick() -> void:
	var s := get_viewport().get_visible_rect().size
	_joy_base.position = Vector2(170, s.y / _k - 160) * _k
	_joy_knob.position = _joy_base.position


func _add_button(action: String, text: String, r: float, col: Color, anchor: Callable) -> void:
	var b := TouchScreenButton.new()
	b.texture_normal = _circle(int(r), Color(col.r, col.g, col.b, 0.35))
	b.texture_pressed = _circle(int(r), Color(col.r, col.g, col.b, 0.75))
	var shape := CircleShape2D.new()
	shape.radius = r
	b.shape = shape
	b.shape_centered = true
	b.action = action
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", int(r * 0.34))
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.size = Vector2(r * 2, r * 2)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.add_child(l)
	add_child(b)
	_buttons.append([b, r, anchor])


func _sprite(r: float, col: Color) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = _circle(int(r), col)
	add_child(s)
	return s


func _circle(r: int, col: Color) -> ImageTexture:
	var img := Image.create(r * 2, r * 2, false, Image.FORMAT_RGBA8)
	for y in r * 2:
		for x in r * 2:
			var d := Vector2(x - r + 0.5, y - r + 0.5).length()
			var a := clampf(r - d, 0.0, 1.0)
			var rim := 1.0 if d > r - 4.0 else 0.6       # brighter rim
			img.set_pixel(x, y, Color(col.r, col.g, col.b, col.a * a * rim))
	return ImageTexture.create_from_image(img)


func _lighten_graphics() -> void:
	# Phones: start on the Low tier (no real-time shadows, 75% resolution) unless a tier was picked before.
	var g := get_tree().get_first_node_in_group("graphics")
	if g and not g.chosen:
		g.set_tier(0)
