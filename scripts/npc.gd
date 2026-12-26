extends Node3D
## Shopkeeper NPC: animation rig dressed by avatar.gd, name tag, opens the shop on interact.

const Avatar := preload("res://scripts/avatar.gd")

@export var display_name := "Merchant"
@export var model_scene: PackedScene          ## UAL rig
@export var parts: Array[PackedScene] = []    ## head, hair, outfit
@export var outfit_tex: Texture2D
@export var hair_color := Color(0.3, 0.2, 0.12)
@export var stock: Array[String] = []         ## item slots for sale (empty = everything)
@export var max_price := 0                    ## only items up to this price (0 = no limit)
@export var greeting := "Welcome! Gear for every kind of trainer."
@export var idle_clip := "Idle_Talking"

var _anim: AnimationPlayer
var _model: Node3D
var _rest_yaw := 0.0


func _ready() -> void:
	add_to_group("interactable")
	if model_scene:
		var m: Node3D = model_scene.instantiate()
		add_child(m)
		if not parts.is_empty():
			Avatar.dress(m, {"parts": parts, "tex": outfit_tex, "hair": hair_color})
		for ap in m.find_children("*", "AnimationPlayer", true, false):
			var clip := idle_clip if ap.has_animation(idle_clip) else "Idle"
			if ap.has_animation(clip):
				ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
				ap.play(clip)
				_anim = ap
		_model = m
		_rest_yaw = m.rotation.y
	var tag := Label3D.new()
	tag.text = display_name
	tag.font_size = 56
	tag.outline_size = 12
	tag.modulate = Color(1, 0.9, 0.5)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position.y = 2.3
	tag.visibility_range_begin = 3.8
	add_child(tag)


## Looks at you when you come close; otherwise tends the stall, switching between two idles.
func _process(delta: float) -> void:
	if _model == null:
		return
	var p: Node3D = get_tree().get_first_node_in_group("player")
	if p == null:
		return
	var to := p.global_position - global_position
	var near := to.length_squared() < 36.0
	if _anim:
		_anim.active = to.length_squared() < 4900.0
		var want := idle_clip if near else "Idle"
		if _anim.current_animation != want and _anim.has_animation(want):
			_anim.get_animation(want).loop_mode = Animation.LOOP_LINEAR
			_anim.play(want, 0.35)
	var yaw := atan2(to.x, to.z) - global_rotation.y if near else _rest_yaw
	_model.rotation.y = lerp_angle(_model.rotation.y, yaw, minf(delta * 4.0, 1.0))


func can_interact() -> bool:
	return true


func open_shop() -> void:
	pass   # menus.gd builds the shop UI from stock / greeting
