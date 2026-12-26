extends RefCounted
## Dresses the animation rig as an everyday person of the Tarai: shirts and trousers, kurtas, sarees, salwar suits, school uniforms.
## Bodies and clothes: assets/people (tools/twin/make_people.py), colours by shaders/twin/people.gdshader.

const RIG := "res://assets/animations/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb"
const BODY := {"man": ["res://assets/people/man.gltf", "res://assets/characters/T_Superhero_Male_Dark.png", 1.525], "woman": ["res://assets/people/woman.gltf", "res://assets/characters/T_Superhero_Female_Dark_BaseColor.png", 1.465]}
const HAIR := {"Hair_SimpleParted": "res://assets/characters/Hair_SimpleParted.gltf", "Hair_Buzzed": "res://assets/characters/Hair_Buzzed.gltf", "Hair_BuzzedFemale": "res://assets/characters/Hair_BuzzedFemale.gltf",
	"Hair_Long": "res://assets/characters/Hair_Long.gltf", "Hair_Buns": "res://assets/characters/Hair_Buns.gltf", "Hair_Beard": "res://assets/characters/Hair_Beard.gltf"}
const SKIN := [Color(0.70, 0.54, 0.43), Color(0.62, 0.46, 0.35), Color(0.54, 0.39, 0.29), Color(0.78, 0.62, 0.50), Color(0.47, 0.335, 0.25)]
const SHIRT := [Color(0.72, 0.76, 0.80), Color(0.35, 0.47, 0.62), Color(0.55, 0.18, 0.16), Color(0.75, 0.70, 0.58), Color(0.22, 0.34, 0.28), Color(0.48, 0.44, 0.40), Color(0.68, 0.52, 0.30), Color(0.13, 0.15, 0.22), Color(0.62, 0.42, 0.46), Color(0.80, 0.79, 0.75)]
const PANTS := [Color(0.13, 0.15, 0.20), Color(0.20, 0.18, 0.16), Color(0.32, 0.29, 0.24), Color(0.14, 0.20, 0.31), Color(0.42, 0.39, 0.33), Color(0.07, 0.07, 0.08)]
const SAREE := [Color(0.62, 0.10, 0.14), Color(0.70, 0.42, 0.06), Color(0.10, 0.32, 0.28), Color(0.44, 0.10, 0.36), Color(0.12, 0.20, 0.48), Color(0.72, 0.30, 0.32), Color(0.38, 0.46, 0.14), Color(0.74, 0.62, 0.36), Color(0.10, 0.42, 0.52)]
static var hero := {"wear": "shirt", "upper": "294d6b", "lower": "1a1f2b", "hair": "Hair_SimpleParted", "beard": false}      ## what the hero wears (shops change it)
static var limbs: Node                                ## limbs.gd: moves them all (null in tools: everybody moves by themselves)
static var rig: PackedScene
static var src := {}
static var mats := {}


static func setup() -> void:
	if rig:
		return
	rig = load(RIG)
	for k: String in BODY:
		src[k] = load(BODY[k][0])
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/twin/people.gdshader")
		m.set_shader_parameter("skin_tex", load(BODY[k][1]))
		m.set_shader_parameter("detail", load("res://assets/generated/grain.png"))
		m.set_shader_parameter("neck_y", BODY[k][2])
		mats[k] = m
	for k: String in HAIR:
		src[k] = load(HAIR[k])
	var eye := StandardMaterial3D.new()
	eye.albedo_texture = load("res://assets/characters/T_Eye_Brown.png")
	eye.roughness = 0.2
	mats.eye = eye
	for i in 4:
		var h := StandardMaterial3D.new()
		h.albedo_texture = load("res://assets/characters/T_Hair_1_BaseColor.png")
		h.albedo_color = [Color(0.055, 0.045, 0.04), Color(0.09, 0.065, 0.05), Color(0.36, 0.34, 0.32), Color(0.62, 0.61, 0.59)][i]
		h.roughness = 0.6
		h.cull_mode = BaseMaterial3D.CULL_DISABLED
		mats["hair%d" % i] = h


## who = seed. want = "", "man", "woman", "boy", "girl", "hero", "driver"
static func make(who: int, want := "") -> Node3D:
	setup()
	var m: Node3D = rig.instantiate()
	dress(m, who, want)
	if is_instance_valid(limbs):
		limbs.add(m)
	return m


## age: exact age of a person of the simulation, else decided by the seed
static func dress(m: Node3D, who: int, want := "", age := -1) -> void:
	setup()
	var r := RandomNumberGenerator.new()
	r.seed = who * 7919 + 13
	var child := want in ["boy", "girl"] or (want == "" and r.randf() < 0.14)
	var woman := want in ["woman", "girl"] or (not want in ["man", "boy", "hero", "driver"] and r.randf() < 0.46)
	var old := not child and want != "hero" and r.randf() < 0.18
	if age >= 0:
		old = age > 57
		child = age < 16
	m.set_meta("is", {"woman": woman, "child": child, "old": old})
	var skel: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
	for c in skel.get_children():
		if c.has_meta("worn"):                                   # changing clothes
			skel.remove_child(c)
			c.queue_free()
		elif c is MeshInstance3D:
			c.visible = false
	var body: Node = src["woman" if woman else "man"].instantiate()
	var mat: Material = mats["woman" if woman else "man"]
	var skin: Color = SKIN[r.randi() % SKIN.size()]
	var upper: Color = SHIRT[r.randi() % SHIRT.size()]
	var lower: Color = PANTS[r.randi() % PANTS.size()]
	var trim: Color = SAREE[r.randi() % SAREE.size()].lightened(0.15)
	var pat: float = [0.0, 0.0, 0.0, 0.2, 0.2, 0.4][r.randi() % 6]
	var sleeve := 0.40 if r.randf() < 0.55 else 0.68
	var hem := 0.075
	var shoe := Color(0.06, 0.05, 0.045, 0.09) if r.randf() < 0.6 else Color(0.20, 0.12, 0.07, 0.022)
	var show_ := ["Body", "Eyes", "Eyebrows"]
	var kind := r.randf()
	var out_ := r.randf() < 0.55 and not child                    # shirt not tucked in
	if want == "hero":
		upper = Color(hero.upper); lower = Color(hero.lower); pat = 0.0; sleeve = 0.42; shoe = Color(0.75, 0.74, 0.70, 0.10); skin = SKIN[1]; trim = Color(0.75, 0.6, 0.3)
		if hero.wear == "kurta":
			show_.append("Kurta"); sleeve = 0.68; shoe = Color(0.20, 0.12, 0.07, 0.022)
	elif child:                                          # school uniform
		upper = Color(0.72, 0.78, 0.84) if r.randf() < 0.7 else upper
		lower = [Color(0.12, 0.16, 0.28), Color(0.34, 0.12, 0.13), Color(0.30, 0.30, 0.31)][r.randi() % 3]
		pat = 0.0
		if woman:
			show_.append("Kameez")
			trim = lower
	elif woman:
		if kind < 0.45:
			var c: Color = SAREE[r.randi() % SAREE.size()]
			upper = trim.darkened(0.25); lower = c; pat = 0.8; sleeve = 0.30; hem = 0.0
			show_.append_array(["Saree", "Pallu"])
		elif kind < 0.92:
			upper = SAREE[r.randi() % SAREE.size()].lerp(Color(0.6, 0.55, 0.5), r.randf() * 0.4)
			lower = trim if r.randf() < 0.6 else Color(0.75, 0.72, 0.66)
			pat = [0.0, 0.6, 0.6][r.randi() % 3]; sleeve = 0.46 if r.randf() < 0.5 else 0.62
			show_.append_array(["Kameez", "Dupatta"])
		else:
			lower = Color(0.16, 0.22, 0.33)
	elif kind < 0.26 or (old and kind < 0.6):
		upper = [Color(0.80, 0.78, 0.72), Color(0.72, 0.66, 0.50), Color(0.50, 0.56, 0.62), Color(0.60, 0.36, 0.18)][r.randi() % 4]
		lower = Color(0.78, 0.76, 0.70); pat = 0.0; sleeve = 0.68; shoe = Color(0.20, 0.12, 0.07, 0.022); trim = Color(0.62, 0.30, 0.12)
		show_.append("Kurta")
		if r.randf() < 0.3:
			show_.append("Gamchha")
		if old and r.randf() < 0.35:
			show_.append("Lungi")
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name) in show_:
			_wear(skel, mi, mat if not mi.name in ["Eyes", "Eyebrows"] else (mats.eye if mi.name == "Eyes" else mats["hair2" if old else "hair0"]))
			if not mi.name in ["Eyes", "Eyebrows"]:
				mi.set_instance_shader_parameter("skin_c", Color(skin.r, skin.g, skin.b, 0.0 if show_.size() > 3 else (0.7 if out_ else 1.0)))
				mi.set_instance_shader_parameter("upper", Color(upper.r, upper.g, upper.b, sleeve))
				mi.set_instance_shader_parameter("lower", Color(lower.r, lower.g, lower.b, hem))
				mi.set_instance_shader_parameter("trim", Color(trim.r, trim.g, trim.b, pat))
				mi.set_instance_shader_parameter("shoe", shoe)
	body.free()
	var hair := "hair%d" % ((2 + r.randi() % 2) if old else r.randi() % 2)
	var cuts := (["Hair_Buns", "Hair_Long"] if child else ["Hair_Long"]) if woman else ["Hair_SimpleParted", "Hair_SimpleParted", "Hair_Buzzed"]
	_part(skel, cuts[r.randi() % cuts.size()] if want != "hero" else hero.hair, mats[hair])
	if (hero.beard if want == "hero" else not woman and not child and r.randf() < 0.45):
		_part(skel, "Hair_Beard", mats[hair])
	m.scale = Vector3.ONE * (r.randf_range(0.60, 0.80) if child else (r.randf_range(0.90, 0.99) if want != "hero" else 0.97))


static func play(m: Node3D, clip: String, rate := 1.0) -> AnimationPlayer:
	var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
	ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	ap.play(clip, -1, rate)
	ap.seek(randf() * 1.5, true)
	return ap


static func _part(skel: Skeleton3D, k: String, mat: Material) -> void:
	var s: Node = src[k].instantiate()
	for mi in s.find_children("*", "MeshInstance3D", true, false):
		_wear(skel, mi, mat)
	s.free()


static func _wear(skel: Skeleton3D, mi: MeshInstance3D, mat: Material) -> void:
	mi.get_parent().remove_child(mi)
	mi.owner = null
	mi.transform = Transform3D.IDENTITY
	mi.set_meta("worn", true)
	skel.add_child(mi)
	mi.skeleton = NodePath("..")
	mi.material_override = mat
	if mat == mats.eye or String(mi.name).begins_with("Eyebrow") or String(mi.name).contains("Beard"):      # too small to see from afar
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 22.0
