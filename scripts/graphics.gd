extends Node
## Look of the game + quality tiers. Lives in arena.tscn ("Graphics"). Two renderers, one project:
##   desktop = Forward+ : Low / Medium / High (AO, indirect light, screen-space reflections, volumetric fog,
##             subsurface scattering, soft shadows) / Ultra (+ global illumination and ray-traced reflections)
##   web + phones = Compatibility : Low / High (soft sun shadows, glow; everything the shaders do still works)
## F2 or the button on the controls screen (H) cycles; the choice is stored in user://graphics.cfg.
## Also: upgrades model materials (surface_fx.gd), hides small props far away, keeps only the nearest lamps lit.

const SurfaceFx := preload("res://scripts/surface_fx.gd")
const RtReflections := preload("res://scripts/rt_reflections.gd")
const GroundShader := preload("res://shaders/ground.gdshader")
const CFG := "user://graphics.cfg"
const NAMES_FORWARD := ["Low", "Medium", "High", "Ultra (ray tracing)"]
const NAMES_COMPAT := ["Low", "High"]

signal changed(label: String)

@export var grass_material: ShaderMaterial
static var forced_tier := -1                ## tests / screenshot tools: fixed tier, nothing read or saved

var forward := false
var tier := 0
var rt: CompositorEffect                    ## rt_reflections.gd when the GPU can trace rays
var chosen := false                         ## the player picked the tier: never lower it automatically
var _env: Environment
var _sun: DirectionalLight3D
var _player: Node3D
var _lights: Array = []
var _light_t := 0.0
var _watch_t := 0.0
var _watch_frames := 0


func _ready() -> void:
	add_to_group("graphics")
	process_mode = Node.PROCESS_MODE_ALWAYS          # F2 also works on the paused controls screen
	forward = RenderingServer.get_current_rendering_method() == "forward_plus"
	var root := get_parent()
	_player = root.get_node_or_null("Player")
	_sun = root.get_node_or_null("Sun")
	var we: WorldEnvironment = root.get_node_or_null("WorldEnvironment")
	_env = we.environment if we else null
	SurfaceFx.enhance(root)
	_cull_small_things(root)
	for l in get_tree().get_nodes_in_group("lamp"):
		_lights.append(l)
		l.visible = false
	if forward and we:
		rt = RtReflections.new()
		if rt.supported():
			var c := Compositor.new()
			c.compositor_effects = [rt]
			we.compositor = c
			rt.setup(root, _sun)
		else:
			rt = null
	tier = _default_tier()
	if forced_tier >= 0:
		tier = clampi(forced_tier, 0, names().size() - 1)
	else:
		var cfg := ConfigFile.new()
		if cfg.load(CFG) == OK and cfg.has_section_key("graphics", _key()):
			tier = clampi(int(cfg.get_value("graphics", _key())), 0, names().size() - 1)
			chosen = true
	apply()


func names() -> Array:
	if not forward:
		return NAMES_COMPAT
	return NAMES_FORWARD if rt else NAMES_FORWARD.slice(0, 3)


func label() -> String:
	return names()[tier]


func _key() -> String:
	return "forward" if forward else "compat"      # the web build and the desktop build keep separate choices


func _default_tier() -> int:
	if not forward:
		return 0 if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") else 1
	return names().size() - 1 if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU else 1


func cycle() -> void:
	set_tier((tier + 1) % names().size())
	chosen = true
	if forced_tier < 0:
		var cfg := ConfigFile.new()
		cfg.load(CFG)
		cfg.set_value("graphics", _key(), tier)
		cfg.save(CFG)


func set_tier(t: int) -> void:
	tier = clampi(t, 0, names().size() - 1)
	apply()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("graphics_cycle"):
		cycle()


func apply() -> void:
	if _env == null or _sun == null:
		return
	var vp := get_viewport()
	var e := _env
	e.glow_enabled = tier > 0
	if forward:
		var high := tier >= 2
		var ultra := tier >= 3
		e.ssao_enabled = tier >= 1
		e.ssao_radius = 1.4
		e.ssao_intensity = 2.6
		e.ssao_light_affect = 0.15
		e.ssao_ao_channel_affect = 0.6
		e.ssil_enabled = high and not ultra         # Ultra has real bounce light
		e.ssil_intensity = 0.9
		e.ssr_enabled = high and rt == null or tier == 2
		e.ssr_max_steps = 64
		e.ssr_fade_in = 0.1
		e.ssr_fade_out = 1.6
		e.sdfgi_enabled = ultra
		e.sdfgi_use_occlusion = true
		e.sdfgi_cascades = 5
		e.sdfgi_min_cell_size = 0.25
		e.sdfgi_energy = 1.0
		e.sdfgi_read_sky_light = true
		e.volumetric_fog_enabled = high
		e.volumetric_fog_density = 0.006
		e.volumetric_fog_albedo = Color(1.0, 0.94, 0.86)
		e.volumetric_fog_anisotropy = 0.55
		e.volumetric_fog_length = 90.0
		e.volumetric_fog_ambient_inject = 0.25
		e.volumetric_fog_sky_affect = 0.0
		if rt:
			rt.enabled = ultra
		_sun.shadow_enabled = true
		_sun.light_angular_distance = 0.9 if tier >= 1 else 0.0     # contact-hardening penumbra
		_sun.shadow_blur = 1.4 if tier >= 1 else 1.0
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if tier >= 1 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_sun.directional_shadow_max_distance = 130.0 if high else 80.0
		_sun.directional_shadow_pancake_size = 100.0        # towers cast from 60 m away: the default 20 cuts their shadow off near the camera
		_sun.directional_shadow_blend_splits = high
		RenderingServer.directional_soft_shadow_filter_set_quality([
			RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][tier])
		RenderingServer.positional_soft_shadow_filter_set_quality([
			RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][tier])
		RenderingServer.sub_surface_scattering_set_quality([
			RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_DISABLED, RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_LOW,
			RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_MEDIUM, RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_HIGH][tier])
		vp.use_taa = high
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if high else Viewport.SCREEN_SPACE_AA_FXAA
		vp.scaling_3d_scale = 0.77 if tier == 0 else 1.0
	else:
		# no bounce light here: a brighter, flat sky light keeps the shade readable
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.66, 0.70, 0.82)
		e.ambient_light_energy = 1.7
		e.ambient_light_sky_contribution = 0.0
		e.tonemap_mode = Environment.TONE_MAPPER_FILMIC     # ACES crushes the shade without bounce light
		e.tonemap_white = 3.2
		e.tonemap_exposure = 0.92
		e.adjustment_contrast = 1.0
		_sun.shadow_enabled = tier > 0
		_sun.directional_shadow_max_distance = 70.0
		_sun.directional_shadow_pancake_size = 100.0        # towers cast from 60 m away: the default 20 cuts their shadow off near the camera
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_sun.shadow_blur = 1.5
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
		vp.scaling_3d_scale = 0.75 if tier == 0 else 1.0
		vp.msaa_3d = Viewport.MSAA_2X if tier > 0 else Viewport.MSAA_DISABLED
	var g := get_parent().get_node_or_null("GrassField")
	if g:
		g.rebuild([1500, 7000, 14000, 20000][tier] if forward else [0, 5000][tier], 64.0 if forward else 44.0)
	_light_t = 0.0
	changed.emit(label())


## Small props stop drawing far away, where they'd be a pixel or two; the map is large.
func _cull_small_things(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = n
		if m.mesh == null or m.visibility_range_end > 0.0:
			continue
		var s := (m.global_transform.basis * m.get_aabb().size).abs().length()
		if s > 14.0:
			continue
		m.visibility_range_end = 45.0 if s < 1.0 else 75.0 if s < 2.5 else 125.0 if s < 6.0 else 190.0
		m.visibility_range_end_margin = 4.0
		if s < 1.0 or (not forward and s < 1.8):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process(delta: float) -> void:
	if _player == null:
		return
	if grass_material:
		grass_material.set_shader_parameter("player_pos", _player.global_position)
	if rt and rt.enabled:
		rt.update(get_viewport().get_camera_3d())
	_light_t -= delta
	if _light_t <= 0.0:
		_light_t = 0.35
		_pick_lights()
	_watch(delta)


func _pick_lights() -> void:
	var cam := get_viewport().get_camera_3d()
	var from := cam.global_position if cam else _player.global_position
	var near := []
	for l in _lights:
		if is_instance_valid(l) and l.is_inside_tree():
			near.append([from.distance_squared_to(l.global_position), l])
	near.sort_custom(func(a, b): return a[0] < b[0])
	var count: int = [6, 12, 20, 28][tier] if forward else [2, 6][tier]
	for i in near.size():
		var l: OmniLight3D = near[i][1]
		l.visible = i < count and near[i][0] < 80.0 * 80.0
		l.shadow_enabled = forward and tier >= 2 and i < 4


## First seconds of play: if this machine can't keep up, step down once per check (unless the player chose).
func _watch(delta: float) -> void:
	if chosen or tier == 0 or _watch_t < 0.0 or forced_tier >= 0 or DisplayServer.get_name() == "headless" \
			or not _player.get("can_control") or not get_window().has_focus():
		return
	_watch_t += delta / maxf(Engine.time_scale, 0.05)
	_watch_frames += 1
	if _watch_t > 5.0:
		var fps := _watch_frames / _watch_t
		_watch_t = 0.0
		_watch_frames = 0
		if fps < 32.0:
			set_tier(tier - 1)
		else:
			_watch_t = -1.0
