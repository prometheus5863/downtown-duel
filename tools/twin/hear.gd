extends SceneTree
## Records what the player hears in a few places: SHOTDIR=<dir> godot --headless --path . -s tools/twin/hear.gd  (then look at the .wav files)
const Geo := preload("res://scripts/twin/geo.gd")
var g: Node


func _init() -> void:
	load("res://scripts/graphics.gd").forced_tier = 0
	load("res://scripts/twin/game.gd").save_path = "user://twin_test_%d.json" % OS.get_process_id()
	g = load("res://scenes/twin.tscn").instantiate()
	root.add_child(g)
	await process_frame
	while g._busy:
		await process_frame
	var tape := AudioEffectRecord.new()
	tape.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(0, tape)
	for j: Array in [["bazaar_day", 1395, 430, 11.0, ""], ["bazaar_night", 1395, 430, 23.0, ""], ["field_morning", -250, 8700, 7.0, ""], ["field_night", -250, 8700, 21.5, ""], ["river", 2440, 120, 12.0, ""], ["walk", 1395, 430, 11.0, "walk"], ["motorcycle", 560, 10480, 11.0, "bike"]]:
		g.light.hour = j[3]
		g.travel(Vector2(j[1], j[2]), true, 0.0)
		await process_frame
		while g._busy:
			await process_frame
		if j[4] == "bike":
			g.change_ride("bike")
			g.get_on()
		if j[4] != "":
			Input.action_press("move_forward")
			Input.action_press("sprint")
		await create_timer(5.0).timeout
		tape.set_recording_active(true)
		await create_timer(6.0).timeout
		tape.set_recording_active(false)
		tape.get_recording().save_to_wav("%s/%s.wav" % [OS.get_environment("SHOTDIR"), j[0]])
		print(j[0], " ", get_first_node_in_group("twin_sounds").want)
		Input.action_release("move_forward")
		Input.action_release("sprint")
		if j[4] == "bike":
			g.ride.speed = 0.0
			g.get_off()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(load("res://scripts/twin/game.gd").save_path))
	quit()
