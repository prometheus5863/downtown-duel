extends SceneTree
## Photographs a plan on the real town, with its people at a given time. Settings come from the environment:
##   PLAN=res://data/plans/x.json  AT=17.5,18.2 (hours)  VIEWS="name:x,z,up,yaw,pitch;…"  MODE=0|1|2  SHOT=<folder>  SIZE=1600x900
const World := preload("res://scripts/twin/world.gd")
const Light := preload("res://scripts/twin/light.gd")
const Geo := preload("res://scripts/twin/geo.gd")
const Land := preload("res://scripts/plan/land.gd")
const Plan := preload("res://scripts/plan/plan.gd")
const Engine_ := preload("res://scripts/plan/engine.gd")
const Crowd := preload("res://scripts/plan/crowd.gd")
const Run := preload("res://scripts/plan/run.gd")
const Props := preload("res://scripts/plan/props.gd")
var cam := Camera3D.new()


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var size := OS.get_environment("SIZE").split("x")
	if size.size() == 2:
		DisplayServer.window_set_size(Vector2i(int(size[0]), int(size[1])))
	var plan := Plan.read(OS.get_environment("PLAN"))
	if plan.is_empty():
		print("no plan ", OS.get_environment("PLAN"))
		quit()
		return
	var c := Plan.v(plan.at)
	cam.far = 60000.0
	cam.near = 0.2
	cam.fov = 50.0
	root.add_child(cam)
	cam.position = Vector3(c.x, 60, c.y)
	cam.make_current()
	var twin := Node3D.new()
	root.add_child(twin)
	var world := World.new()
	world.name = "World"
	twin.add_child(world)
	var env := Light.new()
	env.name = "Env"
	twin.add_child(env)
	var land := Land.new(int(plan.size) * 2)
	root.add_child(land)
	var crowd := Crowd.new()
	root.add_child(crowd)
	await process_frame
	await land.town(world, c)
	await land.paint(plan)
	RenderingServer.global_shader_parameter_set("plan_marks", land.picture())
	var props := Props.new()
	root.add_child(props)
	props.night = 1.0 if OS.get_environment("HOUR") != "" and absf(float(OS.get_environment("HOUR")) - 12.0) > 6.3 else 0.0
	props.show_plan(plan)
	var e := Engine_.new(int(plan.size) * 2)
	var run := Run.new()
	if not run.begin(plan, land, e):
		print(run.failed)
		quit()
		return
	crowd.limit = float(plan.limit)
	crowd.attach(run.who, land.at, e.m)
	crowd.total.texture_rd_rid = run.memory()
	crowd.mode = int(OS.get_environment("MODE"))
	crowd.heat = int(OS.get_environment("HEAT"))
	crowd.tint = float(OS.get_environment("TINT"))
	crowd.refresh()
	for h: String in OS.get_environment("AT").split(","):
		var until := (float(h) - float(plan.start)) * 3600.0
		env.hour = float(h) if OS.get_environment("HOUR") == "" else float(OS.get_environment("HOUR"))
		var t := Time.get_ticks_msec()
		while e.time() < until and not run.done:
			run.steps(50)
			await process_frame
		for i in 4:
			await process_frame
		print(h, " after ", Time.get_ticks_msec() - t, " ms: ", run.log[-1].slice(0, 6) if run.log.size() > 0 else [], " film ", run.film.size(), " alerts ", run.alerts.size())
		for v: String in OS.get_environment("VIEWS").split(";", false):
			var a := v.get_slice(":", 0)
			var q := v.get_slice(":", 1).split_floats(",")
			cam.position = Vector3(q[0], Geo.height(q[0], q[1]) + q[2], q[1])
			cam.rotation_degrees = Vector3(q[4], q[3], 0)
			for i in 400:
				crowd.show_people(cam, run, until + (0.0 if i == 0 else 0.0), 1.0 / 60.0)
				await process_frame
				if i > 12 and world.ready_near and world.busy.is_empty():
					break
			var t1 := Time.get_ticks_usec()
			for i in 30:
				crowd.show_people(cam, run, until + (0.0 if i == 0 else 0.0), 1.0 / 60.0)
				await process_frame
			print("  ", a, "  drawn ", crowd.drawn(), "  ", snappedf((Time.get_ticks_usec() - t1) / 30000.0, 0.01), " ms a frame")
			root.get_texture().get_image().save_jpg(OS.get_environment("SHOT") + "/%s_%s.jpg" % [a, h.replace(".", "")], 0.92)
	for a: Dictionary in run.alerts:
		print("  tight ", a.at, " from ", snappedf(plan.start + a.from / 3600.0, 0.01), " to ", snappedf(plan.start + a.to / 3600.0, 0.01), " worst ", a.worst)
	var bytes := 0
	for q: PackedByteArray in run.film:
		bytes += q.size()
	print("film ", bytes / 1048576.0, " MB for ", run.film.size(), " pictures")
	crowd.attach(PackedByteArray(), land.at, e.m)
	crowd.total.texture_rd_rid = RID()
	run.free_all()
	e.free_all()
	quit()
