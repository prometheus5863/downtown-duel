extends RefCounted
## The crowd engine: tens of thousands of people who walk, wait, queue and leave, worked out on the graphics card (shaders/plan/).
## One step is a tenth of a second. The same plan always gives the same result: sums over people are whole numbers, no step depends on
## timing, and every other sum is worked out as it is written, see _exact().
## Ways lead around every wall: each place and each way home has its own map of distances, renewed while people walk so that they avoid jams.

const DIR := "res://shaders/plan/"
const CELL := 0.5                              ## metres of a map cell
const HC := 0.75
const DT := 0.1
const WALK := 1.27                             ## metres a second (Chattaraj, Seyfried, Chakroborty 2009: free speed in India)
const AGENT := 128                             ## bytes per person, see common.txt
const RENEW := 100                             ## steps between two way maps being renewed
const AGAIN := 400                             ## and before the same one gets its turn again
const ROUNDS := 256                            ## most rounds of the way solver in one go
enum {COMING, GOING, STAYING, LEAVING, GONE, FLEEING}
const C_GATES := 8
const C_GOALS := 136
const C_AREAS := 200
const C_QUEUES := 264
const C_WAITS := 328
const C_LANES := 392
const COUNTS := 648
static var error := ""
static var _code := {}

var rd: RenderingDevice
var n := 0                                     ## map cells along one side
var m := 0                                     ## square metres along one side
var hn := 0
var count := 0
var step := 0
var evac := 1e9
var strict := false                            ## fleeing: only ground from where a way home begins is safe, not a closed yard
var par := {"evac_a": 5.0, "evac_b": 45.0, "limit": 4.0, "rush": 1.25, "follow": 0.45, "left": 0.03, "push": 3.6, "slow": 0.05, "jam": 5.4, "tau": 0.5, "near": 1.0}
var aware := 0.6                               ## how much people know about jams ahead (0..1): signs, announcements, stewards
var goals: Array = []                          ## places to go to: {at, holds, pull, stay: [a, b], comfort, spots: PackedVector2Array}
var homes: Array = []                          ## where people come from and go home to: {at, radius}
var gates: Array = []                          ## {a, b, n, service, flags, lanes}
var layers: PackedInt32Array                   ## which layer holds the way map of goal / home / flee k
var spare := 0
var passes := 0
var lanes := 0
var ready := false
var room := Rect2()                            ## metres: around everything people can want to reach; empty = the whole map
var box := Rect2i()                            ## the blocks of 8 m that are worked on
var net := Rect2i()                            ## and the search grid there, cells of HC metres
var need: Array = []                           ## [first, last second] somebody may need way map k
var kinds: PackedInt32Array                    ## what sort of person everybody is, for crowd.gd
var _rid := {}
var _pipe := {}
var _extra := {}
var _own: Array[RID] = []
var _last: PackedInt32Array
var _turn := 0
var _near: RID
var _line: RID


func _init(cells := 2048) -> void:
	n = cells
	m = n / 2
	hn = int(ceil(n * CELL / HC))
	rd = RenderingServer.get_rendering_device()
	if rd == null:
		error = "This needs a graphics card with Vulkan."
		return
	box = Rect2i(0, 0, n / 16, n / 16)
	for s in ["insert", "grid", "sum", "sort", "stat", "claim", "lane", "contact", "steer", "finish", "solve", "start", "reset", "blur"]:
		if not _build(s):
			return
	var st := RDSamplerState.new()
	_near = rd.sampler_create(st)
	st = RDSamplerState.new()
	st.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	st.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_line = rd.sampler_create(st)
	_own.append_array([_near, _line])
	_rid.par = rd.uniform_buffer_create(144)
	_rid.head = rd.storage_buffer_create((hn * hn + 1) * 4)
	_rid.sums = rd.storage_buffer_create(4096 * 4)
	_rid.acc = rd.storage_buffer_create(m * m * 16)
	_rid.counts = rd.storage_buffer_create(COUNTS * 4)
	_rid.blocks = rd.storage_buffer_create((m / 8) * (m / 8) * 4)
	var nb := (n / 16) * (n / 16)
	_rid.list = rd.storage_buffer_create(nb * 8)
	_rid.flag = rd.storage_buffer_create(nb * 8)
	# how many blocks each round has to work on. The card reads its orders from "orders", which no shader writes to: Godot only waits
	# for one kind of use per buffer and pass, so a buffer that is written and ordered from in the same pass is read too early.
	var blank := PackedInt32Array()
	for i in ROUNDS + 2:
		blank.append_array([0, 1, 1, 0])
	_rid.blank = rd.storage_buffer_create(blank.size() * 4, blank.to_byte_array())
	_rid.args = rd.storage_buffer_create(blank.size() * 4)
	_rid.orders = rd.storage_buffer_create(16, PackedByteArray(), RenderingDevice.STORAGE_BUFFER_USAGE_DISPATCH_INDIRECT)
	_rid.many = rd.storage_buffer_create(16, PackedByteArray(), RenderingDevice.STORAGE_BUFFER_USAGE_DISPATCH_INDIRECT)
	_rid.codes = _tex(n, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM, 1, false)
	_rid.marks = _tex(n, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM, 1, false)
	_rid.raw = _tex(n, RenderingDevice.DATA_FORMAT_R8_UNORM, 1, false)
	_rid.solid = _tex(n, RenderingDevice.DATA_FORMAT_R16_SFLOAT, 1, true)
	_rid.crowd = _tex(m, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, 1, true)
	_rid.stat = _tex(m, RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT, 1, true)
	_rid.pace = _tex(m, RenderingDevice.DATA_FORMAT_R16_SFLOAT, 1, true)


## Compiles one step. fixed: values of "par" worked into it, as a driver may do by itself once it has seen that they never change (for the tests).
func _build(s: String, fixed := {}) -> bool:
	var key := s if fixed.is_empty() else "%s %d" % [s, fixed.hash()]
	if not _code.has(key):
		if not _code.has("common"):
			_code.common = FileAccess.get_file_as_string(DIR + "common.txt")
		var body := FileAccess.get_file_as_string(DIR + s + ".txt")
		var need := body.get_slice("\n", 0).trim_prefix("//@ ").strip_edges().split(" ")
		var t := "#version 450\n"
		for w in need:
			t += "#define W_%s\n" % w
		var src := RDShaderSource.new()
		t += String(_code.common).replace("#version 450", "") + body
		src.source_compute = t if fixed.is_empty() else _worked_in(t, fixed)
		var spirv := rd.shader_compile_spirv_from_source(src)
		if spirv.compile_error_compute != "":
			error = "%s: %s" % [s, spirv.compile_error_compute]
			push_error(error)
			return false
		spirv.bytecode_compute = _exact(spirv.bytecode_compute)
		_code[key] = spirv
	var shader := rd.shader_create_from_spirv(_code[key], s)
	_pipe[s] = {"shader": shader, "pipe": rd.compute_pipeline_create(shader), "need": FileAccess.get_file_as_string(DIR + s + ".txt").get_slice("\n", 0)}
	_own.append(shader)
	return true


## Marks every sum and product of a compiled step "as written" (SPIR-V: NoContraction). Without it the driver works out a * b + c in one go
## or in two, as it likes, and changes its mind while the program runs: the last digit differs, and with it, minutes later, who stands where.
static func _exact(b: PackedByteArray) -> PackedByteArray:
	var w := b.to_int32_array()
	var marks := PackedInt32Array()
	var at := 0
	var i := 5
	while i < w.size():
		var op := w[i] & 0xffff
		if op == 71 and at == 0:                                   # the first "OpDecorate"
			at = i
		elif op in [127, 129, 131, 133, 136, 142, 148]:            # minus, a + b, a - b, a * b, a / b, vector * number, dot
			marks.append_array([3 << 16 | 71, w[i + 2], 42])
		i += maxi(w[i] >> 16, 1)
	var out := w.slice(0, at)
	out.append_array(marks)
	out.append_array(w.slice(at))
	return out.to_byte_array()


## A step with fixed values instead of "par.name": the compiler in the driver gets to see them as constants.
static func _worked_in(t: String, fixed: Dictionary) -> String:
	var cut := t.find("} par;") + 6
	var rest := t.substr(cut)
	var head := "\n"
	var k := 0
	for name: String in fixed:
		var names := PackedStringArray()
		for v in (fixed[name] if fixed[name] is Array else [fixed[name]]):
			if v is int:
				names.append(str(v))
				continue
			var digits := String.num(PackedFloat32Array([v])[0], 14)
			head += "layout(constant_id = %d) const float FIX%d = %s;\n" % [k, k, digits if "." in digits else digits + ".0"]
			names.append("FIX%d" % k)
			k += 1
		rest = RegEx.create_from_string("\\bpar\\.%s\\b" % name).sub(rest, names[0] if names.size() == 1 else "ivec4(%s)" % ", ".join(names), true)
	return t.substr(0, cut) + head + rest


func _tex(size: int, format: int, layers_: int, store: bool) -> RID:
	var f := RDTextureFormat.new()
	f.width = size
	f.height = size
	f.format = format as RenderingDevice.DataFormat
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	if store:
		f.usage_bits |= RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	if layers_ > 1:
		f.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
		f.array_layers = layers_
	return rd.texture_create(f, RDTextureView.new())


## The land: codes (RGBA8: way cost * 32, gate or one-way street), solid (R8: share of wall), marks (RGBA8: place, way home, area number).
func land(codes: Image, solid: Image, marks: Image) -> void:
	rd.texture_update(_rid.codes, 0, codes.get_data())
	rd.texture_update(_rid.raw, 0, solid.get_data())
	rd.texture_update(_rid.marks, 0, marks.get_data())
	_params()
	_sets()
	_run("blur", n / 8, n / 8)


## Everything that isn't land or people. Call it after goals, homes, gates changed, then ways().
func setup() -> void:
	var want := goals.size() + homes.size() + 2
	if want != layers.size() + 1:
		_drop("field")
		_rid.field = _tex(n, RenderingDevice.DATA_FORMAT_R32_SFLOAT, want, true)
		layers.resize(want - 1)
		for i in want - 1:
			layers[i] = i
		spare = want - 1
	var g := PackedByteArray()
	g.resize(maxi(gates.size(), 1) * 48)
	lanes = 0
	var l := PackedByteArray()
	for i in gates.size():
		var q: Dictionary = gates[i]
		var a: Vector2 = q.a
		var b: Vector2 = q.b
		var o := i * 48
		for k: Array in [[0, a.x], [4, a.y], [8, b.x], [12, b.y], [16, q.n.x], [20, q.n.y], [24, q.service]]:
			g.encode_float(o + k[0], k[1])
		var many: int = maxi(int(q.get("lanes", 1)), 1)
		g.encode_u32(o + 28, q.flags)
		g.encode_u32(o + 32, many)
		g.encode_u32(o + 36, lanes)
		lanes += many
		for k in many:
			l.append_array(PackedInt32Array([-1, -1, 0, 0]).to_byte_array())
			l.encode_float(l.size() - 4, q.service)
	if l.is_empty():
		l.resize(16)
	_keep("gates", g)
	_keep("lanes", l)
	var spots := PackedVector2Array()
	for q: Dictionary in goals:
		q["_at"] = spots.size()
		spots.append_array(q.get("spots", PackedVector2Array()))
	if spots.is_empty():
		spots.append(Vector2.ZERO)
	_keep("spots", spots.to_byte_array())
	_goals()
	_params()
	_sets()


func _goals() -> void:
	var b := PackedByteArray()
	b.resize(maxi(goals.size() + homes.size(), 1) * 48)
	for i in goals.size() + homes.size():
		var home := i >= goals.size()
		var q: Dictionary = homes[i - goals.size()] if home else goals[i]
		var o := i * 48
		b.encode_float(o, q.at.x)
		b.encode_float(o + 4, q.at.y)
		b.encode_float(o + 8, q.get("radius", 3.0) if home else q.get("holds", 1e6))
		b.encode_float(o + 12, q.get("pull", 1.0))
		b.encode_u32(o + 16, layers[i])
		b.encode_u32(o + 20, q.get("_at", 0))
		b.encode_u32(o + 24, q.get("spots", PackedVector2Array()).size())
		b.encode_u32(o + 28, q.get("kind", 0))
		b.encode_float(o + 32, q.get("stay", [60.0, 60.0])[0])
		b.encode_float(o + 36, q.get("stay", [60.0, 60.0])[1])
		b.encode_float(o + 40, q.get("comfort", 2.5))
		b.encode_float(o + 44, q.get("area", 0.0))
	_keep("goals", b)


## The people: PackedByteArray of AGENT bytes each (see person()).
func people(b: PackedByteArray) -> void:
	count = b.size() / AGENT
	kinds.resize(count)
	for i in count:
		kinds[i] = b.decode_u32(i * AGENT + 92)
	_drop("agents")
	_drop("pred")
	_drop("next")
	_drop("awake")
	_drop("folk")
	_rid.awake = rd.storage_buffer_create(maxi(count, 1) * 4 + 16)
	_rid.folk = rd.storage_buffer_create(maxi(count, 1) * 32)
	_rid.agents = rd.storage_buffer_create(maxi(b.size(), AGENT), b)
	_rid.pred = rd.storage_buffer_create(maxi(count, 1) * 64)
	rd.buffer_clear(_rid.pred, 0, maxi(count, 1) * 64)
	_rid.next = rd.storage_buffer_create(maxi(count, 1) * 4)


## one person: p {at, state, goal, home, speed, radius, born, leave, seed, group, lead, face}
static func person(b: PackedByteArray, i: int, p: Dictionary) -> void:
	var o := i * AGENT
	var at: Vector2 = p.get("at", Vector2.ZERO)
	var aim: Vector2 = p.get("aim", at)
	for k in 2:
		b.encode_float(o + k * 4, at[k])
		b.encode_float(o + 16 + k * 4, at[k])
		b.encode_float(o + 24 + k * 4, aim[k])
	b.encode_float(o + 32, p.get("speed", 1.27))
	b.encode_float(o + 36, p.get("radius", 0.2))
	b.encode_float(o + 40, p.get("t", 0.0))
	b.encode_float(o + 44, fposmod(i * 0.618034, 1.0))
	b.encode_u32(o + 48, p.get("state", COMING))
	b.encode_u32(o + 52, p.get("goal", 0))
	b.encode_u32(o + 60, p.get("seed", i * 7 + 3))
	b.encode_float(o + 64, p.get("face", 0.0))
	b.encode_float(o + 72, p.get("born", 0.0))
	b.encode_float(o + 76, p.get("leave", 1e9))
	b.encode_u32(o + 80, p.get("lead", i))
	b.encode_u32(o + 84, p.get("home", 0))
	b.encode_u32(o + 88, p.get("hist", 0))
	b.encode_u32(o + 92, p.get("kind", 0))
	b.encode_float(o + 100, -1.0)
	b.encode_float(o + 104, -1.0)
	b.encode_u32(o + 112, p.get("group", i * 7 + 3))


## Back to the first second.
func reset() -> void:
	step = 0
	evac = 1e9
	_turn = 0
	_last.resize(layers.size())
	_last.fill(-AGAIN)
	rd.buffer_clear(_rid.counts, 0, COUNTS * 4)
	rd.buffer_clear(_rid.blocks, 0, (m / 8) * (m / 8) * 4)
	for t in ["crowd", "stat"]:
		rd.texture_clear(_rid[t], Color(0, 0, 0, 0), 0, 1, 0, 1)
	rd.texture_clear(_rid.pace, Color(1, 1, 1, 1), 0, 1, 0, 1)
	_params()


## What the steps need to know about the plan, in the order of "par" in common.txt.
func values() -> Dictionary:
	var a := Vector2i((Vector2(box.position) * 8.0 / HC).floor())
	net = Rect2i(a, Vector2i((Vector2(box.end) * 8.0 / HC).ceil()).clampi(0, hn) - a)
	return {"n": n, "m": m, "hn": hn, "count": count, "gates": gates.size(), "goals": goals.size(), "homes": homes.size(), "flee_layer": layers[layers.size() - 1] if layers.size() > 0 else 0,
		"evac": evac, "evac_a": par.evac_a, "evac_b": par.evac_b, "limit": par.limit, "rush": par.rush, "follow": par.follow, "left": par.left, "push_": par.push, "slow": par.slow,
		"unjam": 1.0 / par.jam, "ease": minf(DT / par.tau, 1.0), "spare": par.near, "aware": aware, "walk": WALK, "unwalk": 1.0 / WALK, "gap": 1.0 / sqrt(par.push),
		"box": [box.position.x, box.position.y, box.end.x, box.end.y], "net": [net.position.x, net.position.y, net.size.x, net.size.y], "unit": 1.0 / m}


func _params() -> void:
	var b := PackedByteArray()
	for v in values().values():
		b.append_array(PackedInt32Array(v).to_byte_array() if v is Array else (PackedInt32Array([v]) if v is int else PackedFloat32Array([v])).to_byte_array())
	b.resize(144)
	rd.buffer_update(_rid.par, 0, 144, b)


func _keep(k: String, b: PackedByteArray) -> void:
	if _rid.has(k) and _rid.get("size_" + k, 0) == b.size():
		rd.buffer_update(_rid[k], 0, b.size(), b)
		return
	_drop(k)
	_rid[k] = rd.storage_buffer_create(b.size(), b)
	_rid["size_" + k] = b.size()


func _drop(k: String) -> void:
	if _rid.has(k) and _rid[k].is_valid():
		rd.free_rid(_rid[k])
		_rid.erase(k)


func _uniform(type: int, at: int, ids: Array) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = type as RenderingDevice.UniformType
	u.binding = at
	for i in ids:
		u.add_id(i)
	return u


func _sets() -> void:
	var S := RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	var T := RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	var I := RenderingDevice.UNIFORM_TYPE_IMAGE
	var all := {"Agents": [S, 1, "agents"], "Pred": [S, 2, "pred"], "Head": [S, 3, "head"], "Next": [S, 4, "next"], "Acc": [S, 5, "acc"], "Codes": [T, 6, "codes"], "Solid": [T, 7, "solid"],
		"Field": [I, 8, "field"], "CrowdW": [I, 9, "crowd"], "Crowd": [T, 10, "crowd"], "StatW": [I, 11, "stat"], "Stat": [T, 22, "stat"], "PaceW": [I, 27, "pace"], "Pace": [T, 28, "pace"], "Gates": [S, 12, "gates"], "Lanes": [S, 13, "lanes"], "Goals": [S, 14, "goals"],
		"Spots": [S, 15, "spots"], "Counts": [S, 16, "counts"], "Blocks": [S, 17, "blocks"], "Marks": [T, 21, "marks"], "Raw": [T, 23, "raw"], "SolidW": [I, 24, "solid"], "Awake": [S, 33, "awake"], "Folk": [S, 25, "folk"], "Sums": [S, 26, "sums"]}
	for s in _pipe:
		var l: Array[RDUniform] = [_uniform(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 0, [_rid.par])]
		for w in String(_pipe[s].need).trim_prefix("//@ ").strip_edges().split(" "):
			var a: Array = all[w]
			if not _rid.has(a[2]):
				l.clear()
				break
			l.append(_uniform(a[0], a[1], [_line if w in ["Solid", "Crowd"] else _near, _rid[a[2]]] if a[0] == T else [_rid[a[2]]]))
		if l.is_empty() or (s in ["pack", "probe"] and not _extra.has(s)):
			continue
		for a: Array in _extra.get(s, []):
			l.append(_uniform(S, a[0], [a[1]]))
		for a: Array in {"solve": [[18, "list"], [19, "args"], [20, "flag"]], "start": [[18, "list"], [19, "args"], [20, "flag"]]}.get(s, []):
			l.append(_uniform(S, a[0], [_rid[a[1]]]))
		var old: RID = _pipe[s].get("set", RID())
		if old.is_valid() and rd.uniform_set_is_valid(old):
			rd.free_rid(old)
		_pipe[s]["set"] = rd.uniform_set_create(l, _pipe[s].shader, 0)
	ready = true


func _run(s: String, x: int, y: int, t := 0.0, st := 0, a := 0, b := 0) -> void:
	var push := PackedByteArray()
	push.resize(16)
	push.encode_float(0, t)
	push.encode_s32(4, st)
	push.encode_s32(8, a)
	push.encode_s32(12, b)
	var c := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(c, _pipe[s].pipe)
	rd.compute_list_bind_uniform_set(c, _pipe[s].set, 0)
	rd.compute_list_set_push_constant(c, push, 16)
	if x == 0:
		rd.compute_list_dispatch_indirect(c, _rid.orders if s == "solve" else _rid.many, 0)
	else:
		rd.compute_list_dispatch(c, x, y, 1)
	rd.compute_list_end()


## The way map of place / way home / alarm k, from scratch, into the spare layer. crowds: how much jams count. Returns the rounds it took if asked to check.
func solve(k: int, crowds: float, most := 0) -> int:
	var layer := spare
	var kind := 0 if k < goals.size() else (1 if k < goals.size() + homes.size() else 2)
	var size := (ROUNDS + 2) * 16
	rd.buffer_clear(_rid.flag, 0, (n / 16) * (n / 16) * 8)
	rd.buffer_copy(_rid.blank, _rid.args, 0, 0, size)
	_run("start", n / 16, n / 16, 0.0, layer, kind, [k + 1, k - goals.size() + 1, 1 if strict else 0][kind])
	var rule: int = ([1, 2, 4][kind] | (8 if kind == 1 and step * DT >= evac else 0)) << 8 | layer      # 8: after an alarm nobody goes home through the event
	var done := 0
	while true:
		var go := ROUNDS if most == 0 else mini(ROUNDS, (most - done + 1) / 2 * 2)
		for i in go:
			rd.buffer_copy(_rid.args, _rid.orders, i * 16, 0, 16)
			_run("solve", 0, 0, crowds, rule, i & 1, i)
		done += go
		if most == 0:                                        # look whether it's finished
			var a := rd.buffer_get_data(_rid.args).to_int32_array()
			if a[go * 4] + a[go * 4 + 4] == 0:
				for i in go + 1:
					if a[i * 4] + a[i * 4 + 4] == 0:
						done -= go - i
						break
				break
			if done > 8000:
				done = 0
				break
		elif done >= most:
			break
		# carry the open blocks over to the next go
		rd.buffer_copy(_rid.args, _rid.orders, go * 16, 0, 16)
		rd.buffer_copy(_rid.blank, _rid.args, 0, 0, size)
		rd.buffer_copy(_rid.orders, _rid.args, 0, 0, 16)
	spare = layers[k]
	layers[k] = layer
	return done


## All way maps for an empty town. Blocks until they are finished; returns how many rounds it took (0 = failed).
## Then the map is cut down to where people can want to walk, as long as that makes no way any longer.
func ways() -> int:
	_box(Rect2i(0, 0, n / 16, n / 16))
	if not _all() or room.size.x <= 0.0:
		return passes
	var far := _probe()
	for more in [80.0, 200.0]:
		var r := room.grow(more)
		var a := Vector2i((r.position / 8.0).floor()).clampi(0, n / 16)
		var b := Vector2i((r.end / 8.0).ceil()).clampi(0, n / 16)
		if (b - a).x * (b - a).y > n / 16 * (n / 16) * 0.8:
			break
		_box(Rect2i(a, b - a))
		if _all() and _same(far, _probe()):
			return passes
	_box(Rect2i(0, 0, n / 16, n / 16))
	_all()
	return passes


func _all() -> bool:
	passes = 0
	strict = homes.size() > 0
	for k in layers.size():
		if k == layers.size() - 1:                           # the way out builds on the ways home
			_goals()
			_params()
		passes = maxi(passes, solve(k, 0.0))
	if strict and goals.size() > 0:                          # no way home without crossing the event: then everything outside is safe
		var p := _probe()
		var each := p.size() / layers.size()
		var open := false
		for i in each:
			open = open or p[each * (layers.size() - 1) + i] < 1e8
		if not open:
			strict = false
			passes = maxi(passes, solve(layers.size() - 1, 0.0))
	_goals()
	_params()
	return passes > 0


func _box(b: Rect2i) -> void:
	box = b
	_params()


## how far it is from every way home, place and gate to the goal of every way map
func _probe() -> PackedFloat32Array:
	var p := PackedVector2Array()
	for q: Dictionary in goals + homes:
		p.append(q.at)
		p.append_array(q.get("spots", PackedVector2Array()).slice(0, 3))
	for q: Dictionary in gates:
		p.append((q.a + q.b) * 0.5 + q.n * 2.0)
		p.append((q.a + q.b) * 0.5 - q.n * 2.0)
	var pts := rd.storage_buffer_create(p.size() * 8, p.to_byte_array())
	var got := rd.storage_buffer_create(p.size() * layers.size() * 4)
	add_pass("probe", [[31, pts], [32, got]])
	for k in layers.size():
		_run("probe", (p.size() + 63) / 64, 1, 0.0, layers[k], p.size(), k * p.size())
	var out := rd.buffer_get_data(got).to_float32_array()
	drop_pass("probe")
	rd.free_rid(pts)
	rd.free_rid(got)
	return out


static func _same(a: PackedFloat32Array, b: PackedFloat32Array) -> bool:
	for i in a.size():
		if a[i] < 1e8 and b[i] > a[i] * 1.01 + 0.6:
			return false
	return true


## the next way map whose turn it is, for the crowd as it is now
func _renew() -> void:
	var t := step * DT
	for j in layers.size():
		var k := (_turn + j) % layers.size()
		var flee := k == layers.size() - 1
		if (flee and t < evac) or (k < goals.size() and t >= evac) or (not flee and k < need.size() and (t < need[k][0] or t > need[k][1])):
			continue
		if step - _last[k] < (AGAIN / 2 if flee else AGAIN):
			continue
		solve(k, aware, passes + 32)
		_last[k] = step
		_turn = k + 1
		_goals()
		_params()
		return


func time() -> float:
	return step * DT


## A pass that belongs to somebody else (run.gd's film): extra = [[binding, storage buffer]]
func add_pass(s: String, extra: Array) -> void:
	if not _pipe.has(s):
		_build(s)
	_extra[s] = extra
	_sets()


func drop_pass(s: String) -> void:
	if _pipe.has(s):
		var u: RID = _pipe[s].get("set", RID())
		if u.is_valid() and rd.uniform_set_is_valid(u):
			rd.free_rid(u)
		_pipe[s].erase("set")
	_extra.erase(s)


## how full it is right now, without moving anybody (after people() in the middle of a run)
func warm() -> void:
	_empty()
	_run("insert", (count + 63) / 64, 1, step * DT, step)
	_run("grid", box.size.x, box.size.y)


func _empty() -> void:
	var a := box.position.y * 8
	var b := box.end.y * 8
	rd.buffer_clear(_rid.acc, a * m * 16, (b - a) * m * 16)
	rd.buffer_clear(_rid.head, 0, (net.size.x * net.size.y + 1) * 4)


func _process_step() -> void:
	var t := step * DT
	var g := (count + 63) / 64
	var look := step % 5 == 4
	if step % RENEW == RENEW - 1 and aware > 0.0:
		_renew()
	_empty()
	_run("insert", g, 1, t, step)
	_run("grid", box.size.x, box.size.y)
	if lanes > 0:
		_run("claim", g, 1, t, step)
		_run("lane", (lanes + 63) / 64, 1, t, step, lanes)
	var cells := net.size.x * net.size.y + 1
	_run("sum", (cells + 2047) / 2048, 1, t, step, 0, cells)
	_run("sum", 1, 1, t, step, 1, cells)
	_run("sum", (cells + 2047) / 2048, 1, t, step, 2, cells)
	rd.buffer_copy(_rid.blank, _rid.awake, 0, 0, 16)
	_run("sort", g, 1, t, step)
	rd.buffer_copy(_rid.awake, _rid.many, 0, 0, 16)
	_run("steer", 0, 0, t, step)
	for i in 4:
		_run("contact", 0, 0, t, step, i & 1)
	if look:
		_run("reset", 1, 1, 0.0, 0, 0, 8)
		_run("reset", 8, 1, 0.0, 0, C_GOALS, 512)
	_run("finish", g, 1, t, step, 0, 1 if look else 0)
	if look:
		_run("stat", box.size.x, box.size.y, t, step)
	step += 1


func run(times: int) -> void:
	for i in times:
		_process_step()


func alarm() -> void:
	evac = step * DT
	_params()


## Blocks until the graphics card is done; for tests and reports.
func read_people() -> PackedByteArray:
	return rd.buffer_get_data(_rid.agents)


func read_counts() -> PackedInt32Array:
	return rd.buffer_get_data(_rid.counts).to_int32_array()


func read_stat() -> PackedFloat32Array:
	return rd.texture_get_data(_rid.stat, 0).to_float32_array()


func read_way(k: int) -> PackedFloat32Array:
	return rd.texture_get_data(_rid.field, layers[k]).to_float32_array()


func free_all() -> void:
	ready = false
	for s in _pipe:
		var u: RID = _pipe[s].get("set", RID())
		if u.is_valid() and rd.uniform_set_is_valid(u):
			rd.free_rid(u)
	for k in _rid.keys():
		if _rid[k] is RID and _rid[k].is_valid():
			rd.free_rid(_rid[k])
	for r in _own:
		rd.free_rid(r)
	_rid.clear()
	_own.clear()
	_pipe.clear()
