extends RefCounted
## The hero's animation graph, built in code on the UAL rig:
##   idle -> walk -> jog -> sprint blend (by real speed)  ->  upper-body one-shots (attacks while moving: the legs
##   keep running)  ->  full-body one-shots (attacks standing still, rolls, hits)
## plus procedural motion on the model: it turns smoothly although the body snaps to its facing, leans into
## corners and into starts and stops. A tool appears in the right hand while it's being used.

const LEGS := ["root", "pelvis", "thigh", "calf", "foot", "ball"]
const LOCO := [["Idle", 0.0], ["Walk", 1.7], ["Jog_Fwd", 6.0], ["Sprint", 9.3]]      ## clip, its speed in m/s

var tree: AnimationTree
var model: Node3D
var _anim: AnimationPlayer
var _graph: AnimationNodeBlendTree
var _speed := 0.0
var _yaw := 0.0
var _lean := Vector2.ZERO               # forward, sideways
var _prev_v := Vector3.ZERO
var _tools := {}                        # "pick" / "axe" -> model in the hand
var _tool_t := 0.0


func _init(m: Node3D, tool_models: Array) -> void:
	model = m
	_anim = m.find_children("*", "AnimationPlayer", true, false)[0]
	for l in LOCO:
		_anim.get_animation(l[0]).loop_mode = Animation.LOOP_LINEAR
	_graph = AnimationNodeBlendTree.new()
	var loco := AnimationNodeBlendSpace1D.new()
	loco.max_space = LOCO.size() - 1
	loco.min_space = 0
	loco.sync = true
	for i in LOCO.size():
		loco.add_blend_point(_clip(LOCO[i][0]), i, -1, LOCO[i][0])
	_graph.add_node("loco", loco)
	_graph.add_node("rate", AnimationNodeTimeScale.new())
	_graph.connect_node("rate", 0, "loco")
	_layer("upper", "rate", true)
	_layer("full", "upper", false)
	_graph.connect_node("output", 0, "full")
	tree = AnimationTree.new()
	tree.name = "HeroAnim"
	tree.tree_root = _graph
	m.add_child(tree)
	tree.root_node = tree.get_path_to(_anim.get_node(_anim.root_node))
	tree.anim_player = tree.get_path_to(_anim)
	tree.active = true
	_yaw = m.global_rotation.y
	var skel: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
	for scene in tool_models:
		var hand := BoneAttachment3D.new()
		hand.bone_name = "hand_r"
		skel.add_child(hand)
		var t: Node3D = scene.instantiate()
		hand.add_child(t)
		t.rotation = Vector3(0, 0, -PI / 2)
		t.position = Vector3(0.0, 0.09, 0.03)
		hand.visible = false
		_tools["pick" if scene.resource_path.contains("Pickaxe") else "axe"] = hand


func _clip(n: String) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = n
	return a


## One-shot layer `n` over `below`: act_<n> -> <n>_rate -> one-shot.
func _layer(n: String, below: String, only_upper: bool) -> void:
	var shot := AnimationNodeOneShot.new()
	shot.fadein_time = 0.07
	shot.fadeout_time = 0.22
	if only_upper:
		shot.filter_enabled = true
		var a := _anim.get_animation("Punch_Cross")
		for i in a.get_track_count():
			var p := a.track_get_path(i)
			var bone := String(p.get_concatenated_subnames())
			if not LEGS.any(func(l): return bone.begins_with(l)):
				shot.set_filter_path(p, true)
	_graph.add_node("act_" + n, _clip("Punch_Cross"))
	_graph.add_node(n + "_rate", AnimationNodeTimeScale.new())
	_graph.add_node(n, shot)
	_graph.connect_node(n + "_rate", 0, "act_" + n)
	_graph.connect_node(n, 0, below)
	_graph.connect_node(n, 1, n + "_rate")


## Plays a clip once; `moving` keeps the legs running underneath.
func act(clip: String, speed := 1.0, moving := false) -> void:
	if not _anim.has_animation(clip):
		return
	var layer := "upper" if moving else "full"
	_anim.get_animation(clip).loop_mode = Animation.LOOP_NONE
	(_graph.get_node("act_" + layer) as AnimationNodeAnimation).animation = clip
	tree.set("parameters/%s_rate/scale" % layer, speed)
	tree.set("parameters/%s/request" % layer, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func acting() -> bool:
	return tree.get("parameters/upper/active") or tree.get("parameters/full/active")


func roll(time: float) -> void:
	tree.set("parameters/upper/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	act("Roll", _anim.get_animation("Roll").length / time)


## One swing with a tool ("pick" / "axe"), or reaching out by hand.
func use(kind: String) -> void:
	for k in _tools:
		_tools[k].visible = k == kind
	_tool_t = 0.9
	if kind == "hand":
		act("Interact", 2.4)
	else:
		act("Sword_Attack", 2.4)


## The graph has no "stay dead" state: the plain player holds the last frame of the clip.
func die() -> void:
	tree.active = false
	_anim.get_animation("Death01").loop_mode = Animation.LOOP_NONE
	_anim.play("Death01", 0.15)


func revive() -> void:
	_anim.stop()
	tree.active = true


func update(delta: float, body: Node3D, v: Vector3, locked: bool) -> void:
	if _tool_t > 0.0:
		_tool_t -= delta
		if _tool_t <= 0.0:
			for k in _tools:
				_tools[k].visible = false
	_speed = lerpf(_speed, v.length(), 1.0 - exp(-12.0 * delta))
	var at := 0.0
	for i in range(1, LOCO.size()):
		if _speed > LOCO[i - 1][1]:
			at = i - 1 + clampf(inverse_lerp(LOCO[i - 1][1], LOCO[i][1], _speed), 0.0, 1.0)
	tree.set("parameters/loco/blend_position", at)
	tree.set("parameters/rate/scale", clampf(_speed / 6.0, 1.0, 1.25) if at >= 2.0 else 1.0)
	if not body.get("alive"):
		return
	# turn: the body faces instantly (hit detection uses it), the model follows
	var want := body.global_rotation.y
	var before := _yaw
	_yaw = lerp_angle(_yaw, want, 1.0 - exp(-(28.0 if locked or acting() else 14.0) * delta))
	var turn := angle_difference(before, _yaw) / maxf(delta, 0.001)
	var push := (v - _prev_v) / maxf(delta, 0.001)
	_prev_v = v
	var fwd := -body.global_basis.z
	var goal := Vector2(clampf(push.dot(fwd) * 0.004, -0.14, 0.16) + _speed * 0.006, clampf(turn * _speed * 0.0045, -0.2, 0.2))
	_lean = _lean.lerp(goal, 1.0 - exp(-9.0 * delta))
	model.rotation = Vector3(_lean.x, PI + angle_difference(want, _yaw), -_lean.y)
