extends Node3D
## What you hear: the street, birds by day and crickets by night, wind, water, your engine and those that pass, horns, steps, temple bells,
## doors, coins. All made by tools/make_sounds.py. How loud each is follows the houses around you, the river, the hour and your speed.

const Geo := preload("res://scripts/twin/geo.gd")
const Streets := preload("res://scripts/twin/streets.gd")
const Vehicle := preload("res://scripts/twin/vehicle.gd")
const DIR := "res://assets/sounds/"
const LOOPS := {"town": 0.50, "birds": 0.42, "crickets": 0.34, "wind": 0.40, "river": 0.42}      ## loudest they get
const MOTOR := {"scooter": "two", "bike": "two", "car": "car", "rickshaw": "", "jeep": "diesel", "tractor": "diesel", "tempo": "diesel", "truck": "diesel", "bus": "diesel"}
const HORN := {"scooter": "horn1", "bike": "horn1", "rickshaw": "horn1", "cycle": "", "tractor": "", "truck": "horn3", "bus": "horn3"}      ## the others: horn2

var game: Node3D
var want := {}                                      ## name -> 0..1
var _beds := {}
var _files := {}
var _mine := AudioStreamPlayer.new()
var _pass: Array = []                               ## [player, vehicle of traffic.gd or null]
var _shots: Array = []
var _here := AudioStreamPlayer.new()
var _t := 0.0
var _step := 0.0
var _horn := 6.0
var _bell := 8.0
var _strokes := 0
var _coins := -1
var _rev := 0.8


func _ready() -> void:
	add_to_group("twin_sounds")
	for n: String in LOOPS:
		var a := AudioStreamPlayer.new()
		a.stream = _file(n, true)
		a.volume_db = -80.0
		add_child(a)
		a.play(randf() * a.stream.get_length())
		_beds[n] = a
		want[n] = 0.0
	add_child(_mine)
	add_child(_here)
	for i in 4:
		_pass.append([_far_player(7.0, 85.0), null])
	for i in 5:
		_shots.append(_far_player(9.0, 160.0))
	game.player.progress_changed.connect(func() -> void:
		if _coins >= 0 and game.player.coins != _coins:
			_near("coins", 0.6)
		_coins = game.player.coins)


func _far_player(size: float, reach: float) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.unit_size = size
	a.max_distance = reach
	a.attenuation_filter_cutoff_hz = 6000.0
	add_child(a)
	return a


func _file(n: String, loop := false) -> AudioStreamWAV:
	if not _files.has(n):
		var s: AudioStreamWAV = load(DIR + n + ".wav")
		if loop:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_end = int(s.get_length() * s.mix_rate)
		_files[n] = s
	return _files[n]


## one sound at a place
func play(n: String, at: Vector3, loud := 1.0) -> void:
	for a: AudioStreamPlayer3D in _shots:
		if not a.playing:
			a.stream = _file(n)
			a.global_position = at
			a.volume_db = linear_to_db(loud)
			a.pitch_scale = randf_range(0.95, 1.05)
			a.play()
			return


## one sound at your ear
func _near(n: String, loud: float, pitch := 1.0) -> void:
	_here.stream = _file(n)
	_here.volume_db = linear_to_db(loud)
	_here.pitch_scale = pitch
	_here.play()


func _process(dt: float) -> void:
	if game.player == null or game.ride == null:
		return
	_t -= dt
	if _t <= 0.0:
		_t = 0.4
		_listen()
	for n: String in _beds:
		var now := db_to_linear(_beds[n].volume_db)
		_beds[n].volume_db = linear_to_db(maxf(move_toward(now, want[n] * LOOPS[n], dt * 0.35), 0.0001))
	_engine(dt)
	for q: Array in _pass:
		if q[1] != null and is_instance_valid(q[1].n):
			q[0].global_position = q[1].n.global_position + Vector3.UP * 0.6
			q[0].pitch_scale = lerpf(0.8, 1.7, clampf(absf(q[1].v) / 16.0, 0.0, 1.0))
	_steps(dt)
	_bells(dt)
	_horn -= dt * (0.15 + want.town)
	if _horn <= 0.0:
		_horn = randf_range(3.0, 11.0)
		var near: Array = game.traffic.cars.filter(func(c): return c.n.global_position.distance_to(game.player.global_position) < 110.0 and HORN.get(c.kind, "horn2") != "")
		if not near.is_empty():
			var c: Dictionary = near.pick_random()
			play(HORN.get(c.kind, "horn2"), c.n.global_position + Vector3.UP, 0.5)


func _listen() -> void:
	var p: Vector3 = game.player.global_position
	var at := Vector2(p.x, p.z)
	var h: float = game.light.hour
	var houses := clampf(Streets.buildings_near(game.world, at, 70.0).size() / 34.0, 0.0, 1.0)
	var out: float = 1.0 if game.doors.inside == null else 0.3
	var water := 0.0
	for r: float in [6.0, 16.0, 32.0, 50.0]:
		for i in 8:
			if water == 0.0 and Geo.ground(at.x + cos(i * PI / 4.0) * r, at.y + sin(i * PI / 4.0) * r) == Geo.CLASS.WATER:
				water = 1.0 - r / 62.0
	want.town = houses * lerpf(0.10, 1.0, smoothstep(5.5, 9.0, h) * (1.0 - smoothstep(20.0, 22.5, h))) * out
	want.birds = smoothstep(5.0, 6.2, h) * (1.0 - smoothstep(17.4, 18.6, h)) * lerpf(1.0, 0.35, houses) * out
	want.crickets = (1.0 - smoothstep(5.0, 6.4, h) + smoothstep(18.0, 19.4, h)) * lerpf(1.0, 0.3, houses) * out
	want.wind = (lerpf(0.30, 0.12, houses) + (clampf(absf(game.ride.speed) / 26.0, 0.0, 1.0) * 0.7 if game.player.riding else 0.0)) * out
	want.river = water * out
	# the four closest vehicles with an engine
	var near: Array = game.traffic.cars.filter(func(c): return MOTOR.get(c.kind, "") != "" and c.n.global_position.distance_to(p) < 75.0)
	near.sort_custom(func(a, b): return a.n.global_position.distance_squared_to(p) < b.n.global_position.distance_squared_to(p))
	near = near.slice(0, _pass.size())
	for q: Array in _pass:
		if q[1] != null and not near.any(func(c): return is_same(c, q[1])):
			q[1] = null
			q[0].stop()
	for c: Dictionary in near:
		if _pass.any(func(q): return q[1] != null and is_same(q[1], c)):
			continue
		for q: Array in _pass:
			if q[1] == null:
				q[1] = c
				q[0].stream = _file(MOTOR[c.kind], true)
				q[0].volume_db = linear_to_db(0.55 * out)
				q[0].global_position = c.n.global_position
				q[0].play(randf() * 1.5)
				break


func _engine(dt: float) -> void:
	var m: String = MOTOR.get(game.ride.kind, "") if game.player.riding else ""
	if m == "":
		if _mine.playing:
			_mine.stop()
		return
	if not _mine.playing or _mine.stream != _file(m, true):
		_mine.stream = _file(m, true)
		_mine.play()
	var x: float = clampf(absf(game.ride.speed) / Vehicle.KIND[game.ride.kind][0], 0.0, 1.0)
	var gear := minf(floorf(x * 4.0), 3.0)
	var to := 0.78 + (x * 4.0 - gear) * lerpf(1.0, 0.7, gear / 3.0) + gear * 0.17
	_rev = move_toward(_rev, to, dt * 2.2)
	_mine.pitch_scale = _rev
	_mine.volume_db = linear_to_db(0.26 + 0.16 * Input.get_action_strength("move_forward") + 0.10 * x)


func _steps(dt: float) -> void:
	var p: CharacterBody3D = game.player
	var v := Vector2(p.velocity.x, p.velocity.z).length()
	if p.riding or v < 0.8 or not p.is_on_floor():
		_step = 0.1
		return
	_step -= dt
	if _step <= 0.0:
		_step = clampf(0.56 - v * 0.035, 0.25, 0.52)
		_near("step%d" % (1 + randi() % 3), 0.30, randf_range(0.9, 1.1))


## a temple close by: a stroke now and then, many at the prayers of the morning and evening
func _bells(dt: float) -> void:
	_bell -= dt
	if _bell > 0.0:
		return
	var h: float = game.light.hour
	var prayer := (h > 5.5 and h < 7.5) or (h > 18.0 and h < 20.0)
	_strokes -= 1
	if _strokes <= 0:
		_strokes = randi_range(7, 16) if prayer else randi_range(1, 2)
		_bell = randf_range(12.0, 26.0) if prayer else randf_range(45.0, 120.0)
	else:
		_bell = randf_range(0.8, 1.3)
	if h < 5.0 or h > 21.5:
		return
	var p: Vector3 = game.player.global_position
	for a: Array in Streets.places:
		if a[3] == "place_of_worship" and a[6] == "hindu" and absf(a[0] - p.x) < 150.0 and absf(a[1] - p.z) < 150.0:
			play("bell", Vector3(a[0], Geo.height(a[0], a[1]) + 3.0, a[1]), 0.6)
			return
