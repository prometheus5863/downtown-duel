extends Node3D
## The street lamps close to you really shine on walls and people after dark (the light on the ground is painted by pool.gdshader,
## so that it is there as far as you can see).

const N := 14
var world: Node3D
var _lights: Array[OmniLight3D] = []
var _at := {}                                       ## lamp position -> light
var _fill := OmniLight3D.new()                      ## what lit streets and walls throw back: without it people with a lamp in front of them are black
var _t := 0.0


func _ready() -> void:
	for i in N:
		var l := OmniLight3D.new()
		l.omni_range = 15.0
		l.omni_attenuation = 1.1
		l.light_color = Color(1.0, 0.93, 0.80)
		l.light_energy = 0.0
		l.light_specular = 0.4
		l.light_cull_mask = 0xFFFFF & ~2                # not on the ground and the roads
		l.visible = false
		add_child(l)
		_lights.append(l)
	_fill.omni_range = 13.0
	_fill.omni_attenuation = 0.6
	_fill.light_color = Color(1.0, 0.93, 0.82)
	_fill.light_specular = 0.0
	_fill.light_cull_mask = 0xFFFFF & ~2
	_fill.visible = false
	add_child(_fill)


func _process(dt: float) -> void:
	var night: float = world.night
	if night < 0.03:
		if not _at.is_empty():
			_at.clear()
			for l in _lights:
				l.visible = false
			_fill.visible = false
		return
	var eye := get_viewport().get_camera_3d()
	if eye:
		_fill.visible = true
		_fill.global_position = eye.global_position + Vector3.UP * 0.6
		_fill.light_energy = move_toward(_fill.light_energy, night * lerpf(0.10, 0.55, clampf(_at.size() / 7.0, 0.0, 1.0)), dt)
	for l in _lights:
		if l.visible:
			l.light_energy = move_toward(l.light_energy, 3.2 * night if l.get_meta("on", false) else 0.0, dt * 8.0)
			if l.light_energy <= 0.0:
				l.visible = false
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.25
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position - cam.global_basis.z * 6.0
	var near := []
	for k in world.tiles:
		var t: Dictionary = world.tiles[k]
		if t.level == 0 and world._gap(k, Vector2(p.x, p.z)) < 60.0:
			for h: Vector3 in t.heads:
				var d := h.distance_squared_to(p)
				if d < 4900.0:
					near.append([d, h])
	near.sort_custom(func(a, b): return a[0] < b[0])
	var want := {}
	for q in near.slice(0, N):
		want[q[1]] = true
	for h in _at.keys():
		if not want.has(h):
			_at[h].set_meta("on", false)
			_at.erase(h)
	for h in want:
		if _at.has(h):
			continue
		for l in _lights:
			if not l.visible:
				l.global_position = h - Vector3(0, 0.25, 0)
				l.light_energy = 0.0
				l.visible = true
				l.set_meta("on", true)
				_at[h] = l
				break
