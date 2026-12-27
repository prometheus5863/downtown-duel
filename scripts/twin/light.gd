extends Node3D
## Sun, sky, haze and exposure of the real-size map, for a time of day in Haldwani (latitude 29.2 N, late October).

const Facade := preload("res://scripts/twin/facade.gd")
const Marks := preload("res://scripts/twin/landmarks.gd")
const Shade := preload("res://scripts/twin/shade.gd")
var hour := 9.5:
	set(v):
		hour = fposmod(v, 24.0)
		_apply()
var speed := 0.0                                ## hours per second (the game sets it)
var indoors := false                            ## your eyes get used to a room by day
var _eyes := 0.0
var sun := DirectionalLight3D.new()
var env := Environment.new()
var sky := ShaderMaterial.new()
var to_light := Vector3.UP                        ## towards the sun or the moon


func _ready() -> void:
	var w := WorldEnvironment.new()
	w.environment = env
	add_child(w)
	add_child(sun)
	if Shade.on:
		_web()
		return
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	sky.shader = load("res://shaders/twin/sky.gdshader")
	sky.set_shader_parameter("detail", load("res://assets/generated/grain.png"))
	env.sky.sky_material = sky
	env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_sky_contribution = 0.45           # the rest is light thrown back by dusty ground and walls
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_agx_contrast = 1.5
	env.tonemap_exposure = 0.97
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.2
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.02
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.06
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.000045                      # the haze of the plains: the hills fade but stay visible
	env.fog_aerial_perspective = 0.75
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.12
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 420.0
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.18
	sun.directional_shadow_split_3 = 0.45
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.4
	sun.light_angular_distance = 0.5
	_apply()


## the browser version: no light of Godot's at all (see shade.gd), and a sky that is one sheet behind everything
func _web() -> void:
	sun.visible = false
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR            # the materials do it: web_tone.gdshaderinc
	env.adjustment_enabled = false
	env.fog_enabled = false
	sky.shader = load("res://shaders/twin/web_sky.gdshader")
	sky.set_shader_parameter("detail", load("res://assets/generated/grain.png"))
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	var m := MeshInstance3D.new()
	m.mesh = q
	m.material_override = sky
	m.custom_aabb = AABB(Vector3.ONE * -60000.0, Vector3.ONE * 120000.0)
	add_child(m)
	_apply()


func _process(dt: float) -> void:
	if speed > 0.0:
		hour += speed * dt
	var to := 1.0 if indoors and sun.light_energy > 0.5 else 0.0
	if _eyes != to:
		_eyes = move_toward(_eyes, to, dt / 0.9)
		env.tonemap_exposure = 0.97 * (1.0 + 0.30 * smoothstep(0.0, 1.0, _eyes))


func _apply() -> void:
	if not is_inside_tree():
		return
	# where the sun really stands: declination -12 degrees
	var lat := deg_to_rad(29.2)
	var dec := deg_to_rad(-12.0)
	var ha := deg_to_rad((hour - 12.1) * 15.0)
	var up := sin(lat) * sin(dec) + cos(lat) * cos(dec) * cos(ha)
	var east := -cos(dec) * sin(ha)
	var north := cos(lat) * sin(dec) - sin(lat) * cos(dec) * cos(ha)
	var to_sun := Vector3(east, up, -north).normalized()
	var day := smoothstep(-0.10, 0.22, up)
	var low := 1.0 - smoothstep(0.05, 0.5, up)
	var moon := day < 0.02
	var d := to_sun if not moon else Vector3(0.4, 0.8, 0.3).normalized()
	sun.look_at_from_position(Vector3.ZERO, -d, Vector3.UP)
	sun.light_color = Color(1.0, 0.955, 0.88).lerp(Color(1.0, 0.62, 0.34), low * 0.85) if not moon else Color(0.55, 0.65, 0.9)
	sun.light_energy = lerpf(0.0, 1.75, day) if not moon else 0.20
	var top := Color(0.012, 0.018, 0.045).lerp(Color(0.20, 0.38, 0.66), day)
	var far := Color(0.03, 0.035, 0.06).lerp(Color(0.70, 0.765, 0.82).lerp(Color(0.95, 0.66, 0.42), low * 0.6), day)
	sky.set_shader_parameter("top_c", Vector3(top.r, top.g, top.b))
	sky.set_shader_parameter("low_c", Vector3(far.r, far.g, far.b))
	sky.set_shader_parameter("day", day)
	env.fog_light_color = far * 0.95
	env.fog_light_energy = lerpf(0.25, 0.9, day)
	env.ambient_light_energy = lerpf(0.75, 0.86, day)
	env.ambient_light_color = Color(0.13, 0.15, 0.23).lerp(Color(0.78, 0.74, 0.68), day)
	if Shade.on:
		to_light = d
		var s := sun.light_color.srgb_to_linear() * sun.light_energy
		var a := env.ambient_light_color.srgb_to_linear() * env.ambient_light_energy
		RenderingServer.global_shader_parameter_set("web_sun", Vector4(d.x, d.y, d.z, smoothstep(0.02, 0.17, d.y)))
		RenderingServer.global_shader_parameter_set("web_warm", Vector4(s.r, s.g, s.b, 0.0))
		RenderingServer.global_shader_parameter_set("web_sky", Vector4(a.r * 0.55 + top.r * 0.10 + far.r * 0.25, a.g * 0.55 + top.g * 0.10 + far.g * 0.25, a.b * 0.55 + top.b * 0.10 + far.b * 0.25, 0.0))
		RenderingServer.global_shader_parameter_set("web_low", Vector4(a.r * 0.55 + far.r * 0.18, a.g * 0.55 + far.g * 0.17, a.b * 0.55 + far.b * 0.14, 0.0))
		RenderingServer.global_shader_parameter_set("web_haze", Vector4(far.r * 0.85, far.g * 0.85, far.b * 0.85, 0.00007))
	# everything that shines: lamps, windows, shops, headlights
	var night := 1.0 - smoothstep(-0.03, 0.10, up)
	RenderingServer.global_shader_parameter_set("twin_night", night)
	Facade.slot = int(hour * 2.0)
	RenderingServer.global_shader_parameter_set("twin_slot", float(Facade.slot))
	var w := get_node_or_null("../World")
	if w and "night" in w:
		if (w.night > 0.03) != (night > 0.03):
			get_tree().call_group("twin_night", "set_visible", night > 0.03)
		w.night = night
		if (night > 0.4) != Marks.dark:
			Marks.dark = night > 0.4
			get_tree().call_group("twin_text", "set_draw_flag", Label3D.FLAG_SHADED, not Marks.dark and not Shade.on)
