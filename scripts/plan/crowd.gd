extends Node3D
## Shows the people of a run (run.gd) at any moment of its film. The graphics card itself decides who is in view and how detailed they
## have to be (shaders/plan/draw.txt) and writes them into one MultiMesh per outfit and level, so 50,000 people cost the processor nothing.
## It also works out how full every square metre is at that moment (seen.txt) for the heat map on the ground (heat.gdshaderinc).

const Geo := preload("res://scripts/twin/geo.gd")
const FIGURES := "res://assets/plan/figures.res"
const LEVELS := 5                              ## three finer ones, one for far away, and one that only casts shadows
const MOTIONS := ["Walk", "Walk_Formal", "Jog_Fwd", "Idle", "Idle_Talking", "Sitting_Idle", "Dance"]
## outfits per sort of person (man, woman, child, old man, old woman), see tools/plan/make_figures.gd
const WEAR := [[0, 0, 0, 1, 1, 2, 2, 0], [3, 4, 4, 3, 4, 3, 4, 4], [5, 6, 5, 6, 5, 6, 5, 6], [7, 2, 2, 7, 7, 2, 7, 2], [8, 8, 8, 3, 8, 8, 3, 8]]

var mode := 0:                                 ## 0 clothes, 1 what they are doing, 2 how full it is around them
	set(v):
		mode = v
		for m: ShaderMaterial in _mats:
			m.set_shader_parameter("mode", v)
var hidden := false:                           ## only the ground colours, no people
	set(v):
		hidden = v
		for p: Dictionary in _parts:
			RenderingServer.instance_set_visible(p.node, not v)
var far := Vector3(14.0, 42.0, 170.0)          ## where the coarser levels begin
var shadows := true
var heat := 0:                                 ## 0 off, 1 now, 2 highest, 3 time above the limit, 4 how many passed
	set(v):
		heat = v
		_last = -1e9                            # work the picture out anew
		_show()
var strength := 0.85
var limit := 4.0
var tint := 0.0                                ## how strongly drawn areas are coloured
var walking := false                           ## seen from the street: ambulance ways are coloured too (from above they are lines)
var corner := Vector2.ZERO
var metres := 1024
var clock := 0.0
var count := 0
var total := Texture2DRD.new()                 ## the run's memory (engine stat texture): what heat 2 to 4 show
var _now := Texture2DRD.new()
var _parts: Array = []                         ## {mm, node, room, outfit, level, cmd, set}
var _mats: Array = []
var _meshes: Array = []
var _clips := {}
var _rd: RenderingDevice
var _rid := {}
var _code := {}
var _at := [-1, -1]                            ## which pictures of the film are loaded
var _last := -1e9


## which outfit somebody wears; look = 0..15
static func outfit(sort: int, look: int) -> int:
	return WEAR[sort][look & 7]


func _ready() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return
	var f: Resource = load(FIGURES)
	_meshes = f.get_meta("meshes")
	_clips = f.get_meta("clips")
	var poses := ImageTexture.create_from_image(f.get_meta("bones"))
	var c := PackedVector4Array()
	for k in 8:
		var q: Array = _clips[MOTIONS[mini(k, 6)]]
		c.append(Vector4(q[0], q[1], q[2], 0))
	for o in _meshes.size():
		var woman: bool = o in [3, 4, 6, 8]
		for l in LEVELS:
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/plan/crowd.gdshader")
			m.set_shader_parameter("poses", poses)
			m.set_shader_parameter("clips", c)
			m.set_shader_parameter("skin_tex", load("res://assets/characters/T_Superhero_Female_Dark_BaseColor.png" if woman else "res://assets/characters/T_Superhero_Male_Dark.png"))
			m.set_shader_parameter("eye_tex", load("res://assets/characters/T_Eye_Brown.png"))
			m.set_shader_parameter("detail", load("res://assets/generated/grain.png"))
			m.set_shader_parameter("neck_y", 1.465 if woman else 1.525)
			m.set_shader_parameter("fine", 1 if l < 2 else 0)
			m.set_shader_parameter("outfit", o)
			_mats.append(m)
	_rid.view = _rd.uniform_buffer_create(304)
	_rid.near = _rd.sampler_create(RDSamplerState.new())
	for s in ["draw", "seen"]:
		var src := RDShaderSource.new()
		src.source_compute = "#version 450\n" + FileAccess.get_file_as_string("res://shaders/plan/film.txt") + FileAccess.get_file_as_string("res://shaders/plan/%s.txt" % s)
		var spirv := _rd.shader_compile_spirv_from_source(src)
		if spirv.compile_error_compute != "":
			push_error("%s: %s" % [s, spirv.compile_error_compute])
			return
		_code[s] = _rd.shader_create_from_spirv(spirv, s)
		_code[s + "_pipe"] = _rd.compute_pipeline_create(_code[s])


## New people: who = 16 bytes each (seed, sort and clothes, speed they like, group), as run.gd makes them.
func attach(who: PackedByteArray, corner_: Vector2, metres_: int) -> void:
	_clear()
	count = who.size() / 16
	corner = corner_
	metres = metres_
	_at = [-1, -1]
	_last = -1e9
	_show()
	if _rd == null or count == 0 or not _code.has("seen_pipe"):
		return
	_rid.who = _rd.storage_buffer_create(who.size(), who)
	_rid.a = _rd.storage_buffer_create(count * 8)
	_rid.b = _rd.storage_buffer_create(count * 8)
	_rid.acc = _rd.storage_buffer_create(metres * metres * 4)
	var f := RDTextureFormat.new()
	f.width = metres
	f.height = metres
	f.format = RenderingDevice.DATA_FORMAT_R32_SFLOAT
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	_rid.now = _rd.texture_create(f, RDTextureView.new())
	_rd.texture_clear(_rid.now, Color(0, 0, 0, 0), 0, 1, 0, 1)
	_now.texture_rd_rid = _rid.now
	_show()
	var film := _film()
	_rid.seen = _rd.uniform_set_create(film + [_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 7, [_rid.acc]), _uniform(RenderingDevice.UNIFORM_TYPE_IMAGE, 8, [_rid.now])], _code.seen, 0)
	var many := PackedInt32Array()
	many.resize(_meshes.size())
	for i in count:
		many[who.decode_u32(i * 16 + 4) >> 12 & 15] += 1
	var heights := RenderingServer.texture_get_rd_texture(Geo.tex.height.get_rid())
	for o in _meshes.size():
		if many[o] == 0:
			continue
		for l in LEVELS if shadows else LEVELS - 1:
			var mm := RenderingServer.multimesh_create()
			RenderingServer.multimesh_allocate_data(mm, many[o], RenderingServer.MULTIMESH_TRANSFORM_3D, false, true, true)
			RenderingServer.multimesh_set_mesh(mm, _meshes[o][mini(l, 3)].get_rid())      # after the space: only then the draw order (command buffer) exists
			RenderingServer.multimesh_set_custom_aabb(mm, AABB(Vector3(-40000, -500, -40000), Vector3(80000, 3000, 80000)))
			var node := RenderingServer.instance_create2(mm, get_world_3d().scenario)
			RenderingServer.instance_geometry_set_material_override(node, _mats[o * LEVELS + l].get_rid())
			RenderingServer.instance_geometry_set_cast_shadows_setting(node, RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY if l == 4 else RenderingServer.SHADOW_CASTING_SETTING_OFF)
			RenderingServer.instance_set_visible(node, not hidden)
			var p := {"mm": mm, "node": node, "room": many[o], "outfit": o, "level": l, "cmd": RenderingServer.multimesh_get_command_buffer_rd_rid(mm)}
			p["set"] = _rd.uniform_set_create(film + [_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 4, [_rid.near, heights]),
				_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 5, [RenderingServer.multimesh_get_buffer_rd_rid(mm)]), _uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 6, [p.cmd])], _code.draw, 0)
			_parts.append(p)


func _film() -> Array[RDUniform]:
	return [_uniform(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 0, [_rid.view]), _uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 1, [_rid.who]),
		_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 2, [_rid.a]), _uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 3, [_rid.b])]


func _uniform(type: int, at: int, ids: Array) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = type as RenderingDevice.UniformType
	u.binding = at
	for i in ids:
		u.add_id(i)
	return u


## Every frame: the film of a run at time t (seconds after its start). dt = seconds the standing people move on
func show_people(cam: Camera3D, run: RefCounted, t: float, dt: float) -> void:
	if _parts.is_empty() or run == null or run.film.is_empty():
		return
	clock += dt
	var every: float = run.every * 0.1
	var last: int = run.film.size() - 1
	var x := clampf(t / every, 0.0, float(last))
	var k := mini(int(x), maxi(last - 1, 0))
	_load(run, k, mini(k + 1, last))
	var b := PackedFloat32Array()
	for p: Plane in cam.get_frustum():
		b.append_array([p.normal.x, p.normal.y, p.normal.z, p.d])
	b.resize(24)
	var e := cam.global_position
	b.append_array([e.x, e.y, e.z, tan(deg_to_rad(cam.fov) * 0.5) / 0.4663])
	b.append_array([corner.x, corner.y, Geo.x0, Geo.z0, far.x, far.y, far.z, Geo.step, x - k, clock, float(mode), float(metres)])
	var jump := absf(t - _last)
	_last = t
	b.append_array([float(count), every, float(metres), clampf(jump / 1.5, 0.0, 1.0) if jump < every * 3.0 else 1.0])      # the picture of how full it is follows in 1.5 s
	for q in 8:
		var c: Array = _clips[MOTIONS[mini(q, 6)]]
		b.append_array([c[0], c[1], c[2], 0.0])
	_rd.buffer_update(_rid.view, 0, 304, b.to_byte_array())
	var groups: int = (count + 63) / 64
	if heat == 1 and jump > 0.0:
		_rd.buffer_clear(_rid.acc, 0, metres * metres * 4)
		_pass("seen", _rid.seen, [0, 0, 0, 0], groups, 1)
		_pass("seen", _rid.seen, [0, 0, 1, 0], (metres + 63) / 64, metres)
	for p: Dictionary in _parts:
		_rd.buffer_clear(p.cmd, 4, 4)
	var c := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(c, _code.draw_pipe)
	for p: Dictionary in _parts:
		_rd.compute_list_bind_uniform_set(c, p.set, 0)
		_rd.compute_list_set_push_constant(c, PackedInt32Array([p.room, p.outfit, p.level, 0]).to_byte_array(), 16)
		_rd.compute_list_dispatch(c, groups, 1, 1)
	_rd.compute_list_end()


func _pass(s: String, set_: RID, push: Array, x: int, y: int) -> void:
	var c := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(c, _code[s + "_pipe"])
	_rd.compute_list_bind_uniform_set(c, set_, 0)
	_rd.compute_list_set_push_constant(c, PackedInt32Array(push).to_byte_array(), 16)
	_rd.compute_list_dispatch(c, x, y, 1)
	_rd.compute_list_end()


func _load(run: RefCounted, a: int, b: int) -> void:
	if _at[0] != a and _at[1] == a:                      # moved on by one: the old second picture is the new first one
		_rd.buffer_copy(_rid.b, _rid.a, 0, 0, count * 8)
		_at[0] = a
	for q: Array in [[0, a, "a"], [1, b, "b"]]:
		if _at[q[0]] != q[1]:
			var d: PackedByteArray = run.picture(q[1])
			if d.size() == count * 8:
				_rd.buffer_update(_rid[q[2]], 0, d.size(), d)
				_at[q[0]] = q[1]


## the ground colours follow these settings
func _show() -> void:
	if _rd == null:
		return
	RenderingServer.global_shader_parameter_set("plan_box", Vector4(corner.x, corner.y, float(metres) if count > 0 or tint > 0.0 else 0.0, tint))
	var on := heat if count > 0 else 0
	if on > 1 and not total.texture_rd_rid.is_valid():
		on = 0
	if on > 0:
		RenderingServer.global_shader_parameter_set("plan_heat", _now if on == 1 else total)
	RenderingServer.global_shader_parameter_set("plan_show", Vector4(on, limit, strength, float(walking)))


func refresh() -> void:
	_show()


## the memory of a run as a texture (heat 2 to 4), RID() = none
func remember(memory: RID) -> void:
	total.texture_rd_rid = memory


## another film with the same people (the evacuation test)
func cut() -> void:
	_at = [-1, -1]
	_last = -1e9
	_show()


## how many are drawn per level (waits for the graphics card; for tests)
func drawn() -> Array:
	var out := [0, 0, 0, 0, 0]
	for p: Dictionary in _parts:
		out[p.level] += _rd.buffer_get_data(p.cmd, 4, 4).decode_u32(0)
	return out


func _clear() -> void:
	for p: Dictionary in _parts:
		if _rd.uniform_set_is_valid(p.set):
			_rd.free_rid(p.set)
		RenderingServer.free_rid(p.node)
		RenderingServer.free_rid(p.mm)
		_rd.free_rid(p.cmd)                                  # Godot forgets this one
	_parts.clear()
	_now.texture_rd_rid = RID()
	for k in ["seen", "who", "a", "b", "acc", "now"]:
		if _rid.has(k):
			if k != "seen" or _rd.uniform_set_is_valid(_rid[k]):
				_rd.free_rid(_rid[k])
			_rid.erase(k)


func _exit_tree() -> void:
	if _rd == null:
		return
	_clear()
	total.texture_rd_rid = RID()
	RenderingServer.global_shader_parameter_set("plan_box", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set("plan_show", Vector4.ZERO)
	for k in ["view", "near"]:
		if _rid.has(k):
			_rd.free_rid(_rid[k])
	for k in ["draw", "seen"]:
		if _code.has(k):
			_rd.free_rid(_code[k])
	_rid.clear()
	_code.clear()
