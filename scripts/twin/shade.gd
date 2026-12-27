extends Node
## The browser version draws with Godot's Compatibility renderer, whose own light and shadows are slow to start there. This gives the town a light of
## its own (shaders/twin/web.gdshaderinc) and draws the shadow picture: everything that was given to cast(), seen from the sun and laid out on one
## level, bright = high. It is drawn again only when something has changed. On Windows nothing of this is used (`on` is false).

const LAYER := 1 << 10                         ## only this node's camera sees it
static var on := RenderingServer.get_current_rendering_method() == "gl_compatibility"
static var mat: ShaderMaterial
static var due := true                         ## something was built or taken away
var side := 2048                               ## texels
var wide := 600.0                              ## metres the picture covers
var _view := SubViewport.new()
var _cam := Camera3D.new()
var _at := Vector2(1e9, 0)
var _wide := 0.0
var _sun := Vector3.ZERO
var _low := 0.0
var _t := 0.0


## many of one plant: 16 numbers each, 12 for the place and 4 of its own (the browser version: see white())
static func many(mesh: Mesh, b: PackedFloat32Array) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = on
	mm.mesh = mesh
	mm.instance_count = b.size() / (20 if on else 16)
	mm.buffer = b
	return mm


## The Compatibility renderer mixes the last four numbers into the colours of the mesh when a MultiMesh has them but no colours, so there each
## plant gets a white one in front of them.
static func white(b: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var one := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
	for i in range(0, b.size(), 16):
		out.append_array(b.slice(i, i + 12))
		out.append_array(one)
		out.append_array(b.slice(i + 12, i + 16))
	return out


## a copy of a thing that only throws a shadow; mesh = a simpler shape for it, b = the numbers of its MultiMesh (asking the graphics card for them is slow)
static func cast(m: GeometryInstance3D, mesh: Mesh = null, b := PackedFloat32Array()) -> void:
	if not on:
		return
	var c: GeometryInstance3D
	if m is MultiMeshInstance3D:
		c = MultiMeshInstance3D.new()
		c.multimesh = m.multimesh
		if mesh != null:
			c.multimesh = many(mesh, b)
	else:
		c = MeshInstance3D.new()
		c.mesh = m.mesh if mesh == null else mesh
	c.material_override = material()
	c.layers = LAYER
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.add_child(c)
	due = true


static func material() -> ShaderMaterial:
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = load("res://shaders/twin/shade.gdshader")
	return mat


func _ready() -> void:
	name = "Shade"
	_view.size = Vector2i(side, side)
	_view.transparent_bg = false
	_view.gui_disable_input = true
	_view.positional_shadow_atlas_size = 0
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.cull_mask = LAYER
	_cam.near = 1.0
	_cam.far = 9000.0
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color.BLACK
	_cam.environment = e
	_view.add_child(_cam)
	RenderingServer.global_shader_parameter_set("web_shade", _view.get_texture())


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("web_box", Vector4.ZERO)


## to_sun = where the light comes from. middle, wide = the ground that matters
func look(to_sun: Vector3, middle: Vector2, dt: float) -> void:
	_t -= dt
	var moved := middle.distance_to(_at) > _wide * 0.12 or wide > _wide * 1.3 or wide < _wide * 0.6 or to_sun.angle_to(_sun) > 0.012
	if _t > 0.0 or not (due or moved):
		return
	_t = 0.5
	due = false
	_wide = wide
	_at = middle
	_sun = to_sun
	var geo := preload("res://scripts/twin/geo.gd")
	var up := maxf(to_sun.y, 0.17)
	var shift := -Vector2(to_sun.x, to_sun.z) / Vector2(to_sun.x, to_sun.z).length() * sqrt(1.0 - up * up) / up      # metres a shadow moves per metre of height
	_low = 1e9
	var top := -1e9
	for z in 9:
		for x in 9:
			var h: float = geo.height(middle.x + (x - 4) * wide / 8.0, middle.y + (z - 4) * wide / 8.0)
			_low = minf(_low, h)
			top = maxf(top, h)
	_low -= 3.0
	var tall := top - _low + 32.0
	var corner := middle - Vector2.ONE * wide * 0.5 + shift * (geo.height(middle.x, middle.y) - _low)
	RenderingServer.global_shader_parameter_set("web_cast", Vector4(shift.x, shift.y, _low, tall))
	RenderingServer.global_shader_parameter_set("web_box", Vector4(corner.x, corner.y, wide, side))
	_cam.size = wide * 1.3
	_cam.position = Vector3(middle.x, top + 4000.0, middle.y)
	_cam.rotation = Vector3(-PI * 0.5, 0, 0)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
