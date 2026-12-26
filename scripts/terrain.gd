extends Node3D
## The hills: heights from data/height.json (written by tools/gen_world.py from the real relief around Haldwani).
## Only the parts above the plain are built, in chunks, with a matching collider. height_at() uses the same
## triangles, so anything placed with it stands exactly on the ground.

@export var material: Material

const BLOCK := 25                             # cells per chunk side

var n := 0
var cell := 4.0
var half := 600.0
var _h: PackedFloat32Array = []


func _enter_tree() -> void:
	add_to_group("terrain")


func _ready() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/height.json"))
	n = int(d.n)
	cell = float(d.cell)
	half = n * cell * 0.5
	var raw := Marshalls.base64_to_raw(d.cm).decompress(n * n * 2, FileAccess.COMPRESSION_DEFLATE)
	_h.resize(n * n)
	for i in n * n:
		_h[i] = raw.decode_u16(i * 2) * 0.01
	for bz in range(0, n - 1, BLOCK):
		for bx in range(0, n - 1, BLOCK):
			_chunk(bx, bz)


func height_at(x: float, z: float) -> float:
	var u := clampf((x + half) / cell - 0.5, 0.0, n - 1.001)
	var v := clampf((z + half) / cell - 0.5, 0.0, n - 1.001)
	var j := int(u)
	var i := int(v)
	var fx := u - j
	var fz := v - i
	var a := _h[i * n + j]
	var b := _h[i * n + j + 1]
	var c := _h[(i + 1) * n + j]
	var d := _h[(i + 1) * n + j + 1]
	return a + (b - a) * fx + (c - a) * fz if fx + fz <= 1.0 else d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)


func _p(i: int, j: int) -> Vector3:
	return Vector3((j + 0.5) * cell - half, _h[i * n + j], (i + 0.5) * cell - half)


func _n(i: int, j: int) -> Vector3:
	var l := _h[i * n + maxi(j - 1, 0)]
	var r := _h[i * n + mini(j + 1, n - 1)]
	var u := _h[maxi(i - 1, 0) * n + j]
	var d := _h[mini(i + 1, n - 1) * n + j]
	return Vector3(l - r, 2.0 * cell, u - d).normalized()


func _chunk(bx: int, bz: int) -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	for i in range(bz, mini(bz + BLOCK, n - 1)):
		for j in range(bx, mini(bx + BLOCK, n - 1)):
			var k := i * n + j
			if _h[k] + _h[k + 1] + _h[k + n] + _h[k + n + 1] <= 0.0:
				continue
			for q in [[i, j], [i, j + 1], [i + 1, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]]:
				verts.append(_p(q[0], q[1]))
				norms.append(_n(q[0], q[1]))
	if verts.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, material)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(verts)
	shape.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.shape = shape
	var body := StaticBody3D.new()
	body.add_child(cs)
	add_child(body)
