extends RefCounted
## Upgrades the imported model materials in place: they're shared resources, so each one is touched once and
## every instance (also ones spawned later) benefits. Works by material name, see _tune().
##  - city kit: vertex colours are the pack's wear mask, not a tint (they showed up as red smears)
##  - roughness / normal / AO maps to full strength, wet and polished surfaces smoother so they reflect
##  - emissive windows, lamps, screens and sci-fi trims
##  - skin and creatures: subsurface scattering (Forward+), leaves: light shining through (backlight)

static var _done := {}                 # material instance id -> true
static var glow := 1.0                 ## emission multiplier


## Tunes every material used below `root`.
static func enhance(root: Node) -> void:
	if root == null:
		return
	if root is MeshInstance3D:
		_mesh(root)
	for n in root.find_children("*", "MeshInstance3D", true, false):
		_mesh(n)


static func _mesh(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for i in mi.mesh.get_surface_count():
		tune(mi.mesh.surface_get_material(i), mi.mesh.resource_path)
		if i < mi.get_surface_override_material_count() and mi.get_surface_override_material(i):
			tune(mi.get_surface_override_material(i), mi.mesh.resource_path)


static func tune(mat: Material, path := "") -> void:
	if not (mat is BaseMaterial3D) or _done.has(mat.get_instance_id()):
		return
	var m: BaseMaterial3D = mat
	_done[m.get_instance_id()] = true
	var n := m.resource_name
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if m.ao_enabled:
		m.ao_light_affect = 0.4
	if path.contains("assets/city/"):
		_city(m, n)
	elif path.contains("assets/monsters/"):
		_scatter(m, 0.35, Color(0.35, 0.12, 0.08))
		m.roughness = 0.55
		m.rim_enabled = true
		m.rim = 0.35
		m.rim_tint = 0.6
	elif path.contains("assets/stylized-nature/"):
		_nature(m, n)
	elif path.contains("assets/modular-sci-fi/"):
		_scifi(m, n)
	elif n.contains("Superhero") or n.contains("Regular_"):
		_scatter(m, 0.55, Color(0.55, 0.16, 0.1))
		m.subsurf_scatter_skin_mode = true
		if m.roughness_texture == null:
			m.roughness = 0.55
	elif n.begins_with("MI_Hair"):
		m.roughness = 0.45
		m.anisotropy_enabled = true
		m.anisotropy = 0.5
	elif n == "MI_Eyes":
		m.roughness = 0.08
		m.clearcoat_enabled = true
	elif n == "MI_WindowGlass":
		_window(m, Color(1.0, 0.66, 0.3), 0.55)
	elif n == "MI_Trim_Props_Vertex":
		pass                                    # apples, candles: the vertex colour really is the colour here
	elif n == "MI_Vine":
		_leaf(m)


static func _city(m: BaseMaterial3D, n: String) -> void:
	m.vertex_color_use_as_albedo = false
	if n.begins_with("MI_FakeInterior"):
		m.cull_mode = BaseMaterial3D.CULL_BACK       # painted rooms: only visible from the street
		if n.ends_with("4"):                         # the unlit room
			return
		m.emission_enabled = true
		m.emission_texture = m.albedo_texture
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		m.emission = Color(1.0, 0.82, 0.58)
		m.emission_energy_multiplier = 1.5 * glow
	elif n == "MI_Glass":
		m.albedo_color = Color(0.55, 0.68, 0.72, 0.16)
		m.roughness = 0.03
		m.metallic_specular = 0.9
	elif n == "MI_InteriorFloor":
		m.roughness_texture = null                   # polished marble
		m.roughness = 0.13
		m.metallic_texture = null
		m.metallic = 0.0
	elif n == "MI_Trim_Green":
		m.albedo_color = Color(0.36, 0.52, 0.42)
	elif n == "MI_Trim_Dark":
		m.albedo_color = Color(0.3, 0.29, 0.3)
	elif n == "MI_RedBrick_Pale":
		m.albedo_color = Color(1.0, 0.9, 0.82)
	elif n == "MI_InteriorWall":
		m.albedo_color = Color(0.95, 0.88, 0.8)


static func _nature(m: BaseMaterial3D, n: String) -> void:
	if n.begins_with("Leaves") or n in ["Grass", "Flowers"]:
		_leaf(m)
	elif n == "Mushrooms":
		_scatter(m, 0.6, Color(0.6, 0.3, 0.2))
		m.roughness = 0.5
	else:
		m.normal_scale = 1.4 if m.normal_enabled else 1.0


static func _leaf(m: BaseMaterial3D) -> void:
	m.backlight_enabled = true
	m.backlight = Color(0.42, 0.5, 0.16)
	m.roughness = 0.75
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_OFF


static func _scifi(m: BaseMaterial3D, n: String) -> void:
	if n == "M_Light":
		_emit(m, Color(0.55, 0.92, 1.0), 4.0)
	elif n.begins_with("M_LightFade"):
		_emit(m, Color(1.0, 0.3, 0.16), 3.0)
	elif n.begins_with("M_Decal"):
		m.emission_enabled = true
		m.emission_texture = m.albedo_texture
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		m.emission = Color(0.5, 0.95, 1.0)
		m.emission_energy_multiplier = 2.2 * glow
	elif n == "M_Glass":
		m.roughness = 0.04
	elif n.begins_with("M_Alien"):
		_scatter(m, 0.8, Color(0.5, 0.2, 0.3))
		m.roughness = 0.25
	elif n.begins_with("MI_Trim_02"):
		m.roughness = 0.75                           # scales the ORM map: brushed metal catches reflections


static func _window(m: BaseMaterial3D, col: Color, energy: float) -> void:
	m.roughness = 0.06
	_emit(m, col, energy)


static func _emit(m: BaseMaterial3D, col: Color, energy: float) -> void:
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy * glow


static func _scatter(m: BaseMaterial3D, strength: float, col: Color) -> void:
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		return
	m.subsurf_scatter_enabled = true
	m.subsurf_scatter_strength = strength
	m.subsurf_scatter_transmittance_enabled = true
	m.subsurf_scatter_transmittance_color = col
	m.subsurf_scatter_transmittance_depth = 0.12
	m.subsurf_scatter_transmittance_boost = 0.15
