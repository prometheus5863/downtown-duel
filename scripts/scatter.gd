extends Node3D
## Many copies of one model (trees, crops, facade pieces), drawn as one MultiMesh per 80 m square so squares out of
## view or range cost nothing. xf = x, y, z, yaw, scale for each copy. col = trunk box (0 = walk through).

@export var model_scene: PackedScene
@export var xf := PackedFloat32Array()
@export var col := Vector3.ZERO
@export var reach := 190.0                    ## m: not drawn beyond this
@export var tint := Color.WHITE
@export var stretch := Vector3.ONE
@export var shadows := true

const CHUNK := 80.0

var _groves := []                             # [MultiMeshes, collision shapes, centre] per square, when this is a forest


func _ready() -> void:
	if model_scene == null:
		return
	var m: Node3D = model_scene.instantiate()
	add_child(m)
	var parts := []                            # [mesh, transform inside the model]
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = mi.mesh
		if tint != Color.WHITE:
			mesh = mesh.duplicate()
			for s in mesh.get_surface_count():
				var mat := mesh.surface_get_material(s)
				if mat is BaseMaterial3D:
					mat = mat.duplicate()
					mat.albedo_color = mat.albedo_color * tint
					mesh.surface_set_material(s, mat)
		parts.append([mesh, m.global_transform.affine_inverse() * mi.global_transform])
	remove_child(m)
	m.free()
	var far := reach * (0.6 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.0)
	var chunks := {}
	for i in range(0, xf.size(), 5):
		var k := Vector2i(floori(xf[i] / CHUNK), floori(xf[i + 2] / CHUNK))
		if not chunks.has(k):
			chunks[k] = []
		chunks[k].append(i)
	if col != Vector3.ZERO and xf.size() > 5 * 60:
		add_to_group("forest")
	for k in chunks:
		var ids: Array = chunks[k]
		var grove := [[], [], Vector3((k.x + 0.5) * CHUNK, 0, (k.y + 0.5) * CHUNK)]
		_groves.append(grove)
		var at := Vector3((k.x + 0.5) * CHUNK, xf[ids[0] + 1], (k.y + 0.5) * CHUNK)
		for p in parts:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = p[0]
			mm.instance_count = ids.size()
			for n in ids.size():
				mm.set_instance_transform(n, _at(ids[n], -at) * p[1])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.position = at
			mmi.visibility_range_end = far + CHUNK * 0.5
			if not shadows:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
			grove[0].append(mm)
		if col != Vector3.ZERO:
			var body := StaticBody3D.new()
			body.set_meta("thin", col.x < 1.1)      # follow_cam.gd: trunks don't push the camera
			add_child(body)
			for i in ids:
				var shape := BoxShape3D.new()
				shape.size = col * Vector3(xf[i + 4], xf[i + 4], xf[i + 4])
				var cs := CollisionShape3D.new()
				cs.shape = shape
				cs.position = Vector3(xf[i], xf[i + 1] + shape.size.y * 0.5, xf[i + 2])
				body.add_child(cs)
				grove[1].append(cs)


## Shows as many trees as the nearest town has left standing (world_state.gd, once a year).
func thin(world: Node) -> void:
	for g in _groves:
		var left: float = world.sim.s.towns[world.nearest_town(g[2])].forest
		var n := ceili(clampf(0.25 + left * 1.5, 0.12, 1.0) * g[1].size())
		for mm in g[0]:
			mm.visible_instance_count = n
		for i in g[1].size():
			if g[1][i].disabled != (i >= n):
				g[1][i].set_deferred("disabled", i >= n)


func _at(i: int, off: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, xf[i + 3]).scaled_local(stretch * xf[i + 4]), Vector3(xf[i], xf[i + 1], xf[i + 2]) + off)
