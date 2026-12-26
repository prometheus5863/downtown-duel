extends Node
## Moves the limbs of everybody in the streets. A hundred people each animating themselves in every frame would cost a quarter of the
## frame: those close to you move in every frame, the others less often, and nobody far away throws a shadow of their own.

var list: Array = []                                ## [person, AnimationPlayer, seconds not shown yet, throws a shadow, pieces]


func add(m: Node3D) -> void:
	var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for p in list:
		if is_same(p[1], ap):                       # the same body in other clothes
			p[4] = _pieces(m)
			p[3] = true
			return
	list.append([m, ap, randf() * 0.05, true, _pieces(m)])


func _pieces(m: Node3D) -> Array:
	return m.find_children("*", "MeshInstance3D", true, false).filter(func(c): return c.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and c.visible)


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	var ahead := -cam.global_basis.z
	var i := list.size()
	while i > 0:
		i -= 1
		var p: Array = list[i]
		if not is_instance_valid(p[0]):
			list[i] = list[-1]
			list.pop_back()
			continue
		p[2] += dt
		var v: Vector3 = p[0].global_position - eye
		var d := v.length_squared()
		var wait := 0.0
		if d > 16.0 and v.dot(ahead) < 0.3 * sqrt(d):      # beside you or behind you
			wait = 0.25
		elif d > 196.0:
			wait = 0.030 if d < 1600.0 else 0.062
		if p[2] >= wait:
			p[1].advance(p[2])
			p[2] = 0.0
		var near := d < 1225.0
		if near != p[3]:
			p[3] = near
			for c in p[4]:
				if is_instance_valid(c):
					c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
