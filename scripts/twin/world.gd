extends Node3D
## Real-size Haldwani: draws the ground around the camera and loads the 256 m tiles near it on worker threads.

const Geo := preload("res://scripts/twin/geo.gd")
const Tile := preload("res://scripts/twin/tile.gd")
const Flora := preload("res://scripts/twin/flora.gd")
const Verge := preload("res://scripts/twin/verge.gd")
const Marks := preload("res://scripts/twin/landmarks.gd")
const Lamps := preload("res://scripts/twin/lamps.gd")
const Jobs := preload("res://scripts/twin/jobs.gd")
const Shade := preload("res://scripts/twin/shade.gd")
const Kit := preload("res://scripts/twin/kit.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const Builder := preload("res://scripts/twin/builder.gd")
const T := 256.0
const RINGS := 7
const CELLS := 192

## how far (metres) each level of detail reaches
var reach := [330.0, 1100.0, 3600.0]
var eye: Node3D                               ## what the world loads around (player or camera)
var focus = null                              ## Vector2: detail around this point instead of the camera (the planner looks from far above)
var tiles := {}                               ## Vector2i -> {level, node}
var busy := {}
var done: Array = []
var lock := Mutex.new()
var jobs := Jobs.new()
var builder: RefCounted                        ## the browser version: who builds the tiles there (builder.gd)
var data := {}                                ## name -> PackedByteArray (index + records)
var tw := 0
var td := 0
var ground: ShaderMaterial
var wall_mat: ShaderMaterial
var roof_mat: ShaderMaterial
var road_mat: ShaderMaterial
var tree_mesh: Array = []
var tank: Mesh
var pole: Mesh
var sign_mat := ShaderMaterial.new()
var lamp_mat := ShaderMaterial.new()
var pool_mat: ShaderMaterial
var glow_mat := ShaderMaterial.new()
var arm: Mesh                                 ## a lamp on an electric pole
var mast: Mesh                                ## a lamp post on a divider
var pool := QuadMesh.new()
var glow := QuadMesh.new()
static var threads := DisplayServer.get_name() != "headless"      ## the dummy renderer of the tests can't make meshes on other threads
static var solid := true                      ## walls that stop bodies; the browser version has nobody who could run into them
var night := 0.0                              ## 0 day .. 1 night, set by light.gd
var wire_mat := ShaderMaterial.new()
var body: StaticBody3D
var verge: Node3D
var floor_at := Vector2i(1 << 20, 0)
var ready_near := false
var shade: Node                                ## the browser version's own shadows (shade.gd)


func _ready() -> void:
	add_to_group("twin")
	add_to_group("terrain")
	Geo.setup()
	builder = Builder.find()
	var noise: Texture2D = load("res://assets/generated/grain.png")
	ground = _shader("terrain", noise)
	ground.set_shader_parameter("stones", load("res://assets/generated/stones.png"))
	_lay()
	ground.set_shader_parameter("far_sat", Geo.tex.far_sat)
	ground.set_shader_parameter("far_height", Geo.tex.far_height)
	var f: Dictionary = Geo.meta.far
	ground.set_shader_parameter("far_area", Vector4(f.x0, f.z0, (f.w - 1) * f.step, (f.d - 1) * f.step))
	ground.set_shader_parameter("far_grid", float(f.step))
	wall_mat = _shader("facade", noise)
	road_mat = _shader("road", noise)
	roof_mat = _shader("roof", noise)
	tank = _tank()
	pole = _pole()
	Marks.setup()
	sign_mat.shader = load("res://shaders/twin/sign.gdshader")
	sign_mat.set_shader_parameter("boards", load("res://assets/generated/shop_signs.png"))
	lamp_mat.shader = load("res://shaders/twin/lamp.gdshader")
	if not Shade.on:                               # the browser version has no lamplight
		glow_mat.shader = load("res://shaders/twin/glow.gdshader")
		pool_mat = _shader("pool", noise)
	pool.size = Vector2(28, 28)
	pool.orientation = PlaneMesh.FACE_Y
	glow.size = Vector2(2, 2)
	arm = _arm()
	mast = _mast()
	wire_mat.shader = load("res://shaders/twin/wire.gdshader")
	Flora.setup()
	_rings()
	verge = Verge.new()
	verge.world = self
	add_child(verge)
	if Shade.on:
		shade = Shade.new()
		add_child(shade)
	else:
		var lamps := Lamps.new()
		lamps.world = self
		add_child(lamps)
	body = StaticBody3D.new()
	body.collision_layer = 1 | 32                    # also under the rooms you walk into (doors.gd)
	add_child(body)


## the map of geo.gd: the tiles to build, and the ground
func _lay() -> void:
	tw = int(Geo.meta.tw)
	td = int(Geo.meta.td)
	for k in ["lines", "buildings", "trees", "walls"]:
		if Geo.has(k):
			data[k] = Geo.read(k)
	for k in ["cls", "sat", "dirs"]:
		ground.set_shader_parameter({"cls": "cls_map"}.get(k, k), Geo.tex[k])
	ground.set_shader_parameter("height_map", Geo.tex.height)
	var a: Array = Geo.meta.area
	ground.set_shader_parameter("area", Vector4(a[0], a[1], a[2], a[3]))
	ground.set_shader_parameter("map_at", Vector2(Geo.x0, Geo.z0))


## the browser version: everything around the middle of the town has arrived
func widen(town: PackedByteArray) -> void:
	var a: Array = Geo.meta.area
	var had := Rect2i(int(a[0] / T) + 2, int(a[1] / T) + 2, int(a[2] / T) - 4, int(a[3] / T) - 4)       # so much of it was built up
	jobs.finish()
	busy.clear()
	Geo.open(town)
	_lay()
	Geo.close()
	for q: Dictionary in [Streets.cache, Streets.shops, Streets.walls, Streets.ends]:
		q.clear()
	for k: Vector2i in tiles.keys():
		if not had.has_point(k):
			tiles[k].node.queue_free()
			tiles.erase(k)


func height_at(x: float, z: float) -> float:
	return Geo.height(x, z) + 0.07


func _shader(n: String, noise: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/twin/%s.gdshader" % n)
	m.set_shader_parameter("detail", noise)
	return m


func _rings() -> void:
	for r in RINGS:
		var v := PackedVector3Array()
		var idx := PackedInt32Array()
		for j in CELLS + 1:
			for i in CELLS + 1:
				v.append(Vector3(i - CELLS / 2, 0, j - CELLS / 2))
		var q := CELLS / 4 + 1
		for j in CELLS:
			for i in CELLS:
				if r > 0 and i >= q and i < CELLS - q and j >= q and j < CELLS - q:
					continue
				var a := j * (CELLS + 1) + i
				idx.append_array([a, a + 1, a + CELLS + 1, a + 1, a + CELLS + 2, a + CELLS + 1])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var n := MeshInstance3D.new()
		n.name = "Ring%d" % r
		n.mesh = m
		n.material_override = ground
		n.layers = 2
		var s := 4.0 * pow(2, r)
		n.custom_aabb = AABB(Vector3(-CELLS * s, -100, -CELLS * s), Vector3(CELLS * s * 2, 4000, CELLS * s * 2))
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if r > 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(n)
		n.set_instance_shader_parameter("cell", s)
		n.set_instance_shader_parameter("half_cells", CELLS / 2.0)
		n.set_meta("cell", s)


func _tank() -> Mesh:
	if Shade.on:                                    # Godot's standard material is what takes a browser so long
		var k := Kit.new()
		k.cyl(Vector3(0, -0.62, 0), 0.55, 0.42, 1.25, Kit.paint(Color(0.26, 0.26, 0.27), Kit.PLASTIC), 10)
		return k.mesh()
	var c := CylinderMesh.new()
	c.top_radius = 0.42
	c.bottom_radius = 0.55
	c.height = 1.25
	c.radial_segments = 12
	c.rings = 1
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.045, 0.045, 0.05)
	m.roughness = 0.45
	c.material = m
	return c


## a prestressed concrete pole with its cross arm, as they stand along every street here
func _pole() -> Mesh:
	var t := Tile.new()
	var grey := Color(0.46, 0.45, 0.42)
	t.box(Vector3(0, -0.5, 0), Vector3(0.10, 0, 0), Vector3(0, 0, 0.13), 7.9, grey)
	t.box(Vector3(0, 7.22, 0), Vector3(0.68, 0, 0), Vector3(0, 0, 0.035), 0.07, Color(0.20, 0.19, 0.18), true)
	for x in [-0.55, 0.0, 0.55]:
		t.box(Vector3(x, 7.28, 0), Vector3(0.03, 0, 0), Vector3(0, 0, 0.03), 0.12 if x != 0.0 else 0.22, Color(0.34, 0.17, 0.10))
	t.box(Vector3(0.12, 2.6, 0), Vector3(0.05, 0, 0), Vector3(0, 0, 0.12), 0.35, Color(0.30, 0.31, 0.32))
	return t._mesh_roofs()


## x points away from the road
func _arm() -> Mesh:
	var t := Tile.new()
	var steel := Color(0.42, 0.43, 0.44)
	t.box(Vector3(-0.12, 6.35, 0), Vector3(0.03, 0, 0), Vector3(0, 0, 0.03), 0.35, steel)
	t.box(Vector3(-0.85, 6.62, 0), Vector3(0.80, 0.0, 0), Vector3(0, 0, 0.025), 0.05, steel, true)
	_lamp_head(t, Vector3(-1.75, 6.60, 0), steel)
	return t._mesh_roofs()


func _mast() -> Mesh:
	var t := Tile.new()
	var steel := Color(0.50, 0.51, 0.52)
	t.box(Vector3(0, -0.1, 0), Vector3(0.16, 0, 0), Vector3(0, 0, 0.16), 0.35, Color(0.46, 0.45, 0.42))
	t.box(Vector3(0, 0.2, 0), Vector3(0.065, 0, 0), Vector3(0, 0, 0.065), 4.0, steel)
	t.box(Vector3(0, 4.2, 0), Vector3(0.045, 0, 0), Vector3(0, 0, 0.045), 3.9, steel)
	t.box(Vector3(0, 7.98, 0), Vector3(1.8, 0, 0), Vector3(0, 0, 0.03), 0.06, steel, true)
	for x: float in [-2.0, 2.0]:
		_lamp_head(t, Vector3(x, 7.96, 0), steel)
	return t._mesh_roofs()


func _lamp_head(t: RefCounted, o: Vector3, steel: Color) -> void:
	t.box(o, Vector3(0.32, 0, 0), Vector3(0, 0, 0.11), 0.09, steel)
	t._quad(o + Vector3(-0.3, -0.005, -0.1), o + Vector3(-0.3, -0.005, 0.1), o + Vector3(0.3, -0.005, 0.1), o + Vector3(0.3, -0.005, -0.1), Color(0.9, 0.9, 0.85, 0.0))


func _exit_tree() -> void:
	jobs.finish()


func _process(_dt: float) -> void:
	jobs.collect()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var e: Vector2 = Vector2(cam.global_position.x, cam.global_position.z) if focus == null else focus
	ground.set_shader_parameter("eye", e)
	if builder != null:
		var t := Time.get_ticks_usec() + int(Jobs.spare * 1000.0)
		while Time.get_ticks_usec() < t:
			var o: Dictionary = builder.take()
			if o.is_empty():
				break
			_place(o)
	for n in get_children():
		if n.has_meta("cell"):
			var s: float = n.get_meta("cell") * 2.0
			n.position = Vector3(floorf(e.x / s + 0.5) * s, 0, floorf(e.y / s + 0.5) * s)
	_take()
	_plan(e, 3 if ready_near else 24)
	_floor()


## Which tiles should exist, and how detailed; nearest first.
func _plan(e: Vector2, start_max: int) -> void:
	var c := Vector2i(floori(e.x / T), floori(e.y / T))
	var far := int(reach[2] / T) + 1
	var want: Array = []
	for z in range(-far, far + 1):
		for x in range(-far, far + 1):
			var k := c + Vector2i(x, z)
			var g := _gap(k, e)
			if g > reach[2]:
				continue
			var lv := 0 if g < reach[0] else (1 if g < reach[1] else 2)
			var have: int = tiles[k].level if tiles.has(k) else 9
			if have == lv or busy.has(k) or (have == lv - 1 and g < reach[have] * 1.12):      # a little slack so borders don't flicker
				continue
			want.append([g, k, lv])
	want.sort_custom(func(a, b): return a[0] < b[0])
	ready_near = want.is_empty() or want[0][0] > reach[0]
	var room := 10 - busy.size()
	if builder != null:
		room = 48 - busy.size()
		start_max = room
	for w in want.slice(0, mini(maxi(room, 0), start_max)):
		busy[w[1]] = true
		if builder != null:
			builder.ask(w[1], w[2])
		elif threads:
			jobs.add(_make.bind(w[1], w[2]))
		else:
			_make(w[1], w[2])
	for k in tiles.keys():
		if _gap(k, e) > reach[2] + 300.0:
			tiles[k].node.queue_free()
			tiles.erase(k)


func _gap(k: Vector2i, e: Vector2) -> float:
	var a := Vector2(k) * T
	return Vector2(maxf(maxf(a.x - e.x, e.x - a.x - T), 0.0), maxf(maxf(a.y - e.y, e.y - a.y - T), 0.0)).length()


func _span(name_: String, k: Vector2i) -> Vector2i:
	var x := k.x - int(Geo.meta.tx0)
	var z := k.y - int(Geo.meta.tz0)
	if not data.has(name_) or x < 0 or z < 0 or x >= tw or z >= td:
		return Vector2i.ZERO
	var i := (z * tw + x) * 4
	var head := (tw * td + 1) * 4
	var d: PackedByteArray = data[name_]
	return Vector2i(d.decode_u32(i) + head, d.decode_u32(i + 4) + head)


func _make(k: Vector2i, level: int) -> void:
	var out := {"k": k, "level": level}
	var s := _span("buildings", k)
	if s.y > s.x:
		var b := Tile.new()
		b.real = Geo.signs.get(k, {}).get("signs", [])
		b.plots = _span("walls", k)
		b.plot_data = data.walls
		out.merge(b.buildings(data.buildings, s.x, s.y, k.x, k.y, level))
	s = _span("lines", k)
	if s.y > s.x:
		var at := _span("buildings", k)
		out.merge(Tile.new().lines(data.lines, s.x, s.y, k.x, k.y, level, at.y - at.x > 1800))      # built-up: street lamps
	s = _span("trees", k)
	if s.y > s.x:
		out["trees"] = _trees(k, s, level)
	if solid and level == 0 and out.get("faces", PackedVector3Array()).size() > 0:
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(out.faces)
		out["shape"] = shape
	if solid and out.get("kerbs", PackedVector3Array()).size() > 0:
		for q: Array in [["kerbs", "kerb"], ["stops", "stop"]]:
			var c := ConcavePolygonShape3D.new()
			c.backface_collision = true
			c.set_faces(out[q[0]])
			out[q[1]] = c
	lock.lock()
	done.append(out)
	lock.unlock()


## Trees of a tile as MultiMesh buffers. Close tiles are cut into 64 m cells so near and middle meshes can take turns.
func _trees(k: Vector2i, s: Vector2i, level: int) -> Array:
	var d: PackedByteArray = data.trees
	var parts := {}                                   # cell * 8 + kind -> buffer
	for at in range(s.x, s.y, 4):
		var x := float(d[at]) + 0.5
		var z := float(d[at + 1]) + 0.5
		var tall := maxf(d[at + 2] * 0.2, 1.6)
		var kind := d[at + 3]
		var i := at / 4
		var r := Tile.rnd(i * 7 + 1)
		var v := Tile.rnd(i * 19 + 5)
		if kind == 0:                                    # which broadleaf shape: tall ones are mostly sal
			kind = (0 if v < 0.8 else 5) if tall > 13.0 else (5 if v < 0.5 else 6)
		elif kind == 1 and v < 0.45:
			kind = 7
		x += Tile.rnd(i * 11) * 0.8 - 0.4
		var cell := (int(z) >> 6) * 4 + (int(x) >> 6) if level == 0 else 0
		var key := cell * 8 + kind
		if not parts.has(key):
			parts[key] = PackedFloat32Array()
		var wide := tall * lerpf(0.85, 1.25, r)
		var c := cos(r * TAU) * wide
		var sn := sin(r * TAU) * wide
		var y := Geo.height(k.x * T + x, k.y * T + z)
		var t := Tile.rnd(i * 13)
		parts[key].append_array([c, 0.0, sn, x, 0.0, tall, 0.0, y, -sn, 0.0, c, z, 0.52 + 0.32 * t, 0.56 + 0.22 * Tile.rnd(i * 17), 0.70 + 0.40 * t, 1.0])
	var out := []
	for key in parts:
		out.append([key % 8, key / 8, parts[key]])
	return out


func _plant(n: Node3D, parts: Array, level: int) -> void:
	for p in parts:
		var kind: int = p[0]
		var b: PackedFloat32Array = p[-1]
		if Shade.on and p.size() == 3:                    # builder.gd has them ready
			b = Shade.white(b)
		for lod in ([0, 1] if level == 0 else [level]):
			var i := MultiMeshInstance3D.new()
			i.multimesh = Shade.many(Flora.meshes[kind][lod], b)
			i.material_override = Flora.mats[lod]
			if lod == 2:
				i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if level == 0:
				if lod == 0:
					i.visibility_range_end = 150.0
				else:
					i.visibility_range_begin = 150.0
			n.add_child(i)
			if Shade.on and lod == 1:
				Shade.cast(i, Flora.meshes[kind][2], b)


func _take() -> void:
	lock.lock()
	var got := done.slice(0, 3 if ready_near else 40)
	done = done.slice(got.size())
	lock.unlock()
	for o in got:
		_place(o)


## a finished tile
func _place(o: Dictionary) -> void:
	var k: Vector2i = o.k
	busy.erase(k)
	var n := Node3D.new()
	n.name = "T_%d_%d" % [k.x, k.y]
	n.position = Vector3(k.x * T, 0, k.y * T)
	var wall := _mesh(n, o.get("walls"), wall_mat, o.level < 2)
	var roof := _mesh(n, o.get("roofs"), roof_mat, o.level < 2)
	if Shade.on and o.level < 2:
		for m in [wall, roof]:
			if m != null:
				Shade.cast(m)
	var road := _mesh(n, o.get("roads"), road_mat, false)
	if road:
		road.layers = 2
	if o.get("tanks", []).size() > 0 and o.level < 2:
		_many(n, tank, o.tanks)
	if o.get("poles", []).size() > 0:
		_many(n, pole, o.poles, roof_mat)
	if o.get("arms", []).size() > 0:
		_many(n, arm, o.arms, lamp_mat)
	if o.get("masts", []).size() > 0:
		_many(n, mast, o.masts, lamp_mat)
	var heads: PackedVector3Array = o.get("heads", PackedVector3Array())
	if heads.size() > 0 and not Shade.on:
		_shine(n, k, heads, o.level < 2)
	_mesh(n, o.get("wires"), wire_mat, false)
	_mesh(n, o.get("signs"), sign_mat, false)
	if o.level < 2:
		Marks.place(n, k, o.level == 0, roof_mat)
	for q in ["hedges", "bushes"]:
		if o.get(q, PackedFloat32Array()).size() > 0:
			o.trees = o.get("trees", []) + [[4, 0, o[q]]]
	_plant(n, o.get("trees", o.get("plants", [])), o.level)
	for q: Array in [["shape", 1], ["kerb", 1 | 32], ["stop", 64]]:         # 64: only for wheels
		if o.has(q[0]):
			var b := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			cs.shape = o[q[0]]
			b.collision_layer = q[1]
			b.add_child(cs)
			n.add_child(b)
	add_child(n)
	for i in heads.size():
		heads[i] += n.position
	if tiles.has(k):
		tiles[k].node.queue_free()
	tiles[k] = {"level": o.level, "node": n, "wall": wall, "heads": heads}


## street lamps after dark: a star where the lamp is, and its light on the ground
func _shine(n: Node3D, k: Vector2i, heads: PackedVector3Array, close: bool) -> void:
	var stars := []
	var light := []
	for h in heads:
		stars.append(Transform3D(Basis(), h))
		if close:
			var x := k.x * T + h.x
			var z := k.y * T + h.z
			var up := Geo.normal(x, z)
			var rt := up.cross(Vector3.FORWARD).normalized()
			light.append(Transform3D(Basis(rt, up, rt.cross(up)), Vector3(h.x, Geo.height(x, z) + 0.24, h.z)))
	for q: Array in [[glow, stars, glow_mat], [pool, light, pool_mat]]:
		if q[1].is_empty():
			continue
		var m := _many(n, q[0], q[1], q[2])
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = night > 0.03
		m.add_to_group("twin_night")


func _mesh(p: Node3D, m, mat: Material, shadow: bool) -> MeshInstance3D:
	if m == null:
		return null
	var i := MeshInstance3D.new()
	i.mesh = m
	i.material_override = mat
	if not shadow:
		i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(i)
	return i


## at = Array of Transform3D, or their numbers one after the other
func _many(p: Node3D, mesh: Mesh, at: Variant, mat: Material = null) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	if at is PackedFloat32Array:
		mm.instance_count = at.size() / 12
		mm.buffer = at
	else:
		mm.instance_count = at.size()
		for i in at.size():
			mm.set_instance_transform(i, at[i])
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = mat
	p.add_child(n)
	return n


## the ground you walk on: a height field of 2 m cells around the player
func _floor() -> void:
	if eye == null:
		return
	var c := Vector2i(roundi(eye.global_position.x / 64.0), roundi(eye.global_position.z / 64.0))
	if c == floor_at:
		return
	floor_at = c
	var n := 129
	var s := 2.0
	var h := PackedFloat32Array()
	h.resize(n * n)
	for j in n:
		for i in n:
			h[j * n + i] = Geo.height(c.x * 64.0 + (i - 64) * s, c.y * 64.0 + (j - 64) * s) / s
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = h
	for x in body.get_children():
		x.queue_free()
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3(c.x * 64.0, 0, c.y * 64.0)
	cs.scale = Vector3.ONE * s
	body.add_child(cs)
