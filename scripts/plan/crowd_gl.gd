extends Node3D
## Shows the people of a recorded run (replay.gd) in the browser version, where the graphics card can't calculate: every figure looks its person up in a
## picture that holds a piece of the film (shaders/plan/film.gdshaderinc). This script only decides how detailed everybody has to be, some hundred people
## in every frame, and brings the next piece of the film. It has the names of crowd.gd, so app.gd and the panels work with either.

const Geo := preload("res://scripts/twin/geo.gd")
const Crowd := preload("res://scripts/plan/crowd.gd")
const Replay := preload("res://scripts/plan/replay.gd")
const FIGURES := "res://data/web/figures.res"  ## tools/plan/pack_figures.gd
const LEVELS := 5                              ## the four of figures.res and pegs for far away
const LONG := Replay.LONG
const WIDE := Replay.WIDE

var mode := 0
var hidden := false:                           ## only the ground colours, no people
	set(v):
		hidden = v
		_all.visible = not v
var far := Vector4(9.0, 26.0, 110.0, 260.0)    ## where the coarser levels begin
var heat := 0:                                 ## 0 off, 1 now, 2 highest, 3 time above the limit, 4 how many passed
	set(v):
		heat = v
		_last = -1e9
		_show()
var strength := 0.85
var limit := 4.0
var tint := 0.0                                ## how strongly drawn areas are coloured
var walking := false
var corner := Vector2.ZERO
var metres := 1024
var clock := 0.0
var count := 0
var waiting := false                           ## the piece of the film for this moment hasn't come yet
var ahead := 1                                 ## so many pieces are fetched in advance
var budget := 1.5                              ## milliseconds a frame for sorting people by distance
var _all := Node3D.new()
var _parts: Array = []                         ## outfit * LEVELS + level -> MultiMeshInstance3D
var _mats: Array[ShaderMaterial] = []
var _spots: MultiMeshInstance3D                ## a soft shadow under everybody
var _spot_mat := ShaderMaterial.new()
var _seen: SubViewport                         ## how full it is now, one pixel a square metre
var _seen_mat := ShaderMaterial.new()
var _seen_many: MultiMeshInstance2D
var _total: Texture2D                          ## the run's memory: heat 2 to 4
var _wear := PackedByteArray()                 ## outfit of everybody
var _tex: Array = [null, null]                 ## two pieces of the film: the one that is shown and the next one
var _data: Array = [PackedByteArray(), PackedByteArray()]
var _which := [-1, -1]
var _cur := 0
var _next := PackedByteArray()                 ## unpacked, on its way to the graphics card
var _next_is := -1
var _turn: ImageTexture                        ## everybody's number, list after list
var _turn_im: Image
var _lists: Array = []
var _at := 0                                   ## how far the sorting has come
var _calm := false                             ## nothing has moved since everybody was sorted
var _moment := Vector4()
var _eye := Transform3D()
var _last := -1e9


func _ready() -> void:
	add_child(_all)
	var f: Resource = load(FIGURES)
	var meshes: Array = f.get_meta("meshes")
	var clips: Dictionary = f.get_meta("clips")
	var poses := ImageTexture.create_from_image(f.get_meta("bones"))
	var c := PackedVector4Array()
	for k in 8:
		var q: Array = clips[Crowd.MOTIONS[mini(k, 6)]]
		c.append(Vector4(q[0], q[1], q[2], 0))
	for o in meshes.size():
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
			m.set_shader_parameter("fine", 1 if l < 2 else (0 if l < 4 else -1))
			m.set_shader_parameter("outfit", o)
			_mats.append(m)
			var n := MultiMeshInstance3D.new()
			n.multimesh = MultiMesh.new()
			n.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			n.multimesh.mesh = meshes[o][l] if l < 4 else _peg(o)
			n.material_override = m
			n.custom_aabb = AABB(Vector3(-40000, -500, -40000), Vector3(80000, 3000, 80000))
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.visible = false
			_all.add_child(n)
			_parts.append(n)
			_lists.append(PackedFloat32Array())
	_spot_mat.shader = load("res://shaders/plan/spot.gdshader")
	_spots = MultiMeshInstance3D.new()
	_spots.multimesh = MultiMesh.new()
	_spots.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	_spots.multimesh.mesh = q
	_spots.material_override = _spot_mat
	_spots.custom_aabb = AABB(Vector3(-40000, -500, -40000), Vector3(80000, 3000, 80000))
	_all.add_child(_spots)
	_seen_mat.shader = load("res://shaders/plan/seen.gdshader")
	_seen = SubViewport.new()
	_seen.disable_3d = true
	_seen.transparent_bg = true
	_seen.gui_disable_input = true
	_seen.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_seen)
	_seen_many = MultiMeshInstance2D.new()
	_seen_many.multimesh = MultiMesh.new()
	_seen_many.multimesh.transform_format = MultiMesh.TRANSFORM_2D
	_seen_many.multimesh.mesh = q
	_seen_many.material = _seen_mat
	_seen.add_child(_seen_many)
	RenderingServer.canvas_item_set_custom_rect(_seen_many.get_canvas_item(), true, Rect2(-10, -10, 9000, 9000))


## A person of some thirty points for far away. The clothes are found by height, like those of the finer figures: UV2 = where on the body, blue = piece.
func _peg(outfit: int) -> Mesh:
	var dress := outfit in [3, 8]
	var long := outfit in [2, 4, 7]
	var rings := [[0.0, 0.10, 0.09, 0.0], [0.90, 0.16, 0.11, 0.0]]                                # height, half width, half depth, piece
	if dress:
		rings = [[0.02, 0.21, 0.19, 0.8], [0.95, 0.17, 0.13, 0.8]]
	elif long:
		rings = [[0.0, 0.10, 0.09, 0.0], [0.55, 0.13, 0.11, 0.0], [0.55, 0.20, 0.14, 0.4]]
	rings += [[1.40, 0.22, 0.11, 0.4 if long else 0.0], [1.52, 0.07, 0.07, 0.0], [1.66, 0.085, 0.10, 0.0], [1.66, 0.09, 0.105, 1.0], [1.76, 0.05, 0.06, 1.0]]
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	for r in rings.size():
		for k in 5:
			var a := k * TAU / 5.0
			var p := Vector3(cos(a) * rings[r][1], rings[r][0], sin(a) * rings[r][2])
			v.append(p)
			nn.append(Vector3(cos(a), 0.15 + 0.5 * float(r == rings.size() - 1), sin(a)).normalized())
			uv.append(Vector2(0.5, 0.5))
			uv2.append(Vector2(p.x, p.y))
			col.append(Color(p.z * 2.5 + 0.5, 0.0, rings[r][3]))
			if r > 0 and rings[r][0] > rings[r - 1][0]:
				var i := r * 5 + k
				var j := r * 5 + (k + 1) % 5
				idx.append_array([i, i - 5, j, j, i - 5, j - 5])
	var top := (rings.size() - 1) * 5
	idx.append_array([top, top + 1, top + 2, top, top + 2, top + 3, top, top + 3, top + 4])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## New people: who = 8 half floats each (record.gd _who)
func attach(who: PackedByteArray, corner_: Vector2, metres_: int) -> void:
	count = who.size() / 16
	corner = corner_
	metres = metres_
	cut()
	for n: MultiMeshInstance3D in _parts:
		n.visible = false
	_spots.visible = count > 0
	if count == 0:
		return
	_wear.resize(count)
	var many := PackedInt32Array()
	many.resize(9)
	for i in count:
		_wear[i] = int(who.decode_half(i * 16 + 14) + 0.5)
		many[_wear[i]] += 1
	for k in _parts.size():
		_parts[k].multimesh.instance_count = many[k / LEVELS]
	_spots.multimesh.instance_count = count
	_seen_many.multimesh.instance_count = count
	var b := PackedFloat32Array()
	b.resize(count * 8)
	for i in count:
		b[i * 8] = 1.0
		b[i * 8 + 5] = 1.0
	_seen_many.multimesh.buffer = b
	_seen.size = Vector2i(metres, metres)
	var tall := ceili(count / 256.0)
	var w := who.duplicate()
	w.resize(tall * 256 * 16)
	var folk := ImageTexture.create_from_image(Image.create_from_data(512, tall, false, Image.FORMAT_RGBAH, w))
	_turn_im = Image.create_empty(256, tall, false, Image.FORMAT_RF)
	_turn = ImageTexture.create_from_image(_turn_im)
	for m: ShaderMaterial in _mats + [_spot_mat, _seen_mat]:
		m.set_shader_parameter("folk", folk)
		m.set_shader_parameter("turn", _turn)
		m.set_shader_parameter("height_map", Geo.tex.height)
		m.set_shader_parameter("height_at", Vector3(Geo.x0, Geo.z0, Geo.step))


## Every frame: the film of a run at time t (seconds after its start). dt = seconds the standing people move on
func show_people(cam: Camera3D, run: RefCounted, t: float, dt: float) -> void:
	if count == 0 or run == null:
		return
	clock += dt
	var every: float = run.every * 0.1
	var x := clampf(t / every, 0.0, float(run.pictures - 1))
	var p: int = run.piece_at(t + run.t0)
	waiting = not _bring(run, p)
	if waiting and _which[_cur] < 0:
		_all.visible = false
		return
	_all.visible = not hidden
	if not waiting:
		var k := x - p * (LONG - 1)
		var i := mini(int(k), LONG - 2)
		_moment = Vector4(i, k - i, every, 0.0)
	RenderingServer.global_shader_parameter_set("plan_film", Vector4(_moment.x, _moment.y, every, clock))
	RenderingServer.global_shader_parameter_set("plan_crowd", Vector4(corner.x, corner.y, tan(deg_to_rad(cam.fov) * 0.5) / 0.4663, float(mode)))
	var jump := absf(t - _last)
	_last = t
	if jump > 0.0 or cam.global_transform != _eye:
		_calm = false
	_eye = cam.global_transform
	if not _calm:
		_sort(cam, 1e9 if jump > every * 20.0 else budget)
	if heat == 1 and jump > 0.0:
		_seen.render_target_update_mode = SubViewport.UPDATE_ONCE


## the piece of the film that holds this moment, and the next one while there is time
func _bring(run: RefCounted, p: int) -> bool:
	run.want(p, ahead)
	if _which[_cur] != p:
		var o := 1 - _cur
		if _which[o] != p:
			if not run.has(p):
				return false
			_fill(o, _next if _next_is == p else _open(run, p), p)
		_cur = o
		for m: ShaderMaterial in _mats + [_spot_mat, _seen_mat]:
			m.set_shader_parameter("film", _tex[_cur])
		_at = 0
	elif p + 1 < run.pieces() and _which[1 - _cur] != p + 1 and run.has(p + 1):
		if _next_is != p + 1:                                   # unpacked in one frame, handed over in the next one
			_next = _open(run, p + 1)
			_next_is = p + 1
		else:
			_fill(1 - _cur, _next, p + 1)
	return true


func _open(run: RefCounted, p: int) -> PackedByteArray:
	return run.piece(p).decompress(WIDE * _rows() * 8, FileAccess.COMPRESSION_ZSTD)


func _rows() -> int:
	return ceili(count * LONG / float(WIDE))


func _fill(o: int, b: PackedByteArray, p: int) -> void:
	var im := Image.create_from_data(WIDE, _rows() * 2, false, Image.FORMAT_RGBA8, b)
	if _tex[o] == null or _tex[o].get_size() != Vector2(im.get_size()):
		_tex[o] = ImageTexture.create_from_image(im)
	else:
		_tex[o].update(im)
	_data[o] = b
	_which[o] = p
	_next_is = -1
	_next = PackedByteArray()


## Who is how far away: goes through everybody in turn, for `ms` milliseconds, and hands the lists out when it is through.
func _sort(cam: Camera3D, ms: float) -> void:
	var stop := Time.get_ticks_usec() + int(minf(ms, 1e6) * 1000.0)
	var d: PackedByteArray = _data[_cur]
	var low := _rows() * WIDE * 4
	var k := int(_moment.x) + int(_moment.y >= 0.5)
	var e := cam.global_position
	var ex := e.x - corner.x
	var ez := e.z - corner.y
	var up := pow(e.y - Geo.height(e.x, e.z), 2.0)
	var zoom := pow(tan(deg_to_rad(cam.fov) * 0.5) / 0.4663, 2.0)
	var f0 := far.x * far.x / zoom - up
	var f1 := far.y * far.y / zoom - up
	var f2 := far.z * far.z / zoom - up
	var f3 := far.w * far.w / zoom - up
	if _at == 0:
		for l: PackedFloat32Array in _lists:
			l.clear()
	while _at < count:
		var to := mini(_at + 128, count)
		for i in range(_at, to):
			var o := ((i >> 5) * WIDE + (i & 31) * LONG + k) * 4
			var a := d.decode_u32(o)
			var b := d.decode_u32(o + low)
			var dx := ((a & 255) | (b & 255) << 8) * 0.0625 - ex
			var dz := ((a >> 8 & 255) | (b & 0xff00)) * 0.0625 - ez
			var q := dx * dx + dz * dz
			_lists[_wear[i] * LEVELS + (4 if q > f3 else (3 if q > f2 else (2 if q > f1 else (1 if q > f0 else 0))))].append(i)
		_at = to
		if Time.get_ticks_usec() > stop:
			break
	if _at < count:
		return
	_at = 0
	_calm = true
	var out := PackedFloat32Array()
	for n in _lists.size():
		var m: MultiMeshInstance3D = _parts[n]
		var many: int = _lists[n].size()
		m.visible = many > 0
		if many > 0:
			m.multimesh.visible_instance_count = many
			_mats[n].set_shader_parameter("first", out.size())
			out.append_array(_lists[n])
	out.resize(256 * _turn_im.get_height())
	_turn_im.set_data(256, _turn_im.get_height(), false, Image.FORMAT_RF, out.to_byte_array())
	_turn.update(_turn_im)


## the ground colours follow these settings
func _show() -> void:
	RenderingServer.global_shader_parameter_set("plan_box", Vector4(corner.x, corner.y, float(metres) if count > 0 or tint > 0.0 else 0.0, tint))
	var on := heat if count > 0 else 0
	if on > 1 and _total == null:
		on = 0
	if on > 0:
		RenderingServer.global_shader_parameter_set("plan_heat", _seen.get_texture() if on == 1 else _total)
	RenderingServer.global_shader_parameter_set("plan_show", Vector4(on, limit, strength, float(walking)))


func refresh() -> void:
	_show()


## the memory of a run as a texture (heat 2 to 4), anything else = none
func remember(memory: Variant) -> void:
	_total = memory if memory is Texture2D else null


## another film with the same people (the evacuation test)
func cut() -> void:
	_which = [-1, -1]
	_next_is = -1
	_at = 0
	_calm = false
	_last = -1e9
	_show()


## how many figures there are of each level (for tests)
func drawn() -> Array:
	var out := [0, 0, 0, 0, 0]
	for n in _parts.size():
		if _parts[n].visible:
			out[n % LEVELS] += _parts[n].multimesh.visible_instance_count
	return out


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("plan_box", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set("plan_show", Vector4.ZERO)
