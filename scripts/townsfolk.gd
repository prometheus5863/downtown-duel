extends Node3D
## People who live here: walk a route (Walk clip, pausing now and then), or stay and sit / work / dance.
## They stop and turn to you when you talk to them. Dressed like shopkeepers (avatar.gd).

const Avatar := preload("res://scripts/avatar.gd")

@export var display_name := "Townsperson"
@export var model_scene: PackedScene
@export var parts: Array[PackedScene] = []
@export var outfit_tex: Texture2D
@export var hair_color := Color(0.3, 0.2, 0.12)
@export var route := PackedVector3Array()      ## world points; empty = stays put
@export var clip := "Idle"                     ## clip while standing (or sitting) still
@export var lines: Array[String] = []
@export var walk_speed := 1.25

var _anim: AnimationPlayer
var _model: Node3D
var _i := 0
var _wait := 0.0
var _talk := false
var _line := 0
var _rest_yaw := 0.0
var _player: Node3D


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("townsfolk")
	_rest_yaw = rotation.y
	if model_scene == null:
		return
	_model = model_scene.instantiate()
	add_child(_model)
	if not parts.is_empty():
		Avatar.dress(_model, {"parts": parts, "tex": outfit_tex, "hair": hair_color})
	for ap in _model.find_children("*", "AnimationPlayer", true, false):
		_anim = ap
	_play(clip)
	if _anim:
		_anim.seek(randf() * 1.5, true)
	_wait = randf_range(0.5, 3.0)


func _play(n: String, speed := 1.0) -> void:
	if _anim == null or not _anim.has_animation(n):
		return
	_anim.speed_scale = speed
	if _anim.current_animation != n:
		_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		_anim.play(n, 0.3)


func _process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")
		return
	var to_player := _player.global_position - global_position
	var near := to_player.length_squared() < 70.0 * 70.0
	visible = near
	if _anim:
		_anim.active = near
	if not near:
		return
	if _talk:
		_turn(to_player, delta * 6.0)
		return
	if route.is_empty():
		if clip.begins_with("Idle") and to_player.length() < 4.0:
			_turn(to_player, delta * 4.0)            # notices you
		else:
			rotation.y = lerp_angle(rotation.y, _rest_yaw, delta * 2.0)
		return
	if _wait > 0.0:
		_wait -= delta
		_play("Idle")
		return
	var to := route[_i] - global_position
	to.y = 0.0
	if to.length() < 0.25:
		_i = (_i + 1) % route.size()
		_wait = randf_range(0.0, 4.0) if randf() < 0.5 else 0.0
		return
	if to_player.length() < 1.3 and to.dot(to_player) > 0.0:     # don't walk through the hero
		_play("Idle")
		return
	_turn(to, delta * 5.0)
	global_position += to.normalized() * walk_speed * delta
	_play("Walk", walk_speed / 1.35)


func _turn(dir: Vector3, w: float) -> void:
	if Vector2(dir.x, dir.z).length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(w, 0.0, 1.0))


func can_interact() -> bool:
	return visible and not lines.is_empty()


func talk_begin() -> Dictionary:
	_talk = true
	if not clip.begins_with("Sitting"):
		_play("Idle_Talking")
	return _say()


func talk_choose(_option: String) -> Dictionary:
	_line += 1
	return _say()


func talk_end(_result: String) -> void:
	_talk = false
	_line += 1
	_play(clip)


func _say() -> Dictionary:
	return {"title": display_name, "text": lines[_line % lines.size()],
		"options": ["Tell me more", "Leave"] if lines.size() > 1 else ["Leave"], "end": ""}
