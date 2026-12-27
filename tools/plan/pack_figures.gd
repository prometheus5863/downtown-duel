extends SceneTree
## The figures of the crowd for the browser version: assets/plan/figures.res -> data/web/figures.res (made again by tools/build_site.py).
## Godot's Compatibility renderer reads only the first of four bytes in CUSTOM0 and CUSTOM1, so bones and weights are stored as numbers here.
##   godot --headless --path . -s tools/plan/pack_figures.gd

func _init() -> void:
	var f: Resource = load("res://assets/plan/figures.res")
	var out := Resource.new()
	out.set_meta("bones", f.get_meta("bones"))
	out.set_meta("clips", f.get_meta("clips"))
	var all := []
	var points := 0
	for levels: Array in f.get_meta("meshes"):
		var l := []
		for m: ArrayMesh in levels:
			var a := m.surface_get_arrays(0)
			for k in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1]:
				var n := PackedFloat32Array()
				for b: int in a[k]:
					n.append(b / 255.0)
				a[k] = n
			a[Mesh.ARRAY_TANGENT] = null
			points += a[Mesh.ARRAY_VERTEX].size()
			var o := ArrayMesh.new()
			o.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
			l.append(o)
		all.append(l)
	out.set_meta("meshes", all)
	DirAccess.make_dir_recursive_absolute("res://data/web")
	var e := ResourceSaver.save(out, "res://data/web/figures.res", ResourceSaver.FLAG_COMPRESS)
	print("data/web/figures.res: ", points, " points, ", FileAccess.get_file_as_bytes("res://data/web/figures.res").size() / 1024, " KB, ", error_string(e))
	quit(e)
