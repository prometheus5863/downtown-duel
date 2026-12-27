extends SceneTree
## Saves the walkable map of places in the town as pictures, for laying out example plans: two pixels per metre, black = no way through.
##   SITES="ramlila:1678:432:160;..." SHOT=<folder> godot --path . -s tools/plan/ground.gd     (needs a window: the graphics card paints it)
const Land := preload("res://scripts/plan/land.gd")
const Plan := preload("res://scripts/plan/plan.gd")


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	await process_frame
	var tw: Node = load("res://scenes/planner.tscn").instantiate()
	tw.set_script(null)
	root.add_child(tw)
	await process_frame
	var land := Land.new(1024)
	root.add_child(land)
	for s: String in OS.get_environment("SITES").split(";", false):
		var a := s.split(":")
		var c := Vector2(float(a[1]), float(a[2]))
		var m := int(float(a[3]) * 2.0)
		await land.town(tw.get_node("World"), c)
		await land.paint(Plan.blank(c))
		var from := Vector2i(((c - land.at) * 2.0).round()) - Vector2i(m, m) / 2
		var out := Image.create(m, m, false, Image.FORMAT_RGB8)
		for y in m:
			for x in m:
				var q := from + Vector2i(x, y)
				if q.x >= 0 and q.y >= 0 and q.x < land.n and q.y < land.n:
					var k := land.codes.get_pixelv(q).r8
					var w := land.built.get_pixelv(q).r
					out.set_pixel(x, y, Color(0.12, 0.12, 0.15) if k == 0 else (Color(1, 1, 1) if k == 32 else Color(0.93 - k / 500.0, 0.90 - k / 900.0, 0.78 - k / 420.0)).lerp(Color(0.12, 0.12, 0.15), w * 0.8))
		out.save_png(OS.get_environment("SHOT") + "/ground_%s.png" % a[0])
		print(a[0], " ", land.at)
	quit()
