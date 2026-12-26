extends CharacterBody3D
## A vehicle you can drive (F to get on and off). Steers like a bicycle model: the front wheels turn, grip limits how fast you corner.
## Height comes straight from the land, walls and houses stop it.

const Models := preload("res://scripts/twin/vehicle_models.gd")
const Geo := preload("res://scripts/twin/geo.gd")
const Person := preload("res://scripts/twin/person.gd")
## top speed (m/s), pull (m/s2), wheelbase, sideways grip (m/s2), size (half width, half length), two wheels, name, camera distance
const KIND := {"scooter": [23.0, 4.2, 1.25, 7.5, 0.35, 0.85, true, "Scooter", 4.6], "bike": [31.0, 6.0, 1.3, 8.5, 0.35, 0.95, true, "Motorcycle", 4.8], "cycle": [8.0, 1.8, 1.05, 5.0, 0.3, 0.8, true, "Bicycle", 4.2],
	"car": [36.0, 4.6, 2.45, 8.0, 0.82, 1.9, false, "Car", 6.8], "jeep": [33.0, 4.4, 2.45, 7.5, 0.84, 1.9, false, "Jeep", 7.0], "rickshaw": [9.0, 1.8, 1.8, 5.0, 0.5, 1.25, false, "E-rickshaw", 5.4], "tempo": [20.0, 2.6, 2.4, 6.0, 0.75, 1.9, false, "Goods carrier", 6.8],
	"tractor": [10.0, 2.4, 1.8, 5.0, 0.85, 1.4, false, "Tractor", 6.4], "truck": [22.0, 1.7, 4.0, 5.0, 1.2, 3.4, false, "Truck", 10.0], "bus": [24.0, 1.8, 5.9, 5.0, 1.22, 4.95, false, "Bus", 12.0]}
var kind := "scooter"
var paint := Color(0.5, 0.05, 0.05)
var speed := 0.0
var steer := 0.0
var driver: Node3D
var _model: MeshInstance3D
var _lean := 0.0
var _tilt := Basis()
static var mat: ShaderMaterial


static func material() -> ShaderMaterial:
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = load("res://shaders/twin/vehicle.gdshader")
		mat.set_shader_parameter("detail", load("res://assets/generated/detail.png"))
	return mat


static func model(k: String, c: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = Models.get_mesh(k)
	m.material_override = material()
	m.set_instance_shader_parameter("paint", c)
	m.visibility_range_end = 420.0
	return m


## someone sitting on it (two-wheelers, rickshaws and tractors are open)
static func rider(k: String, who: int, want := "driver") -> Node3D:
	var at: Array = {"scooter": [0.0, 0.18, 0.30], "bike": [0.0, 0.24, 0.32], "cycle": [0.0, 0.38, 0.18], "rickshaw": [0.0, 0.08, -0.38], "tractor": [0.0, 0.54, 0.74]}.get(k, [])
	if at.is_empty():
		return null
	var p := Person.make(who, want)
	p.rotation.y = PI
	p.position = Vector3(at[0], at[1], at[2])
	var ap: AnimationPlayer = p.find_children("*", "AnimationPlayer", true, false)[0]
	ap.get_animation("Driving").loop_mode = Animation.LOOP_LINEAR
	ap.play("Driving", -1, 0.35)
	return p


func _ready() -> void:
	add_to_group("vehicle")
	collision_layer = 8
	collision_mask = 1 | 8
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_model = model(kind, paint)
	add_child(_model)
	var k: Array = KIND[kind]
	var n := 1 if k[6] else int(ceilf(k[5] / 1.3)) + 1
	for i in n:
		var cs := CollisionShape3D.new()
		var s := SphereShape3D.new()
		s.radius = maxf(k[4], 0.42)
		cs.shape = s
		cs.position = Vector3(0, s.radius + 0.42, 0.0 if n == 1 else lerpf(-k[5] + s.radius, k[5] - s.radius, float(i) / (n - 1)))
		add_child(cs)
	_settle(1.0)


func seat() -> Vector3:
	return global_position + Vector3.UP * (1.35 if KIND[kind][6] else 1.45)


func mount(who: int) -> void:
	driver = rider(kind, who, "hero")
	if driver:
		_model.add_child(driver)


func unmount() -> void:
	if driver:
		driver.queue_free()
	driver = null
	speed = 0.0
	velocity = Vector3.ZERO


func drive(delta: float, control: bool) -> void:
	var k: Array = KIND[kind]
	var gas := Input.get_axis("move_back", "move_forward") if control else 0.0
	var turn := Input.get_axis("move_right", "move_left") if control else 0.0
	var brake := control and Input.is_action_pressed("dodge")
	var g := Geo.ground(global_position.x, global_position.z)
	var rough := 1.0 if g in [9, Geo.CLASS.PAVED, Geo.CLASS.YARD] else (0.62 if kind != "tractor" and kind != "jeep" else 0.9)
	var top: float = k[0] * rough * (1.0 if Input.is_action_pressed("sprint") else 0.62)
	var fw := -global_basis.z
	var slope := (Geo.height(global_position.x + fw.x * 3.0, global_position.z + fw.z * 3.0) - Geo.height(global_position.x - fw.x * 3.0, global_position.z - fw.z * 3.0)) / 6.0
	if brake:
		speed = move_toward(speed, 0.0, 9.0 * delta)
	elif gas > 0.0:
		speed = move_toward(speed, top, (k[1] * (1.0 - clampf(speed / top, 0.0, 1.0) * 0.7) if speed >= 0.0 else 8.0) * delta) if speed < top else move_toward(speed, top, 3.0 * delta)
	elif gas < 0.0:
		speed = move_toward(speed, -3.0, (7.0 if speed > 0.0 else 2.0) * delta)
	else:
		speed = move_toward(speed, 0.0, (0.7 + absf(speed) * 0.05) * delta)
	speed -= slope * 4.0 * delta if absf(speed) > 0.5 else 0.0
	steer = lerpf(steer, turn, 1.0 - exp(-(6.0 if turn != 0.0 else 9.0) * delta))
	var grip: float = k[3]
	var most := minf(0.62, atan(grip * k[2] / maxf(speed * speed, 1.0)))        # radians of front wheel the tyres can hold
	var rate := speed / float(k[2]) * tan(steer * most)
	rotation.y += rate * delta
	var before := global_position
	velocity = -global_basis.z * speed
	velocity.y = 0.0
	move_and_slide()
	var moved := (global_position - before) * Vector3(1, 0, 1)
	if absf(speed) > 1.0 and moved.length() < absf(speed) * delta * 0.55:      # ran into something
		speed *= 0.35
	_lean = lerpf(_lean, clampf(rate * speed / 9.8, -0.75, 0.75), 1.0 - exp(-7.0 * delta))
	_settle(delta)


func _settle(delta: float) -> void:
	var x := global_position.x
	var z := global_position.z
	global_position.y = Geo.height(x, z) + 0.12
	var b := Basis(Vector3.UP, rotation.y)
	var up := (b.inverse() * Geo.normal(x, z)).normalized()
	var rt := Vector3.RIGHT.slide(up).normalized()
	_tilt = _tilt.slerp(Basis(rt, up, rt.cross(up)).orthonormalized(), 1.0 - exp(-9.0 * delta)).orthonormalized()
	_model.basis = _tilt * Basis(Vector3.BACK, _lean if KIND[kind][6] else -_lean * 0.08)
