extends Control
## Drawing on the map: the tools, outlines and names of everything in the plan, and the handles to change them.
## Left button picks, moves and draws; the right button turns the view, or ends a line; Esc stops.

const Plan := preload("res://scripts/plan/plan.gd")
const Look := preload("res://scripts/plan/look.gd")
const NEAR := 9.0                              ## pixels: this close counts as on it
const POLY := ["area", "place"]
const LINE := ["fence", "street", "route", "measure"]
const TWO := ["gate", "oneway", "stall"]
const TURNS := ["stage", "tent", "service"]    ## things with a front
const HINTS := {
	"select": "Click a thing to change it, drag to move it. Drag the ground to move the map, right button turns it, wheel zooms.",
	"area": "Click the corners of the event area, or drag a rectangle. Double-click or Enter closes it.",
	"place": "Click the corners of the place where people want to be, or drag a rectangle. Double-click or Enter closes it.",
	"fence": "Click along the barrier. Double-click or Enter ends it.",
	"street": "Click along the street that is closed to traffic. Double-click or Enter ends it.",
	"route": "Click along the way that must stay free for ambulance and fire engine. Double-click or Enter ends it.",
	"measure": "Click along what you want to measure. Double-click or Enter ends it.",
	"gate": "Click on a barrier for a gate of 4 m, or drag along it for its width.",
	"oneway": "Drag in the direction people are allowed to walk.",
	"stall": "Drag along the row; customers stand on the right-hand side of the line.",
	"home": "Click where people arrive and go home: a street, a bus stand, a car park.",
	"stage": "Click where the stage stands. Hold the button and drag to turn its front.",
	"tent": "Click where the tent stands. Hold the button and drag to turn it.",
	"service": "Click where it stands. Hold the button and drag to turn its front.",
	"note": "Click where the note belongs, then type it on the right."}

signal picked
signal tool_changed

var app: Node3D
var view: Node3D
var tool := "select":
	set(v):
		tool = v
		_stop()
		tool_changed.emit()
var kinds := {"service": "firstaid", "place": "show", "gate": "in", "stall": "food"}      ## what the next one will be
var sel := 0
var pts := PackedVector2Array()
var spot: Variant = null                       ## the ground under the mouse, snapped
var measured := PackedVector2Array()
var quiet := false                             ## no outlines and names, for pictures
var bare := false                              ## outlines, but nothing for the mouse
var big := 1.0                                 ## names and signs larger: for the pictures of the report, which are shown smaller than the window
var within := Rect2()                          ## names stay inside this part of the window (the picture that will be cut out of it)
var _mouse := Vector2.ZERO
var _down := false
var _from := Vector2.ZERO
var _from_ground: Variant = null
var _pan := false
var _grab := {}
var _right := Vector2.ZERO
var _turn := 0.0
var _hover := 0
var _tags: Array = []                          ## [Rect2, id] of the names drawn last, to click on them
var _marks: Array[Rect2] = []                  ## where signs stand: names go elsewhere if they can
var _redraw := true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.moved.connect(refresh)
	resized.connect(refresh)


func refresh() -> void:
	_redraw = true


func _process(_dt: float) -> void:
	if _redraw or (app.shown != null and app.playing):
		_redraw = false
		queue_redraw()


func hint() -> String:
	if tool in LINE + POLY and pts.size() > 0:
		return HINTS[tool] + "  Backspace takes the last point back, Shift draws at right angles."
	return HINTS.get(tool, "")


func select(id: int) -> void:
	if id != sel:
		sel = id
		_redraw = true
		picked.emit()


func _stop() -> void:
	pts = PackedVector2Array()
	_grab = {}
	_down = false
	_pan = false
	_redraw = true


# ------------------------------------------------------------------ mouse and keys

func _unhandled_input(e: InputEvent) -> void:
	if view.hands_off:
		return
	if e is InputEventMouseMotion:
		_mouse = e.position
		_move(e)
	elif e is InputEventMouseButton:
		_mouse = e.position
		if e.button_index == MOUSE_BUTTON_LEFT:
			get_viewport().gui_release_focus()
			if e.pressed:
				_press(e)
			else:
				_release(e)
			get_viewport().set_input_as_handled()
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			if e.pressed:
				_right = e.position
			elif _right.distance_to(e.position) < 5.0:
				if pts.size() > 0:
					finish()
				elif tool != "select":
					tool = "select"
				else:
					select(hit(e.position))
	elif e is InputEventKey and e.pressed:
		if _key(e):
			get_viewport().set_input_as_handled()


func _key(e: InputEventKey) -> bool:
	match e.keycode:
		KEY_ESCAPE:
			if pts.size() > 0 or not _grab.is_empty():
				_stop()
			elif tool != "select":
				tool = "select"
			elif sel > 0:
				select(0)
			else:
				return false
		KEY_ENTER, KEY_KP_ENTER:
			if pts.size() == 0:
				return false
			finish()
		KEY_BACKSPACE:
			if pts.size() == 0:
				return false
			pts.remove_at(pts.size() - 1)
			_redraw = true
		KEY_DELETE:
			if sel == 0:
				return false
			remove()
		KEY_R:
			if sel == 0 and not tool in TURNS:
				return false
			turn(deg_to_rad(-15.0 if e.shift_pressed else 15.0))
		_:
			return false
	return true


func _ground(p: Vector2, snap_ := true) -> Variant:
	var g = view.ground_at(p)
	if g == null or not snap_:
		return g
	var w: Vector2 = g
	if tool in ["area", "place", "fence", "street", "route", "measure"] or _grab.get("what", "") == "point":
		var best := NEAR * 1.3                               # corners of other things
		for i: Dictionary in app.plan.items:
			if not i.type in ["area", "place", "fence", "street", "route"] or (_grab.get("what", "") == "point" and int(i.id) == sel):
				continue
			for q in i.p:
				var v := Plan.v(q)
				if view.seen(v):
					var d: float = view.to_screen(v).distance_to(p)
					if d < best:
						best = d
						w = v
		if pts.size() > 0 and Input.is_key_pressed(KEY_SHIFT):      # at right angles to the line before
			var a := pts[-1]
			var x := (pts[-1] - pts[-2]).normalized() if pts.size() > 1 else Vector2.from_angle(-view.yaw)
			var y := Vector2(-x.y, x.x)
			var d := w - a
			w = a + (x * d.dot(x) if absf(d.dot(x)) > absf(d.dot(y)) else y * d.dot(y))
	return w


## the closest barrier or border of an area: {at, dir, off (metres)}
func edge(p: Vector2, most: float) -> Dictionary:
	var out := {}
	for i: Dictionary in app.plan.items:
		if not (i.type == "fence" or i.type == "area") or i.p.size() < 2:
			continue
		var l := Plan.line(i)
		if i.type == "area":
			l.append(l[0])
		for k in l.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, l[k], l[k + 1])
			var d := q.distance_to(p)
			if d < most and l[k].distance_to(l[k + 1]) > 0.5:
				most = d
				out = {"at": q, "dir": (l[k + 1] - l[k]).normalized(), "off": d, "a": l[k], "b": l[k + 1], "item": i}
	return out


func _reach() -> float:
	return maxf(3.0, 14.0 / view.scale_here())


## a gate of this width on the barrier next to p, or a free one
func _gate_at(p: Vector2, w: float) -> PackedVector2Array:
	var e := edge(p, _reach())
	if e.is_empty():
		var x := Vector2.from_angle(-view._y) * w * 0.5
		return PackedVector2Array([p - x, p + x])
	var l: float = e.a.distance_to(e.b)
	var at := clampf(e.at.distance_to(e.a), minf(w, l) * 0.5, l - minf(w, l) * 0.5)
	return PackedVector2Array([e.a + e.dir * (at - minf(w, l) * 0.5), e.a + e.dir * (at + minf(w, l) * 0.5)])


func _press(e: InputEventMouseButton) -> void:
	_down = true
	_from = e.position
	_from_ground = _ground(e.position)
	spot = _from_ground
	if tool == "select" and view.walking:                    # down there a small movement of the hand would move things far away
		_pan = true
		return
	if tool == "select":
		var h := _handle(e.position)
		if not h.is_empty():
			_grab = h
			_grab["was"] = _find().duplicate(true)
			return
		var id := hit(e.position)
		if id > 0:
			select(id)
			if _from_ground != null:
				_grab = {"what": "body", "was": _find().duplicate(true), "gates": _belonging(_find())}
		else:
			_pan = true
		return
	if spot == null:
		return
	if tool in POLY + LINE:
		if e.double_click and pts.size() > 1:
			finish()
			return
		if tool in POLY and pts.size() > 2 and view.to_screen(pts[0]).distance_to(e.position) < NEAR * 1.3:
			finish()
	_redraw = true


func _move(e: InputEventMouseMotion) -> void:
	if _down and _pan:
		if view.walking:
			view.look(e.relative)
		else:
			view.pan(e.relative)
		return
	if view._drag > 0:
		return
	spot = _ground(e.position)
	if tool == "select":
		if _down and not _grab.is_empty():
			if _from.distance_to(e.position) > 3.0 or _grab.get("moving", false):
				_grab["moving"] = true
				_drag_on(e.position)
				app.touch()
				_redraw = true
			return
		var h := hit(e.position)
		if h != _hover:
			_hover = h
			_redraw = true
		return
	if tool in TURNS and _down and _from_ground != null and spot != null and spot.distance_to(_from_ground) > 1.0:
		_turn = _front(spot - _from_ground)
	_redraw = true


func _release(e: InputEventMouseButton) -> void:
	if not _down:
		return
	_down = false
	var far := _from.distance_to(e.position)
	if tool == "select":
		if _grab.get("moving", false):
			app.commit("Moved")
		elif _pan and far < 4.0:
			select(hit(e.position) if view.walking else 0)
		_grab = {}
		_pan = false
		return
	spot = _ground(e.position)
	if spot == null or _from_ground == null:
		return
	var a: Vector2 = _from_ground
	var b: Vector2 = spot
	if tool in POLY:
		if pts.is_empty() and far > 14.0:                       # a rectangle, straight as the view is
			pts = _rect(a, b)
			finish()
		elif pts.is_empty() or pts[-1].distance_to(b) > 0.3:
			pts.append(b)
	elif tool in LINE:
		if pts.is_empty() and far > 14.0:
			pts = PackedVector2Array([a, b])
			finish()
		elif pts.is_empty() or pts[-1].distance_to(b) > 0.3:
			pts.append(b)
	elif tool == "gate":
		if far > 8.0:
			var ea := edge(a, _reach())
			var eb := edge(b, _reach())
			if not ea.is_empty() and not eb.is_empty():
				a = ea.at
				b = eb.at
			pts = PackedVector2Array([a, b])
		else:
			pts = _gate_at(b, 4.0)
		finish()
	elif tool in TWO:
		if far > 8.0:
			pts = PackedVector2Array([a, b])
			finish()
		elif pts.size() > 0 and pts[-1].distance_to(b) > 0.5:
			pts.append(b)
			finish()
		else:
			pts.append(b)
	else:
		pts = PackedVector2Array([a])
		finish()
	_redraw = true


func _rect(a: Vector2, b: Vector2) -> PackedVector2Array:
	var x := Vector2.from_angle(-view.yaw)
	var y := Vector2(-x.y, x.x)
	var d := b - a
	return PackedVector2Array([a, a + x * d.dot(x), b, a + y * d.dot(y)])


## the angle a thing needs so that its front (local +z) looks along d
static func _front(d: Vector2) -> float:
	return d.angle() - PI * 0.5


func finish() -> void:
	var p := pts
	pts = PackedVector2Array()
	_redraw = true
	if tool == "measure":
		measured = p
		return
	if p.size() < (3 if tool in POLY else (2 if tool in LINE + TWO else 1)):
		return
	if tool in POLY and absf(Plan.size_of(p)) < 2.0:
		return
	if tool in TWO and p[0].distance_to(p[-1]) < 0.6:
		return
	var more := {}
	match tool:
		"service": more = {"kind": kinds.service, "a": _turn}
		"stage", "tent": more = {"a": _turn}
		"place": more = {"kind": kinds.place}
		"gate": more = {"mode": kinds.gate}
		"stall": more = {"sell": kinds.stall}
	if tool == "gate" and kinds.gate in ["in", "both"]:
		more.merge({"check": "bag", "lanes": maxi(int(p[0].distance_to(p[-1]) / 1.1), 1)})
	var l := []
	for q in p:
		l.append([q.x, q.y])
	var i := Plan.add(app.plan, tool, l, more)
	var was := tool
	if not Input.is_key_pressed(KEY_SHIFT):
		tool = "select"
	select(int(i.id))
	picked.emit()
	app.commit("Added: %s" % Plan.TYPES[was].name)


func remove() -> void:
	var i := _find()
	if i.is_empty():
		return
	app.plan.items.erase(i)
	select(0)
	app.commit("Removed: %s" % Plan.title_of(i))


func copy() -> void:
	var i := _find()
	if i.is_empty():
		return
	var c := i.duplicate(true)
	c.id = int(app.plan.next)
	app.plan.next = int(app.plan.next) + 1
	var off := Vector2.from_angle(-view.yaw) * maxf(4.0, 30.0 / view.scale_here())
	for q in c.p:
		q[0] = snappedf(q[0] + off.x, 0.01)
		q[1] = snappedf(q[1] + off.y, 0.01)
	app.plan.items.append(c)
	select(int(c.id))
	app.commit("Copied: %s" % Plan.title_of(c))


func turn(by: float) -> void:
	if tool in TURNS:
		_turn = wrapf(_turn + by, -PI, PI)
		_redraw = true
		return
	var i := _find()
	if i.is_empty() or i.type in ["home", "note"]:
		return
	if i.has("a"):
		i.a = snappedf(wrapf(float(i.a) + by, -PI, PI), 0.0001)
	else:
		var l := Plan.line(i)
		var c := Plan.centre(l)
		for k in l.size():
			var q := c + (l[k] - c).rotated(by)
			i.p[k] = [snappedf(q.x, 0.01), snappedf(q.y, 0.01)]
	app.commit("Turned")


func _find() -> Dictionary:
	return Plan.find(app.plan, sel)


## the gates that sit in the border of an area or in a barrier: they move with it. [[gate, a copy of it]]
func _belonging(i: Dictionary) -> Array:
	var out := []
	if i.is_empty() or not i.type in ["area", "fence"] or i.p.size() < 2:
		return out
	var l := Plan.line(i)
	if i.type == "area":
		l.append(l[0])
	for g: Dictionary in app.plan.items:
		if g.type == "gate" and Plan._along(l, Plan.v(g.p[0])).y < 1.5 and Plan._along(l, Plan.v(g.p[-1])).y < 1.5:
			out.append([g, g.duplicate(true)])
	return out


## handles of the selected thing: [{what, k, at (ground)}]
func _handles() -> Array:
	var i := _find()
	if i.is_empty():
		return []
	var out := []
	var px := 1.0 / maxf(view.scale_here(), 0.01)
	if i.type in TURNS:
		var c := Plan.v(i.p[0])
		var a := float(i.a)
		var w := Plan.foot(i).x
		var d := Plan.foot(i).y
		var y := Vector2(-sin(a), cos(a))
		out.append({"what": "turn", "at": c + y * (d * 0.5 + maxf(28.0 * px, 1.5))})
		if i.type != "service":
			out.append({"what": "size", "at": c + Vector2.from_angle(a) * w * 0.5 + y * d * 0.5})
	elif i.type in ["home", "note"]:
		pass
	else:
		for k in i.p.size():
			out.append({"what": "point", "k": k, "at": Plan.v(i.p[k])})
		if i.type in POLY + LINE:
			var many: int = i.p.size() if i.type in POLY else i.p.size() - 1
			for k in many:
				var a := Plan.v(i.p[k])
				var b := Plan.v(i.p[(k + 1) % i.p.size()])
				if a.distance_to(b) > 44.0 * px:
					out.append({"what": "middle", "k": k, "at": (a + b) * 0.5})
	return out


func _handle(p: Vector2) -> Dictionary:
	var best := NEAR + 1.0
	var out := {}
	for h: Dictionary in _handles():
		if view.seen(h.at):
			var d: float = view.to_screen(h.at).distance_to(p) + (2.0 if h.what == "middle" else 0.0)
			if d < best:
				best = d
				out = h
	return out


func _drag_on(p: Vector2) -> void:
	var i := _find()
	if i.is_empty() or spot == null:
		return
	var w: Vector2 = spot
	var was: Dictionary = _grab.was
	var r := func(v: Vector2) -> Array: return [snappedf(v.x, 0.01), snappedf(v.y, 0.01)]
	match _grab.what:
		"middle":                                              # a new corner
			i.p.insert(int(_grab.k) + 1, r.call(w))
			_grab = {"what": "point", "k": int(_grab.k) + 1, "was": i.duplicate(true), "moving": true}
		"point":
			if not _grab.has("gates"):
				_grab["gates"] = _belonging(was)
			if i.type == "gate":
				var e := edge(w, _reach())
				if not e.is_empty():
					w = e.at
			i.p[_grab.k] = r.call(w)
			for g: Array in _grab.gates:                          # its gates stay in the border
				var a := Plan.v(g[1].p[0])
				var b := Plan.v(g[1].p[-1])
				var e := edge((a + b) * 0.5, 60.0)
				if not e.is_empty():
					var half := minf(a.distance_to(b), e.a.distance_to(e.b)) * 0.5
					var x: Vector2 = e.dir * (1.0 if e.dir.dot(b - a) >= 0.0 else -1.0)
					var at := clampf(e.at.distance_to(e.a), half, e.a.distance_to(e.b) - half)
					var c: Vector2 = e.a + e.dir * at
					g[0].p[0] = r.call(c - x * half)
					g[0].p[-1] = r.call(c + x * half)
		"body":
			var d: Vector2 = w - _from_ground
			if i.type == "gate":
				var a := Plan.v(was.p[0])
				var b := Plan.v(was.p[-1])
				var l := _gate_at((a + b) * 0.5 + d, a.distance_to(b))
				var turned := (l[1] - l[0]).dot(b - a) < 0.0
				i.p[0] = r.call(l[1] if turned else l[0])
				i.p[-1] = r.call(l[0] if turned else l[1])
				return
			for k in i.p.size():
				i.p[k] = r.call(Plan.v(was.p[k]) + d)
			for g: Array in _grab.gates:
				for k in g[0].p.size():
					g[0].p[k] = r.call(Plan.v(g[1].p[k]) + d)
		"turn":
			var c := Plan.v(i.p[0])
			if w.distance_to(c) > 0.3:
				i.a = _front(w - c)
				if not Input.is_key_pressed(KEY_SHIFT):
					i.a = snappedf(i.a, deg_to_rad(1.0))
				else:
					i.a = snappedf(i.a, deg_to_rad(15.0))
		"size":
			var q: Vector2 = (w - Plan.v(i.p[0])).rotated(-float(i.a))
			i.w = clampf(snappedf(absf(q.x) * 2.0, 0.5), 2.0, 200.0)
			i.d = clampf(snappedf(absf(q.y) * 2.0, 0.5), 2.0, 200.0)


## the thing under a point of the screen, 0 = none
func hit(p: Vector2) -> int:
	for t: Array in _tags:
		if t[0].has_point(p):
			return t[1]
	if view.walking:
		return 0
	var g = view.ground_at(p)
	var best := 1e9
	var out := 0
	for i: Dictionary in app.plan.items:
		var s := 1e9
		match i.type:
			"home", "note":
				s = _px(Plan.v(i.p[0]), p) - (10.0 if i.type == "home" else 6.0)
			"stage", "tent", "service":
				if g != null:
					var w := maxf(Plan.foot(i).x, 1.0)
					var d := maxf(Plan.foot(i).y, 1.0)
					var q: Vector2 = (g - Plan.v(i.p[0])).rotated(-float(i.a))
					var o: float = Vector2(maxf(absf(q.x) - w * 0.5, 0.0), maxf(absf(q.y) - d * 0.5, 0.0)).length() * view.scale_here()
					s = o - 6.0 + (4.0 if i.type == "tent" else 0.0)
				s = minf(s, _px(Plan.v(i.p[0]), p) - 9.0)
			_:
				var l := Plan.line(i)
				var ring: bool = i.type in POLY
				for k in (l.size() if ring else l.size() - 1):
					var a := l[k]
					var b := l[(k + 1) % l.size()]
					if view.seen(a) and view.seen(b):
						s = minf(s, Geometry2D.get_closest_point_to_segment(p, view.to_screen(a), view.to_screen(b)).distance_to(p))
				if i.type == "gate":
					s -= 5.0
				if i.type in ["street", "route", "oneway", "stall"] and g != null and s > NEAR:
					for k in l.size() - 1:
						if Geometry2D.get_closest_point_to_segment(g, l[k], l[k + 1]).distance_to(g) < float(i.get("w", 4.0)) * 0.5:
							s = NEAR - 0.5
				if ring and s > NEAR and g != null and i.type == "place" and Geometry2D.is_point_in_polygon(g, l):
					s = NEAR - 0.1                                # the inside of a place counts too, that of an area doesn't: there you move the map
		if s < NEAR and s < best:
			best = s
			out = int(i.id)
	return out


func _px(w: Vector2, p: Vector2) -> float:
	return view.to_screen(w).distance_to(p) if view.seen(w) else 1e9


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	_tags.clear()
	_marks.clear()
	if quiet:
		app.names.taken = []
		return
	_font = Look.font(true)
	_plain = Look.font()
	if view.walking:
		_signs()
		_names()
		_drawing()
		_measure()
		return
	_square()
	for t in ["street", "route", "oneway", "area", "place", "tent", "fence", "stall", "stage", "service", "gate", "home", "note"]:
		for i: Dictionary in app.plan.items:
			if i.type == t:
				_item(i, not bare and int(i.id) == sel, not bare and int(i.id) == _hover)
	if not bare:
		_alerts()
	_names()
	if bare:
		return
	for h: Dictionary in _handles():
		if view.seen(h.at):
			var o: Vector2 = view.to_screen(h.at)
			match h.what:
				"point":
					draw_rect(Rect2(o - Vector2(5, 5), Vector2(10, 10)), Look.ACCENT)
					draw_rect(Rect2(o - Vector2(3.5, 3.5), Vector2(7, 7)), Color.WHITE)
				"middle":
					draw_circle(o, 4.0, Color.WHITE, true, -1.0, true)
					draw_arc(o, 4.0, 0, TAU, 16, Look.ACCENT, 1.4, true)
				"size":
					draw_rect(Rect2(o - Vector2(5, 5), Vector2(10, 10)), Look.ACCENT)
				"turn":
					var c: Vector2 = view.to_screen(Plan.v(_find().p[0]))
					draw_line(c, o, Look.ACCENT, 1.5, true)
					draw_circle(o, 6.0, Color.WHITE, true, -1.0, true)
					draw_arc(o, 6.0, 0, TAU, 20, Look.ACCENT, 2.0, true)
	_drawing()
	_measure()


var _font: Font
var _plain: Font
const NEARBY := 45.0                           ## on foot: how far away a thing still has its name
var _want: Array = []                          ## names to place: [how much it matters, point, text, colour, id, second line, where it had better stand]


## On foot, lines over the picture would lie across people and houses. So only names, like boards above their heads: of what stands
## close by and isn't hidden by a house.
func _signs() -> void:
	for i: Dictionary in app.plan.items:
		if i.type in ["area", "street", "route", "fence"]:
			continue
		var l := Plan.line(i)
		var at := l[0]
		match i.type:
			"place": at = Plan.centre(l)
			"gate": at = (l[0] + l[-1]) * 0.5
			"stall", "oneway": at = _middle(l)
		_board(at, Plan.title_of(i), Look.TYPE_COLOR[i.type], int(i.id), _live(i))
	if app.shown != null:
		for a: Dictionary in app.shown.alerts:
			if app.time >= a.from - 5.0 and app.time <= a.to + 20.0:
				_board(a.at, "Tight: %.1f per m²" % a.worst, Look.BAD, 0, "")


func _board(at: Vector2, text: String, c: Color, id: int, second: String) -> void:
	var far: float = at.distance_to(view.middle())
	if far > NEARBY or far < 1.5 or not view.seen(at, 2.9) or view.open(view.middle(), at) < far - 1.0:      # what leans on a wall isn't behind it
		return
	_want.append([10.0 - far * 0.1 + (20.0 if id > 0 and id == sel else 0.0), view.to_screen(at, 2.9), text, c, id, second, Vector2.ZERO])


## the piece of the map a plan covers
func _square() -> void:
	if view.dist < 500.0:
		return
	var a: Vector2 = app.land.at
	var s: float = app.land.n * 0.5
	_path([a, a + Vector2(s, 0), a + Vector2(s, s), a + Vector2(0, s)], true, Color(1, 1, 1, 0.55), 1.2, 9.0)


func _item(i: Dictionary, on: bool, warm: bool) -> void:
	var c: Color = Look.TYPE_COLOR[i.type]
	var l := Plan.line(i)
	var wide := (3.0 if on else (2.6 if warm else 1.8)) * lerpf(1.0, big, 0.6)
	var k: float = view.scale_here()
	match i.type:
		"area", "place":
			if l.size() < 3:
				return
			var fill := Color(c, 0.10 if on else 0.0)
			if on:
				_fill(l, fill)
			_path(l, true, Color(1, 1, 1, 0.75), wide + 2.0)
			_path(l, true, c, wide, 0.0 if i.type == "area" else 7.0)
			var o := Plan.centre(l)
			if i.type == "area":
				var top := l[0]
				for q in l:
					if view.seen(q) and view.to_screen(q).y < view.to_screen(top).y:
						top = q
				o = top
			_tag(5.0 if i.type == "place" else 3.0, o, Plan.title_of(i), c, int(i.id), _live(i))
		"fence":
			if on or warm or view.dist > 260.0:
				_path(l, false, Color(1, 1, 1, 0.7), wide + 1.6)
				_path(l, false, c, wide)
			if on and i.name != "":
				_tag(1.0, Plan.centre(l), i.name, c, int(i.id))
		"street", "route", "oneway":
			var w := float(i.get("w", 6.0))
			for q in l.size() - 1:
				var s: Vector2 = (l[q + 1] - l[q]).orthogonal().normalized() * w * 0.5
				_fill(PackedVector2Array([l[q] - s, l[q + 1] - s, l[q + 1] + s, l[q] + s]), Color(c, 0.34 if on else 0.24))
			_path(l, false, Color(1, 1, 1, 0.9), 3.4 if i.type == "route" else 1.6, 0.0 if i.type == "route" else 10.0)
			if i.type == "route":
				_path(l, false, c, 2.0, 9.0)
			if i.type == "oneway":
				var d := l[-1] - l[0]
				var many := clampi(int(d.length() * k / 60.0), 1, 12)
				for q in many:
					_arrow(l[0] + d * (q + 0.5) / many, d.normalized(), minf(w * 0.32, 26.0 / k), Color.WHITE, c)
			if on or warm:
				_path(l, false, c, 2.0)
			_tag(2.0, _middle(l), Plan.title_of(i), c, int(i.id))
		"gate":
			var a: Vector2 = l[0]
			var b: Vector2 = l[-1]
			var g := {}
			for q: Dictionary in Plan.gates(app.plan):
				if int(q.id) == int(i.id):
					g = q
			if g.is_empty():
				return
			var gc: Color = {"in": Look.TYPE_COLOR.gate, "out": Color("0b7a35"), "both": Color("6a4ce2"), "alarm": Look.BAD}[i.mode]
			_path([a, b], false, Color.WHITE, wide + 5.0)
			_path([a, b], false, gc, wide + 2.4, 5.0 if i.mode == "alarm" else 0.0)
			var m := (a + b) * 0.5
			var size := clampf(11.0 * big / k, 0.5, 9.0)
			if i.mode in ["in", "both"]:
				_arrow(m - g.n * size * (1.1 if i.mode == "both" else 0.0), g.n, size, gc, Color.WHITE)
			if i.mode in ["out", "both", "alarm"]:
				_arrow(m + g.n * size * (1.1 if i.mode == "both" else 0.0), -g.n, size, gc, Color.WHITE)
			if view.seen(m):
				_marks.append(Rect2(view.to_screen(m), Vector2.ZERO).grow(size * k * 1.2))
			var from: Vector2 = m - g.n * size * 1.9
			_tag(6.0, from, Plan.title_of(i), gc, int(i.id), _live(i), 0.0, from - m)
		"home":
			var r := float(i.r)
			_fill(Plan.disc(l[0], r, 24), Color(c, 0.30))
			_path(Plan.disc(l[0], r, 24), true, c, wide)
			if view.seen(l[0]):
				var o: Vector2 = view.to_screen(l[0])
				_marks.append(Rect2(o - Vector2.ONE * 9.0 * big, Vector2.ONE * 18.0 * big))
				draw_circle(o, (8.0 if not on else 10.0) * big, Color.WHITE, true, -1.0, true)
				draw_circle(o, (6.0 if not on else 8.0) * big, c, true, -1.0, true)
			_tag(5.5, l[0], Plan.title_of(i), c, int(i.id), "%d %% of the people" % roundi(100.0 * float(i.share) / maxf(_shares(), 0.001)) if not bare else "")
		"stage", "tent", "service":
			var w := Plan.foot(i).x
			var d := Plan.foot(i).y
			if w > 0.0 and (on or warm or (i.type != "service" and view.dist > 220.0)):
				_path(Plan.rect(l[0], i.a, w, d), true, Color(1, 1, 1, 0.8), wide + 1.6)
				_path(Plan.rect(l[0], i.a, w, d), true, c, wide)
			if i.type == "service":
				if view.seen(l[0]) and (view.dist > 60.0 or w == 0.0):
					var o: Vector2 = view.to_screen(l[0], 2.0)
					_marks.append(Rect2(o - Vector2.ONE * 9.0 * big, Vector2.ONE * 18.0 * big))
					draw_circle(o, 9.5 * big, Color.WHITE, true, -1.0, true)
					draw_circle(o, 8.0 * big, Color(Plan.SERVICES[i.kind].c).darkened(0.12), true, -1.0, true)
					var t: String = Plan.SERVICES[i.kind].mark
					var fs := roundi((9 if t.length() > 1 else 11) * big)
					var s := _font.get_string_size(t, 0, -1, fs)
					draw_string(_font, o + Vector2(-s.x * 0.5, s.y * 0.30), t, 0, -1, fs, Color.WHITE)
				if on or warm or view.dist < 120.0:
					_tag(1.5, l[0], Plan.title_of(i), c, int(i.id), "", 12.0)
			else:
				_tag(3.0, l[0], Plan.title_of(i), c, int(i.id))
		"stall":
			for r: PackedVector2Array in Plan.stalls(i):
				if on or warm or view.dist > 220.0:
					_path(r, true, c, 1.6)
			if on:
				_path(l, false, c, 2.0)
				var d := (l[-1] - l[0]).normalized()
				_arrow(_middle(l) + Vector2(-d.y, d.x) * float(i.side) * 2.4, Vector2(-d.y, d.x) * float(i.side), 1.6, c, Color.WHITE)
			_tag(2.5, _middle(l), Plan.title_of(i), c, int(i.id))
		"note":
			_tag(9.0, l[0], i.name if i.name != "" else "Note", c, int(i.id))


func _shares() -> float:
	var s := 0.0
	for i: Dictionary in app.plan.items:
		if i.type == "home":
			s += float(i.share)
	return s


## the numbers of a running plan under a name
func _live(i: Dictionary) -> String:
	return app.live(int(i.id)) if not bare else ""


static func _middle(l: PackedVector2Array) -> Vector2:
	var all := 0.0
	for k in l.size() - 1:
		all += l[k].distance_to(l[k + 1])
	var at := all * 0.5
	for k in l.size() - 1:
		var d := l[k].distance_to(l[k + 1])
		if at <= d:
			return l[k].lerp(l[k + 1], at / maxf(d, 0.01))
		at -= d
	return l[0]


## a line on the ground, in pieces short enough to follow the hills
func _path(l: Array, ring: bool, c: Color, w: float, dash := 0.0) -> void:
	var run := PackedVector2Array()
	var many := l.size() if ring else l.size() - 1
	for k in many:
		var a: Vector2 = l[k]
		var b: Vector2 = l[(k + 1) % l.size()]
		var n := clampi(int(a.distance_to(b) / 14.0) + 1, 1, 90)
		for j in n + (1 if k == many - 1 else 0):
			var q := a.lerp(b, float(j) / n)
			if view.seen(q):
				run.append(view.to_screen(q))
			else:
				_stroke(run, c, w, dash)
				run = PackedVector2Array()
	_stroke(run, c, w, dash)


func _stroke(p: PackedVector2Array, c: Color, w: float, dash: float) -> void:
	if p.size() < 2:
		return
	if dash <= 0.0:
		draw_polyline(p, c, w, true)
		return
	var on := true                                           # one rhythm along the whole line
	var left := dash
	for k in p.size() - 1:
		var d := p[k].distance_to(p[k + 1])
		if d > 6000.0:
			continue
		var at := 0.0
		while at < d:
			var go := minf(left, d - at)
			if on:
				draw_line(p[k].lerp(p[k + 1], at / d), p[k].lerp(p[k + 1], (at + go) / d), c, w, true)
			at += go
			left -= go
			if left <= 0.01:
				on = not on
				left = dash if on else dash * 0.7


func _fill(l: PackedVector2Array, c: Color) -> void:
	var p := PackedVector2Array()
	for q in l:
		if not view.seen(q):
			return
		p.append(view.to_screen(q))
	if c.a > 0.0 and absf(Plan.size_of(p)) > 4.0 and not Geometry2D.triangulate_polygon(p).is_empty():
		draw_colored_polygon(p, c)


## an arrow head lying on the ground
func _arrow(at: Vector2, d: Vector2, size: float, c: Color, rim: Color) -> void:
	var s := Vector2(-d.y, d.x)
	var p := PackedVector2Array()
	for q: Vector2 in [at + d * size, at - d * size * 0.7 + s * size * 0.8, at - d * size * 0.3, at - d * size * 0.7 - s * size * 0.8]:
		if not view.seen(q):
			return
		p.append(view.to_screen(q))
	if absf(Plan.size_of(p)) < 3.0:
		return
	var o := p.duplicate()
	o.append(p[0])
	draw_polyline(o, rim, 3.0, true)
	if not Geometry2D.triangulate_polygon(p).is_empty():
		draw_colored_polygon(p, c)


## side = where on the ground the name had better stand, seen from the thing itself
func _tag(weight: float, at: Vector2, text: String, c: Color, id: int, second := "", down := 0.0, side := Vector2.ZERO) -> void:
	if view.seen(at):
		var o: Vector2 = view.to_screen(at)
		var d := Vector2.ZERO
		if side != Vector2.ZERO:
			d = (view.to_screen(at + side.normalized()) - o).normalized()
		_want.append([weight + (20.0 if sel > 0 and id == sel and not bare else 0.0), o + Vector2(0, down), text, c, id, second, d])


## the names, the important ones first; one that would cover another moves up or down, or stays away
func _names() -> void:
	_want.sort_custom(func(a, b): return a[0] > b[0])
	var full := within if within.has_area() else Rect2(Vector2.ZERO, size).grow(20.0)
	var had := hash(app.names.taken)
	for w: Array in _want:
		if not full.has_point(w[1]):
			continue
		var fs := roundi(12 * big)
		var s := _font.get_string_size(w[2], 0, -1, fs) / big
		var s2 := _plain.get_string_size(w[5], 0, -1, roundi(11 * big)) / big if w[5] != "" else Vector2.ZERO
		var box := Vector2(maxf(s.x + 12.0, s2.x) + 12.0, 19.0 + (14.0 if w[5] != "" else 0.0)) * big
		var spots: Array[Vector2] = []
		if w[6] != Vector2.ZERO:
			spots.append(w[6] * 9.0 * big + Vector2(w[6].x - 1.0, w[6].y - 1.0) * box * 0.5)
		for dy: float in [12.0 * big, -box.y - 12.0 * big, 34.0 * big, -box.y - 34.0 * big]:
			spots.append(Vector2(-box.x * 0.5, dy))
		for k in spots.size() * 2:                           # first where it covers no sign either
			var r := Rect2(w[1] + spots[k % spots.size()], box)
			if within.has_area():
				r.position.x = clampf(r.position.x, within.position.x + 4.0, maxf(within.end.x - box.x - 4.0, within.position.x + 4.0))
				if r.position.y < within.position.y + 2.0 or r.end.y > within.end.y - 2.0:
					continue
			if _tags.any(func(t): return t[0].grow(1.0).intersects(r)) or (k < spots.size() and _marks.any(func(q): return q.intersects(r))):
				continue
			var st := StyleBoxFlat.new()
			st.bg_color = Color(1, 1, 1, 0.94)
			st.set_corner_radius_all(4)
			st.shadow_color = Color(0, 0, 0, 0.22)
			st.shadow_size = 2
			if sel > 0 and w[4] == sel and not bare:
				st.set_border_width_all(2)
				st.border_color = Look.ACCENT
			draw_style_box(st, r)
			draw_rect(Rect2(r.position + Vector2(6, 6) * big, Vector2(7, 7) * big), w[3])
			draw_string(_font, r.position + Vector2(17, 14) * big, w[2], 0, -1, fs, Look.INK)
			if w[5] != "":
				draw_string(_plain, r.position + Vector2(6, 28) * big, w[5], 0, -1, roundi(11 * big), Look.DIM)
			_tags.append([r, w[4]])
			break
	_want.clear()
	app.names.taken = _tags.map(func(t): return t[0]) + _marks      # the map's own names keep off them
	if hash(app.names.taken) != had:
		app.names.queue_redraw()


## what is being drawn right now
func _drawing() -> void:
	if tool == "select" or spot == null or view._drag > 0:
		return
	var c: Color = Look.TYPE_COLOR.get(tool, Look.ACCENT)
	var w: Vector2 = spot
	var text := ""
	if tool in POLY and pts.is_empty() and _down and _from_ground != null and _from.distance_to(_mouse) > 14.0:
		var r := _rect(_from_ground, w)
		_fill(r, Color(c, 0.18))
		_path(r, true, c, 2.0)
		text = "%s × %s = %s m²" % [Look.metres(r[0].distance_to(r[1])), Look.metres(r[1].distance_to(r[2])), Look.num(absf(Plan.size_of(r)))]
	elif tool in POLY + LINE:
		var l := pts.duplicate()
		if pts.is_empty() and _down and _from_ground != null:
			l.append(_from_ground)
		l.append(w)
		if l.size() > 1:
			if tool in POLY and l.size() > 2:
				_fill(l, Color(c, 0.18))
				_path([l[-1], l[0]], false, Color(c, 0.6), 1.4, 6.0)
			_path(l, false, Color.WHITE, 4.0)
			_path(l, false, c, 2.2)
			var all := 0.0
			for k in l.size() - 1:
				all += l[k].distance_to(l[k + 1])
			text = Look.metres(l[-2].distance_to(w)) + ("" if l.size() < 3 else "  (%s in all)" % Look.metres(all))
			if tool in POLY and l.size() > 2:
				text += "  %s m²" % Look.num(absf(Plan.size_of(l)))
		for q in pts:
			if view.seen(q):
				draw_circle(view.to_screen(q), 4.5, Color.WHITE, true, -1.0, true)
				draw_circle(view.to_screen(q), 3.0, c, true, -1.0, true)
	elif tool == "gate":
		var l := _gate_at(w, 4.0)
		if _down and _from_ground != null and _from.distance_to(_mouse) > 8.0:
			var a := edge(_from_ground, _reach())
			var b := edge(w, _reach())
			l = PackedVector2Array([a.at if not a.is_empty() else _from_ground, b.at if not b.is_empty() else w])
		_path(l, false, Color.WHITE, 8.0)
		_path(l, false, c, 4.5)
		text = "%s wide" % Look.metres(l[0].distance_to(l[1]))
		if edge(w, _reach()).is_empty():
			text += "  (no barrier here)"
	elif tool in TWO:
		var a = _from_ground if _down else (pts[0] if pts.size() > 0 else null)
		if a != null:
			if tool == "stall":
				for r: PackedVector2Array in Plan.stalls({"p": [[a.x, a.y], [w.x, w.y]], "d": 3.0, "side": 1}):
					_fill(r, Color(c, 0.35))
					_path(r, true, c, 1.6)
			else:
				var s: Vector2 = (w - a).orthogonal().normalized() * 3.0
				_fill(PackedVector2Array([a - s, w - s, w + s, a + s]), Color(c, 0.3))
				if a.distance_to(w) > 1.0:
					_arrow(w, (w - a).normalized(), 2.5, c, Color.WHITE)
			_path([a, w], false, c, 2.0)
			text = Look.metres(a.distance_to(w))
	elif tool in TURNS:
		var at: Vector2 = _from_ground if _down and _from_ground != null else w
		var fp := Vector2(12, 8) if tool == "stage" else (Vector2(20, 12) if tool == "tent" else Plan.foot({"type": "service", "kind": kinds.service}).max(Vector2.ONE))
		var r := Plan.rect(at, _turn, fp.x, fp.y)
		_fill(r, Color(c, 0.35))
		_path(r, true, c, 2.0)
		var y := Vector2(-sin(_turn), cos(_turn))
		_arrow(at + y * (fp.y * 0.5 + 12.0 / view.scale_here()), y, 9.0 / view.scale_here(), c, Color.WHITE)
	elif view.seen(w):
		draw_circle(view.to_screen(w), 8.0, Color.WHITE, true, -1.0, true)
		draw_circle(view.to_screen(w), 6.0, c, true, -1.0, true)
	if text != "":
		_note(_mouse + Vector2(16, 22), text)


func _note(at: Vector2, text: String) -> void:
	var s := _font.get_string_size(text, 0, -1, 12)
	var r := Rect2(at, Vector2(s.x + 14, 22))
	draw_style_box(Look.box(Color(0.12, 0.15, 0.20, 0.92), 4, 0), r)
	draw_string(_font, at + Vector2(7, 15), text, 0, -1, 12, Color.WHITE)


func _measure() -> void:
	if measured.size() < 2:
		return
	var all := 0.0
	for k in measured.size() - 1:
		all += measured[k].distance_to(measured[k + 1])
	_path(measured, false, Color.WHITE, 4.0)
	_path(measured, false, Look.INK, 2.0)
	for q in measured:
		if view.seen(q):
			draw_circle(view.to_screen(q), 4.0, Color.WHITE, true, -1.0, true)
			draw_circle(view.to_screen(q), 2.6, Look.INK, true, -1.0, true)
	if view.seen(measured[-1]):
		_note(view.to_screen(measured[-1]) + Vector2(10, 8), Look.metres(all) + ("" if measured.size() < 3 else "   inside: %s m²" % Look.num(absf(Plan.size_of(measured)))))


## tight spots of the run at the moment that is shown
func _alerts() -> void:
	if app.shown == null:
		return
	var k: float = view.scale_here()
	for a: Dictionary in app.shown.alerts:
		if app.time < a.from - 5.0 or app.time > a.to + 20.0 or not view.seen(a.at):
			continue
		var o: Vector2 = view.to_screen(a.at)
		var r := maxf(minf(5.0 + a.size * 0.4, 9.0) * k, 16.0)
		var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006) if app.playing else 1.0
		draw_arc(o, r + 3.0 * beat, 0, TAU, 40, Color.WHITE, 5.0, true)
		draw_arc(o, r + 3.0 * beat, 0, TAU, 40, Look.BAD, 2.6, true)
		_want.append([12.0, o + Vector2(0, r), "Tight: %.1f per m²" % a.worst, Look.BAD, 0, "", Vector2.ZERO])
