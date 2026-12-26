extends CharacterBody3D
## Player: movement, camera, lock-on, two attacks, dodge roll (i-frames), HP, death/respawn.
## Animation: hero_anim.gd (blended locomotion, upper-body attacks on the run, turning and leaning).

const ProjectileScript := preload("res://scripts/projectile.gd")
const Items := preload("res://scripts/items.gd")
const Avatar := preload("res://scripts/avatar.gd")
const SaveGame := preload("res://scripts/save_game.gd")
const InputSetup := preload("res://scripts/input_setup.gd")
const Factory := preload("res://scripts/creature_factory.gd")
const Data_ := preload("res://scripts/data.gd")
const HeroAnim := preload("res://scripts/hero_anim.gd")
const FollowCam := preload("res://scripts/follow_cam.gd")
const Graphics := preload("res://scripts/graphics.gd")
const GRAVITY := 20.0

@export var speed := 6.0
@export var sprint_mult := 1.55          ## Shift; on touch: hold the stick fully over for a moment
@export var accel := 45.0                ## m/s^2 when starting, stopping and turning
@export var lock_range := 25.0          ## max distance for Tab lock-on
var target: Node3D                      ## current lock-on target (nearest enemy)
@export var mouse_sensitivity := 0.0026 ## radians per screen pixel (times the camera speed option)
@export var key_turn_speed := 2.2        ## rad/s for Q / E
@export var cam_height := 1.0           ## pivot height above player origin
@export var model_scene: PackedScene    ## animation rig (Universal Animation Library), dressed by avatar.gd
@export var wardrobe: Array[PackedScene] = []    ## head, hair and outfit glTFs that armor looks refer to
@export var wardrobe_tex: Array[Texture2D] = []  ## outfit texture variants that armor looks refer to
@export var hair_color := Color(0.28, 0.17, 0.1)
@export var tool_models: Array[PackedScene] = []  ## pickaxe / axe shown in the hand while using a tool
@export var ui_icons: Array[Texture2D] = []      ## item icons for menus (assets/voxel/items), by basename

@export_group("Strike (J)")
@export var strike_damage := 10
@export var strike_cooldown := 0.4
@export_group("Ember (K)")
@export var ember_damage := 15
@export var ember_cooldown := 1.0
@export_group("Dodge (Space)")
@export var roll_time := 0.5
@export var roll_speed := 11.0
@export var dodge_cooldown := 0.7
@export var iframe_start := 0.04            ## i-frames from this many s into the roll...
@export var iframe_end := 0.42              ## ...until this many s
@export_group("Health")
@export var max_hp := 100
@export var regen_delay := 5.0              ## s without damage before regen
@export var regen_rate := 6.0               ## hp/s

signal hp_changed(hp: int, max_hp: int)
signal progress_changed                  ## level / xp / coins / gear / route counters changed
signal leveled_up(level: int)
signal interact_requested(node: Node)
signal party_changed                     ## party members, their order or the party command changed
signal hurt(amount: int)
signal dodged
signal died

@onready var cam_pivot: Node3D = $CamPivot
@onready var spring_arm: SpringArm3D = $CamPivot/SpringArm3D
@onready var camera: Camera3D = $CamPivot/SpringArm3D/Camera3D
@onready var melee_hitbox: Area3D = $MeleeHitbox
@onready var swipe: MeshInstance3D = $MeleeHitbox/Swipe

var locked := false
var can_control := true                 ## turned off during the intro flyover
var touch_mode := false                 ## set by touch_controls.gd on phones/tablets
var cooldowns := {"strike": 0.0, "ember": 0.0, "dodge": 0.0}
var hp := 100.0
var alive := true
var spawn_point := Vector3.ZERO

# --- progression -------------------------------------------------------
var level := 1
var xp := 0
var coins := 0
var gear := Items.STARTER.duplicate()
var owned: Array = ["wood_knuckles", "cloth_tunic"]
var route := {"defeated": 0, "spared": 0, "friends": 0}
var party: Array = []                    ## active companions (enemy.gd nodes with friend = true), max MAX_PARTY
var storage: Array = []                  ## records of companions waiting at the Creature Ledger (unlimited)
var party_command := "follow"            ## attack | follow | hold | heel (see companion.gd)
var befriended_origins: Array = []       ## scene paths of wild creatures that are now stored companions
var inventory := {"berry_bite": 3, "salt_cracker": 2, "wood_pick": 1, "wood_axe": 1}  ## item id -> count (treats, tools, materials)
const MAX_PARTY := 3
const COMMANDS := {"cmd_attack": "attack", "cmd_follow": "follow", "cmd_hold": "hold", "cmd_return": "heel", "cmd_work": "work"}
const COMMAND_TEXT := {"attack": "ATTACK!", "follow": "FOLLOW", "hold": "HOLD", "heel": "RETURN", "work": "WORK!"}
const REACH := 2.8                       ## gathering reach for resource nodes
const MINE_REACH := 5.0                  ## block reach in mines
var _tool_cd := 0.0
var last_xp_gain := 0                    ## shown on the level-up card
var mythic_claimed: Array = []           ## Alphas (by drop id) that already paid out their one Mythic Morsel
var talking := false                    ## dialogue / shop open
var _queued_attack := ""                # LMB/RMB while mouse-captured
var _roll_t := -1.0                     # time since roll start (-1 = not rolling)
var _roll_dir := Vector3.ZERO
var _knock_v := Vector3.ZERO
var _since_hurt := 99.0
var rig: Node                           ## follow_cam.gd
var _want_capture := true               # mouse look wanted (Esc turns it off, a click on again)
var _had_control := false
var drag_look := false                  ## the browser refused to capture the mouse: hold a button and drag to look
var _lock_wait := 0.0                   # s left for a requested capture to happen
var _drag_btn := 0
var _drag_len := 0.0
var hero: RefCounted                    ## hero_anim.gd
var sprinting := false
var indoors: Node = null                ## interior.gd of the building we're in, or null
var _full_tilt := 0.0                   # s the touch stick has been fully over
var _run_v := Vector3.ZERO              # own movement velocity (without knock-back)
var _outer_len := 0.0                   # camera distance to go back to when leaving a building
var _indoor_t := 0.0
var _jab := false
var _model: Node3D
var _parts := {}                        # wardrobe basename -> resource
var dresser: Callable                   ## the real-size map dresses the hero itself
var riding: Node3D = null               ## a vehicle of the real-size map (scripts/twin/vehicle.gd) while driving it


func _ready() -> void:
	# Camera must not inherit player rotation, otherwise turning the player
	# turns the camera that defines "forward" -> spiralling controls.
	cam_pivot.top_level = true
	cam_pivot.global_position = global_position + Vector3.UP * cam_height
	swipe.visible = false
	add_to_group("player")
	# physics interpolation is on in the project, but only creatures opt in; the hero and camera do their own (rig)
	get_tree().root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	collision_mask |= 4                      # layer 3: shorelines (only characters collide, not the camera)
	floor_snap_length = 0.45                 # stay on stairs when walking down
	floor_max_angle = deg_to_rad(50.0)
	InputSetup.ensure()
	hp = max_hp
	spawn_point = global_position
	if model_scene:
		$Body.visible = false
		$Nose.visible = false
		var m: Node3D = model_scene.instantiate()
		m.position.y = -1.0              # origin is capsule centre; feet at -1
		m.rotation.y = PI                # model faces +Z, we move along -Z
		add_child(m)
		_model = m
		hero = HeroAnim.new(m, tool_models)
		for r in wardrobe + wardrobe_tex:
			if r:
				_parts[r.resource_path.get_file().get_basename()] = r
		refresh_look()
	rig = FollowCam.new()
	add_child(rig)
	rig.setup(self)
	rig.model = _model


func _unhandled_input(event: InputEvent) -> void:
	if not can_control:
		return
	# Mouse capture refused (some embedded browsers): drag looks, a short click attacks.
	if drag_look and not touch_mode and not talking and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if event.pressed:
				_drag_btn = event.button_index
				_drag_len = 0.0
			elif event.button_index == _drag_btn:
				if _drag_len < 8.0:
					_queued_attack = "strike" if _drag_btn == MOUSE_BUTTON_LEFT else "ember"
				_drag_btn = 0
		elif event is InputEventMouseMotion and _drag_btn != 0:
			_drag_len += event.screen_relative.length()
			if _drag_len >= 8.0:
				rotate_camera(event.screen_relative * mouse_sensitivity * 1.8, true)
	# Desktop: click to capture the mouse (mouse-look), Esc to release.
	if event is InputEventMouseButton and event.pressed:
		var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		if captured and event.button_index == MOUSE_BUTTON_LEFT:
			_queued_attack = "strike"
		elif captured and event.button_index == MOUSE_BUTTON_RIGHT:
			_queued_attack = "ember"
		elif event.button_index == MOUSE_BUTTON_LEFT and not touch_mode and not talking:
			_want_capture = true
			_lock_wait = 0.5
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_camera(-0.8)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_camera(0.8)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_want_capture = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_camera(event.screen_relative * mouse_sensitivity)


## Turn the camera. delta.x = yaw, delta.y = pitch (radians). Used by mouse and touch.
func rotate_camera(d: Vector2, smooth := false) -> void:
	rig.look(d, smooth)


## Mouse look without having to click first: whenever the player gets control (intro over, a menu closed).
## Browsers only allow it after a key press or click, so there the first capture waits for a click.
func _grab_mouse() -> void:
	if touch_mode or not _want_capture or Graphics.forced_tier >= 0 or not get_window().has_focus():
		return
	if not (OS.has_feature("web") and not _had_control):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED and can_control and not talking:
		_grab_mouse()


func zoom_camera(amount: float) -> void:
	spring_arm.spring_length = clampf(spring_arm.spring_length + amount, 2.2 if indoors else 3.0, _indoor_len() if indoors else 12.0)


func _indoor_len() -> float:
	return 3.0 if indoors and indoors.half.x < 4.5 else 4.6


## Buildings: bring the camera in close, and back out when leaving.
func _check_indoors(delta: float) -> void:
	_indoor_t -= delta
	if _indoor_t <= 0.0:
		_indoor_t = 0.2
		var now: Node = null
		for i in get_tree().get_nodes_in_group("interior"):
			if i.contains(global_position):
				now = i
		if now and not indoors:
			_outer_len = spring_arm.spring_length
		elif indoors and not now:
			create_tween().tween_property(spring_arm, "spring_length", _outer_len, 0.5).set_trans(Tween.TRANS_SINE)
		indoors = now
	if indoors and spring_arm.spring_length > _indoor_len():
		spring_arm.spring_length = move_toward(spring_arm.spring_length, _indoor_len(), delta * 8.0)


func _physics_process(delta: float) -> void:
	for k in cooldowns:
		cooldowns[k] = maxf(cooldowns[k] - delta, 0.0)
	_tool_cd = maxf(_tool_cd - delta, 0.0)

	if riding:
		riding.drive(delta, can_control and alive)
		global_position = riding.seat()
		velocity = riding.velocity
		rotation.y = riding.rotation.y
		_queued_attack = ""
		rig.tick()
		return

	# Drop lock if the target died / was removed.
	if locked and not _target_alive():
		locked = false

	var input := Vector2.ZERO
	var rolling := _roll_t >= 0.0
	if can_control and alive and not rolling:
		if Input.is_action_just_pressed("dodge") and cooldowns.dodge == 0.0:
			_start_roll()
			rolling = true
	if can_control and alive and not rolling:
		if Input.is_action_just_pressed("lock_on"):
			if locked:
				locked = false
			else:
				target = _nearest_enemy()
				locked = target != null
				if not locked:
					rig.recentre()       # nobody around: the button looks ahead instead
		if (Input.is_action_just_pressed("attack_strike") or _queued_attack == "strike") and cooldowns.strike == 0.0:
			_strike()
		if (Input.is_action_just_pressed("attack_ember") or _queued_attack == "ember") and cooldowns.ember == 0.0:
			_ember()
		for action in COMMANDS:
			if Input.is_action_just_pressed(action):
				command_party(COMMANDS[action])
		if Input.is_action_pressed("use_tool"):
			use_tool()
		if Input.is_action_just_pressed("place_block"):
			place_block()
		if Input.is_action_just_pressed("eat"):
			eat()
		if Input.is_action_just_pressed("interact"):
			var n := nearest_interactable()
			if n:
				interact_requested.emit(n)
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var turn := Input.get_axis("cam_left", "cam_right")
		if turn != 0.0:
			rotate_camera(Vector2(turn * key_turn_speed * delta, 0.0), true)

	_queued_attack = ""
	# --- Movement, relative to camera yaw ---
	var b := cam_pivot.global_transform.basis
	var dir := b.x * input.x + b.z * input.y
	dir.y = 0.0
	dir = dir.normalized()

	_full_tilt = _full_tilt + delta if touch_mode and input.length() > 0.95 else 0.0
	sprinting = dir != Vector3.ZERO and (Input.is_action_pressed("sprint") or _full_tilt > 1.0)
	var spd := speed * (1.0 + Items.stat(gear, "speed")) * (sprint_mult if sprinting else 1.0)
	_run_v = _run_v.move_toward(dir * spd * clampf(input.length(), 0.0, 1.0), accel * delta)
	velocity.x = _run_v.x + _knock_v.x
	velocity.z = _run_v.z + _knock_v.z
	_knock_v = _knock_v.move_toward(Vector3.ZERO, 30.0 * delta)
	if rolling:
		_roll_t += delta
		velocity.x = _roll_dir.x * roll_speed
		velocity.z = _roll_dir.z * roll_speed
		if _roll_t >= roll_time:
			_roll_t = -1.0
	_since_hurt += delta
	if alive and _since_hurt > regen_delay and hp < max_hp:
		hp = minf(hp + (regen_rate + Items.stat(gear, "regen")) * delta, max_hp)
		hp_changed.emit(int(hp), max_hp)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()

	_check_indoors(delta)

	# --- Facing: rolling -> roll dir, locked -> target, free -> movement ---
	if _roll_t >= 0.0:
		_face(_roll_dir)
	elif not alive:
		pass
	elif locked:
		_face(target.global_position - global_position)
	elif dir.length() > 0.0:
		_face(dir)

	rig.tick()
	if hero:                             # after facing, so turning and leaning use this frame's direction
		hero.update(delta, self, _run_v if _roll_t < 0.0 else Vector3.ZERO, locked)


func _process(delta: float) -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_lock_wait = 0.0
		drag_look = false
	elif _lock_wait > 0.0:
		_lock_wait -= delta
		if _lock_wait <= 0.0 and not drag_look:
			drag_look = true
			rig.touch_defaults()
	if can_control != _had_control:
		if can_control and not talking:
			_grab_mouse()
		_had_control = can_control


# ---------------------------------------------------------------- attacks

func _strike() -> void:
	cooldowns.strike = strike_cooldown
	_jab = not _jab
	_play("Punch_Jab" if _jab else "Punch_Cross", 1.6)
	_flash_swipe()
	for body in melee_hitbox.get_overlapping_bodies():
		if body != self and body.has_method("take_damage") and not body.get("friend"):
			body.take_damage(strike_power(), -global_transform.basis.z, self)
			_on_hit(0.25, 0.07)


func _ember() -> void:
	cooldowns.ember = ember_cooldown
	_play("Spell_Simple_Shoot", 1.5)
	var dir := -global_transform.basis.z
	if locked:
		var aim: Vector3 = target.aim_point() if target.has_method("aim_point") else target.global_position
		dir = (aim - global_position).normalized()
	var p: Area3D = ProjectileScript.new()
	p.shooter = self
	p.direction = dir
	p.damage = ember_power()
	p.element = "ember"
	get_parent().add_child(p)
	p.global_position = global_position + dir * 0.9
	p.hit.connect(_on_hit.bind(0.15, 0.04))


func _on_hit(shake: float, stop_time: float) -> void:
	rig.shake(shake * 1.6)
	# Hit-stop: nearly freeze time for a few frames so the impact "lands".
	Engine.time_scale = 0.05
	await get_tree().create_timer(stop_time, true, false, true).timeout
	Engine.time_scale = 1.0


func _flash_swipe() -> void:
	swipe.visible = true
	await get_tree().create_timer(0.08).timeout
	swipe.visible = false


# ---------------------------------------------------------------- helpers

# ---------------------------------------------------------------- dodge / damage

func _start_roll() -> void:
	cooldowns.dodge = maxf(dodge_cooldown - Items.stat(gear, "dodge_cd"), 0.1) + roll_time
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var b := cam_pivot.global_transform.basis
	_roll_dir = (b.x * input.x + b.z * input.y) * Vector3(1, 0, 1)
	if _roll_dir.length() < 0.1:
		_roll_dir = -global_transform.basis.z * Vector3(1, 0, 1)   # no input: roll forward
	_roll_dir = _roll_dir.normalized()
	_roll_t = 0.0
	_run_v = _roll_dir * speed               # come out of the roll running
	if hero:
		hero.roll(roll_time)


# ---------------------------------------------------------------- progression

func strike_power() -> int:
	return strike_damage + (level - 1) * 2 + int(Items.stat(gear, "atk"))


func ember_power() -> int:
	return ember_damage + (level - 1) * 2 + int(Items.stat(gear, "ember"))


func defense() -> int:
	return int(Items.stat(gear, "def"))


func xp_to_next() -> int:
	return 30 + level * 25


## Called by monsters when defeated / spared.
func reward(xp_gain: int, coin_gain: int, kind: String) -> void:
	if route.has(kind):
		route[kind] += 1
	coins += coin_gain
	xp += xp_gain
	var txt := "+%d XP" % xp_gain + ("   +%d coins" % coin_gain if coin_gain > 0 else "")
	last_xp_gain = xp_gain
	if xp < xp_to_next():                    # on a level-up the HUD's level card shows the gain instead
		_popup(txt, Color(0.6, 1.0, 0.5) if kind == "spared" else Color(1.0, 0.85, 0.3))
	for c in party:                          # XP is shared with the whole active party
		if is_instance_valid(c) and c.gain_xp(xp_gain):
			_popup("%s  Lv %d!" % [c.display_name, c.level], Color(0.6, 0.95, 1.0), 2.3)
	while xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		max_hp += 12
		hp = max_hp
		hp_changed.emit(int(hp), max_hp)
		leveled_up.emit(level)
		_level_fx()
	progress_changed.emit()


func route_name() -> String:
	if route.defeated == 0 and route.spared + route.friends > 0:
		return "Pacifist"
	if route.defeated >= 8 and route.spared + route.friends == 0:
		return "Hunter"
	return "Balanced"


func buy(id: String) -> String:
	var it := Items.get_item(id)
	if it.is_empty():
		return "Unknown item."
	if id in owned:
		equip(id)
		return "Equipped %s." % it.name
	if coins < it.price:
		return "Not enough coins (%d / %d)." % [coins, it.price]
	coins -= it.price
	owned.append(id)
	equip(id)
	return "Bought and equipped %s!" % it.name


func equip(id: String) -> void:
	var it := Items.get_item(id)
	if it.is_empty() or not (id in owned):
		return
	gear[it.slot] = id
	if it.slot == "armor":
		refresh_look()
	progress_changed.emit()


## Re-dress the character for the equipped armor.
func refresh_look() -> void:
	if _model == null or dresser.is_valid():
		return
	Avatar.dress(_model, look_for(gear.armor))


## Avatar.dress() description of the hero wearing armor `armor_id` (menus use it for previews).
func look_for(armor_id: String) -> Dictionary:
	if _parts.is_empty():
		for r in wardrobe + wardrobe_tex:
			if r:
				_parts[r.resource_path.get_file().get_basename()] = r
	var look: Dictionary = Items.get_item(armor_id).get("look", {})
	var names := ["Superhero_Male_Head"]
	if not look.get("hood", false):
		names.append("Hair_SimpleParted")
	names.append_array(look.get("parts", ["Male_Peasant"]))
	var parts := []
	for n in names:
		if _parts.has(n):
			parts.append(_parts[n])
	return {"parts": parts, "tex": _parts.get(look.get("tex", "")), "tint": look.get("tint", Color.WHITE),
		"metal": look.get("metal", 0.0), "hair": hair_color}


## Combat stats with some slots swapped (`over` = {slot: item id}); {} = as equipped now. Menus compare these.
func stats_with(over: Dictionary) -> Dictionary:
	var g := gear.duplicate()
	for slot in over:
		g[slot] = over[slot]
	return {
		"strike": strike_damage + (level - 1) * 2 + int(Items.stat(g, "atk")),
		"ember": ember_damage + (level - 1) * 2 + int(Items.stat(g, "ember")),
		"defense": int(Items.stat(g, "def")),
		"speed": Items.stat(g, "speed"),
	}


## Menu icon by basename ("pick_iron"), or null.
func icon_for(icon_name: String) -> Texture2D:
	for t in ui_icons:
		if t and t.resource_path.get_file().get_basename() == icon_name:
			return t
	return null


func spend(amount: int) -> bool:
	if coins < amount:
		return false
	coins -= amount
	progress_changed.emit()
	return true


# ---------------------------------------------------------------- tools, gathering, mining

## Best tool of a kind ("pick" / "axe") in the inventory: {id, tier}. Tier 0 = bare hands.
func best_tool(kind: String) -> Dictionary:
	var best := {"id": "", "tier": 0}
	var tools := Data_.rows("tools")
	for id in inventory:
		var t: Dictionary = tools.get(id, {})
		if t.get("kind", "") == kind and int(t.tier) > int(best.tier):
			best = {"id": id, "tier": int(t.tier)}
	return best


## What the tool would act on right now:
##   {type: "block", mine, cell, place_cell, label}  - a mine block under the camera's aim (within MINE_REACH)
##   {type: "node", field, index, label}             - the resource node in front of you (within REACH)
##   {} - nothing
func tool_target() -> Dictionary:
	var b := _block_ray()
	if not b.is_empty():
		return b
	var fwd := -global_transform.basis.z
	var best := {}
	var best_d := REACH
	for f in get_tree().get_nodes_in_group("resource_field"):
		var i: int = f.nearest(global_position, REACH + 1.5)
		if i < 0:
			continue
		var to: Vector3 = f.world_pos(i) - global_position
		to.y = 0.0
		var d := maxf(to.length() - 0.8, 0.0)              # measured to the node's edge, roughly
		if d < best_d and (to.length() < 1.3 or fwd.dot(to.normalized()) > 0.1):
			best_d = d
			best = {"type": "node", "field": f, "index": i, "label": f.info.get("name", f.kind)}
	return best


func _block_ray() -> Dictionary:
	if get_tree().get_nodes_in_group("mine").is_empty() or not is_inside_tree():
		return {}
	var dir := -camera.global_basis.z
	var from: Vector3 = camera.global_position + dir * maxf(rig._dist - 0.3, 0.0)   # level with the hero: nothing behind them counts
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * (spring_arm.spring_length + MINE_REACH + 1.0))
	q.exclude = [get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty() or not (r.collider is GridMap) or not r.collider.get_parent().is_in_group("mine"):
		return {}
	if r.position.distance_to(global_position) > MINE_REACH:
		return {}
	var mine: Node = r.collider.get_parent()
	var cell: Vector3i = mine.world_to_cell(r.position - r.normal * 0.5)
	var b: String = mine.block_at(cell)
	if b == "":
		return {}
	return {"type": "block", "mine": mine, "cell": cell, "place_cell": mine.world_to_cell(r.position + r.normal * 0.5),
		"label": Data_.table("blocks")[b].name}


## One swing at whatever tool_target() finds. Returns a short status ("" when nothing happened).
func use_tool() -> String:
	if _tool_cd > 0.0 or not alive:
		return ""
	var t := tool_target()
	if t.is_empty():
		return ""
	_tool_cd = 0.35
	if hero:
		var kind: String = "pick" if t.type == "block" else t.field.info.get("tool", "hand")
		hero.use(kind if kind == "hand" or best_tool(kind).tier > 0 else "hand")
	if t.type == "block":
		var r: Dictionary = t.mine.hit(t.cell, int(best_tool("pick").tier))
		if r.broke and r.drop != "":
			add_item(r.drop, 1)
		elif r.msg.contains("needs"):
			_popup(r.msg, Color(1.0, 0.6, 0.5), 2.0)
		return r.msg
	var need: String = t.field.info.get("tool", "hand")
	var tier := 1 if need == "hand" else int(best_tool(need).tier)
	var res: Dictionary = t.field.hit(t.index, need, tier)
	if res.msg != "":
		_popup(res.msg, Color(1.0, 0.6, 0.5), 2.0)
	for item in res.drops:
		add_item(item, res.drops[item])
	return res.msg


## Put a stone (or dirt) block from the inventory against the block you're aiming at.
func place_block() -> bool:
	var t := _block_ray()
	if t.is_empty():
		return false
	var id := "stone" if item_count("stone") > 0 else "dirt" if item_count("dirt") > 0 else ""
	if id == "" or not t.mine.place(t.place_cell, id):
		return false
	remove_item(id, 1)
	return true


# ---------------------------------------------------------------- inventory

func item_count(id: String) -> int:
	return int(inventory.get(id, 0))


func add_item(id: String, n := 1) -> void:
	inventory[id] = item_count(id) + n
	var nm := item_name(id)
	_popup("+%d %s" % [n, nm], Color(0.85, 0.75, 1.0), 2.0)
	progress_changed.emit()


func item_name(id: String) -> String:
	for t in ["treats", "materials", "tools"]:
		if Data_.table(t).has(id):
			return Data_.table(t)[id].name
	return id


func remove_item(id: String, n := 1) -> bool:
	if item_count(id) < n:
		return false
	inventory[id] = item_count(id) - n
	if inventory[id] == 0:
		inventory.erase(id)
	progress_changed.emit()
	return true


# ---------------------------------------------------------------- party

## A wild creature agreed to join. Goes to the party, or straight to storage when the party is full.
## Returns "party" or "storage".
func befriend(e: Node) -> String:
	route.friends += 1
	var w := get_tree().get_first_node_in_group("world_state")
	if w:
		w.creature_deed("friend", String(e.species))
	e.adopt(self, {}, String(get_parent().get_path_to(e)))
	var where := "party"
	if party.size() < MAX_PARTY:
		party.append(e)
	else:
		storage.append(e.make_record())
		e.queue_free()
		where = "storage"
	progress_changed.emit()
	party_changed.emit()
	return where


## A companion grows into its next form (creatures.json evolves_to), keeping its name if you gave it one, level and XP.
func evolve(e: Node) -> Node:
	if not is_instance_valid(e) or not e in party:
		return null
	var was: Dictionary = Data_.creature(e.species)
	if not was.has("evolves_to"):
		return null
	var now: Dictionary = Data_.creature(was.evolves_to)
	var rec: Dictionary = e.make_record()
	rec["species"] = was.evolves_to
	if rec.name == was.name:
		rec["name"] = now.name
	rec["hp"] = -1
	var i := party.find(e)
	var c := preload("res://scripts/creature_factory.gd").spawn_companion(rec, self, e.global_position)
	if c == null:
		return null
	party[i] = c
	e.queue_free()
	if c.has_method("react_affection"):
		c.react_affection(30, true)
	_popup("%s evolved into %s!" % [was.name, now.name], Color(1.0, 0.9, 0.5), 2.6)
	party_changed.emit()
	return c


## Eat something from the bag: `id`, or whatever fits the wound best.
func eat(id := "") -> bool:
	if not alive or hp >= max_hp:
		return false
	if id == "":
		var best := 1e9
		for k in inventory:
			var heal := int(Data_.table("materials").get(k, {}).get("heal", 0))
			if heal > 0:
				var off := absf(max_hp - hp - heal) + (20.0 if heal > max_hp - hp else 0.0)
				if off < best:
					best = off
					id = k
	var amount := int(Data_.table("materials").get(id, {}).get("heal", 0))
	if amount <= 0 or not remove_item(id, 1):
		return false
	hp = mini(hp + amount, max_hp)
	hp_changed.emit(hp, max_hp)
	_popup("%s  +%d" % [item_name(id), amount], Color(0.5, 1.0, 0.6), 2.0)
	return true


## Party member i -> storage.
func deposit(i: int) -> bool:
	if i < 0 or i >= party.size():
		return false
	var c: Node = party[i]
	party.remove_at(i)
	storage.append(c.make_record())
	c.queue_free()
	party_changed.emit()
	return true


## Stored record i -> party (spawned next to the player).
func withdraw(i: int) -> bool:
	if i < 0 or i >= storage.size() or party.size() >= MAX_PARTY:
		return false
	var c := Factory.spawn_companion(storage[i], self, _companion_spot(party.size()))
	if c == null:
		return false
	storage.remove_at(i)
	party.append(c)
	party_changed.emit()
	return true


func command_party(cmd: String) -> void:
	party_command = cmd
	for c in party:
		if is_instance_valid(c) and c.brain:
			c.brain.on_command(cmd)
	if not party.is_empty():
		_popup(COMMAND_TEXT.get(cmd, cmd), Color(0.6, 0.95, 1.0), 2.2)
	party_changed.emit()


## Sanctuary / ledger rest: full heal for the player and every companion, exhausted ones get back up.
func rest() -> void:
	hp = max_hp
	hp_changed.emit(int(hp), max_hp)
	for c in party:
		if is_instance_valid(c):
			c.heal_full()
	for r in storage:
		r["hp"] = -1                         # stored companions are at full health when taken out
	party_changed.emit()


func party_records() -> Array:
	var out := []
	for c in party:
		if is_instance_valid(c):
			out.append(c.make_record())
	return out


## Rebuilds the party and storage from saved records (called by Game.apply after from_save).
func load_companions(party_recs: Array, storage_recs: Array) -> void:
	for c in party:
		if is_instance_valid(c):
			c.queue_free()
	party.clear()
	storage.assign(storage_recs)
	for r in party_recs:
		if party.size() >= MAX_PARTY:
			storage.append(r)
			continue
		var c := Factory.spawn_companion(r, self, _companion_spot(party.size()))
		if c:
			party.append(c)
	party_changed.emit()


func _companion_spot(i: int) -> Vector3:
	var back := global_transform.basis.z * Vector3(1, 0, 1)
	return global_position + back.normalized().rotated(Vector3.UP, [-0.7, 0.7, 0.0][i % 3]) * 2.5 - Vector3(0, 1.0, 0)


func nearest_interactable(max_dist := 3.2) -> Node:
	var best: Node = null
	var best_d := max_dist
	for n in get_tree().get_nodes_in_group("interactable"):
		var d := global_position.distance_to(n.global_position)
		if d < best_d and (not n.has_method("can_interact") or n.can_interact()):
			best_d = d
			best = n
	return best


# ---------------------------------------------------------------- save / load

func to_save() -> Dictionary:
	return {
		"level": level, "xp": xp, "coins": coins, "max_hp": max_hp, "hp": int(hp),
		"pos": SaveGame.arr(global_position), "spawn": SaveGame.arr(spawn_point),
		"gear": gear.duplicate(), "owned": owned.duplicate(), "route": route.duplicate(),
		"party_command": party_command,
		"mythic_claimed": mythic_claimed.duplicate(),
	}


func from_save(d: Dictionary) -> void:
	level = int(d.get("level", 1))
	xp = int(d.get("xp", 0))
	coins = int(d.get("coins", 0))
	max_hp = int(d.get("max_hp", max_hp))
	hp = clampf(float(d.get("hp", max_hp)), 1.0, max_hp)
	for slot in gear:
		gear[slot] = String(d.get("gear", {}).get(slot, gear[slot]))
	owned.assign(d.get("owned", owned))
	party_command = String(d.get("party_command", "follow"))
	mythic_claimed.assign(d.get("mythic_claimed", []))
	for k in route:
		route[k] = int(d.get("route", {}).get(k, 0))
	if d.has("pos"):
		global_position = SaveGame.v3(d.pos)
		spawn_point = SaveGame.v3(d.get("spawn", d.pos))
		velocity = Vector3.ZERO
		rig.snap()
	refresh_look()
	hp_changed.emit(int(hp), max_hp)
	progress_changed.emit()


func is_invulnerable() -> bool:
	return _roll_t >= iframe_start and _roll_t <= iframe_end


## Returns true if the hit landed, false if dodged / ignored.
func take_damage(amount: int, from_dir: Vector3, _source: Node = null, _element := "") -> bool:
	if not alive or not can_control:
		return false
	if is_invulnerable():
		dodged.emit()
		_popup("DODGE!", Color(0.4, 0.9, 1.0))
		return false
	amount = maxi(amount - int(Items.stat(gear, "def")), 1)
	hp = maxf(hp - amount, 0.0)
	_since_hurt = 0.0
	hp_changed.emit(int(hp), max_hp)
	hurt.emit(amount)
	rig.shake(0.55)
	_knock_v = from_dir.normalized() * 7.0 * Vector3(1, 0, 1)
	if hp <= 0.0:
		_die()
	else:
		_play("Hit_Chest", 1.4)
	return true


func _die() -> void:
	alive = false
	locked = false
	_roll_t = -1.0
	died.emit()
	_run_v = Vector3.ZERO
	if hero:
		hero.die()
	await get_tree().create_timer(2.8).timeout
	global_position = spawn_point
	velocity = Vector3.ZERO
	_knock_v = Vector3.ZERO
	hp = max_hp
	alive = true
	_since_hurt = 99.0
	hp_changed.emit(int(hp), max_hp)
	if hero:
		hero.revive()


## Level-up burst on the hero: an expanding gold ring on the ground, rising sparkles, a light flash and a
## short camera punch-in.
func _level_fx() -> void:
	if not is_inside_tree():
		return
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.85
	tm.outer_radius = 1.0
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(1.0, 0.85, 0.35, 0.9)
	tm.material = rmat
	ring.mesh = tm
	ring.scale = Vector3(0.3, 0.3, 0.3)
	add_child(ring)
	ring.position.y = -0.95
	var rt := ring.create_tween().set_parallel()
	rt.tween_property(ring, "scale", Vector3(3.2, 1.0, 3.2), 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	rt.tween_property(rmat, "albedo_color:a", 0.0, 0.7)
	rt.chain().tween_callback(ring.queue_free)
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 60
	p.lifetime = 1.4
	p.explosiveness = 0.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.9
	p.emission_ring_inner_radius = 0.6
	p.emission_ring_height = 0.1
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0, -0.6, 0)
	var sm := SphereMesh.new()
	sm.radius = 0.04
	sm.height = 0.08
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(1.0, 0.9, 0.5)
	sm.material = smat
	p.mesh = sm
	add_child(p)
	p.position.y = -0.9
	p.emitting = true
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.85, 0.45)
	glow.omni_range = 6.0
	glow.light_energy = 3.0
	add_child(glow)
	glow.position.y = 0.5
	glow.create_tween().tween_property(glow, "light_energy", 0.0, 0.9)
	get_tree().create_timer(1.8).timeout.connect(func():
		p.queue_free()
		glow.queue_free())
	var base_fov := camera.fov
	var ct := camera.create_tween()
	ct.tween_property(camera, "fov", base_fov - 8.0, 0.18).set_trans(Tween.TRANS_SINE)
	ct.tween_property(camera, "fov", base_fov, 0.6).set_trans(Tween.TRANS_SINE)


func _popup(text: String, col: Color, height := 1.6) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.outline_size = 12
	l.modulate = col
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	get_parent().add_child(l)
	l.global_position = global_position + Vector3(0, height, 0)
	var t := l.create_tween().set_parallel()
	t.tween_property(l, "position:y", l.position.y + 0.8, 0.5)
	t.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.15)
	t.chain().tween_callback(l.queue_free)


func _nearest_enemy() -> Node3D:
	var best: Node3D = null
	var best_d := lock_range
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.get("alive") == false or e.get("friend"):
			continue
		var d := global_position.distance_to(e.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


## Lock on to the next creature to the left (-1) or right (+1) of the current one, as seen on screen.
func switch_target(side: float) -> void:
	var fwd := -cam_pivot.global_basis.z
	var best: Node3D = null
	var best_a := 1.9
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == target or e.get("alive") == false or e.get("friend") or global_position.distance_to(e.global_position) > lock_range:
			continue
		var to: Vector3 = (e.global_position - global_position) * Vector3(1, 0, 1)
		var a := -fwd.signed_angle_to(to, Vector3.UP) * side       # + = on the side we flicked to
		if a > 0.02 and a < best_a:
			best_a = a
			best = e
	if best:
		target = best


func _target_alive() -> bool:
	return is_instance_valid(target) and target.get("alive") != false \
		and global_position.distance_to(target.global_position) < lock_range * 1.4


func _play(clip: String, speed_scale: float) -> void:
	if hero:
		hero.act(clip, speed_scale, _run_v.length() > 1.5)


func _face(v: Vector3) -> void:
	v.y = 0.0
	if v.length() > 0.01:
		look_at(global_position + v, Vector3.UP)
