extends Node
## Files that lie beside the browser version: there they are fetched from the address of the page, elsewhere (tests) read from the folder of the site.

const LANES := 3                               ## so many at the same time
static var base := ""                          ## address or folder, with / at the end
var bytes := 0                                 ## what has come so far
var _line: Array = []                          ## [path, call, tries]
var _busy := 0


func _ready() -> void:
	if base == "":
		base = String(JavaScriptBridge.eval("new URL('.', location.href).href")) if OS.has_feature("web") else ProjectSettings.globalize_path("res://export/site/app/")


## call(PackedByteArray) when it is there, with nothing in it if it can't be had; first = before everything that waits
func ask(path: String, call: Callable, first := false) -> void:
	if first:
		_line.push_front([path, call, 0])
	else:
		_line.append([path, call, 0])
	_next()


## nobody waits for these any more
func drop(beginning: String) -> void:
	_line = _line.filter(func(q: Array) -> bool: return not q[0].begins_with(beginning))


func _next() -> void:
	while _busy < LANES and not _line.is_empty():
		var q: Array = _line.pop_front()
		_busy += 1
		if not base.begins_with("http"):
			_read.call_deferred(q)
			continue
		var r := HTTPRequest.new()
		r.accept_gzip = false                                   # the browser does that by itself
		add_child(r)
		r.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
			r.queue_free()
			_busy -= 1
			if result == HTTPRequest.RESULT_SUCCESS and code == 200:
				bytes += body.size()
				q[1].call(body)
			elif q[2] < 3:                                      # a bad connection: try again, a little later each time
				q[2] += 1
				get_tree().create_timer(q[2] * 0.7).timeout.connect(func() -> void:
					_line.push_front(q)
					_next())
			else:
				q[1].call(PackedByteArray())
			_next())
		if r.request(base + q[0]) != OK:
			r.queue_free()
			_busy -= 1
			q[1].call(PackedByteArray())


func _read(q: Array) -> void:
	_busy -= 1
	var b := FileAccess.get_file_as_bytes(base + q[0])
	bytes += b.size()
	q[1].call(b)
	_next()
