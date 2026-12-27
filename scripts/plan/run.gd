extends RefCounted
## One run of a plan: the crowd engine works it out from the first arrival until everybody is home, as fast as the computer allows,
## and everything is written down on the way: a film of where everybody was, counts every ten seconds, tight spots, people's times.
## Call begin(), then work() every frame until it's done. evacuation() starts a second, short run from any ten-minute mark.

const Plan := preload("res://scripts/plan/plan.gd")
const Engine_ := preload("res://scripts/plan/engine.gd")
const LOOK := 100                              ## steps between two lines of the log (10 s)
const MARK := 6000                             ## steps between two marks to restart from (10 min)
const LAG := 5                                 ## lines of the log a run goes on after its end, see steps()
const TIGHT := 12.0                            ## metres: tight spots closer than this are one

signal changed

var plan := {}
var engine: RefCounted
var corner := Vector2.ZERO
var who: PackedByteArray                       ## 16 bytes a person for crowd.gd
var count := 0
var every := 20                                ## steps between two pictures of the film
var film: Array = []                           ## compressed pictures, 8 bytes a person (shaders/plan/pack.txt)
var log: Array = []                            ## PackedInt32Array of the engine's counters, every ten seconds
var inside := PackedInt32Array()               ## people on the event ground, every ten seconds
var queue := PackedInt32Array()                ## people waiting at the ways in
var dense := PackedFloat32Array()              ## people per square metre at the fullest spot
var alerts: Array = []                         ## {kind, at, from, to, worst}: times in seconds after the start
var marks: Array = []                          ## [{step, agents, lanes, counts}]
var people: PackedByteArray                    ## everybody at the end, with their times
var totals: PackedFloat32Array                 ## the engine's memory per square metre at the end
var done := false
var failed := ""
var shut: Array = []                            ## places nobody can get to
var reach := {}                                 ## gates of the event area that can't be used, see land.gd
var alarm_at := -1.0                           ## evacuation runs: when the alarm went, seconds after the start of the plan
var t0 := 0.0                                  ## evacuation runs begin here
var after := 0.0                               ## seconds a run goes on although nobody moves
var spent := 0.0                               ## real seconds
var light := false                             ## no film: only the numbers are wanted
var stat: RID
var _pack := {}
var _waiting := 0
var _steps := 0.0
var _until := 0.0
var _looks := 0                                ## lines of the log that were asked for
var _judged := 0                               ## the last one after which it was checked whether the run is over
var _ending := false                           ## it is over, only the last lines and pictures are still on their way
var _serial := 0


## Everything the engine needs. land must have painted this plan already.
func begin(plan_: Dictionary, land: Node, engine_: RefCounted) -> bool:
	plan = plan_.duplicate(true)
	engine = engine_
	corner = land.at
	Plan.furnish(engine, plan, land)
	if engine.goals.is_empty():
		failed = "Draw at least one place people want to go to."
	elif Plan.homes(plan).is_empty():
		failed = "Set at least one arrival point."
	if failed != "":
		done = true
		return false
	engine.land(land.codes, land.solid, land.marks)
	engine.room = Rect2()
	engine.setup()
	engine.reset()
	if engine.ways() == 0:
		failed = "No way could be found through this plan."
		done = true
		return false
	_reachable()
	reach = land.reach.duplicate()
	engine.setup()
	var b: PackedByteArray = Plan.people(plan, land, engine)
	count = b.size() / Engine_.AGENT
	if count == 0:
		failed = "Nobody comes: set how many people you expect."
		done = true
		return false
	engine.people(b)
	var r := Rect2()                                     # how much of the map is needed, and when which ways are
	for i: Dictionary in plan.items.filter(func(q): return q.type in ["area", "place", "home", "gate"]):
		for p in i.p:
			var v := Rect2(Plan.v(p) - corner, Vector2.ZERO).grow(float(i.get("r", 0.0)))
			r = v if r.size == Vector2.ZERO and r.position == Vector2.ZERO else r.merge(v)
	engine.room = r
	var first := 1e9
	var last := 0.0
	for i in count:
		var t := b.decode_float(i * Engine_.AGENT + 76)
		first = minf(first, t)
		last = maxf(last, t)
	engine.need = []
	for k in engine.goals.size():
		engine.need.append([0.0, last])
	var hs := Plan.homes(plan).size()
	for k in engine.homes.size():                        # the ways to the assembly points are for evacuations
		engine.need.append([1e9, 1e9] if k >= hs else [0.0 if first > 1e8 else first - 60.0, 1e9])
	engine.setup()
	engine.reset()
	if engine.ways() == 0:
		failed = "No way could be found through this plan."
		done = true
		return false
	who.resize(count * 16)
	for i in count:
		var o := i * Engine_.AGENT
		who.encode_u32(i * 16, b.decode_u32(o + 60))
		who.encode_u32(i * 16 + 4, b.decode_u32(o + 92))
		who.encode_u32(i * 16 + 8, b.decode_u32(o + 32))
		who.encode_u32(i * 16 + 12, b.decode_u32(o + 112))
	every = 20 if count <= 12000 else (30 if count <= 30000 else 50)
	_until = (float(plan.people.end if plan.people.leave == "end" else plan.people.to + plan.people.stay[1] / 60.0) - float(plan.start)) * 3600.0 + float(plan.people.within) * 60.0 + 5400.0
	_begin()
	return true


## Nobody stands in a yard without a way out: spots that no way home begins at are dropped. Places nobody can get to are noted.
func _reachable() -> void:
	var n: int = engine.n
	var open := PackedByteArray()
	open.resize(n * n)
	for k in Plan.homes(plan).size():
		var way: PackedFloat32Array = engine.read_way(engine.goals.size() + k)
		for g: Dictionary in engine.goals:
			for p: Vector2 in g.spots:
				var c := int(p.y * 2.0) * n + int(p.x * 2.0)
				if c >= 0 and c < n * n and way[c] < 1e8:
					open[c] = 1
	shut = []
	var names := Plan.places(plan)
	for k in engine.goals.size():
		var g: Dictionary = engine.goals[k]
		var had: int = g.spots.size()
		var l := PackedVector2Array()
		for p: Vector2 in g.spots:
			if open[int(p.y * 2.0) * n + int(p.x * 2.0)] == 1:
				l.append(p)
		if l.size() < maxi(had / 20, 1):
			shut.append(names[k])
		else:
			g.spots = l


func _begin() -> void:
	_steps = 0.0
	_make_pack()
	_picture()


func _make_pack() -> void:
	var rd: RenderingDevice = engine.rd
	_drop_pack()
	_pack.track = rd.storage_buffer_create(count * 8)
	engine.add_pass("pack", [[34, _pack.track]])


func _drop_pack() -> void:
	if _pack.has("track"):
		engine.drop_pass("pack")
		engine.rd.free_rid(_pack.track)
		_pack.clear()


## Works for about ms milliseconds of graphics time; call it once per frame with the time the last frame took.
func work(frame_ms: float, goal_ms := 24.0) -> void:
	if done:
		return
	var t := Time.get_ticks_usec()
	if _steps == 0.0:
		_steps = 20.0
	else:
		_steps = clampf(_steps * clampf(goal_ms / maxf(frame_ms, 1.0), 0.6, 1.25), 12.0, 400.0)      # not fewer: another program may be what slows the window down
	if _waiting > 90:                                    # the pictures come back slower than they are taken
		return
	steps(int(_steps))
	spent += frame_ms / 1000.0
	if Time.get_ticks_usec() - t > 200000:
		_steps *= 0.5


## Whether a run is over is read from its log, whose lines come back from the graphics card with a delay. So every line is judged LAG lines
## later, and if it isn't there by then the run waits for it: the end depends on the crowd alone, not on how fast this computer is.
func steps(n: int) -> void:
	for i in n:
		if _ending:
			done = done or _waiting == 0
			return
		if _judged < _looks:
			if log.size() < _looks - LAG:
				return
			_judged = _looks
			if _over(_looks - LAG):
				_finish()
				return
		engine.run(1)
		if engine.step % every == 0:
			_picture()
		if engine.step % LOOK == 0:
			_look()
			_looks += 1
		if engine.step % MARK == 0 and alarm_at < 0.0:
			_mark()


func time() -> float:
	return t0 + (film.size() - 1) * every * 0.1 if film.size() > 0 else t0


## how far the run is, 0..1 (a guess until it is done)
func progress() -> float:
	return 1.0 if done else clampf(engine.time() / maxf(_until - 5400.0 + 900.0, 60.0), 0.0, 0.99)


func _picture() -> void:
	if light:
		return
	engine._run("pack", (count + 63) / 64, 1)
	_waiting += 1
	var run := _serial
	engine.rd.buffer_get_data_async(_pack.track, func(d: PackedByteArray) -> void:
		_waiting -= 1
		if run == _serial:
			film.append(d.compress(FileAccess.COMPRESSION_ZSTD)))


func picture(k: int) -> PackedByteArray:
	return film[k].decompress(count * 8, FileAccess.COMPRESSION_ZSTD) if k >= 0 and k < film.size() else PackedByteArray()


func _look() -> void:
	var rd: RenderingDevice = engine.rd
	var at: float = engine.time()
	var run := _serial
	_waiting += 1
	rd.buffer_get_data_async(engine._rid.counts, func(d: PackedByteArray) -> void:
		_waiting -= 1
		if run == _serial:
			_note(d.to_int32_array())
			changed.emit())
	_waiting += 1
	rd.buffer_get_data_async(engine._rid.blocks, func(d: PackedByteArray) -> void:
		_waiting -= 1
		if run == _serial:
			_tight(d.to_int32_array(), at))
	rd.buffer_clear(engine._rid.blocks, 0, (engine.m / 8) * (engine.m / 8) * 4)


func _note(l: PackedInt32Array) -> void:
	log.append(l.slice(0, Engine_.C_LANES))
	var a := 0
	var top := 0
	for k in 32:
		a += l[Engine_.C_AREAS + k * 2] if k > 0 else 0
		top = maxi(top, l[Engine_.C_AREAS + k * 2 + 1])
	var q := 0
	for k in engine.gates.size():
		q += l[Engine_.C_QUEUES + k]
	inside.append(a)
	queue.append(q)
	dense.append(top / 100.0)


## new tight spots, or the same ones again; at = seconds after the start of the plan
func _tight(b: PackedInt32Array, at: float) -> void:
	var limit := int(float(plan.limit) * 1000.0)
	var side: int = engine.m / 8
	if log.size() > 0:                                   # most of the time there are none: ask the counters first
		var top := 0
		var l: PackedInt32Array = log[-1]
		for k in 32:
			top = maxi(top, l[Engine_.C_AREAS + k * 2 + 1])
		if top * 10 < limit * 0.8:
			return
	for k in b.size():
		if b[k] < limit:
			continue
		var p := Vector2(k % side, k / side) * 8.0 + Vector2(4, 4) + corner
		var old := {}
		for a: Dictionary in alerts:
			if a.kind == "tight" and at - a.to < 90.0 and p.distance_to(a.at) < TIGHT + a.size:
				old = a
				break
		if old.is_empty():
			alerts.append({"kind": "tight", "at": p, "from": at, "to": at, "worst": b[k] / 1000.0, "size": 0.0, "when": at})
		else:
			old.to = at
			old.size = maxf(old.size, minf(p.distance_to(old.at), 24.0))
			if b[k] / 1000.0 > old.worst:
				old.worst = b[k] / 1000.0
				old.at = p
				old.when = at


## is it over, as far as the first n lines of the log say
func _over(n: int) -> bool:
	if engine.time() > _until:                           # the engine's clock runs on in an evacuation
		return true
	if n < 6:
		return false
	var l: PackedInt32Array = log[n - 1]
	if alarm_at >= 0.0:
		var inside := 0
		for k in range(1, 32):
			inside += l[Engine_.C_AREAS + k * 2]
		if n > 60 and inside > 0 and inside <= maxi(3, count / 200):      # a few in a yard without a way out: no use waiting for them
			var was := 0
			for k in range(1, 32):
				was += log[n - 30][Engine_.C_AREAS + k * 2]
			return was == inside
		return inside == 0 and l[1] + l[2] + l[5] == 0 and n > 9
	if l[0] + l[1] + l[2] + l[3] + l[5] == 0:
		return true
	if l[0] + l[1] + l[2] + l[5] == 0 and l[3] <= maxi(3, count / 100) and n > 60 and log[n - 60][3] == l[3] and n % 12 == 0:
		var b: PackedByteArray = engine.read_people()         # a few who don't find home are reported as such, but wait for those who are only slow
		for i in count:
			var o := i * Engine_.AGENT
			if b.decode_u32(o + 48) == 3 and Vector2(b.decode_float(o + 8), b.decode_float(o + 12)).length() > 0.15:
				return false
		return true
	return false


func _mark() -> void:
	var rd: RenderingDevice = engine.rd
	marks.append({"step": engine.step, "agents": rd.buffer_get_data(engine._rid.agents), "lanes": rd.buffer_get_data(engine._rid.lanes)})


func _finish() -> void:
	people = engine.read_people()
	totals = engine.read_stat()
	stat = _copy_stat()
	_steps = 0.0
	_ending = true


## the memory per square metre as a texture for the heat map: the engine's own while the run goes on, a copy afterwards
func memory() -> RID:
	return stat if stat.is_valid() else (engine._rid.stat if not done and engine != null else RID())


func _copy_stat() -> RID:
	var rd: RenderingDevice = engine.rd
	var t: RID = engine._tex(engine.m, RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT, 1, true)
	rd.texture_copy(engine._rid.stat, t, Vector3.ZERO, Vector3.ZERO, Vector3(engine.m, engine.m, 1), 0, 0, 0, 0)
	return t


## The time of the mark an evacuation at time t starts from (seconds), -1 = none yet
func mark_before(t: float) -> int:
	var out := -1
	for k in marks.size():
		if marks[k].step * 0.1 <= t + 300.0:
			out = k
	return out


## A second run: the alarm goes at mark k of this one. Needs the engine, so this run has to be done.
func evacuation(k: int) -> RefCounted:
	var r: RefCounted = get_script().new()
	r.plan = plan
	r.engine = engine
	r.corner = corner
	r.who = who
	r.count = count
	r.reach = reach
	r.every = every
	r.light = light
	r.t0 = marks[k].step * 0.1
	r.alarm_at = r.t0
	r._until = r.t0 + 2700.0
	_drop_pack()
	engine.people(marks[k].agents)
	engine.setup()
	engine.reset()
	engine.rd.buffer_update(engine._rid.lanes, 0, marks[k].lanes.size(), marks[k].lanes)
	engine.step = marks[k].step
	engine.need = []
	engine.alarm()                                       # first: from now on nobody walks back through the event
	engine.ways()
	engine.warm()
	r._begin()
	return r


func free_all() -> void:
	_serial += 1
	_drop_pack()
	if stat.is_valid():
		engine.rd.free_rid(stat)
		stat = RID()
