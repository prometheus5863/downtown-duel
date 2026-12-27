extends RefCounted
## Lines, dots, boxes and filled shapes, collected and drawn as one piece. One by one each of them is a job of its own for the graphics
## card, and two hundred such jobs keep a browser longer than the whole town. Letters come afterwards: say(), which sorts them by font.

const SOFT := 1.25                             ## pixels over which an edge fades out

static var _order := PackedInt32Array()        ## everything is made of four-cornered pieces: 0 1 2, 0 2 3, 4 5 6, 4 6 7, ...
static var _shapes := {}                       ## what is drawn again and again: discs by size, boxes by size, their colours

var _p := PackedVector2Array()
var _c := PackedColorArray()
var _said := {}                                ## [font, size, outline] -> [[at, text, colour, turned by], ...]


func to(item: CanvasItem) -> void:
	var n := _p.size() / 4 * 6
	while _order.size() < n:
		var k := _order.size() / 6 * 4
		_order.append_array([k, k + 1, k + 2, k, k + 2, k + 3])
	if n > 0:
		RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(), _order.slice(0, n), _p, _c)
	_p.clear()
	_c.clear()
	for outline: bool in [true, false]:
		for k: Array in _said:
			if (k[2] > 0) != outline:
				continue
			for t: Array in _said[k]:
				if t[3] != 0.0:
					item.draw_set_transform(t[0], t[3])
				var at: Vector2 = t[0] if t[3] == 0.0 else Vector2(-t[4] * 0.5, k[1] * 0.36)
				if outline:
					item.draw_string_outline(k[0], at, t[1], 0, -1, k[1], k[2], t[2])
				else:
					item.draw_string(k[0], at, t[1], 0, -1, k[1], t[2])
				if t[3] != 0.0:
					item.draw_set_transform(Vector2.ZERO)
	_said.clear()


## letters, beginning at `at`; turned ones lie around it instead and need their length
func say(font: Font, at: Vector2, text: String, size: int, c: Color, outline := 0, turn := 0.0, long := 0.0) -> void:
	var k := [font, size, outline]
	if not _said.has(k):
		_said[k] = []
	_said[k].append([at, text, c, turn, long])


func line(l: PackedVector2Array, c: Color, w: float) -> void:
	var q := PackedVector2Array()                            # without points on top of each other
	for o in l:
		if q.is_empty() or q[-1].distance_squared_to(o) > 0.01:
			q.append(o)
	var n := q.size()
	if n < 2:
		return
	var h := w * 0.5
	var e := h + SOFT * minf(w, 1.0)
	var t := Color(c, 0.0)
	var cols := PackedColorArray([t, t, c, c, c, c, c, c, c, c, t, t])
	var ring := n > 2 and q[0].distance_squared_to(q[-1]) < 0.01
	var d := q[0].direction_to(q[1])
	var s := _corner(q[-2].direction_to(q[-1]), d) if ring else d.orthogonal()
	if not ring:
		_end(q[0], -d, s * h, c, t)
	var a0 := q[0] + s * e
	var a1 := q[0] + s * h
	var a2 := q[0] - s * h
	var a3 := q[0] - s * e
	for k in range(1, n):
		var b := q[k]
		if k < n - 1 or ring:
			var on := b.direction_to(q[k + 1] if k < n - 1 else q[1])
			s = _corner(d, on)
			d = on
		else:
			s = d.orthogonal()
			_end(b, d, s * h, c, t)
		var b0 := b + s * e
		var b1 := b + s * h
		var b2 := b - s * h
		var b3 := b - s * e
		_p.append_array([a0, b0, b1, a1, a1, b1, b2, a2, a2, b2, b3, a3])
		_c.append_array(cols)
		a0 = b0
		a1 = b1
		a2 = b2
		a3 = b3


func _end(o: Vector2, d: Vector2, s: Vector2, c: Color, t: Color) -> void:
	_p.append_array([o + s, o - s, o - s + d * SOFT, o + s + d * SOFT])
	_c.append_array([c, c, t, t])


## across the corner between two directions, so long that the line keeps its width
static func _corner(a: Vector2, b: Vector2) -> Vector2:
	var m := a + b
	var k := m.length_squared()
	return b.orthogonal() if k < 0.35 else m.orthogonal() * (2.0 / k)


## one rhythm along the whole line
func dashes(l: PackedVector2Array, c: Color, w: float, dash: float) -> void:
	var h := w * 0.5
	var e := h + SOFT * minf(w, 1.0)
	var t := Color(c, 0.0)
	var cols := PackedColorArray([t, t, c, c, c, c, c, c, c, c, t, t])
	var on := true
	var left := dash
	for k in l.size() - 1:
		var from := l[k]
		var long := from.distance_to(l[k + 1])
		if long > 6000.0:
			continue
		var d := from.direction_to(l[k + 1])
		var s := d.orthogonal() * h
		var r := d.orthogonal() * e
		var at := 0.0
		while at < long:
			var go := minf(left, long - at)
			if on:
				var a := from + d * at
				var b := a + d * go
				_p.append_array([a + r, b + r, b + s, a + s, a + s, b + s, b - s, a - s, a - s, b - s, b - r, a - r])
				_c.append_array(cols)
			at += go
			left -= go
			if left <= 0.01:
				on = not on
				left = dash if on else dash * 0.7


func fill(l: PackedVector2Array, c: Color) -> void:
	var t := Geometry2D.triangulate_polygon(l)
	for k in range(0, t.size(), 3):
		_p.append_array([l[t[k]], l[t[k + 1]], l[t[k + 2]], l[t[k + 2]]])
		_c.append_array([c, c, c, c])


func rect(r: Rect2, c: Color) -> void:
	_p.append_array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	_c.append_array([c, c, c, c])


func disc(o: Vector2, r: float, c: Color) -> void:
	var n := clampi(int(r) + 5, 6, 24) * 2
	var key := roundi(r * 100.0)
	if not _shapes.has(key):
		var p := PackedVector2Array()
		for k in range(0, n, 2):
			p.append_array([Vector2.ZERO, Vector2.from_angle(TAU * k / n) * r, Vector2.from_angle(TAU * (k + 1) / n) * r, Vector2.from_angle(TAU * (k + 2) / n) * r])
		for k in n:
			var a := Vector2.from_angle(TAU * k / n)
			var b := Vector2.from_angle(TAU * (k + 1) / n)
			p.append_array([a * r, b * r, b * (r + SOFT), a * (r + SOFT)])
		_shapes[key] = p
	_p.append_array(Transform2D(0.0, o) * (_shapes[key] as PackedVector2Array))
	_paint(c, n / 2, n)


## `full` pieces in this colour and `rim` pieces that fade out from it
func _paint(c: Color, full: int, rim: int) -> void:
	var key := Vector3i(full, rim, c.to_rgba32())
	if not _shapes.has(key):
		var t := Color(c, 0.0)
		var l := PackedColorArray()
		for k in full:
			l.append_array([c, c, c, c])
		for k in rim:
			l.append_array([c, c, t, t])
		_shapes[key] = l
	_c.append_array(_shapes[key])


func ring(o: Vector2, r: float, c: Color, w: float) -> void:
	var l := PackedVector2Array()
	var n := clampi(int(r) + 8, 12, 48)
	for k in n + 1:
		l.append(o + Vector2.from_angle(TAU * k / n) * r)
	line(l, c, w)


## a small sheet with round corners and a shadow, for a name; with a rim if it is the chosen one
func box(r: Rect2, c: Color, rim := Color(0, 0, 0, 0)) -> void:
	_sheet(r, 4.0, 2.0, Color(0, 0, 0, 0.22))
	if rim.a > 0.0:
		_sheet(r, 4.0, 0.6, rim)
		r = r.grow(-2.0)
	_sheet(r, 4.0 if rim.a == 0.0 else 2.5, 0.6, c)


func _sheet(r: Rect2, corner: float, soft: float, c: Color) -> void:
	var key := [r.size.round(), corner, soft]
	if not _shapes.has(key):
		var at := PackedVector2Array()                       # around the edge, a quarter turn at every corner
		var out := PackedVector2Array()
		var s: Vector2 = key[0]
		for k in 4:
			var m := Vector2(corner if k in [2, 3] else s.x - corner, corner if k in [0, 3] else s.y - corner)
			for j in 5:
				var d := Vector2.from_angle(PI * 0.5 * (k - 1 + j / 4.0))
				at.append(m + d * corner)
				out.append(m + d * (corner + soft))
		var p := PackedVector2Array()
		var n := at.size()
		for k in range(0, n, 2):
			p.append_array([s * 0.5, at[k], at[(k + 1) % n], at[(k + 2) % n]])
		for k in n:
			p.append_array([at[k], at[(k + 1) % n], out[(k + 1) % n], out[k]])
		if _shapes.size() > 4000:                            # numbers that change make new sizes, but not endlessly many at a time
			_shapes.clear()
		_shapes[key] = p
	_p.append_array(Transform2D(0.0, r.position) * (_shapes[key] as PackedVector2Array))
	_paint(c, 10, 20)
