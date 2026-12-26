extends SceneTree
## The gameplay camera (follow_cam.gd): creatures never move it, walls do, blockers turn see-through, companions
## stay out of the view, lock-on is smooth, touch drags / pinch / flicks work.

const Harness := preload("res://tests/harness.gd")
const Factory := preload("res://scripts/creature_factory.gd")

var t: Harness
var p: Node
var rig: Node


func _init() -> void:
	_run()


func wait(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func place(at: Vector3, yaw := 0.0) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	p.cam_pivot.rotation = Vector3(0, yaw, 0)
	p.spring_arm.rotation.x = -0.3
	p.spring_arm.spring_length = 6.0
	await wait(60)


func creature(at: Vector3) -> Node:
	for e in get_nodes_in_group("enemy"):
		if not e.is_boss and not e.is_dummy() and e.alive:
			e.global_position = at
			e.set_physics_process(false)
			e.remove_from_group("enemy")
			e.add_to_group("enemy")
			return e
	return null


func _run() -> void:
	t = Harness.new(self, 60.0)
	var arena: Node = await t.world()
	p = arena.get_node("Player")
	rig = p.rig
	p.regen_rate = 9999.0
	var open := Vector3(3, 1.1, 14)
	await place(open)
	t.ok(absf(rig._dist - 6.0) < 0.1, "open ground: full distance", str(rig._dist))

	# --- creatures don't push the camera, they fade
	p.spring_arm.rotation.x = -0.02                 # level view: even a small creature is in the way
	var e := creature(p.global_position + Vector3(0, -0.4, 3.0))
	await wait(40)
	t.ok(absf(rig._dist - 6.0) < 0.1, "a creature between camera and hero doesn't move the camera", str(rig._dist))
	t.ok(rig.fade_of(e) > 0.5, "it turns see-through", str(rig.fade_of(e)))
	e.global_position = p.global_position + Vector3(0, -1.0, -4.0)
	await wait(40)
	t.ok(rig.fade_of(e) == 0.0, "and solid again in front of the hero")
	e.global_position = p.camera.global_position - Vector3.UP * e.height * 0.5
	await wait(40)
	t.ok(absf(rig._dist - 6.0) < 0.1 and rig.fade_of(e) > 0.8, "right on the lens: almost gone, camera still", str(rig.fade_of(e)))

	# --- a wall does, at once, and lets go slowly
	e.global_position = Vector3(60, 0, 60)
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3(8, 8, 0.4)
	wall.add_child(cs)
	arena.add_child(wall)
	wall.global_position = p.global_position + Vector3(0, 0, 3.0)
	await wait(3)
	t.ok(rig._dist < 3.2, "a wall pulls it in at once", str(rig._dist))
	t.ok(p.camera.global_position.z < wall.global_position.z - 0.2, "the lens stays on our side of the wall")
	wall.global_position.y = 100.0
	await wait(6)
	t.ok(rig._dist < 4.0, "it doesn't jump back", str(rig._dist))
	await wait(90)
	t.ok(rig._dist > 5.8, "but gets there", str(rig._dist))
	wall.queue_free()
	wall = StaticBody3D.new()
	cs = CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3(0.5, 8, 0.5)
	wall.add_child(cs)
	arena.add_child(wall)
	wall.global_position = p.global_position + Vector3(0, 0, 3.0)
	await wait(5)
	t.ok(rig._dist > 5.8, "a thin post doesn't", str(rig._dist))
	wall.queue_free()

	# --- smooth: no jumps while running, whatever the frame rate does
	await place(Vector3(3, 1.1, 14))
	var worst := 0.0
	Input.action_press("move_forward")
	await wait(20)
	var last: Vector3 = p.camera.global_position
	var last_step := 0.0
	for i in 40:
		await process_frame
		var step: float = p.camera.global_position.distance_to(last)
		worst = maxf(worst, step)
		last = p.camera.global_position
		last_step = step
	Input.action_release("move_forward")
	t.ok(worst < 0.6 and last_step >= 0.0, "running: the camera glides", str(worst))

	# --- lock-on turns smoothly and can switch target
	await place(open)
	var a := creature(p.global_position + Vector3(6, -1.0, 0))
	for x in get_nodes_in_group("enemy"):
		if x != a and x.global_position.distance_to(p.global_position) < 26.0:
			x.global_position += Vector3(0, 0, 400)
			x.set_physics_process(false)
	p.target = a
	p.locked = true
	await process_frame
	await process_frame
	t.ok(absf(p.cam_pivot.rotation.y) < 0.8, "lock-on doesn't snap", str(p.cam_pivot.rotation.y))
	await wait(90)
	t.ok(absf(angle_difference(p.cam_pivot.rotation.y, -PI / 2.0)) < 0.1, "it ends up facing the target", str(p.cam_pivot.rotation.y))
	var b: Node = null
	for x in get_nodes_in_group("enemy"):
		if x != a and not x.is_dummy() and x.alive:
			b = x
			break
	b.global_position = p.global_position + Vector3(6, -1.0, 5)         # to the right of `a`, seen from the camera
	b.set_physics_process(false)
	p.rotate_camera(Vector2(0.5, 0))
	t.ok(p.target == b, "a flick to the right picks the creature on the right")
	p.locked = false
	a.global_position.z += 400
	b.global_position.z += 400

	# --- companions keep out of the picture
	await place(open)
	var c: Node = Factory.spawn_companion({"uid": "cam", "species": a.species, "name": "Pal", "level": 1}, p, p.global_position + Vector3(0, -1, 2))
	p.party.append(c)
	await wait(120)
	var rel: Vector3 = (c.global_position - p.global_position).rotated(Vector3.UP, -p.cam_pivot.rotation.y)
	t.ok(absf(rel.x) > 1.5, "a companion waits beside the hero, not in front of the lens", str(rel))
	t.ok(rig.fade_of(c) == 0.0, "and is fully visible there")
	var moved: Vector3 = c.global_position
	p.rotate_camera(Vector2(0.6, 0))
	await wait(60)
	t.ok(c.global_position.distance_to(moved) < 0.6, "looking around doesn't make it run in circles", str(c.global_position.distance_to(moved)))

	p.party_command = "heel"
	Input.action_press("move_forward")
	await wait(90)
	rel = (c.global_position - p.global_position).rotated(Vector3.UP, -p.cam_pivot.rotation.y)
	Input.action_release("move_forward")
	t.ok(absf(rel.x) > 1.2 and rel.z < 1.5, "on the run it keeps up at the hero's side", str(rel))

	# --- auto-follow
	await place(open)
	rig.opt.follow = true
	Input.action_press("move_right")
	await wait(150)
	Input.action_release("move_right")
	t.ok(p.cam_pivot.rotation.y < -0.2, "auto-follow swings in behind a running hero", str(p.cam_pivot.rotation.y))
	rig.opt.follow = false
	p.look_at(p.global_position + Vector3(1, 0, 0))
	rig.recentre()
	await wait(60)
	t.ok(absf(angle_difference(p.cam_pivot.rotation.y, p.global_rotation.y)) < 0.05, "recentre looks where the hero looks")

	# --- a browser that refuses to capture the mouse (headless refuses too): drag looks, a short click attacks
	var press := func(down: bool):
		var e2 := InputEventMouseButton.new()
		e2.button_index = MOUSE_BUTTON_LEFT
		e2.pressed = down
		p._unhandled_input(e2)
	press.call(true)
	press.call(false)
	await create_timer(0.8).timeout
	t.ok(p.drag_look, "refused mouse capture switches to drag-look")
	var yaw: float = p.cam_pivot.rotation.y
	press.call(true)
	for i in 10:
		var mv := InputEventMouseMotion.new()
		mv.screen_relative = Vector2(20, 0)
		p._unhandled_input(mv)
	await wait(20)
	t.ok(absf(angle_difference(yaw, p.cam_pivot.rotation.y)) > 0.5, "dragging turns the camera", str(p.cam_pivot.rotation.y - yaw))
	p._queued_attack = ""
	press.call(false)
	t.ok(p._queued_attack == "", "letting go after a drag doesn't attack")
	press.call(true)
	press.call(false)
	t.ok(p._queued_attack == "strike", "a short click does")

	# --- options
	rig.opt.invert = true
	var pitch: float = p.spring_arm.rotation.x
	p.rotate_camera(Vector2(0, 0.1))
	t.ok(p.spring_arm.rotation.x > pitch, "invert up/down")
	rig.opt.invert = false
	t.finish()
