extends Node3D
## Inside of a building (placed by tools/gen_world.py). Its children are the furniture: only drawn while the
## player is close. Everything that asks "am I indoors?" (camera, minimap) uses contains().

@export var center := Vector3.ZERO           ## world position of the floor's middle
@export var half := Vector3(3, 3, 3)         ## half width / full height / half depth, before `yaw`
@export var yaw := 0.0
@export var show_range := 42.0

var _player: Node3D
var _t := 0.0


func _ready() -> void:
	add_to_group("interior")
	_t = randf() * 0.4


func contains(p: Vector3) -> bool:
	if process_mode == PROCESS_MODE_DISABLED:           # not built yet in this age
		return false
	var l := (p - center).rotated(Vector3.UP, -yaw)
	return absf(l.x) < half.x and absf(l.z) < half.z and l.y > -0.5 and l.y < half.y


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.4
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")
	if _player:
		var cam := get_viewport().get_camera_3d()
		var d := minf(_player.global_position.distance_to(center), cam.global_position.distance_to(center) if cam else INF)
		visible = d < show_range + half.x
