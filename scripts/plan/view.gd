extends Node3D
## The planner's camera: turns around a point on the ground, from street level up to a map from three kilometres. V walks through the plan.

const Geo := preload("res://scripts/twin/geo.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const Shade := preload("res://scripts/twin/shade.gd")
const NEAR := 12.0
const FAR := 3600.0

signal moved

var cam := Camera3D.new()
var focus := Vector2.ZERO                      ## the point on the ground we look at
var dist := 260.0
var yaw := 0.0                                 ## 0 = north is up
var pitch := 0.85                              ## 0 flat .. PI/2 straight down
var walking := false
var hands_off := false                         ## a dialog is open
var _f := Vector2.ZERO
var _d := 260.0
var _y := 0.0
var _p := 0.85
var _was := [0.0, 0.85]
var _drag := 0
var _eye := Vector2.ZERO
var _look := Vector2.ZERO                      ## yaw, pitch while walking
var _last := Transform3D()
var limits := Rect2()                          ## the browser version: nobody gets further than the map reaches (nothing in it = no limits)
var world: Node                                ## the town: on foot its houses stop you and hide what is behind them
var _houses: Array = []                        ## around the one who walks
var _houses_at := Vector2(1e9, 0)
var fingers := {}                              ## on a touch screen: number -> where it is. One finger is the left mouse button for everybody else
var stick := Vector2.ZERO                      ## on foot: where the thumb on the pad of a phone wants to go (show_ui.gd)
var _two := ""                                 ## what two fingers are doing: "" not clear yet, tilt, free
var _start: Array = []                         ## where they began


func _ready() -> void:
	cam.fov = 45.0
	cam.near = 0.3
	cam.far = 60000.0
	cam.cull_mask &= ~Shade.LAYER
	add_child(cam)
	cam.make_current()


func go(p: Vector2, d := -1.0, at_once := false) -> void:
	focus = p
	if d > 0.0:
		dist = clampf(d, NEAR, FAR)
	if walking:
		walking = false
	if at_once:
		_now()


## show all of a piece of ground
func frame(r: Rect2, at_once := false) -> void:
	go(r.get_center(), maxf(maxf(r.size.x * 0.8, r.size.y * 1.25), 60.0) + 40.0, at_once)


func top(on: bool) -> void:
	if on:
		if pitch < 1.5:
			_was = [yaw, pitch]
		pitch = PI * 0.5
		yaw = 0.0
	else:
		pitch = _was[1] if _was[1] < 1.4 else 0.85
		yaw = _was[0]


func is_top() -> bool:
	return pitch > 1.5


func walk(on: bool) -> void:
	walking = on
	if on:
		_eye = _outside(_f)
		_look = Vector2(_ahead(_y), 0.0)
	else:
		focus = _eye
		_f = _eye
		dist = 60.0
		_d = 60.0
		yaw = _look.x
		_y = yaw


## down in the street at a chosen spot
func stand(p: Vector2, turned: float) -> void:
	walking = true
	_eye = p
	_look = Vector2(turned, -0.04)


## the houses near a spot; asked again only after some steps
func _around(p: Vector2) -> Array:
	if world != null and p.distance_to(_houses_at) > 6.0:
		_houses_at = p
		_houses.clear()
		var box := Rect2(p, Vector2.ZERO).grow(60.0)
		var k0 := Vector2i((box.position / 256.0).floor()) - Vector2i.ONE      # a house can reach over from the next tile
		var k1 := Vector2i((box.end / 256.0).floor()) + Vector2i.ONE
		for z in range(k0.y, k1.y + 1):
			for x in range(k0.x, k1.x + 1):
				for b: Dictionary in Streets.built(world, Vector2i(x, z)):
					if b.box.intersects(box):
						_houses.append(b)
	return _houses


func _shut(p: Vector2) -> bool:
	return _around(_eye).any(func(b: Dictionary) -> bool: return b.box.has_point(p) and Geometry2D.is_point_in_polygon(p, b.ring))


## how far one can see from a to b (metres) until a house is in the way, at most their distance
func open(a: Vector2, b: Vector2) -> float:
	var far := a.distance_to(b)
	var way := Rect2(a, Vector2.ZERO).expand(b).grow(0.1)
	for h: Dictionary in _around(_eye):
		if h.box.intersects(way):
			for k in h.ring.size():
				var x = Geometry2D.segment_intersects_segment(a, b, h.ring[k], h.ring[(k + 1) % h.ring.size()])
				if x != null:
					far = minf(far, a.distance_to(x))
	return far


## who goes down into a street wants to look along it, not at a wall: the open direction closest to the old one
func _ahead(yaw_: float) -> float:
	var best := -1e9
	var out := yaw_
	for k in 24:
		var turned := angle_difference(0.0, k * TAU / 24.0)
		var d := Vector2(0, -1).rotated(-yaw_ - turned)
		var score := minf(open(_eye, _eye + d * 40.0), minf(open(_eye, _eye + d.rotated(0.25) * 30.0), open(_eye, _eye + d.rotated(-0.25) * 30.0)) * 1.6)
		score = minf(score, 24.0) - absf(turned) * 5.0
		if score > best:
			best = score
			out = yaw_ + turned
	return out


## the nearest spot in the open: rather some steps away in a street than in a gap between walls
func _outside(p: Vector2) -> Vector2:
	_eye = p
	var first := Vector2.INF
	for r in 60:
		for k in (1 if r == 0 else 16):
			var q := p + Vector2.from_angle(k * TAU / 16.0) * r * 0.8
			if _shut(q) or _shut(q + (q - p).normalized() * 0.6):
				continue
			if first == Vector2.INF:
				first = q
			elif r % 4 > 0 or k % 2 > 0:                      # not everywhere, it takes time
				continue
			for d in 8:
				var way := Vector2.from_angle(d * TAU / 8.0) * 15.0
				if open(q, q + way) > 14.9:
					return q
	return first if first != Vector2.INF else p


## turns the head while walking
func look(rel: Vector2) -> void:
	_look -= rel * 0.0035
	_look.y = clampf(_look.y, -1.2, 1.2)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		_touch(e)
		return
	if hands_off:
		return
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and e.pressed and not walking:
			var k := 0.86 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.86
			zoom(k, e.position)
			get_viewport().set_input_as_handled()
		elif e.button_index == MOUSE_BUTTON_RIGHT or e.button_index == MOUSE_BUTTON_MIDDLE:
			if e.pressed:
				_drag = 2 if e.button_index == MOUSE_BUTTON_MIDDLE or e.shift_pressed else 1
			else:
				_drag = 0
	elif e is InputEventMouseMotion and _drag > 0:
		if walking:
			look(e.relative)
		elif _drag == 1:
			yaw -= e.relative.x * 0.005
			pitch = clampf(pitch + e.relative.y * 0.005, 0.06, PI * 0.5)
			_y = yaw
			_p = pitch
		else:
			pan(e.relative)


## Two fingers: apart and together zooms, round turns, both up or down tilts, both in one direction moves the map.
func _touch(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed and not hands_off:
			fingers[e.index] = e.position
		else:
			fingers.erase(e.index)
		_two = ""
		_start = fingers.values()
		return
	if not fingers.has(e.index):
		return
	var was: Vector2 = fingers[e.index]
	fingers[e.index] = e.position
	if fingers.size() != 2 or walking:
		return
	var k: Array = fingers.keys()
	var other: Vector2 = fingers[k[1] if k[0] == e.index else k[0]]
	if _two == "":
		var a: Vector2 = fingers[k[0]] - _start[0]
		var b: Vector2 = fingers[k[1]] - _start[1]
		if maxf(a.length(), b.length()) < 12.0:
			return
		var same := a.y * b.y > 0.0 and absf(a.y) > absf(a.x) * 1.4 and absf(b.y) > absf(b.x) * 1.4 and absf(a.y - b.y) < maxf(absf(a.y), absf(b.y)) * 0.7
		_two = "tilt" if same else "free"
	if _two == "tilt":
		pitch = clampf(pitch + (e.position.y - was.y) * 0.004, 0.06, PI * 0.5)
	else:
		var d0 := was - other
		var d1: Vector2 = e.position - other
		var g = ground_at((was + other) * 0.5)                  # what lies between the fingers stays between them
		if g != null and focus.distance_to(g) > dist * 5.0:
			g = null
		dist = clampf(dist * clampf(d0.length() / maxf(d1.length(), 1.0), 0.5, 2.0), NEAR, FAR)
		yaw += d0.angle_to(d1)
		if g == null:
			pan((e.position - was) * 0.5)
		else:
			for i in 2:
				_now()
				var there = ground_at((e.position + other) * 0.5)
				if there == null or there.distance_to(g) > dist:
					break
				focus += Vector2(g) - Vector2(there)
	_now()


func _now() -> void:
	_f = focus
	_d = dist
	_y = yaw
	_p = pitch
	_place()


func zoom(k: float, at: Vector2) -> void:
	var was := dist
	dist = clampf(dist * k, NEAR, FAR)
	var g = ground_at(at)
	if g != null:
		focus += (Vector2(g) - focus) * (1.0 - dist / was)


## moves the ground with the mouse
func pan(rel: Vector2) -> void:
	var h := float(get_viewport().get_visible_rect().size.y)
	var per := 2.0 * dist * tan(deg_to_rad(cam.fov * 0.5)) / h
	var m := Vector2(-rel.x, -rel.y / maxf(sin(pitch), 0.25)) * per
	focus += m.rotated(-yaw)
	_f = focus


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	if not hands_off and get_viewport().gui_get_focus_owner() == null and not Input.is_key_pressed(KEY_CTRL):
		var v := Vector2(float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)),
			float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))
		var turn := float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
		if walking:
			_look.x -= turn * dt * 1.8
			step((v + stick).limit_length(1.0).rotated(-_look.x) * dt * (12.0 if Input.is_key_pressed(KEY_SHIFT) else (2.6 if stick.length() < 0.8 else 4.5)))
		else:
			focus += v.rotated(-yaw) * dt * dist * 0.75
			yaw -= turn * dt * 1.4
	if limits.has_area():
		focus = focus.clamp(limits.position, limits.end)
		_eye = _eye.clamp(limits.position, limits.end)
	var k := 1.0 - exp(-dt * 11.0)
	_f = _f.lerp(focus, k)
	_d = lerpf(_d, dist, k)
	_y = lerpf(_y, yaw, k)
	_p = lerpf(_p, pitch, k)
	_place()


## one step on foot; houses stop you, or you slide along their walls
func step(way: Vector2) -> void:
	for q: Vector2 in [way, Vector2(way.x, 0.0), Vector2(0.0, way.y)]:
		if q != Vector2.ZERO and (not _shut(_eye + q + q.normalized() * 0.4) or _shut(_eye)):
			_eye += q
			return


func _place() -> void:
	if walking:
		cam.global_transform = Transform3D(Basis.from_euler(Vector3(_look.y, _look.x, 0)), Vector3(_eye.x, Geo.height(_eye.x, _eye.y) + 1.68, _eye.y))
		cam.near = 0.12
	else:
		var o := Vector3(_f.x, Geo.height(_f.x, _f.y) + 1.0, _f.y)
		var p := minf(_p, PI * 0.5 - 0.0005)
		var back := Vector3(sin(_y) * cos(p), sin(p), cos(_y) * cos(p))
		var at := o + back * _d
		at.y = maxf(at.y, Geo.height(at.x, at.z) + 1.2)
		cam.global_position = at
		cam.look_at(o, Vector3(-sin(_y), 0, -cos(_y)) if p > 1.3 else Vector3.UP)
		cam.near = clampf(_d * 0.01, 0.15, 6.0)
	if cam.global_transform != _last:
		_last = cam.global_transform
		moved.emit()


## where the town has to be drawn in detail
func middle() -> Vector2:
	if walking:
		return _eye
	var c := cam.global_position
	return _f.lerp(Vector2(c.x, c.z), 0.15)


func height_above() -> float:
	return cam.global_position.y - Geo.height(cam.global_position.x, cam.global_position.z)


## the ground under a point of the screen, null = sky
func ground_at(p: Vector2) -> Variant:
	var o := cam.project_ray_origin(p)
	var d := cam.project_ray_normal(p)
	if d.y > -0.004:
		return null
	var t := 0.0
	var last := 0.0
	var step := maxf((o.y - Geo.height(o.x, o.z)) * 0.25, 0.5)
	for i in 160:
		var q := o + d * t
		var gap := q.y - Geo.height(q.x, q.z) - 0.07
		if gap <= 0.0:
			for j in 18:                                    # halfway between above and below
				var m := (last + t) * 0.5
				var x := o + d * m
				if x.y - Geo.height(x.x, x.z) - 0.07 > 0.0:
					last = m
				else:
					t = m
			var r := o + d * t
			return Vector2(r.x, r.z)
		last = t
		t += maxf(gap / maxf(-d.y, 0.05) * 0.7, step * 0.05)
		if t > 30000.0:
			break
	return null


func seen(p: Vector2, up := 0.0) -> bool:
	return not cam.is_position_behind(Vector3(p.x, Geo.height(p.x, p.y) + 0.07 + up, p.y))


func to_screen(p: Vector2, up := 0.0) -> Vector2:
	return cam.unproject_position(Vector3(p.x, Geo.height(p.x, p.y) + 0.07 + up, p.y))


## pixels per metre around the point we look at
func scale_here() -> float:
	return get_viewport().get_visible_rect().size.y / (2.0 * maxf(_d, 1.0) * tan(deg_to_rad(cam.fov * 0.5)))
