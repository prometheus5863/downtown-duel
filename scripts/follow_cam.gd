extends Node
## The gameplay camera (created by player.gd as `rig`). It drives CamPivot (yaw) -> SpringArm3D (pitch) -> Camera3D;
## SpringArm3D is only a transform and the home of the wanted distance (`spring_length`): its own collision is off,
## because it treated every creature as a wall and yanked the view in.
##  - runs every rendered frame on the player's interpolated position, so it's smooth above 60 fps
##  - walls pull it in at once and let it out slowly; creatures, people and thin things (trunks, posts) never do
##  - whoever stands between the lens and the hero turns see-through; so does the hero when the camera is very close
##  - lock-on turns smoothly, keeps both fighters in frame; a sideways flick switches target
##  - auto-follow (default on touch): swings in behind you when you run and haven't touched the camera for a moment,
##    and drifts away from a wall that is about to block the view
## Options (controls screen, stored in user://camera.cfg): sens, invert, follow, shake.

const Graphics := preload("res://scripts/graphics.gd")
const PATH := "user://camera.cfg"

var hard_mask := 1                   # world geometry (creatures share the layer and are skipped by type); inside a real house: its rooms
const THIN := 1.1                    # m: colliders narrower than this don't move the camera
const LENS := Vector2(0.26, 0.18)    # half size of the lens probe
const MIN_DIST := 0.45
const PITCH_MIN := -1.25
const PITCH_MAX := 0.45
const REST_PITCH := -0.3
const FOLLOW_DELAY := 0.9            # s without camera input before auto-follow starts
const FOLLOW_RATE := 0.75            # rad/s at a run, moving sideways
const GHOST := 0.6                   # knocked-out companions
const FLICK := 0.45                  # rad of quick sideways look that switches the lock-on target

var player: Node3D
var pivot: Node3D
var arm: SpringArm3D
var camera: Camera3D
var model: Node3D                    ## hero model, moved to the interpolated position every frame

var opt := {"sens": 1.0, "invert": false, "follow": false, "shake": 1.0}
var pos := Vector3.ZERO              ## interpolated player position this frame

var _prev := Vector3.ZERO
var _cur := Vector3.ZERO
var _focus := Vector3.ZERO
var _pending := Vector2.ZERO         # look input still to be applied (touch and keys are smoothed over ~2 frames)
var _spin := Vector2.ZERO            # leftover speed of a finger flick
var _idle_t := 0.0                   # s since the last camera input
var _follow_w := 0.0
var _follow_chosen := false
var _recentre := false
var _want := 6.0
var _dist := 6.0
var _hold_t := 0.0                   # wait a moment before moving back out, so passing pillars don't pump the zoom
var _lock_w := 0.0
var _lock_off := Vector3.ZERO
var _flick := 0.0
var _flick_cd := 0.0
var _trauma := 0.0
var _noise := FastNoiseLite.new()
var _time := 0.0
var _fov := 75.0
var _ignore: Array[RID] = []
var _ignore_t := 0.0
var _thin := {}                      # "collider:shape" -> bool
var _near: Array = []                # characters close enough to block the view
var _near_t := 0.0
var _fades := {}                     # instance id -> current fade
var _hero_fade := 0.0
var _mats := {}                      # mesh instance id -> [mesh, [original overrides], [dithered copies]]


func setup(p: Node3D) -> void:
	player = p
	pivot = p.cam_pivot
	arm = p.spring_arm
	camera = p.camera
	name = "CameraRig"
	process_priority = 10                       # after everything that moves
	arm.set_physics_process_internal(false)
	_noise.frequency = 1.0
	_fov = camera.fov
	_want = arm.spring_length
	_dist = _want
	_load()
	snap()


## Jump to the player (spawn, teleport, load).
func snap() -> void:
	_prev = player.global_position
	_cur = _prev
	pos = _cur
	_focus = _cur + Vector3.UP * player.cam_height
	pivot.global_position = _focus


## Called by the player at the end of each physics tick.
func tick() -> void:
	_prev = _cur
	_cur = player.global_position
	if _prev.distance_to(_cur) > 3.0:
		snap()


# ------------------------------------------------------------------ input

## Turn by `d` radians (x = yaw, y = pitch). smooth = spread over a couple of frames (touch, keys).
func look(d: Vector2, smooth := false) -> void:
	if d == Vector2.ZERO:
		return
	d *= float(opt.sens)
	if opt.invert:
		d.y = -d.y
	_idle_t = 0.0
	_follow_w = 0.0
	_recentre = false
	_spin = Vector2.ZERO
	if player.locked:                            # sideways movement picks another target instead of turning
		_flick += d.x
		if absf(_flick) > FLICK and _flick_cd <= 0.0:
			player.switch_target(signf(_flick))
			_flick = 0.0
			_flick_cd = 0.35
		d.x = 0.0
	if smooth:
		_pending += d
	else:
		_turn(d)


## A finger let go while moving at `v` rad/s: glide to a stop.
func fling(v: Vector2) -> void:
	if v.length() > 0.8 and not player.locked:
		v *= float(opt.sens)
		_spin = Vector2(v.x, v.y * (-0.4 if opt.invert else 0.4)).limit_length(3.5)


## Finger down on the camera side: stop gliding.
func hold() -> void:
	_spin = Vector2.ZERO
	_idle_t = 0.0


## Swing round behind the hero (double tap; lock-on with nobody around).
func recentre() -> void:
	_recentre = true


func shake(amount: float) -> void:
	_trauma = clampf(maxf(_trauma, amount), 0.0, 1.0)


func _turn(d: Vector2) -> void:
	pivot.rotation.y = wrapf(pivot.rotation.y - d.x, -PI, PI)
	arm.rotation.x = clampf(arm.rotation.x - d.y, PITCH_MIN, PITCH_MAX)


# ------------------------------------------------------------------ every frame

func _process(scaled: float) -> void:
	var delta := minf(scaled / maxf(Engine.time_scale, 0.05), 0.1)       # hit-stop must not freeze the view
	_time += delta
	if not player.is_physics_processing():
		tick()
	pos = _prev.lerp(_cur, clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0))
	if model:
		model.position = Vector3(0, -1, 0) + player.global_basis.inverse() * (pos - player.global_position)
	_idle_t += delta
	_flick = move_toward(_flick, 0.0, delta * 1.2)
	_flick_cd -= delta

	var part := 1.0 - exp(-32.0 * delta)
	_turn(_pending * part)
	_pending *= 1.0 - part
	if _spin != Vector2.ZERO:
		_turn(_spin * delta)
		_spin *= exp(-7.0 * delta)
		if _spin.length() < 0.05:
			_spin = Vector2.ZERO
	_steer(delta)
	_place(delta)
	_feel(delta)
	_fade(delta)


## Lock-on, recentring and auto-follow.
func _steer(delta: float) -> void:
	var v: Vector3 = player.velocity * Vector3(1, 0, 1)
	var goal_off := Vector3.ZERO
	if player.locked and is_instance_valid(player.target):
		var to: Vector3 = (player.target.global_position - pos) * Vector3(1, 0, 1)
		var d := to.length()
		if d > 0.3:                              # slower when it's on top of you, or it would whip around
			_yaw_to(atan2(-to.x, -to.z), 7.5 * clampf(d / 3.0, 0.15, 1.0), delta)
		goal_off = (to * 0.22).limit_length(1.6)
		_lock_w = lerpf(_lock_w, 1.0, 1.0 - exp(-4.0 * delta))
	else:
		_lock_w = lerpf(_lock_w, 0.0, 1.0 - exp(-4.0 * delta))
		if _recentre:
			var want: float = player.global_rotation.y
			_yaw_to(want, 9.0, delta)
			arm.rotation.x = lerpf(arm.rotation.x, REST_PITCH, 1.0 - exp(-6.0 * delta))
			if absf(angle_difference(pivot.rotation.y, want)) < 0.03:
				_recentre = false
		elif opt.follow and _idle_t > FOLLOW_DELAY and _spin == Vector2.ZERO and v.length() > 1.5 and player.can_control:
			_follow_w = move_toward(_follow_w, 1.0, delta / 0.7)
			# sin(): full rate when running sideways, none when running away from or straight at the camera
			var off := angle_difference(pivot.rotation.y, atan2(-v.x, -v.z))
			var rate := sin(off) * FOLLOW_RATE * clampf(v.length() / 6.0, 0.0, 1.4) + _whiskers()
			pivot.rotation.y = wrapf(pivot.rotation.y + rate * _follow_w * delta, -PI, PI)
			var p := clampf(arm.rotation.x, -0.55, -0.12)
			arm.rotation.x = lerpf(arm.rotation.x, p, (1.0 - exp(-1.5 * delta)) * _follow_w)
		else:
			_follow_w = 0.0
	_lock_off = _lock_off.lerp(goal_off, 1.0 - exp(-5.0 * delta))


func _yaw_to(want: float, rate: float, delta: float) -> void:
	pivot.rotation.y = lerp_angle(pivot.rotation.y, want, 1.0 - exp(-rate * delta))


## Feelers to both sides of the arm: turn away from the side that is about to be blocked.
func _whiskers() -> float:
	var push := 0.0
	for side in [-1.0, 1.0]:
		var dir := arm.global_basis.z.rotated(Vector3.UP, 0.5 * side)
		var r := _ray(_focus, _focus + dir * _want)
		if not r.is_empty():
			push -= side * (1.0 - _focus.distance_to(r.position) / _want)
	return push * 0.9


func _place(delta: float) -> void:
	var goal: Vector3 = pos + Vector3.UP * player.cam_height
	var f := 1.0 - exp(-20.0 * delta)
	var y := lerpf(_focus.y, goal.y, 1.0 - exp(-10.0 * delta))           # stairs and kerbs: softer than walking
	y = clampf(y, goal.y - 0.8, goal.y + 0.8)
	_focus = Vector3(lerpf(_focus.x, goal.x, f), y, lerpf(_focus.z, goal.z, f))
	var look_from := _focus + _lock_off * _lock_w
	if _lock_off.length() > 0.05:
		var r := _ray(_focus, look_from)
		if not r.is_empty():
			look_from = _focus
	pivot.global_position = look_from

	# looking up from below: come closer instead of scraping along the ground
	var pitch := arm.rotation.x
	var close := lerpf(1.0, 0.5, smoothstep(-0.05, PITCH_MAX, pitch))
	var tall := 0.0
	if player.locked and is_instance_valid(player.target) and player.target.get("height") != null:
		tall = clampf(float(player.target.height) - 1.5, 0.0, 4.0) * 0.6 + 0.6
	var goal_len: float = (arm.spring_length + (tall * _lock_w if not player.indoors else 0.0)) * close
	_want = lerpf(_want, goal_len, 1.0 - exp(-9.0 * delta))
	var clear := _clear_length(look_from, _want)
	if clear < _dist:
		_dist = clear
		_hold_t = 0.18 if clear < _want - 0.05 else 0.0
	else:
		_hold_t -= delta
		if _hold_t <= 0.0:
			_dist = lerpf(_dist, clear, 1.0 - exp(-4.5 * delta))
	camera.position = Vector3(0, 0, _dist)


func _feel(delta: float) -> void:
	_trauma = move_toward(_trauma, 0.0, delta * 1.6)
	var a := _trauma * _trauma * 1.6 * float(opt.shake)                    # smooth noise, not per-frame jitter
	camera.h_offset = _noise.get_noise_2d(_time * 14.0, 0.0) * a
	camera.v_offset = _noise.get_noise_2d(0.0, _time * 14.0) * a
	camera.fov = lerpf(camera.fov, _fov + (6.0 if player.sprinting else 0.0), 1.0 - exp(-5.0 * delta))


# ------------------------------------------------------------------ walls

## How far the camera can sit from `from` along the arm (five rays to the corners and centre of the lens).
func _clear_length(from: Vector3, length: float) -> float:
	_ignore_t -= get_process_delta_time()
	if _ignore_t <= 0.0:
		_ignore_t = 1.0
		_ignore = [player.get_rid()]
	var b := arm.global_basis
	var out := length
	for c in [Vector2.ZERO, Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var end: Vector3 = from + b.z * length + b.x * c.x * LENS.x + b.y * c.y * LENS.y
		var r := _ray(from, end)
		if not r.is_empty():
			out = minf(out, (r.position - from).dot(b.z) - 0.18)
	out = maxf(out, MIN_DIST)
	# never stop inside something that was skipped (a trunk, a post): step in front of it
	var q := PhysicsPointQueryParameters3D.new()
	q.collision_mask = hard_mask
	for i in 6:
		q.position = from + b.z * out
		var inside := false
		for h in _space().intersect_point(q, 4):
			if not (h.collider is CharacterBody3D):
				inside = true
		if not inside or out <= MIN_DIST + 0.3:
			break
		out -= 0.3
	return out


func _space() -> PhysicsDirectSpaceState3D:
	return player.get_world_3d().direct_space_state


## First thing on the way that should stop the camera; {} if none.
func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, hard_mask)
	for i in 10:
		q.exclude = _ignore
		var r := _space().intersect_ray(q)
		if r.is_empty():
			return {}
		if not (r.collider is CharacterBody3D or _is_thin(r.collider, r.shape)):
			return r
		_ignore.append(r.rid)
	return {}


func _is_thin(body: Object, shape: int) -> bool:
	var key := "%d:%d" % [body.get_instance_id(), shape]
	if _thin.has(key):
		return _thin[key]
	var out: bool = body.has_meta("thin") and body.get_meta("thin")      # scatter.gd: a body of nothing but trunks
	# a body with several shapes is a building or a wall set: the exclusion is per body, so never skip those
	if body is StaticBody3D and body.get_shape_owners().size() == 1:
		var id: int = body.get_shape_owners()[0]
		var s: Shape3D = body.shape_owner_get_shape(id, 0) if body.shape_owner_get_shape_count(id) == 1 else null
		var k: Vector3 = body.global_basis.get_scale()
		if s is BoxShape3D:
			out = maxf(s.size.x * k.x, s.size.z * k.z) < THIN
		elif s is CylinderShape3D or s is CapsuleShape3D:
			out = s.radius * 2.0 * k.x < THIN
	_thin[key] = out
	return out


# ------------------------------------------------------------------ see-through creatures

func _fade(delta: float) -> void:
	_near_t -= delta
	if _near_t <= 0.0:
		_near_t = 0.2
		_find_near()
	var eye := camera.global_position
	var chest := pos + Vector3.UP * 0.3
	for c in _near:
		if not is_instance_valid(c):
			continue
		var want := 0.0 if player.talking or not camera.current else _blocking(c, eye, chest)
		if c.get("exhausted"):
			want = maxf(want, GHOST)
		var id: int = c.get_instance_id()
		var now: float = _fades.get(id, 0.0)
		if is_equal_approx(now, want):
			continue
		now = move_toward(now, want, delta * 5.0)
		_fades[id] = now
		_apply_fade(c, now)
		if now == 0.0:
			_fades.erase(id)
	# the hero, when a wall pushes the camera right up to their head
	var h := clampf(inverse_lerp(1.5, 0.7, _dist), 0.0, 1.0) * 0.85
	if absf(h - _hero_fade) > 0.02 or (h == 0.0 and _hero_fade != 0.0):
		_hero_fade = h
		if model:
			for m in model.find_children("*", "MeshInstance3D", true, false):
				_see_through(m, h)


## How see-through a character is right now (0 = solid).
func fade_of(c: Node) -> float:
	return _fades.get(c.get_instance_id(), 0.0)


func _find_near() -> void:
	var list := {}
	for group in ["enemy", "interactable", "townsfolk"]:
		for c in get_tree().get_nodes_in_group(group):
			if (c is CharacterBody3D or c.has_method("open_shop") or group == "townsfolk") and c.global_position.distance_squared_to(pos) < 225.0:
				list[c] = true
	for c in player.party:
		if is_instance_valid(c):
			list[c] = true
	for c in _near:                               # keep the ones that still have to fade back in
		if is_instance_valid(c) and _fades.has(c.get_instance_id()):
			list[c] = true
	_near = list.keys()


## 0 = leave it solid ... 0.85 = almost gone.
func _blocking(c: Node3D, eye: Vector3, chest: Vector3) -> float:
	var h: float = c.get("height") if c.get("height") != null else 1.8
	var r: float = c.get("radius") if c.get("radius") != null else 0.4
	var mid := c.global_position + Vector3.UP * h * 0.5
	var line := chest - eye
	var t := clampf((mid - eye).dot(line) / maxf(line.length_squared(), 0.01), 0.0, 1.0)
	var gap := mid - (eye + line * t)
	var side := Vector2(gap.x, gap.z).length()
	if side < r + 0.7 and absf(gap.y) < h * 0.5 + 0.5 and (eye + line * t).distance_to(eye) < r + 1.0:
		return 0.85                                # right in front of the lens
	if t > 0.9 or side > r + 0.4 or absf(gap.y) > h * 0.5 + 0.35:
		return 0.0
	var fighting: bool = c == player.target and player.locked or c.get("_state") in ["windup", "lunge"]
	return 0.4 if fighting else 0.75               # attacks must stay readable


func _apply_fade(c: Node3D, f: float) -> void:
	var meshes: Array = c._meshes if c.get("_meshes") != null else c.find_children("*", "MeshInstance3D", true, false)
	for m in meshes:
		if is_instance_valid(m):
			_see_through(m, f)
	var tag = c.get("_friend_tag")
	if tag:
		tag.visible = f <= GHOST


## Dithered copies of the materials: works in both renderers (GeometryInstance3D.transparency does nothing in
## Compatibility and turns creatures milky in Forward+) and keeps depth sorting right.
func _see_through(m: MeshInstance3D, f: float) -> void:
	if m.mesh == null:
		return
	var id := m.get_instance_id()
	if f <= 0.0:
		_restore(id)
		return
	if not _mats.has(id):
		var was := []
		var copies := []
		for i in m.get_surface_override_material_count():
			var active := m.get_active_material(i)
			was.append(m.get_surface_override_material(i))
			var copy: Material = active.duplicate() if active is BaseMaterial3D else null
			if copy:
				copy.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
				m.set_surface_override_material(i, copy)
			copies.append(copy)
		_mats[id] = [m, was, copies]
	# distance fade is smoothstep(min, max, distance): a huge range placed so that every distance gives 1 - f
	var x := 0.5 - sin(asin(clampf(1.0 - 2.0 * (1.0 - f), -1.0, 1.0)) / 3.0)
	for copy in _mats[id][2]:
		if copy:
			copy.distance_fade_min_distance = -x * 100000.0
			copy.distance_fade_max_distance = (1.0 - x) * 100000.0


func _restore(id: int) -> void:
	if not _mats.has(id):
		return
	var e: Array = _mats[id]
	_mats.erase(id)
	if not is_instance_valid(e[0]):
		return
	for i in mini(e[2].size(), e[0].get_surface_override_material_count()):
		var now: Material = e[0].get_surface_override_material(i)
		if now == e[2][i]:
			e[0].set_surface_override_material(i, e[1][i])
		elif now is BaseMaterial3D:                  # re-tinted from our copy meanwhile (an Alpha getting angry)
			now.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED


func _exit_tree() -> void:
	for id in _mats.keys():
		_restore(id)


# ------------------------------------------------------------------ options

## Touch controls are on: swing in behind the hero by default, unless the player chose otherwise.
func touch_defaults() -> void:
	if not _follow_chosen:
		opt.follow = true


func set_opt(key: String, value) -> void:
	opt[key] = value
	if key == "follow":
		_follow_chosen = true
	if Graphics.forced_tier >= 0:                  # tests and tools never touch the real settings
		return
	var c := ConfigFile.new()
	for k in opt:
		if k != "follow" or _follow_chosen:
			c.set_value("camera", k, opt[k])
	c.save(PATH)


func _load() -> void:
	var c := ConfigFile.new()
	if Graphics.forced_tier < 0 and c.load(PATH) == OK:
		for k in opt:
			opt[k] = c.get_value("camera", k, opt[k])
		_follow_chosen = c.has_section_key("camera", "follow")
