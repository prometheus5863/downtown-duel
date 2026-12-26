extends Node3D
## Door that swings open for the player and companions and closes behind them. The node is the hinge.

@export var model_scene: PackedScene
@export var open_angle := 1.75               ## radians; the sign picks the direction
@export var opening := Vector3(0.5, 0, 0)    ## middle of the doorway, relative to the hinge

var is_open := false
var _leaf: Node3D
var _t := 0.0
var _tween: Tween


func _ready() -> void:
	add_to_group("door")
	if model_scene:
		_leaf = model_scene.instantiate()
		add_child(_leaf)
	_t = randf() * 0.2


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or _leaf == null:
		return
	_t = 0.15
	var p: Node3D = get_tree().get_first_node_in_group("player")
	if p == null:
		return
	var at := to_global(opening)
	if p.global_position.distance_squared_to(at) > 900.0:
		return
	var someone := p.global_position.distance_to(at) < 2.7
	for c in p.get("party"):
		someone = someone or (is_instance_valid(c) and c.global_position.distance_to(at) < 2.2)
	if someone != is_open:
		is_open = someone
		if _tween:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_property(_leaf, "rotation:y", open_angle if is_open else 0.0, 0.45 if is_open else 0.7) \
			.set_trans(Tween.TRANS_BACK if is_open else Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
