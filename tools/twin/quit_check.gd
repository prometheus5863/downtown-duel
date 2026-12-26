extends SceneTree
## Leaves the game in one of the ways a player can, needs a window: MODE=menu|start|loading|moving godot --path . -s tools/twin/quit_check.gd
## The exit code must be 0: anything else means it crashed on the way out. tools/build_windows.py runs all four.
func _init() -> void:
	root.size = Vector2i(640, 360)
	load("res://scripts/graphics.gd").forced_tier = 0
	var G := load("res://scripts/twin/game.gd")
	G.save_path = "user://twin_test_%d.json" % OS.get_process_id()
	await process_frame
	var g: Node = load("res://scenes/twin.tscn").instantiate()
	root.add_child(g)
	var mode := OS.get_environment("MODE")
	match mode:
		"start":
			await create_timer(0.05).timeout
		"loading":
			await create_timer(0.6).timeout
		"moving":
			await create_timer(4.0).timeout
			for i in 60:
				var p: Vector3 = g.player.global_position + Vector3(-30, 0, -20)
				g.player.global_position = Vector3(p.x, g.world.height_at(p.x, p.z) + 1.0, p.z)
				await process_frame
		_:
			await create_timer(4.0).timeout
	print("leaving: ", mode)
	g.options.leave()
	await create_timer(0.2).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(G.save_path))
