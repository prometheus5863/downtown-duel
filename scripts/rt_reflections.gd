extends CompositorEffect
## Hardware ray-traced reflections (Forward+ on GPUs with ray-tracing pipelines, e.g. RTX). Godot has no built-in ones, so
## this effect builds its own acceleration structures from the world's static meshes and, for every smooth pixel
## (water, puddles, marble, glass, metal), traces a mirror ray:
##   ray hits something visible on screen  -> take that pixel (exact lighting; also catches moving characters)
##   ray hits something off screen         -> shade it here: small albedo texture, sun with a shadow ray, sky light
##   ray hits nothing                      -> keep the sky reflection the renderer already drew
## Pass 1 traces into a half-float texture, pass 2 smooths it by roughness and blends it over the frame.
## Godot 4.7.2 doesn't make buffers and textures visible to hit shaders (they read zeros there), so the hit shader
## only reports what was hit and everything is looked up in the ray generation shader.
## setup() only remembers the scene; geometry is gathered over some frames the first time it's switched on.

const TEX := 128                       ## size of the per-material albedo thumbnails
const RANGE := 130.0                   ## instances further than this from the camera are left out
const REBUILD := 18.0                  ## rebuild the instance list after moving this far
const PER_FRAME := 40                  ## surfaces gathered per frame

var rd: RenderingDevice
var ready_to_trace := false
var instance_count := 0
var _root: Node
var _sun: DirectionalLight3D
var _items: Array = []                 # [MeshInstance3D, mesh]
var _todo: Array = []                  # [mesh, surface] still to gather
var _geo := {}                         # mesh -> [geometry index per surface]
var _verts := PackedFloat32Array()     # x y z u v per vertex
var _geoms: Array = []                 # {first, count, base, vcount, layer, color, emit, cut}
var _layers: Array[Image] = []
var _layer_of := {}                    # texture -> layer
var _shader_trace := RID()
var _shader_blend := RID()
var _pipe_trace := RID()
var _pipe_blend := RID()
var _vbuf := RID()
var _gbuf := RID()
var _nbuf := RID()
var _tex := RID()
var _samp := RID()
var _samp_near := RID()
var _ubuf := RID()
var _blas: Array = []
var _tlas := RID()
var _sbt := RID()
var _range := 0
var _built_at := Vector3.INF
var _frame := 0
var _failed := false


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT
	needs_normal_roughness = true
	enabled = false
	rd = RenderingServer.get_rendering_device()


func supported() -> bool:
	return rd != null and rd.has_feature(RenderingDevice.SUPPORTS_RAYTRACING_PIPELINE)


func setup(root: Node, sun: DirectionalLight3D) -> void:
	_root = root
	_sun = sun


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and rd:
		for r in [_tlas] + _blas + [_sbt, _shader_trace, _shader_blend, _vbuf, _gbuf, _nbuf, _tex, _samp, _samp_near, _ubuf]:
			if r is RID and r.is_valid():
				rd.free_rid(r)


## Called every frame by graphics.gd while the effect is on: gathers geometry, then keeps the instances current.
func update(cam: Camera3D) -> void:
	if _failed or _root == null or cam == null:
		return
	if _items.is_empty():
		for n in _root.find_children("*", "MeshInstance3D", true, false):
			var m: MeshInstance3D = n
			if m.mesh and m.skin == null and m.is_inside_tree() and not _on_creature(m):
				_items.append([m, m.mesh])
				if not _geo.has(m.mesh):
					_geo[m.mesh] = []
					for s in m.mesh.get_surface_count():
						_todo.append([m.mesh, s])
	if not _todo.is_empty():
		for i in mini(PER_FRAME, _todo.size()):
			var t: Array = _todo.pop_back()
			_gather(t[0], t[1])
		if _todo.is_empty():
			_upload()
		return
	if _failed or not _vbuf.is_valid():
		return
	if _built_at.distance_to(cam.global_position) > REBUILD:
		_built_at = cam.global_position
		_build_instances(cam.global_position)


func _on_creature(n: Node) -> bool:
	var p := n.get_parent()
	while p and p != _root:
		if p is CharacterBody3D or p is Skeleton3D:
			return true
		p = p.get_parent()
	return false


func _gather(mesh: Mesh, s: int) -> void:
	if not (mesh is PrimitiveMesh) and mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
		return
	var a := mesh.surface_get_arrays(s)
	if a.is_empty() or a[Mesh.ARRAY_VERTEX] == null:
		return
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var g := {"first": _verts.size() / 5, "count": v.size() if idx.is_empty() else idx.size(),
		"layer": -1, "color": Color(0.5, 0.5, 0.5), "emit": Color.BLACK, "cut": false}
	var mat := mesh.surface_get_material(s)
	if mat is BaseMaterial3D:
		if mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
			return                                        # glass panes: rays go through
		g.color = mat.albedo_color
		g.cut = mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
		g.layer = _layer(mat.albedo_texture)
		if mat.emission_enabled:
			g.emit = mat.emission * mat.emission_energy_multiplier
			if mat.emission_operator == BaseMaterial3D.EMISSION_OP_MULTIPLY and mat.emission_texture:
				g.emit.a = -1.0                           # glows in the colours of its texture
	elif mat is ShaderMaterial:
		g.color = Color(0.40, 0.43, 0.27) if mat.shader.resource_path.contains("ground") else Color(0.1, 0.22, 0.25)
	# One vertex per triangle corner, no index buffer: Godot only records a buffer's largest index in debug builds, so
	# in a release build blas_create() refuses every indexed geometry.
	var at := _verts.size()
	_verts.resize(at + int(g.count) * 5)
	var has_uv := uv.size() == v.size()
	for i in int(g.count):
		var k := i if idx.is_empty() else idx[i]
		var q := v[k]
		_verts[at] = q.x
		_verts[at + 1] = q.y
		_verts[at + 2] = q.z
		if has_uv:
			var w := uv[k]
			_verts[at + 3] = w.x
			_verts[at + 4] = w.y
		at += 5
	_geo[mesh].append(_geoms.size())
	_geoms.append(g)


func _layer(t: Texture2D) -> int:
	if t == null:
		return -1
	if _layer_of.has(t):
		return _layer_of[t]
	var img := t.get_image()
	if img == null or _layers.size() >= 250:
		return -1
	img = img.duplicate()
	if img.is_compressed() and img.decompress() != OK:
		return -1
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	while img.get_width() >= TEX * 2 and img.get_height() >= TEX * 2:
		img.shrink_x2()
	img.resize(TEX, TEX, Image.INTERPOLATE_BILINEAR)
	img.generate_mipmaps()
	_layer_of[t] = _layers.size()
	_layers.append(img)
	return _layer_of[t]


func _fail(why: String) -> void:
	_failed = true
	enabled = false
	push_warning("Ray-traced reflections are off: " + why)


func _upload() -> void:
	_shader_blend = _compile({"compute": BLEND})
	# one shader with all stages, so they share one binding layout
	_shader_trace = _compile({"raygen": COMMON + RAYGEN, "miss": COMMON + MISS, "closest_hit": COMMON + CLOSEST})
	if not _shader_trace.is_valid() or not _shader_blend.is_valid():
		_fail("shader did not compile")
		return
	var ps := RDPipelineShader.new()
	ps.shader = _shader_trace
	var group := RDHitGroup.new()
	group.closest_hit_shader = ps
	_pipe_trace = rd.raytracing_pipeline_create([ps], [ps], [group], 1)
	if not _pipe_trace.is_valid():
		_fail("no ray-tracing pipeline")
		return
	_sbt = rd.hit_sbt_create(_pipe_trace, 1)
	_range = rd.hit_sbt_range_alloc(_sbt, 1)
	rd.hit_sbt_range_update(_sbt, _range, 0, PackedInt32Array([0]))
	_pipe_blend = rd.compute_pipeline_create(_shader_blend)
	var bits := RenderingDevice.BUFFER_CREATION_DEVICE_ADDRESS_BIT | RenderingDevice.BUFFER_CREATION_AS_STORAGE_BIT \
		| RenderingDevice.BUFFER_CREATION_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT
	var vb := _verts.to_byte_array()
	_vbuf = rd.vertex_buffer_create(vb.size(), vb, bits)
	var gb := PackedByteArray()
	for g in _geoms:
		gb.append_array(PackedInt32Array([g.first, 0, g.layer, 1 if g.cut else 0]).to_byte_array())
		var c: Color = g.color.srgb_to_linear()
		var e: Color = g.emit
		gb.append_array(PackedFloat32Array([c.r, c.g, c.b, g.color.a, e.r, e.g, e.b, e.a]).to_byte_array())
	_gbuf = rd.storage_buffer_create(gb.size(), gb)
	if _layers.is_empty():
		_layers.append(Image.create(TEX, TEX, true, Image.FORMAT_RGBA8))
	var tf := RDTextureFormat.new()
	tf.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB
	tf.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	tf.width = TEX
	tf.height = TEX
	tf.array_layers = _layers.size()
	tf.mipmaps = _layers[0].get_mipmap_count() + 1
	tf.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
	var data: Array[PackedByteArray] = []
	for img in _layers:
		data.append(img.get_data())
	_tex = rd.texture_create(tf, RDTextureView.new(), data)
	var ss := RDSamplerState.new()
	ss.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	ss.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	ss.mip_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	ss.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	ss.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	_samp = rd.sampler_create(ss)
	_samp_near = rd.sampler_create(RDSamplerState.new())
	_ubuf = rd.uniform_buffer_create(208)
	for g in _geoms:
		var ag := RDAccelerationStructureGeometry.new()
		ag.vertex_buffer = _vbuf
		ag.vertex_offset = g.first * 20
		ag.vertex_stride = 20
		ag.vertex_count = g.count
		ag.vertex_format = RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
		ag.flags = RenderingDevice.ACCELERATION_STRUCTURE_GEOMETRY_OPAQUE_BIT
		var b := rd.blas_create([ag], RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT)
		if not b.is_valid() or rd.blas_build(b) != OK:
			_fail("acceleration structure build failed")
			return
		_blas.append(b)
	_verts.clear()
	_layers.clear()


func _build_instances(from: Vector3) -> void:
	var list: Array[RDAccelerationStructureInstance] = []
	var info := PackedByteArray()
	for it in _items:
		if not is_instance_valid(it[0]):
			continue
		var m: MeshInstance3D = it[0]
		var t := m.global_transform
		var box := t * m.get_aabb()
		var d := from.clamp(box.position, box.end).distance_to(from)
		# small clutter only matters close by
		if d > RANGE or (box.size.length() < 1.2 and d > 35.0):
			continue
		for gi in _geo[it[1]]:
			var ins := RDAccelerationStructureInstance.new()
			ins.blas = _blas[gi]
			ins.transform = t
			ins.id = list.size()
			ins.mask = 2 if _geoms[gi].cut else 1          # shadow rays skip leaves
			var b := t.basis
			info.append_array(PackedFloat32Array([b.x.x, b.x.y, b.x.z, 0, b.y.x, b.y.y, b.y.z, 0, b.z.x, b.z.y, b.z.z, 0]).to_byte_array())
			info.append_array(PackedInt32Array([gi, 0, 0, 0]).to_byte_array())
			ins.hit_sbt_range = _range
			ins.flags = RenderingDevice.ACCELERATION_STRUCTURE_INSTANCE_TRIANGLE_FACING_CULL_DISABLE_BIT
			list.append(ins)
	if list.is_empty():
		return
	var old := _tlas
	_tlas = rd.tlas_create(list.size(), RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT)
	if not _tlas.is_valid() or rd.tlas_build(_tlas, list) != OK:
		_fail("instance structure build failed")
		return
	if old.is_valid():
		rd.free_rid(old)
		rd.free_rid(_nbuf)
	_nbuf = rd.storage_buffer_create(info.size(), info)
	instance_count = list.size()
	ready_to_trace = true


func _compile(stages: Dictionary) -> RID:
	var s := RDShaderSource.new()
	s.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	for stage in stages:
		s.set("source_" + stage, stages[stage])
	var spirv := rd.shader_compile_spirv_from_source(s)
	for stage in stages:
		var err: String = spirv.get("compile_error_" + stage)
		if err != "":
			push_warning(stage + ": " + err)
			return RID()
	return rd.shader_create_from_spirv(spirv)


func _u(type: int, binding: int, ids: Array) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = type
	u.binding = binding
	for i in ids:
		u.add_id(i)
	return u


func _render_callback(_type: int, data: RenderData) -> void:
	if not ready_to_trace or _failed or not _tlas.is_valid():
		return
	var buffers: RenderSceneBuffersRD = data.get_render_scene_buffers()
	var scene: RenderSceneDataRD = data.get_render_scene_data()
	if buffers == null or scene == null:
		return
	var size := buffers.get_internal_size()
	if size.x < 320 or not buffers.has_texture("forward_clustered", "normal_roughness"):
		return                                         # tiny previews, or no normal buffer this frame
	_frame += 1
	if not buffers.has_texture("rt_reflections", "hit"):
		buffers.create_texture("rt_reflections", "hit", RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,
			RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT,
			RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)
	var hit := buffers.get_texture("rt_reflections", "hit")
	var color := buffers.get_color_layer(0)
	var depth := buffers.get_depth_layer(0)
	var nr := buffers.get_texture("forward_clustered", "normal_roughness")

	var cam := scene.get_cam_transform()
	var proj := scene.get_cam_projection()
	var sun := _sun.global_transform.basis.z if is_instance_valid(_sun) else Vector3.UP
	var sc := (_sun.light_color.srgb_to_linear() * _sun.light_energy) if is_instance_valid(_sun) else Color.WHITE
	var b := cam.basis
	var f := PackedFloat32Array([
		b.x.x, b.x.y, b.x.z, 0, b.y.x, b.y.y, b.y.z, 0, b.z.x, b.z.y, b.z.z, 0,
		cam.origin.x, cam.origin.y, cam.origin.z, 1,
		1.0 / absf(proj.x.x), 1.0 / absf(proj.y.y), proj.get_z_near(), proj.get_z_far(),
		sun.x, sun.y, sun.z, 0, sc.r, sc.g, sc.b, 0,
		0.36, 0.42, 0.52, 0, 0.62, 0.49, 0.38, 0.0022,          # sky light, haze colour + density
		size.x, size.y, float(_frame % 64), 0])
	var bytes := f.to_byte_array()
	bytes.resize(208)
	rd.buffer_update(_ubuf, 0, 208, bytes)

	var set1 := UniformSetCacheRD.get_cache(_shader_trace, 0, [
		_u(RenderingDevice.UNIFORM_TYPE_IMAGE, 0, [hit]),
		_u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 1, [_samp_near, depth]),
		_u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 2, [_samp_near, nr]),
		_u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 3, [_samp_near, color]),
		_u(RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE, 4, [_tlas]),
		_u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 5, [_vbuf]),
		_u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 7, [_gbuf]),
		_u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 8, [_samp, _tex]),
		_u(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 9, [_ubuf]),
		_u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 10, [_nbuf])])
	var set2 := UniformSetCacheRD.get_cache(_shader_blend, 0, [
		_u(RenderingDevice.UNIFORM_TYPE_IMAGE, 0, [color]),
		_u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 1, [_samp_near, hit]),
		_u(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 2, [_samp_near, nr])])
	var gx := ceili(size.x / 8.0)
	var gy := ceili(size.y / 8.0)
	var rl := rd.raytracing_list_begin()
	rd.raytracing_list_bind_raytracing_pipeline(rl, _pipe_trace)
	rd.raytracing_list_bind_uniform_set(rl, set1, 0)
	rd.raytracing_list_trace_rays(rl, 0, _sbt, size.x, size.y, 1)
	rd.raytracing_list_end()
	var cl := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl, _pipe_blend)
	rd.compute_list_bind_uniform_set(cl, set2, 0)
	rd.compute_list_dispatch(cl, gx, gy, 1)
	rd.compute_list_end()


const COMMON := """#version 460
#extension GL_EXT_ray_tracing : require
layout(rgba16f, set = 0, binding = 0) uniform restrict writeonly image2D out_hit;
layout(set = 0, binding = 1) uniform sampler2D depth_tex;
layout(set = 0, binding = 2) uniform sampler2D nr_tex;
layout(set = 0, binding = 3) uniform sampler2D color_tex;
layout(set = 0, binding = 4) uniform accelerationStructureEXT world;
layout(set = 0, binding = 5, std430) restrict readonly buffer V { float v[]; };
struct Geo { ivec4 a; vec4 color; vec4 emit; };
layout(set = 0, binding = 7, std430) restrict readonly buffer G { Geo geo[]; };
struct Inst { vec4 x, y, z; ivec4 a; };      // object to world axes; a.x = geometry
layout(set = 0, binding = 10, std430) restrict readonly buffer N { Inst inst[]; };
layout(set = 0, binding = 8) uniform sampler2DArray albedo_tex;
layout(set = 0, binding = 9, std140) uniform P {
	vec4 cx, cy, cz, eye;      // camera basis and position
	vec4 lens;                 // tan(half fov x), tan(half fov y), near, far
	vec4 sun_dir, sun_col, ambient, haze, screen;
} p;

vec3 vert(uint i) { return vec3(v[i * 5], v[i * 5 + 1], v[i * 5 + 2]); }
vec2 vuv(uint i) { return vec2(v[i * 5 + 3], v[i * 5 + 4]); }
float dist(vec2 uv) { float d = textureLod(depth_tex, uv, 0.0).r; return p.lens.z * p.lens.w / (p.lens.z + d * (p.lens.w - p.lens.z)); }
vec3 view_pos(vec2 uv, float z) { vec2 n = uv * 2.0 - 1.0; return vec3(n.x * p.lens.x * z, -n.y * p.lens.y * z, -z); }
vec2 project(vec3 q) { return vec2(q.x / (p.lens.x * -q.z), -q.y / (p.lens.y * -q.z)) * 0.5 + 0.5; }
vec4 surface(int g, int prim, vec2 bc, float lod) {
	uint f = uint(geo[g].a.x + prim * 3);
	if (geo[g].a.z < 0) return geo[g].color;
	vec2 uv = vuv(f) * (1.0 - bc.x - bc.y) + vuv(f + 1) * bc.x + vuv(f + 2) * bc.y;
	return textureLod(albedo_tex, vec3(uv, float(geo[g].a.z)), lod) * geo[g].color;
}
struct Hit { vec3 normal; float t; vec3 albedo; vec3 emit; };
"""

const RAYGEN := """
layout(location = 0) rayPayloadEXT uvec4 ray;      // distance (bits, 0 = miss), instance, triangle, barycentrics
// Nearest surface along a ray. Leaves: where the texture is see-through the ray carries on behind it.
bool trace(vec3 o, vec3 d, float tmax, float cam_dist, out Hit h) {
	float from = 0.02;
	for (int i = 0; i < 4; i++) {
		ray = uvec4(0u);
		traceRayEXT(world, gl_RayFlagsOpaqueEXT, 0xFF, 0, 0, 0, o, from, d, tmax, 0);
		if (ray.x == 0u) return false;
		Inst n = inst[ray.y];
		int g = n.a.x;
		h.t = uintBitsToFloat(ray.x);
		vec4 s = surface(g, int(ray.z), unpackUnorm2x16(ray.w), clamp(log2(1.0 + (cam_dist + h.t) * 0.16), 0.0, 5.0));
		if (geo[g].a.w == 1 && s.a < 0.4) { from = h.t + 0.01; continue; }
		uint f = uint(geo[g].a.x) + ray.z * 3u;
		vec3 a0 = vert(f);
		vec3 c = mat3(n.x.xyz, n.y.xyz, n.z.xyz) * (vert(f + 1) - a0), e = mat3(n.x.xyz, n.y.xyz, n.z.xyz) * (vert(f + 2) - a0);
		h.normal = normalize(cross(c, e) + vec3(0.0, 1e-9, 0.0));
		if (dot(h.normal, d) > 0.0) h.normal = -h.normal;
		h.albedo = s.rgb;
		h.emit = geo[g].emit.rgb * (geo[g].emit.a < 0.0 ? s.rgb : vec3(1.0));
		return true;
	}
	return false;
}
void main() {
	ivec2 px = ivec2(gl_LaunchIDEXT.xy);
	vec2 uv = (vec2(px) + 0.5) / p.screen.xy;
	vec4 result = vec4(0.0);
	float raw = textureLod(depth_tex, uv, 0.0).r;
	vec4 nr = textureLod(nr_tex, uv, 0.0);
	float rough = nr.w > 0.5 ? 1.0 - nr.w : nr.w;
	rough /= 127.0 / 255.0;
	float smoothness = 1.0 - smoothstep(0.22, 0.42, rough);
	if (raw > 0.0 && smoothness > 0.0) {
		vec3 n = normalize(nr.xyz * 2.0 - 1.0);
		float z = dist(uv);
		vec3 vp = view_pos(uv, z);
		vec3 e = normalize(vp);
		vec3 r = reflect(e, n);
		float ndv = clamp(-dot(e, n), 0.0, 1.0);
		mat3 cam = mat3(p.cx.xyz, p.cy.xyz, p.cz.xyz);
		vec3 wn = cam * n, wr = normalize(cam * r), wo = cam * vp + p.eye.xyz + wn * (0.02 + z * 0.002);
		// polished surfaces: Schlick, a little stronger than plain dielectrics so floors and puddles read
		float f0 = mix(0.05, 0.16, 1.0 - smoothstep(0.0, 0.25, rough));
		float fres = f0 + (1.0 - f0) * pow(1.0 - ndv, 5.0);

		Hit h;
		bool hit = trace(wo, wr, 150.0, z, h);
		float t = hit ? h.t : 150.0;

		// moving characters aren't in the acceleration structure: look for them on screen along the ray
		float jitter = fract(52.9829189 * fract(dot(vec2(px) + p.screen.z * 5.588, vec2(0.06711056, 0.00583715))));
		float reach = min(t, 16.0);
		vec3 found = vec3(0.0); bool on_screen = false;
		for (int i = 0; i < 28; i++) {
			float s = reach * pow((float(i) + jitter) / 28.0, 1.6) + 0.05;
			vec3 q3 = vp + n * 0.03 + r * s;
			if (q3.z > -p.lens.z) break;
			vec2 u = project(q3);
			if (any(lessThan(u, vec2(0.0))) || any(greaterThan(u, vec2(1.0)))) break;
			float behind = -q3.z - dist(u);
			if (behind > 0.03 && behind < 0.12 + s * 0.09) { found = textureLod(color_tex, u, 0.0).rgb; on_screen = true; break; }
		}
		if (!on_screen && hit) {                         // the traced point itself may be visible: use the real pixel
			vec3 q3 = vp + r * t;
			vec2 u = project(q3);
			if (q3.z < -p.lens.z && all(greaterThan(u, vec2(0.004))) && all(lessThan(u, vec2(0.996))) && abs(-q3.z - dist(u)) < 0.1 + 0.015 * -q3.z) {
				found = textureLod(color_tex, u, 0.0).rgb; on_screen = true;
			}
		}
		if (on_screen) {
			result = vec4(min(found, vec3(12.0)), fres * smoothness);
		} else if (hit) {
			vec3 hp = wo + wr * t + h.normal * 0.03;
			float ndl = max(dot(h.normal, p.sun_dir.xyz), 0.0);
			if (ndl > 0.0) {                             // shadow ray: only the miss shader may clear the flag
				ray.x = 1u;
				traceRayEXT(world, gl_RayFlagsOpaqueEXT | gl_RayFlagsTerminateOnFirstHitEXT | gl_RayFlagsSkipClosestHitShaderEXT, 0x01, 0, 0, 0, hp, 0.02, p.sun_dir.xyz, 120.0, 0);
				if (ray.x != 0u) ndl = 0.0;
			}
			vec3 c = h.albedo * (p.sun_col.rgb * ndl + p.ambient.rgb * (0.65 + 0.35 * h.normal.y)) + h.emit;
			c = mix(c, p.haze.rgb, 1.0 - exp(-(z + t) * p.haze.w));
			result = vec4(min(c, vec3(12.0)), fres * smoothness);
		}
	}
	imageStore(out_hit, px, result);
}
"""

const MISS := """
layout(location = 0) rayPayloadInEXT uvec4 ray;
void main() { ray.x = 0u; }
"""

const CLOSEST := """
layout(location = 0) rayPayloadInEXT uvec4 ray;
hitAttributeEXT vec2 bary;
void main() { ray = uvec4(floatBitsToUint(gl_HitTEXT), gl_InstanceCustomIndexEXT, gl_PrimitiveID, packUnorm2x16(bary)); }
"""

const BLEND := """#version 460
layout(local_size_x = 8, local_size_y = 8) in;
layout(rgba16f, set = 0, binding = 0) uniform restrict image2D color;
layout(set = 0, binding = 1) uniform sampler2D hit_tex;
layout(set = 0, binding = 2) uniform sampler2D nr_tex;
void main() {
	ivec2 size = imageSize(color), px = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(px, size))) return;
	vec4 nr = texelFetch(nr_tex, px, 0);
	float rough = (nr.w > 0.5 ? 1.0 - nr.w : nr.w) * 255.0 / 127.0;
	if (rough > 0.42) return;
	vec3 n = nr.xyz * 2.0 - 1.0;
	float r = 0.6 + rough * 9.0;
	vec4 sum = vec4(0.0); float w = 0.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		ivec2 q = clamp(px + ivec2(round(vec2(x, y) * r)), ivec2(0), size - 1);
		vec4 m = texelFetch(nr_tex, q, 0);
		float k = pow(max(dot(normalize(n), normalize(m.xyz * 2.0 - 1.0)), 0.0), 24.0) * ((x == 0 && y == 0) ? 2.0 : 1.0);
		vec4 h = texelFetch(hit_tex, q, 0);
		sum += vec4(h.rgb * h.a, h.a) * k; w += k;
	}
	if (w <= 0.0 || sum.a <= 0.0) return;
	float a = sum.a / w;
	vec4 c = imageLoad(color, px);
	imageStore(color, px, vec4(mix(c.rgb, sum.rgb / sum.a, clamp(a, 0.0, 1.0)), c.a));
}
"""
