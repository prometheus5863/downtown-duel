extends MultiMeshInstance3D
## The grass around the camera: one MultiMesh of tufts at jittered grid points; shaders/grass.gdshader wraps
## them around the camera and hides those standing on roads, floors or water.

var _count := -1


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED


func rebuild(count: int, field: float) -> void:
	visible = count > 0
	if count == _count or count == 0:
		return
	_count = count
	var mat: ShaderMaterial = material_override
	mat.set_shader_parameter("field", field)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _tuft(rng)
	mm.instance_count = count
	var side := ceili(sqrt(count))
	var buf := PackedFloat32Array()
	buf.resize(count * 12)
	for i in count:
		var a := rng.randf() * TAU
		var s := rng.randf_range(0.7, 1.35)
		var c := cos(a) * s
		var n := sin(a) * s
		var x := ((i % side) + rng.randf()) / side * field
		var z := ((i / side) + rng.randf()) / side * field
		var o := i * 12
		buf[o] = c;      buf[o + 2] = n;      buf[o + 3] = x
		buf[o + 5] = s
		buf[o + 8] = -n; buf[o + 10] = c;     buf[o + 11] = z
	mm.buffer = buf
	mm.custom_aabb = AABB(Vector3(-400, -1, -400), Vector3(800, 4, 800))
	multimesh = mm


## Seven bent, tapering blades. UV.y = 0 at the root, 1 at the tip.
func _tuft(rng: RandomNumberGenerator) -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var nm := PackedVector3Array()
	for b in 7:
		var a := rng.randf() * TAU
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x) * rng.randf_range(0.014, 0.024)
		var root := Vector3(rng.randf_range(-0.16, 0.16), 0, rng.randf_range(-0.16, 0.16))
		var h := rng.randf_range(0.2, 0.42)
		var mid := root + dir * h * 0.16 + Vector3.UP * h * 0.55
		var top := root + dir * h * 0.5 + Vector3.UP * h
		for tri in [[root - side, root + side, mid + side * 0.8], [root - side, mid + side * 0.8, mid - side * 0.8],
				[mid - side * 0.8, mid + side * 0.8, top]]:
			for p in tri:
				v.append(p)
				uv.append(Vector2(0.5, p.y / h))
				nm.append(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_TEX_UV] = uv
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
