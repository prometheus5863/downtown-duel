extends CanvasLayer
## The atlas (M, or MAP on phones). Pauses the game. Five pages: Map (towns, trade, prices), World (eight benchmarks with
## their history and what they would be without you), People (families, natures, diaries), Karma (who touched whose life,
## as a graph) and Time (other ages and dimensions, with their benchmarks, and the way there).

const UI := preload("res://scripts/ui_style.gd")
const Data := preload("res://scripts/data.gd")
const Minds := preload("res://scripts/sim/minds.gd")
const Homes := preload("res://scripts/sim/homes.gd")
const ATLAS := preload("res://assets/generated/atlas.png")
const SPAN := 1200.0
const TABS := [["map", "Map"], ["world", "World"], ["people", "People"], ["karma", "Karma"], ["time", "Time"]]
const YOU_COL := Color(0.36, 0.78, 0.98)           ## the world with you
const NOT_COL := Color(0.62, 0.64, 0.70)           ## the world without you
const HINTS := ["Are people fed, and well?", "What a month's work buys", "How evenly things are shared, and how straight trade is", "How well people are", "Quarrels, rivalries and fear",
	"Marriages and friendships", "Forest standing, creatures alive", "What people know and pass on"]

var player: Node
var world: Node
var is_open := false
var tab := "map"
var action := "atlas"
var key := "M"
var hidden: Array = []                             ## pages left out (the real-size map has its own map)

var _root: Control
var _panel: PanelContainer
var _title: Label
var _sub: Label
var _tabs := {}
var _page: Control
var _town := ""
var _person := 0
var _filter := "here"
var _node = null                                   ## picked karma node
var _hop_l: Label
var _veil: Control
var _spots := {}                                   ## karma graph: node -> position (0..1)


func _ready() -> void:
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_panel = UI.panel(UI.TEAL)
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.offset_left = 24
	_panel.offset_top = 24
	_panel.offset_right = -24
	_panel.offset_bottom = -24
	_root.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_panel.add_child(v)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	v.add_child(bar)
	for i in TABS.size():
		var b := UI.button(TABS[i][1], UI.TEAL, str(i + 1), 18)
		b.custom_minimum_size = Vector2(104, 44)
		b.pressed.connect(show_tab.bind(TABS[i][0]))
		b.visible = not TABS[i][0] in hidden
		bar.add_child(b)
		_tabs[TABS[i][0]] = b
	_title = UI.label("", 18, UI.GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_title.clip_text = true
	bar.add_child(_title)
	var x := UI.button("Close", UI.DIM, key, 18)
	x.custom_minimum_size = Vector2(110, 44)
	x.pressed.connect(close)
	bar.add_child(x)
	_page = Control.new()
	_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.clip_contents = true
	v.add_child(_page)
	# time travel: a veil over everything while the years go by
	_veil = Control.new()
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.visible = false
	add_child(_veil)
	_veil.draw.connect(_draw_veil)
	_hop_l = UI.label("", 44, Color.WHITE, true)
	_hop_l.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hop_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hop_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_veil.add_child(_hop_l)


func _unhandled_input(event: InputEvent) -> void:
	if _veil.visible:
		return
	if event.is_action_pressed(action) or (is_open and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		if is_open:
			close()
		else:
			open()
	elif is_open and event is InputEventKey and event.pressed and not event.echo and event.keycode >= KEY_1 and event.keycode <= KEY_5:
		if not TABS[event.keycode - KEY_1][0] in hidden:
			show_tab(TABS[event.keycode - KEY_1][0])


func open() -> void:
	if is_open or not player.can_control or player.talking or not player.alive:
		return
	world = get_tree().get_first_node_in_group("world_state")
	if world == null:
		return
	is_open = true
	_root.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_town = world.nearest_town(player.global_position)
	var short := _root.get_viewport_rect().size.y < 600.0
	for k in _tabs:
		_tabs[k].custom_minimum_size.x = 92.0 if short else 118.0
	_title.visible = not short
	show_tab(tab)
	_root.modulate.a = 0.0
	_root.create_tween().tween_property(_root, "modulate:a", 1.0, 0.18)


func close() -> void:
	if not is_open:
		return
	is_open = false
	_root.visible = false
	get_tree().paused = false


func show_tab(t: String) -> void:
	tab = t
	var sim = world.sim
	_title.text = "%s · %s · %d people   " % [sim.date(), sim.AGES[int(sim.s.age)], sim.s.people.size()]
	for k in _tabs:
		_tabs[k].add_theme_stylebox_override("normal", UI.card_box(UI.TEAL, k == t))
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	call("_%s_page" % t)


# ------------------------------------------------------------------ helpers

func _split(left_share: float) -> Array:
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.add_theme_constant_override("separation", 14)
	_page.add_child(h)
	var a := Control.new()
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	a.size_flags_stretch_ratio = left_share
	a.clip_contents = true
	h.add_child(a)
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_stretch_ratio = 1.0 - left_share
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 7)
	sc.add_child(v)
	return [a, v]


func _para(to: Control, text: String, size := 16, col := UI.TEXT) -> Label:
	var l := UI.label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	to.add_child(l)
	return l


func _link(to: Control, text: String, cb: Callable, col := UI.TEAL, size := 16) -> Button:
	var b := UI.button(text, col, "", size)
	b.custom_minimum_size.y = 36
	b.clip_text = true
	b.pressed.connect(cb)
	to.add_child(b)
	return b


# ------------------------------------------------------------------ map

func _map_page() -> void:
	var s := _split(0.6)
	var m := Control.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_STOP
	s[0].add_child(m)
	m.draw.connect(_draw_map.bind(m))
	m.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			for t in world.sim.towns:
				if _at(m, world.sim.towns[t].pos).distance_to(e.position) < 26.0:
					_town = t
					show_tab("map"))
	_town_card(s[1])


func _map_rect(m: Control) -> Rect2:
	var side := minf(m.size.x, m.size.y)
	return Rect2((m.size - Vector2.ONE * side) * 0.5, Vector2.ONE * side)


func _at(m: Control, p) -> Vector2:
	var r := _map_rect(m)
	return r.position + (Vector2(p[0], p[1]) / SPAN + Vector2.ONE * 0.5) * r.size


func _draw_map(m: Control) -> void:
	var sim = world.sim
	var r := _map_rect(m)
	m.draw_texture_rect(ATLAS, r, false)
	m.draw_rect(r, Color(UI.TEAL, 0.5), false, 2.0)
	for d in world.deals_at(""):
		m.draw_circle(_at(m, sim.towns[d.town].pos) + Vector2(16, -16), 5.0, UI.GOLD)
	var font := m.get_theme_default_font()
	for t in sim.towns:
		var at := _at(m, sim.towns[t].pos)
		var n: int = sim.folk(t).size()
		var fed: float = sim.s.towns[t].fed
		m.draw_circle(at, 5.0 + sqrt(n) * 1.3, Color(0, 0, 0, 0.55))
		m.draw_circle(at, 3.5 + sqrt(n) * 1.3, Color(1.0, 0.45, 0.35) if fed < 0.7 else Color(0.98, 0.93, 0.78))
		if t == _town:
			m.draw_arc(at, 12.0 + sqrt(n) * 1.3, 0, TAU, 32, UI.TEAL, 3.0)
		var nm: String = sim.town_name(t)
		var w := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var under := Vector2(-w * 0.5, -14.0 - sqrt(n) if t in ["kusumkhera", "kathgodam"] else 26.0)          # keeps neighbours apart
		m.draw_string_outline(font, at + under, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, Color(0, 0, 0, 0.9))
		m.draw_string(font, at + under, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	if int(world.tracked) and sim.s.people.has(int(world.tracked)):
		var at := _at(m, sim.towns[sim.s.people[int(world.tracked)].town].pos)
		m.draw_arc(at, 20.0, 0, TAU, 32, YOU_COL, 3.0)
	var p := _at(m, [player.global_position.x, player.global_position.z])
	m.draw_circle(p, 7.0, Color.BLACK)
	m.draw_circle(p, 5.0, YOU_COL)
	m.draw_string(font, r.position + Vector2(8, r.size.y - 8), "Terrain: Copernicus DEM · roads: © OpenStreetMap contributors (ODbL)", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.75))


func _town_card(v: VBoxContainer) -> void:
	var sim = world.sim
	if not sim.s.towns.has(_town):
		return
	var T: Dictionary = sim.s.towns[_town]
	_para(v, sim.town_name(_town), 26, UI.GOLD)
	_para(v, sim.towns[_town].why, 15, UI.DIM)
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 6)
	v.add_child(chips)
	chips.add_child(UI.chip("%d people" % sim.folk(_town).size(), UI.TEAL))
	chips.add_child(UI.chip("fed %d%%" % int(T.fed * 100), UI.GOOD if T.fed > 0.85 else UI.BAD))
	chips.add_child(UI.chip("peace %d" % int(T.peace), UI.GOOD if T.peace > 50 else UI.GOLD))
	chips.add_child(UI.chip("forest %d%%" % int(T.forest * 100), UI.GOOD))
	var st: float = sim.standing(_town)
	chips.add_child(UI.chip("your name %+d" % roundi(st * 100), UI.GOOD if st > 0.05 else UI.BAD if st < -0.05 else UI.DIM))
	var by: Array = sim._open.duplicate()
	var r := func(g): return sim.price(_town, g) / float(sim.goods[g].base)
	by.sort_custom(func(a, b): return r.call(a) < r.call(b))
	var line := func(g): return "%s %d (%+d%%)" % [sim.goods[g].name, roundi(sim.price(_town, g)), roundi((r.call(g) - 1.0) * 100.0)]
	_para(v, "Cheap here", 15, UI.GOOD)
	_para(v, ", ".join(by.filter(func(g): return T.stock[g] >= 1.0).slice(0, 4).map(line)), 15)
	_para(v, "Dear here", 15, UI.BAD)
	by.reverse()
	_para(v, ", ".join(by.slice(0, 4).map(line)), 15)
	var ds: Array = world.deals_at(_town)
	if ds:
		_para(v, "Deals", 15, UI.GOLD)
		for d in ds:
			_para(v, "%s %s %d %s at %.1f, %d s left" % [sim.person(int(d.who)).name, "wants" if d.buy else "offers", d.n, sim.goods[d.g].name, d.unit, int(world.seconds_left(d))], 15)
	_para(v, "News", 15, UI.TEAL)
	var shown := 0
	for n in sim.s.news:
		if n.town == _town and shown < 6:
			shown += 1
			_para(v, "%s  %s" % [_when(n.m), n.t], 14, Color(0.85, 0.87, 0.9))
	_link(v, "Who lives here?", func(): _filter = "town"; show_tab("people"))


func _when(m: int) -> String:
	return "%s %d" % [world.sim.MONTHS[m % 12], world.sim.START_YEAR + m / 12]


# ------------------------------------------------------------------ world

## [[month, 8 values], ...] of a world, with the shared history before the player came.
func _rows(w) -> Array:
	var own: Array = w.s.hist
	var first: int = int(own[0][0]) if own else int(w.s.month) + 1
	var out: Array = Data.table("history").hist.filter(func(r): return int(r[0]) < first and int(r[0]) <= int(w.s.month))
	return out + own


func _world_page() -> void:
	var sc := ScrollContainer.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	sc.add_child(v)
	var sim = world.sim
	var better := 0
	for i in 8:
		better += int(sim.s.bench[i] > world.shadow.s.bench[i] + 0.5) - int(sim.s.bench[i] < world.shadow.s.bench[i] - 0.5)
	var key := HBoxContainer.new()
	key.add_theme_constant_override("separation", 14)
	v.add_child(key)
	key.add_child(UI.label("How the world is doing, 0 to 100", 18, UI.GOLD))
	key.add_child(UI.chip("with you", YOU_COL))
	key.add_child(UI.chip("if you had never come", NOT_COL))
	key.add_child(UI.label("Better off because of you" if better > 1 else "Worse off because of you" if better < -1 else "You have hardly left a mark yet", 16, UI.GOOD if better > 1 else UI.BAD if better < -1 else UI.DIM))
	var g := GridContainer.new()
	g.columns = 4 if _root.get_viewport_rect().size.x > 1000.0 else 2
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	v.add_child(g)
	var with := _rows(sim)
	var without := _rows(world.shadow)
	for i in 8:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UI.card_box(YOU_COL))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(card)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 2)
		card.add_child(cv)
		var top := HBoxContainer.new()
		cv.add_child(top)
		var nm := UI.label(sim.BENCH[i], 18)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(nm)
		top.add_child(UI.label("%d" % roundi(sim.s.bench[i]), 26, YOU_COL))
		var d: float = sim.s.bench[i] - world.shadow.s.bench[i]
		var dl := UI.label("  %s%.1f" % ["▲" if d > 0.05 else "▼" if d < -0.05 else "=", absf(d)] if absf(d) > 0.05 else "  =", 15, UI.GOOD if d > 0.05 else UI.BAD if d < -0.05 else UI.DIM)
		top.add_child(dl)
		var ch := Control.new()
		ch.custom_minimum_size = Vector2(150, 86)
		cv.add_child(ch)
		ch.draw.connect(_draw_line.bind(ch, i, with, without))
		_para(cv, HINTS[i], 13, UI.DIM)
	_para(v, "What happened", 18, UI.GOLD)
	var chron: Array = Data.table("history").chron.filter(func(c): return int(c[0]) <= int(sim.s.month)) + sim.s.chron.filter(func(c): return int(c[0]) > 2304)
	for c in chron.slice(-9):
		_para(v, "%s  %s" % [_when(int(c[0])), c[1]], 15)


func _draw_line(c: Control, i: int, with: Array, without: Array) -> void:
	var font := c.get_theme_default_font()
	var box := Rect2(0, 4, c.size.x - 2, c.size.y - 20)
	for q in [0.0, 0.5, 1.0]:
		var y: float = box.end.y - q * box.size.y
		c.draw_line(Vector2(0, y), Vector2(box.end.x, y), Color(1, 1, 1, 0.08), 1.0)
	if with.size() < 2:
		return
	var a := int(with[0][0])
	var b := maxi(int(with[-1][0]), a + 12)
	var path := func(rows: Array) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for r in rows:
			pts.append(Vector2((int(r[0]) - a) / float(b - a) * box.size.x, box.end.y - float(r[3 + i]) / 100.0 * box.size.y))
		return pts
	var q: PackedVector2Array = path.call(without)
	if q.size() > 1:
		c.draw_polyline(q, NOT_COL, 1.5, true)
	var p: PackedVector2Array = path.call(with)
	c.draw_polyline(p, YOU_COL, 2.0, true)
	c.draw_circle(p[-1], 3.5, YOU_COL)
	c.draw_string(font, Vector2(0, c.size.y - 2), str(world.sim.START_YEAR + a / 12), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UI.DIM)
	var end := str(world.sim.START_YEAR + b / 12)
	c.draw_string(font, Vector2(c.size.x - font.get_string_size(end, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x, c.size.y - 2), end, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UI.DIM)


# ------------------------------------------------------------------ people

func _people_page() -> void:
	var sim = world.sim
	var s := _split(0.36)
	var sc := ScrollContainer.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s[0].add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 5)
	sc.add_child(v)
	var bar := HBoxContainer.new()
	v.add_child(bar)
	if _filter == "here":
		_filter = "town"
	for f in [["town", sim.town_name(_town)], ["story", "In a story"], ["you", "Know you"]]:
		var b := _link(bar, f[1], func(): _filter = f[0]; show_tab("people"), UI.GOLD if _filter == f[0] else UI.DIM, 14)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ids := []
	match _filter:
		"town": ids = Array(sim.folk(_town)).duplicate()
		"story":
			for a in sim.s.arcs:
				ids.append_array(a.who)
		"you": ids = sim.s.people.keys().filter(func(id): return absf(sim.s.people[id].k) > 0.05)
	ids.sort_custom(func(a, b): return sim.age_of(sim.s.people[a]) > sim.age_of(sim.s.people[b]))
	for id in ids:
		var p: Dictionary = sim.s.people[id]
		_link(v, "%s%s, %d%s" % ["! " if sim.story_of(id) else "", p.name, sim.age_of(p), " · " + sim.jobs[p.job].name if p.job != "" else ""], func(): _person = id; show_tab("people"), UI.GOLD if id == _person else UI.TEAL, 15)
	if ids.is_empty():
		_para(v, "Nobody.", 15, UI.DIM)
	if not sim.s.people.has(_person) and ids:
		_person = ids[0]
	if sim.s.people.has(_person):
		_person_card(s[1], sim.s.people[_person])


func _go(id: int) -> void:
	_person = id
	show_tab("people")


func _person_card(v: VBoxContainer, p: Dictionary) -> void:
	var sim = world.sim
	_para(v, p.name, 26, UI.GOLD)
	var role: String = sim.book.mbti[p.mbti].role
	_para(v, "%d, %s, %s · generation %d · %s, %s" % [sim.age_of(p), sim.jobs[p.job].name.to_lower() if p.job != "" else "no trade", sim.town_name(p.town), int(p.gen), p.mbti, role], 15, UI.DIM)
	_link(v, "Mark on the map" if int(world.tracked) != int(p.id) else "Marked. Unmark", func():
		world.tracked = 0 if int(world.tracked) == int(p.id) else int(p.id)
		var res := get_tree().get_first_node_in_group("residents")
		if res:
			res.refresh()
		show_tab("people"))
	# nature: four springs, from one side to the other
	var ends := [["quiet", "outgoing"], ["practical", "imaginative"], ["heart", "head"], ["free", "orderly"]]
	var nat := Control.new()
	nat.custom_minimum_size = Vector2(300, 92)
	v.add_child(nat)
	nat.draw.connect(func():
		var font := nat.get_theme_default_font()
		var mid: float = nat.size.x * 0.5
		var half: float = minf(nat.size.x * 0.5 - 100.0, 170.0)
		for i in 4:
			var y := 14.0 + i * 22.0
			nat.draw_line(Vector2(mid - half, y), Vector2(mid + half, y), Color(1, 1, 1, 0.15), 3.0)
			nat.draw_line(Vector2(mid, y), Vector2(mid + half * p.tr[i], y), YOU_COL, 3.0)
			nat.draw_circle(Vector2(mid + half * p.tr[i], y), 6.0, YOU_COL)
			var w := font.get_string_size(ends[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			nat.draw_string(font, Vector2(mid - half - w - 12.0, y + 5.0), ends[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UI.DIM)
			nat.draw_string(font, Vector2(mid + half + 12.0, y + 5.0), ends[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UI.DIM))
	# family tree: parents, themselves with their partner, children. Living relatives can be opened.
	_para(v, "Family", 17, UI.GOLD)
	for row in [p.pa, [p.id, p.sp] if p.sp else [p.id], p.ch]:
		if row.is_empty():
			continue
		var h := HFlowContainer.new()
		h.alignment = FlowContainer.ALIGNMENT_CENTER
		h.add_theme_constant_override("h_separation", 6)
		v.add_child(h)
		for x in row:
			var here: bool = sim.s.people.has(x)
			var named: String = p.pn[p.pa.find(x)] if x in p.pa and p.get("pn", []).size() == p.pa.size() else sim.karma_name(x)
			var b := _link(h, "%s%s" % [named, ", %d" % sim.age_of(sim.s.people[x]) if here else " †"], _go.bind(x) if here else func(): pass, UI.GOLD if x == p.id else UI.TEAL if here else UI.DIM, 14)
			b.clip_text = false
	var arc: Dictionary = sim.story_of(p.id)
	if arc:
		_para(v, "Right now: %s" % sim.book.stories[arc.tpl].title, 17, UI.GOLD)
		_para(v, sim.fill(sim.chapter(arc).text, arc) + (" " + sim.fill(sim.chapter(arc).ask.text, arc) if not arc.helped else " You have helped."), 15)
	_para(v, "Life", 17, UI.GOLD)
	for l in p.log.slice(-8):
		_para(v, "%d  %s" % [sim.START_YEAR + int(l[0]) / 12, l[1]], 15)
	var home: Dictionary = Homes.home_of(sim, p)
	if home and home.items:
		_para(v, "At home", 17, UI.GOLD)
		var A := Data.table("assets")
		for it in home.items:
			_para(v, "%s (%d)  %s" % [A[it[0]].name, sim.START_YEAR + int(it[1]) / 12, "was %s's" % it[3] if it[3] != "" and not it[0] in Homes.TREES else it[4]], 14, UI.GOLD if it[3] != "" else Color(0.85, 0.87, 0.9))


# ------------------------------------------------------------------ karma

func _karma_page() -> void:
	var s := _split(0.66)
	var sim = world.sim
	var edges := _edges()
	if edges.is_empty():
		_para(s[1], "Karma", 26, UI.GOLD)
		_para(s[1], "Nothing here yet. Help someone, trade, spare a creature, or cheat somebody. What you do to one person, they pass on to the next, and it shows here.", 16)
		return
	_layout(edges)
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	s[0].add_child(c)
	c.draw.connect(_draw_karma.bind(c, edges))
	c.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			for n in _spots:
				if _spot(c, n).distance_to(e.position) < 20.0:
					_node = n
					show_tab("karma"))
	if _node == null or not _spots.has(_node):
		_node = "you"
	_para(s[1], sim.karma_name(_node), 26, UI.GOLD)
	_para(s[1], "Green lines did someone good, red ones harm; thicker is stronger. Things travel: people pass on part of what they were given.", 14, UI.DIM)
	for e in edges:
		if typeof(e.a) == typeof(_node) and e.a == _node:
			_para(s[1], "→ %s: %s" % [sim.karma_name(e.b), e.t], 15, UI.GOOD if e.w > 0 else UI.BAD)
	for e in edges:
		if typeof(e.b) == typeof(_node) and e.b == _node:
			_para(s[1], "← %s: %s" % [sim.karma_name(e.a), e.t], 15, UI.GOOD if e.w > 0 else UI.BAD)
	if _node is int and sim.s.people.has(_node):
		_link(s[1], "Open their page", _go.bind(_node))


func _edges() -> Array:
	var all: Array = world.sim.s.karma.duplicate()
	all.sort_custom(func(a, b): return absf(a.w) + (0.5 if a.a is String and a.a == "you" else 0.0) > absf(b.w) + (0.5 if b.a is String and b.a == "you" else 0.0))
	return all.slice(0, 60)


## Springs pull linked lives together, everything else pushes apart. You sit in the middle.
func _layout(edges: Array) -> void:
	_spots = {"you": Vector2.ZERO}
	var i := 0
	for e in edges:
		for n in [e.a, e.b]:
			if not _spots.has(n):
				_spots[n] = Vector2.from_angle(i * 2.4) * (0.35 + 0.02 * i)
				i += 1
	var names: Array = _spots.keys()
	for step in 90:
		var f := {}
		for n in names:
			f[n] = -_spots[n] * 0.06
		for a in names.size():
			for b in range(a + 1, names.size()):
				var d: Vector2 = _spots[names[a]] - _spots[names[b]]
				var q := maxf(d.length_squared(), 0.002)
				var push := d.normalized() * minf(0.012 / q, 0.5)
				f[names[a]] += push
				f[names[b]] -= push
		for e in edges:
			var d2: Vector2 = _spots[e.b] - _spots[e.a]
			var pull := d2.normalized() * (d2.length() - 0.32) * 0.5
			f[e.a] += pull
			f[e.b] -= pull
		var cool := 0.22 * (1.0 - step / 95.0)
		for n in names:
			if not (n is String and n == "you"):
				_spots[n] += f[n].limit_length(0.5) * cool
	var far := 0.4
	for n in names:
		far = maxf(far, maxf(absf(_spots[n].x), absf(_spots[n].y)))
	for n in names:
		_spots[n] /= far


func _spot(c: Control, n) -> Vector2:
	return c.size * 0.5 + _spots[n] * (c.size * 0.5 - Vector2(70, 26))


func _draw_karma(c: Control, edges: Array) -> void:
	var font := c.get_theme_default_font()
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0, 0, 0, 0.25))
	for e in edges:
		var a := _spot(c, e.a)
		var b := _spot(c, e.b)
		var col := Color(0.35, 0.85, 0.5) if e.w > 0 else Color(0.95, 0.38, 0.32)
		col.a = 0.9 if (typeof(e.a) == typeof(_node) and e.a == _node) or (typeof(e.b) == typeof(_node) and e.b == _node) else 0.38
		c.draw_line(a, b, col, 1.0 + minf(absf(e.w), 2.5) * 1.6, true)
		var d := (b - a).normalized()
		var tip := b - d * 11.0
		c.draw_colored_polygon(PackedVector2Array([tip, tip - d * 8.0 + d.orthogonal() * 4.0, tip - d * 8.0 - d.orthogonal() * 4.0]), col)
	for n in _spots:
		var p := _spot(c, n)
		var kind := Color(0.98, 0.93, 0.78)                # people
		if n is String:
			kind = YOU_COL if n == "you" else UI.GOLD if world.sim.s.towns.has(n) else Color(0.75, 0.6, 1.0)
		c.draw_circle(p, 12.0 if n is String and n == "you" else 8.0, Color(0, 0, 0, 0.8))
		c.draw_circle(p, 10.0 if n is String and n == "you" else 6.0, kind)
		if typeof(n) == typeof(_node) and n == _node:
			c.draw_arc(p, 14.0, 0, TAU, 28, Color.WHITE, 2.0)
		var nm: String = world.sim.karma_name(n)
		if n is int:
			nm = nm.get_slice(" ", 0)
		var w := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		c.draw_string_outline(font, p + Vector2(-w * 0.5, 23), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0, 0, 0, 0.9))
		c.draw_string(font, p + Vector2(-w * 0.5, 23), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)


# ------------------------------------------------------------------ time

func _time_page() -> void:
	var sc := ScrollContainer.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	sc.add_child(v)
	var sim = world.sim
	_para(v, "Your dimensions", 20, UI.GOLD)
	for i in world.dims.size():
		var d: Dictionary = world.dims[i]
		var here: bool = i == world.cur
		var b: Array = sim.s.bench if here else d.bench
		_era(v, "%s, %d%s" % [d.name, sim.year() if here else d.year, "  (you are here)" if here else ""], sim.AGES[int(sim.s.age) if here else int(d.age)], b, "" if here else "Go back", func(): _hop(world.hop_dim.bind(i)),
			"" if here or i == 0 else "Let it go", func(): world.close_dim(i); show_tab("time"))
	_para(v, "Go ahead in this dimension", 20, UI.GOLD)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	for y in [1, 5, 25]:
		_link(row, "%d year%s on" % [y, "s" if y > 1 else ""], func(): _ahead(y)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_para(v, "People will be born, move and die while you are gone. There is no way back to the years you skip.", 14, UI.DIM)
	_para(v, "Open another age", 20, UI.GOLD)
	_para(v, "The past as it was before you. Whatever you change there grows into a dimension of its own, and you can compare them all here.", 14, UI.DIM)
	var ages: Dictionary = Data.table("history").ages
	for k in ages:
		var bench := []
		for r in Data.table("history").hist:
			if int(r[0]) <= (int(k) - sim.START_YEAR) * 12:
				bench = r.slice(3)
		_era(v, k, sim.AGES[int(ages[k].age)], bench, "Go there", func(): _hop(world.hop_to.bind(k)))


## One line per time: name, the eight benchmarks as small bars, a button.
func _era(v: VBoxContainer, name: String, age: String, bench: Array, go: String, cb: Callable, other := "", cb2 := Callable()) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.card_box(UI.TEAL, go == ""))
	v.add_child(card)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	card.add_child(h)
	var n := VBoxContainer.new()
	n.custom_minimum_size.x = 210
	h.add_child(n)
	n.add_child(UI.label(name, 18))
	n.add_child(UI.label(age, 14, UI.DIM))
	var c := Control.new()
	c.custom_minimum_size = Vector2(200, 52)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(c)
	c.draw.connect(func():
		var font := c.get_theme_default_font()
		var w: float = c.size.x / 8.0
		for i in mini(bench.size(), 8):
			var x := i * w
			c.draw_rect(Rect2(x + 2, 20, w - 10, 8), Color(1, 1, 1, 0.10))
			c.draw_rect(Rect2(x + 2, 20, (w - 10) * float(bench[i]) / 100.0, 8), YOU_COL)
			c.draw_string(font, Vector2(x + 2, 14), "%d" % roundi(bench[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UI.TEXT)
			c.draw_string(font, Vector2(x + 2, 45), world.sim.BENCH[i], HORIZONTAL_ALIGNMENT_LEFT, w - 4, 12, UI.DIM))
	for b in [[other, cb2, UI.DIM], [go, cb, UI.GOLD]]:
		if b[0] != "":
			var q := _link(h, b[0], b[1], b[2], 16)
			q.custom_minimum_size = Vector2(120, 40)
			q.clip_text = false
			q.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _hop(go: Callable) -> void:
	_veil.visible = true
	_root.visible = false
	_hop_l.text = "Between dimensions"
	var tw := create_tween()
	_veil.modulate.a = 0.0
	tw.tween_property(_veil, "modulate:a", 1.0, 0.45)
	tw.tween_callback(func(): _hop_l.text = go.call())
	tw.tween_interval(1.6)
	tw.tween_property(_veil, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func():
		_veil.visible = false
		close())


func _ahead(years: int) -> void:
	_veil.visible = true
	_veil.modulate.a = 1.0
	_root.visible = false
	world.hop_ahead(years)


func _process(_delta: float) -> void:
	if not _veil.visible:
		return
	_veil.queue_redraw()
	if world and not world.hop.is_empty():
		_hop_l.text = str(world.sim.date())
		if world.hop.left <= 0:
			_hop_l.text = str(world.sim.date())
	elif world and _root.visible == false and is_open and _hop_l.text == str(world.sim.date()):
		_hop_l.text += " "
		var tw := create_tween()
		tw.tween_interval(0.8)
		tw.tween_property(_veil, "modulate:a", 0.0, 0.5)
		tw.tween_callback(func():
			_veil.visible = false
			close())


## Rings rushing past.
func _draw_veil() -> void:
	var size := _veil.size
	_veil.draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.07))
	var t := Time.get_ticks_msec() / 1000.0
	for i in 26:
		var k := fposmod(i / 26.0 + t * 0.22, 1.0)
		var r := pow(k, 2.4) * size.length() * 0.62
		var mid := size * 0.5 + Vector2(sin(t * 0.7 + k * 4.0), cos(t * 0.9 + k * 3.0)) * (1.0 - k) * 60.0
		_veil.draw_arc(mid, r, t * (0.4 + i % 3 * 0.2) + i, t * (0.4 + i % 3 * 0.2) + i + 4.6, 72, Color.from_hsv(0.52 + 0.22 * k, 0.65, 1.0, k * 0.8), 1.0 + k * 5.0, true)
