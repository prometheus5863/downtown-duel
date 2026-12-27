extends SceneTree
## Smoke test for an exported pack (catches files missing from the export):
##   godot --headless --main-pack export/web/index.pck -s <abs path>/tools/check_pack.gd
## Loads the world from the pack, steps it, and checks that the data tables and key assets came along.
## A pack with scenes/twin.tscn (the real-size map, export/haldwani-windows/Haldwani.pck) is checked as that, one with scenes/planner.tscn as the
## crowd planner. The planner's crowd needs a graphics card, so tools/build_windows.py also lets the finished program check itself.
## Lives in tools/ (not exported); run it with an absolute path.


func _init() -> void:
	await process_frame
	var fails := []
	if ResourceLoader.exists("res://scenes/planner.tscn"):
		await _planner(fails)
		await _end(fails)
		return
	for t in ["creatures", "moves", "elements", "treats", "alphas", "materials", "blocks", "tools", "resources", "world", "people", "goods", "assets", "history"]:
		if not FileAccess.file_exists("res://data/%s.json" % t):
			fails.append("data/%s.json missing" % t)
	# every file a script names must be in the pack (exports only follow scenes, not preloads in scripts)
	var lit := RegEx.create_from_string('"(res://[A-Za-z0-9_ ./()\\[\\]-]+\\.[a-z]+)"')
	if ResourceLoader.exists("res://scenes/twin.tscn"):
		await _twin(fails)
		await _end(fails)
		return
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
	await _end(fails)


func _end(fails: Array) -> void:
	if fails.is_empty():
		print("PACK OK")
	else:
		print("PACK FAIL: ", ", ".join(fails))
	for i in 3:
		await process_frame
	quit(0 if fails.is_empty() else 1)


## the crowd planner: every file its scripts name, all calculation steps, the examples, the page of the report, a town that builds itself
func _planner(fails: Array) -> void:
	var top: String = get_script().resource_path.get_base_dir().get_base_dir() + "/"
	var seen := _follow(fails, top, ["res://scripts/plan/app.gd", "res://scripts/twin/world.gd", "res://scripts/twin/light.gd"])      # not show.gd: the browser version
	if seen < 25:
		fails.append("could not read the scripts to check what they need")
	var many := {}
	for q: Array in [["shaders/plan", ".txt"], ["shaders/plan", ".gdshaderinc"], ["shaders/twin", ".gdshaderinc"], ["data/plans", ".json"], ["data/report", ".html"], ["data/twin", ".bin"]]:
		for f in DirAccess.get_files_at(top + q[0]):
			if f.ends_with(q[1]):
				many[q[0]] = int(many.get(q[0], 0)) + 1
				if FileAccess.get_file_as_bytes("res://%s/%s" % [q[0], f]).is_empty():
					fails.append("%s/%s missing or empty" % [q[0], f])
	var Plan := load("res://scripts/plan/plan.gd")
	for f in DirAccess.get_files_at("res://data/plans"):
		var p: Dictionary = Plan.read("res://data/plans/" + f)
		if p.is_empty() or p.items.size() < 5 or int(p.people.count) < 100:
			fails.append("example %s can't be read" % f)
	if load("res://scenes/planner.tscn") == null or load("res://assets/plan/figures.res") == null:
		fails.append("the planner's scene or the figures of the people are missing")
	var w: Node3D = load("res://scripts/twin/world.gd").new()
	w.focus = Vector2(1678, 432)
	root.add_child(Camera3D.new())
	root.add_child(w)
	var t0 := Time.get_ticks_msec()
	while not w.ready_near and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	if not w.ready_near or w.tiles.size() < 8 or w.data.buildings.size() < 4000000:
		fails.append("the town did not build itself")
	print("pack: %d scripts, %d calculation steps, %d examples, %d tiles of the town" % [seen, many.get("shaders/plan", 0), many.get("data/plans", 0), w.tiles.size()])
	w.queue_free()


## every script used from here on; what they name must be there. How many there are
func _follow(fails: Array, top: String, todo: Array) -> int:
	var lit := RegEx.create_from_string('"(res://[A-Za-z0-9_ ./()\\[\\]-]+\\.[a-z0-9]+)"')
	var seen := {}
	while not todo.is_empty():
		var s: String = todo.pop_back()
		if seen.has(s):
			continue
		seen[s] = true
		for m in lit.search_all(FileAccess.get_file_as_string(s.replace("res://", top))):
			var f := m.get_string(1)
			if f.begins_with("res://data/web/"):          # only the browser version has its map and its figures there
				continue
			if not ResourceLoader.exists(f) and not FileAccess.file_exists(f):
				fails.append("%s (used by %s) missing" % [f, s.get_file()])
			elif f.ends_with(".gd"):
				todo.append(f)
	return seen.size()


## the real-size Haldwani: every file its scripts name, the map data, a town that builds itself, people, a house from inside
func _twin(fails: Array) -> void:
	var top: String = get_script().resource_path.get_base_dir().get_base_dir() + "/"
	var seen := _follow(fails, top, Array(DirAccess.get_files_at(top + "scripts/twin")).filter(func(f): return f.ends_with(".gd")).map(func(f): return "res://scripts/twin/" + f))
	if seen < 40:
		fails.append("could not read the scripts to check what they need")
	var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/creatures.json"))
	for id in rows:
		if id != "_doc" and not ResourceLoader.exists("res://" + String(rows[id].model)):
			fails.append(rows[id].model + " missing")
	load("res://scripts/graphics.gd").forced_tier = 0
	load("res://scripts/twin/game.gd").save_path = "user://pack_test.json"
	var g: Node = load("res://scenes/twin.tscn").instantiate()
	root.add_child(g)
	await process_frame
	var t0 := Time.get_ticks_msec()
	while g._busy and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	for i in 120:
		await process_frame
	var me := Vector2(g.player.global_position.x, g.player.global_position.z)      # every tile within the range of full detail
	var missing := 0
	for z in range(-2, 3):
		for x in range(-2, 3):
			var k := Vector2i(floori(me.x / 256.0) + x, floori(me.y / 256.0) + z)
			var a := Vector2(k) * 256.0
			if me.distance_to(me.clamp(a, a + Vector2(256, 256))) < g.world.reach[0] - 15.0:
				missing += int(not (g.world.tiles.has(k) and g.world.tiles[k].level == 0))
	if missing > 0:
		fails.append("the town did not build itself")
	if g.world.data.buildings.size() < 4000000 or g.sims.sim.s.people.size() < 100 or g.player._model == null:
		fails.append("buildings, people or the hero missing")
	if g.traffic.walkers.is_empty() and g.traffic.cars.is_empty():
		fails.append("the streets are empty")
	var b: Dictionary = {}
	for e in load("res://scripts/twin/streets.gd").buildings_near(g.world, Vector2(1395, 430), 80.0):
		if not g.doors.ways(e[1]).is_empty():
			b = e[1]
			break
	if b.is_empty():
		fails.append("no door to go in at")
	else:
		var room: Node3D = load("res://scripts/twin/inside.gd").new()
		load("res://scripts/twin/streets.gd").base_of(b)
		if not room.build(b, g.doors.ways(b)[0].side) or room.rooms.is_empty():
			fails.append("a house has no rooms")
		room.free()
	print("pack: %d scripts, %d tiles, %d people in the street, %d in the living world" % [seen, g.world.tiles.size(), g.traffic.walkers.size(), g.sims.sim.s.people.size()])
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://pack_test.json"))
	g.queue_free()
	await create_timer(0.3).timeout
