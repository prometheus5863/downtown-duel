extends RefCounted
## A run that was worked out beforehand (tools/plan/record.gd, pack_runs.py). To the panels it looks like a finished run.gd; its film comes in pieces
## while one watches. The browser version (show.gd) shows these, because a browser can't do the calculation itself.

const LONG := 64                               ## pictures in a piece, the last one is the first one of the next
const WIDE := 2048                             ## points a row: 32 people with 64 pictures each

var plan := {}
var corner := Vector2.ZERO
var who: PackedByteArray                       ## 8 half floats a person, see film.gdshaderinc
var count := 0
var every := 20
var log: Array = []
var inside := PackedInt32Array()
var queue := PackedInt32Array()
var dense := PackedFloat32Array()
var alerts: Array = []
var marks: Array = []
var people := PackedByteArray()
var totals := PackedFloat32Array()
var done := true
var failed := ""
var shut: Array = []
var reach := {}
var alarm_at := -1.0
var t0 := 0.0
var spent := 0.0
var light := false
var engine := {"m": 1024}
var pictures := 0
var name := ""                                 ## beginning of the names of its pieces
var heat: Texture2D                            ## the memory of the ground
var fetch: Node
var _have := {}                                ## piece -> compressed, null while it is on its way


## Both runs of a .run file: {plan, checks, others, n, at, marks, ways, run, drill}. {} = the file is damaged
static func read(b: PackedByteArray, name_: String, fetch_: Node) -> Dictionary:
	if b.size() < 100:
		return {}
	var from := 4 + b.decode_u32(0)
	var h: Dictionary = JSON.parse_string(b.slice(4, from).get_string_from_utf8())
	var get_ := func(k: String) -> PackedByteArray:
		var f: Array = h.files[k]
		return b.slice(from + int(f[0]), from + int(f[0]) + int(f[1])).decompress(int(f[2]), FileAccess.COMPRESSION_ZSTD)
	var out: Dictionary = bytes_to_var(get_.call("head"))
	var n := int(out.n) / 2
	for k: String in ["marks", "ways"]:
		out[k] = ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RGB8, get_.call(k)))
	var who_: PackedByteArray = get_.call("who")
	for q: Array in [["run", "a"], ["drill", "b"]]:
		var d: Dictionary = out[q[0]]
		var r: RefCounted = new()
		for k: String in ["count", "corner", "every", "pictures", "inside", "queue", "dense", "alerts", "shut", "reach", "alarm_at", "t0"]:
			r.set(k, d[k])
		r.plan = out.plan
		r.who = who_
		r.name = "%s-%s" % [name_, q[1]]
		r.fetch = fetch_
		r.engine = {"m": int(d.m)}
		var wide: int = d.log.size() / 4 / maxi(int(d.lines), 1)
		for l in int(d.lines):
			r.log.append((d.log as PackedByteArray).slice(l * wide * 4, (l + 1) * wide * 4).to_int32_array())
		r.heat = ImageTexture.create_from_image(Image.create_from_data(int(d.m), int(d.m), false, Image.FORMAT_RGBA8, get_.call("heat_" + q[1])))
		r.set_meta("facts", d.facts)
		r.marks = [{"step": 0}]                                 # the evacuation test is there
		out[q[0]] = r
	return out


func time() -> float:
	return t0 + (pictures - 1) * every * 0.1


func progress() -> float:
	return 1.0


func memory() -> Texture2D:
	return heat


func work(_frame: float, _goal := 0.0) -> void:
	pass


func free_all() -> void:
	pass


func pieces() -> int:
	return maxi(ceili((pictures - 1) / float(LONG - 1)), 1)


## The piece of the film at this many seconds of the plan, see _load() of crowd_gl.gd
func piece_at(t: float) -> int:
	return clampi(int((t - t0) / (every * 0.1) / (LONG - 1)), 0, pieces() - 1)


func has(k: int) -> bool:
	return _have.get(k) != null


## compressed; empty when it isn't there
func piece(k: int) -> PackedByteArray:
	return _have[k] if has(k) else PackedByteArray()


## have this piece fetched, and `more` after it
func want(k: int, more := 1) -> void:
	for i in range(k, mini(k + more + 1, pieces())):
		if not _have.has(i):
			_have[i] = null
			fetch.ask("runs/%s-%d.film" % [name, i], func(b: PackedByteArray) -> void:
				if b.is_empty():
					_have.erase(i)                              # it will be asked for again
				else:
					_have[i] = b, i == k)
