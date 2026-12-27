extends SceneTree
## The film on the web page (site/index.html): the Windows program itself, recorded picture by picture. tools/plan/film.py turns the pictures into film.mp4.
##   SHOT=<empty folder> SIZE=1600x900 godot --path . -s tools/plan/film.gd [-- <only these, e.g. 2 4 stadium>]        (needs a window, 3 minutes)

const FPS := 30.0
## plan, seconds on the screen, what to show, hour or seconds after the alarm at the beginning, how many times as fast as in reality, camera: from, to (x, z, distance,
## turned, tilted in degrees; on foot x, z, turned, up), colours on the ground, with the panels
const SCENES := [
	{"plan": "ramlila-evening", "long": 6.0, "at": 17.80, "speed": 60.0, "from": [1720, 560, 1500, 14, 13], "to": [1676, 432, 230, 20, 46], "heat": 0},
	{"plan": "ramlila-evening", "long": 6.0, "at": 18.25, "speed": 90.0, "from": [1668, 432, 180, 20, 50], "to": [1666, 437, 155, 8, 56], "heat": 1, "ui": true},
	{"plan": "ramlila-evening", "long": 5.5, "at": 19.10, "speed": 1.0, "foot": [1653.5, 446, -86, -2], "foot_to": [1657.5, 445.6, -72, 0], "heat": 0},
	{"plan": "ramlila-evening", "long": 7.5, "alarm": 2.0, "speed": 14.0, "from": [1676, 440, 165, 8, 50], "to": [1674, 446, 130, -10, 56], "heat": 1},
	{"plan": "bazaar-diwali", "long": 6.0, "at": 19.05, "speed": 3.0, "from": [1548, 494.8, 42, -110, 20], "to": [1585, 508.2, 36, -108, 17], "heat": 1}]
## single pictures for the page: the same words, and what the file is called
const STILLS := [
	{"plan": "ramlila-evening", "name": "ramlila", "at": 19.10, "from": [1677, 440, 92, 24, 34], "heat": 0},
	{"plan": "ramlila-evening", "name": "cover", "at": 19.10, "from": [1674, 420, 300, 24, 27], "heat": 0},
	{"plan": "bazaar-diwali", "name": "bazaar", "at": 19.12, "from": [1585, 508.2, 36, -108, 17], "heat": 0},
	{"plan": "stadium-final", "name": "stadium", "at": 16.7, "from": [1452, 172, 150, 14, 26], "heat": 0},
	{"plan": "gaula-flood", "name": "gaula", "at": 5.2, "from": [2275, 0, 120, 32, 20], "heat": 0}]

var app: Node3D
var n := 0
var _left := 0
var _open := ""


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var size := OS.get_environment("SIZE").split("x")
	await process_frame
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(Vector2i(int(size[0]), int(size[1])) if size.size() == 2 else Vector2i(1920, 1080))
	var App := load("res://scripts/plan/app.gd")
	App.tool = true
	app = load("res://scenes/planner.tscn").instantiate()
	root.add_child(app)
	var only := OS.get_cmdline_user_args()
	for plan: String in ["ramlila-evening", "bazaar-diwali", "stadium-final", "gaula-flood"]:
		for k in SCENES.size():
			if SCENES[k].plan == plan and (only.is_empty() or only.has(str(k))):
				await _worked_out(plan)
				await _scene(k, SCENES[k])
		for s: Dictionary in STILLS:
			if s.plan == plan and (only.is_empty() or only.has(s.name)):
				await _worked_out(plan)
				await _still(s)
	while _left > 0:
		await process_frame
	print("%d pictures" % n)
	app._forget()
	app.free()
	await process_frame
	quit()


func _calm() -> void:
	for i in 900:
		await process_frame
		if i > 12 and app.world.ready_near and app.world.busy.is_empty() and not app._painting:
			break
	for i in 8:
		await process_frame


func _worked_out(plan: String) -> void:
	if plan == _open:
		return
	_open = plan
	app._forget()
	app.open(app.Plan.read("res://data/plans/%s.json" % plan))
	await _calm()
	app.hurry = 4.0
	app.start()
	while app._busy or app.run == null or not app.run.done:
		await process_frame
	print("%s is worked out, %d people" % [plan, app.run.count])


func _panels(yes: bool) -> void:
	app.photo = not yes
	for q: Node in [app.ui, app.sketch, app.names]:
		q.visible = yes
	app.ui._toast.visible = false
	app.ui._hint_box.visible = false


func _still(s: Dictionary) -> void:
	app.playing = false
	app._show(app.run)
	app.set_heat(s.heat)
	_panels(false)
	_camera(s, 0.0)
	app.seek((float(s.at) - float(app.plan.start)) * 3600.0)
	await _calm()
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(OS.get_environment("SHOT").path_join(s.name + ".jpg"), 0.95)
	print("picture ", s.name)


func _scene(k: int, s: Dictionary) -> void:
	if s.has("alarm") and app.drill == null:
		app.seek((20.0 - float(app.plan.start)) * 3600.0)
		app.evacuate()
		while app.drill == null or not app.drill.done:
			await process_frame
	app.playing = false
	if s.has("alarm"):
		app._show(app.drill)
	else:
		app._show(app.run)
	app.set_heat(s.heat)
	_panels(s.get("ui", false))
	var t0: float = app.drill.t0 + float(s.alarm) if s.has("alarm") else (float(s.at) - float(app.plan.start)) * 3600.0
	var pictures := int(float(s.long) * FPS)
	_camera(s, 0.0)
	app.seek(t0)
	await _calm()
	app.playing = true                                        # legs move while it plays; the time is set by hand below
	app.rate = 0.0
	var from := n
	for i in range(-6, pictures):                            # some before the first, until light and shadow have settled
		_camera(s, clampf(float(i) / (pictures - 1), 0.0, 1.0))
		app.seek(t0 + maxf(i, 0) / FPS * float(s.speed))
		await RenderingServer.frame_post_draw
		if i >= 0:
			_keep(root.get_texture().get_image(), n)
			n += 1
		while _left > 40:
			await process_frame
	app.playing = false
	app.rate = 10.0
	print("scene %d: pictures %d to %d, %s" % [k, from, n - 1, app.Look.clock(float(app.plan.start) + app.time / 3600.0)])


func _keep(img: Image, i: int) -> void:
	_left += 1
	var path := OS.get_environment("SHOT").path_join("%04d.jpg" % i)
	WorkerThreadPool.add_task(func() -> void:
		img.save_jpg(path, 0.97)
		_done.call_deferred())


func _done() -> void:
	_left -= 1


func _camera(s: Dictionary, k: float) -> void:
	var e := k * k * (3.0 - 2.0 * k) if s.has("to") and s.from[2] > s.to[2] * 1.5 else k      # a long way starts and ends gently
	var mix := func(a: Array, b: Array) -> Array:
		var out := []
		for i in a.size():
			out.append(lerpf(a[i], b[i], e))
		return out
	if s.has("foot"):
		var p: Array = mix.call(s.foot, s.foot_to)
		app.view.stand(Vector2(p[0], p[1]), deg_to_rad(p[2]))
		app.view._look.y = deg_to_rad(p[3])
		return
	var to: Array = s.get("to", s.get("from", []))
	var p: Array = mix.call(s.from, to)
	if s.from[2] > to[2] * 1.5:                             # coming down: every second the same part of the height
		p[2] = s.from[2] * pow(float(to[2]) / s.from[2], e)
	app.view.walking = false
	app.view.yaw = deg_to_rad(p[3])
	app.view.pitch = deg_to_rad(p[4])
	app.view.go(Vector2(p[0], p[1]), p[2], true)
