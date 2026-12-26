extends SceneTree
## Smoke test for an exported pack (catches files missing from the export):
##   godot --headless --main-pack export/web/index.pck -s <abs path>/tools/check_pack.gd
## Loads the world from the pack, steps it, and checks that the data tables and key assets came along.
## Lives in tools/ (not exported); run it with an absolute path.


func _init() -> void:
	await process_frame
	var fails := []
	for t in ["creatures", "moves", "elements", "treats", "alphas", "materials", "blocks", "tools", "resources", "world", "people", "goods", "assets", "history"]:
		if not FileAccess.file_exists("res://data/%s.json" % t):
			fails.append("data/%s.json missing" % t)
	# every file a script names must be in the pack (exports only follow scenes, not preloads in scripts)
	var lit := RegEx.create_from_string('"(res://[A-Za-z0-9_ ./()-]+\\.[a-z]+)"')
	var src: String = get_script().resource_path.get_base_dir().get_base_dir() + "/scripts"
	var seen := 0
	for dir in [src, src + "/sim"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				for m in lit.search_all(FileAccess.get_file_as_string(dir + "/" + f)):
					seen += 1
					if not ResourceLoader.exists(m.get_string(1)) and not FileAccess.file_exists(m.get_string(1)):
						fails.append("%s (used by %s) missing" % [m.get_string(1), f])
	if seen < 50:
		fails.append("could not read the scripts to check what they need")
	var scene: PackedScene = load("res://scenes/arena.tscn")
	if scene == null:
		fails.append("arena.tscn missing")
	else:
		var arena := scene.instantiate()
		root.add_child(arena)
		for i in 120:
			await physics_frame
		var monsters := get_nodes_in_group("enemy").size()
		if monsters < 50:
			fails.append("only %d creatures" % monsters)
		if get_nodes_in_group("mine").is_empty() or get_first_node_in_group("mine").grid.get_used_cells().size() < 500:
			fails.append("mine missing or empty")
		if get_nodes_in_group("resource_field").size() < 5:
			fails.append("resource fields missing")
		if get_nodes_in_group("interior").size() < 40 or get_nodes_in_group("townsfolk").is_empty():
			fails.append("buildings or residents missing")
		for s in ["ground", "grass", "sky", "water"]:
			if not ResourceLoader.exists("res://shaders/%s.gdshader" % s):
				fails.append(s + " shader missing")
		for d in ["creatures", "assets"]:                    # evolved forms and everything people can own
			var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % d))
			for id in rows:
				var path: String = "" if id == "_doc" else "res://" + String(rows[id].get("model", rows[id].get("path", "")))
				if path != "" and not ResourceLoader.exists(path):
					fails.append(path + " missing")
		# lists set in the scene: the exporter once dropped every packed array declared "= []"
		for f in get_nodes_in_group("resource_field"):
			if f.points.is_empty():
				fails.append("%s has no spots" % f.name)
		for f in get_nodes_in_group("forest"):
			if f.xf.is_empty():
				fails.append("%s has no trees" % f.name)
		for r in ["Land/Gaula", "Land/Sukhi", "Land/Nihal", "Motahaldu/Canal"]:
			var river := arena.get_node_or_null("World/" + r)
			if river == null or river.points.size() < 3 or river.mesh == null:
				fails.append(r + " has no water")
		var yards := get_first_node_in_group("yards")
		if yards == null or yards.ids.size() < 40 or yards.ids.size() != yards.models.size():
			fails.append("the things in people's yards are missing")
		var hud := arena.get_node_or_null("HUD")
		if hud == null or hud.get("atlas") == null or hud.get("menus") == null:
			fails.append("HUD, atlas or menus missing")
		var w := get_first_node_in_group("world_state")
		if w == null or w.sim.s.people.size() < 100:
			fails.append("the living world is empty")
		var p := arena.get_node_or_null("Player")
		if p == null or p.get("_model") == null:
			fails.append("player model missing")
		print("pack: %d creatures, %d resource fields" % [monsters, get_nodes_in_group("resource_field").size()])
	if fails.is_empty():
		print("PACK OK")
	else:
		print("PACK FAIL: ", ", ".join(fails))
	for i in 3:
		await process_frame
	quit(0 if fails.is_empty() else 1)
