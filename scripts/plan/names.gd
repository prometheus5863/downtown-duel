extends Control
## Names of streets and places on the map, so that you always know where you are. Names: OpenStreetMap contributors.

const Look := preload("res://scripts/plan/look.gd")
const Streets := preload("res://scripts/twin/streets.gd")
## what matters most is named first; from far away only the first ones
const RANK := {"city": 10.0, "town": 9.5, "suburb": 8.0, "village": 7.5, "neighbourhood": 6.0, "hamlet": 4.5, "station": 8.5, "bus_station": 8.4, "stadium": 7.2, "hospital": 7.0, "fire_station": 6.6, "police": 6.5, "park": 6.0, "pitch": 5.6,
	"college": 5.4, "university": 6.2, "marketplace": 6.4, "sports_centre": 5.2, "place_of_worship": 4.6, "school": 4.0, "events_venue": 4.2, "government": 4.1, "parking": 4.4, "fuel": 3.0, "bank": 2.6, "hotel": 2.8, "cinema": 4.0, "mall": 4.4}

var app: Node3D
var view: Node3D
var on := true:
	set(v):
		on = v
		queue_redraw()
var big := 1.0                                 ## larger letters for the pictures of the report
var within := Rect2()                          ## and nothing that would be cut off at its edge
var taken: Array = []                          ## where the plan's own names stand (sketch.gd)
var _near: Array = []                          ## [[rank, at, name], ...]
var _roads := {}                               ## tile -> [[name, middle, direction, length, width], ...]
var _t := 0.0
var _at := Vector2(1e9, 0)
var _d := 0.0
var _font: Font
var _bold: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = Look.font()
	_bold = Look.font(true)
	view.moved.connect(queue_redraw)
	resized.connect(queue_redraw)


func _process(dt: float) -> void:
	_t -= dt
	if _t < 0.0 and (_at.distance_to(view.focus) > view.dist * 0.15 or absf(_d / view.dist - 1.0) > 0.12):
		_t = 0.3
		_at = view.focus
		_d = view.dist
		_gather()
		queue_redraw()


func _gather() -> void:
	_near.clear()
	var r: float = view.dist * 1.7 + 150.0
	var least := 0.0 if view.dist < 220.0 else (3.5 if view.dist < 500.0 else (4.5 if view.dist < 1100.0 else (6.0 if view.dist < 2200.0 else 7.0)))
	for a: Array in Streets.places:
		var p := Vector2(a[0], a[1])
		if p.distance_squared_to(_at) > r * r:
			continue
		var k: float = RANK.get(a[3], 1.5)
		var n: String = a[4] if a[4] != "" else a[5]
		if k < least or n == "":
			continue
		_near.append([k - p.distance_to(_at) / r, p, n])
	_near.sort_custom(func(a, b): return a[0] > b[0])
	_near = _near.slice(0, 90)
	if view.dist > 1300.0:
		return
	var c := Vector2i((_at / 256.0).floor())
	var far := 1 if view.dist < 260.0 else (2 if view.dist < 700.0 else 3)
	for z in range(-far, far + 1):
		for x in range(-far, far + 1):
			var k := c + Vector2i(x, z)
			if _roads.has(k):
				continue
			var out := []
			for w: Dictionary in Streets.tile(app.world, k):
				if w.name <= 0 or w.p.size() < 2 or w.kind > 8:
					continue
				var best := 0.0
				var at := 0
				for q in w.p.size() - 1:                         # its longest straight piece carries the name
					var d: float = w.p[q].distance_to(w.p[q + 1])
					if d > best:
						best = d
						at = q
				out.append([Streets.names[w.name], (w.p[at] + w.p[at + 1]) * 0.5, (w.p[at + 1] - w.p[at]).normalized(), best, w.kind])
			_roads[k] = out


func _draw() -> void:
	if not on or view.walking:
		return
	var full := within if within.has_area() else Rect2(Vector2.ZERO, size)
	var there: Array[Rect2] = []
	there.assign(taken)
	var many := 0
	for a: Array in _near:
		if many > 34:
			break
		if not view.seen(a[1], 3.0):
			continue
		var o: Vector2 = view.to_screen(a[1], 3.0)
		if not full.has_point(o):
			continue
		var main: bool = a[0] > 6.9
		var fs := roundi((13 if main else 11) * big)
		var f := _bold if main else _font
		var s := f.get_string_size(a[2], 0, -1, fs)
		var r := Rect2(o + Vector2(-s.x * 0.5, 5), Vector2(s.x, s.y))
		if _hits(r.grow(4), there) or (within.has_area() and not within.encloses(r)):
			continue
		there.append(r)
		many += 1
		draw_circle(o, 3.2 * big, Color.WHITE, true, -1.0, true)
		draw_circle(o, 2.1 * big, Color("2d4a63"), true, -1.0, true)
		var b := r.position + Vector2(0, f.get_ascent(fs))
		draw_string_outline(f, b, a[2], 0, -1, fs, roundi(5 * big), Color(1, 1, 1, 0.88))
		draw_string(f, b, a[2], 0, -1, fs, Color("1f3a52"))
	if view.dist > 1300.0:
		return
	var said := {}
	var c := Vector2i((view.focus / 256.0).floor())
	for z in range(-3, 4):
		for x in range(-3, 4):
			for w: Array in _roads.get(c + Vector2i(x, z), []):
				if said.size() > 40 or not view.seen(w[1]):
					continue
				var o: Vector2 = view.to_screen(w[1])
				if not full.has_point(o) or (said.has(w[0]) and said[w[0]].distance_to(o) < 420.0 * big):
					continue
				var e: Vector2 = view.to_screen(w[1] + w[2] * 4.0) - o
				var long: float = e.length() * w[3] / 4.0
				var fs := roundi(11 * big)
				var s := _font.get_string_size(w[0], 0, -1, fs)
				if long < s.x * 0.45:
					continue
				var an := e.angle()
				if absf(an) > PI * 0.5:
					an = wrapf(an + PI, -PI, PI)
				var half := Vector2(absf(cos(an)) * s.x + absf(sin(an)) * s.y, absf(sin(an)) * s.x + absf(cos(an)) * s.y) * 0.5
				var r := Rect2(o - half, half * 2.0)
				if _hits(r.grow(3), there) or (within.has_area() and not within.encloses(r)):
					continue
				there.append(r)
				said[w[0]] = o
				draw_set_transform(o, an)
				draw_string_outline(_font, Vector2(-s.x * 0.5, 4 * big), w[0], 0, -1, fs, roundi(5 * big), Color(1, 1, 1, 0.80))
				draw_string(_font, Vector2(-s.x * 0.5, 4 * big), w[0], 0, -1, fs, Color("3b3f45"))
				draw_set_transform(Vector2.ZERO)


static func _hits(r: Rect2, l: Array[Rect2]) -> bool:
	for q in l:
		if q.intersects(r):
			return true
	return false
