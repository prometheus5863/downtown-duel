extends SceneTree
## The animals side by side, for a close look: standing, walking, grazing, lying. SHOTDIR=<dir> godot --path . -s tools/twin/animal_shots.gd
func _init() -> void:
	root.size = Vector2i(1280, 720)
	var A = load("res://scripts/twin/animal.gd")
	var w := Node3D.new(); root.add_child(w)
	var e := WorldEnvironment.new(); e.environment = Environment.new(); e.environment.background_mode = Environment.BG_COLOR; e.environment.background_color = Color(0.55, 0.62, 0.70); e.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.environment.ambient_light_color = Color(0.7, 0.75, 0.85); e.environment.ambient_light_energy = 0.55; e.environment.tonemap_mode = Environment.TONE_MAPPER_ACES; w.add_child(e)
	var s := DirectionalLight3D.new(); s.rotation = Vector3(-0.8, 0.7, 0); s.light_energy = 1.7; s.shadow_enabled = true; w.add_child(s)
	var g := MeshInstance3D.new(); g.mesh = PlaneMesh.new(); g.mesh.size = Vector2(60, 60); g.material_override = StandardMaterial3D.new(); g.material_override.albedo_color = Color(0.42, 0.37, 0.27); w.add_child(g)
	var c := Camera3D.new(); c.fov = 40; w.add_child(c)
	var all := []
	for i in 4:
		for j in 4:
			var m: MeshInstance3D = A.make(A.KINDS[i], j * 5 + i + 1)
			w.add_child(m); m.scale = Vector3.ONE; m.position = Vector3(-4.6 + i * 3.0 + (0.4 if i > 1 else 0.0) , 0, -4.0 + j * 2.6); m.rotation.y = [1.2, 1.2, 1.2, 1.9][j]; all.append([m, j])
	await process_frame
	for v in [["all", Vector3(4.5, 4.6, 8.0), Vector3(-0.2, 0.2, -0.4)], ["cow", Vector3(-3.4, 1.5, -0.4), Vector3(-4.4, 0.75, -4.0)], ["buffalo", Vector3(-0.2, 1.5, -0.4), Vector3(-1.5, 0.75, -4.0)], ["cow2", Vector3(-7.4, 1.4, 2.6), Vector3(-4.6, 0.7, 0.4)], ["goat", Vector3(3.2, 0.9, -2.2), Vector3(1.8, 0.45, -3.9)], ["dog", Vector3(5.8, 0.8, 0.4), Vector3(4.8, 0.3, -1.3)]]:
		c.look_at_from_position(v[1], v[2])
		for f in 12:
			for q in all:
				A.pose(q[0], 1.1, 0.42 if q[1] == 1 else 0.0, 1.0 if q[1] == 2 else 0.0, 1.0 if q[1] == 3 else 0.0)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("SHOTDIR"), v[0]])
	for k in A.KINDS: print(k, " ", A.meshes[k].get_faces().size() / 3, " triangles")
	quit()
