extends RefCounted
## The street network around a point, read from the packed lines: for traffic, for pedestrians, to name the street you're on and to land on a road.

const Geo := preload("res://scripts/twin/geo.gd")
const Tile := preload("res://scripts/twin/tile.gd")
const T := 256.0
static var names: Array = []
static var places: Array = []
static var cache := {}                        ## tile -> [{kind, flags, w, name, p: PackedVector2Array}]
static var shops := {}                        ## tile -> PackedVector2Array of shop buildings
static var walls := {}                        ## tile -> buildings, see built()
static var ends := {}                         ## quantised end point -> [[way, at its end]]


static func setup() -> void:
	if names.is_empty():
		var p: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/twin/places.json"))
		names = p.names
		places = p.places


static func tile(world: Node, k: Vector2i) -> Array:
	if cache.has(k):
		return cache[k]
	var out := []
	var s: Vector2i = world._span("lines", k)
	var d: PackedByteArray = world.data.lines
	var at := s.x
	while at < s.y:
		var w := {"kind": d.decode_u8(at), "flags": d.decode_u8(at + 1), "w": d.decode_u16(at + 2) * 0.01, "name": d.decode_u16(at + 4), "p": PackedVector2Array(), "len": 0.0}
		var n := d.decode_u16(at + 6)
		at += 12
		for i in n:
			w.p.append(Vector2(k) * T + Vector2(d.decode_s16(at) * 0.0625, d.decode_s16(at + 2) * 0.0625))
			at += 4
			if i > 0:
				w.len += w.p[i].distance_to(w.p[i - 1])
		if w.kind <= 8 and w.len > 1.0:
			out.append(w)
			for e in [[0, w.p[0]], [1, w.p[n - 1]]]:
				var q := _key(e[1])
				if not ends.has(q):
					ends[q] = []
				ends[q].append([w, e[0]])
	cache[k] = out
	return out


## where the shops of a tile stand
static func shops_in(world: Node, k: Vector2i) -> PackedVector2Array:
	if shops.has(k):
		return shops[k]
	var out := PackedVector2Array()
	var s: Vector2i = world._span("buildings", k)
	var d: PackedByteArray = world.data.buildings
	var at := s.x
	while at < s.y:
		if d.decode_u8(at) == 1 and d.decode_u8(at + 3) <= Tile.now:
			out.append(Vector2(k) * T + Vector2(d.decode_s16(at + 12) * 0.0625, d.decode_s16(at + 14) * 0.0625))
		at += 12 + d.decode_u8(at + 2) * 4
	shops[k] = out
	return out


## every building of a tile: {kind, floors, id, named, fronts, ring (world, first side faces the street), box, base}
static func built(world: Node, k: Vector2i) -> Array:
	if walls.has(k):
		return walls[k]
	var out := []
	var s: Vector2i = world._span("buildings", k)
	var d: PackedByteArray = world.data.buildings
	var at := s.x
	while at < s.y:
		if d.decode_u8(at + 3) > Tile.now:                 # not built yet
			at += 12 + d.decode_u8(at + 2) * 4
			continue
		var b := {"kind": d.decode_u8(at), "floors": d.decode_u8(at + 1) & 15, "id": d.decode_u32(at + 8), "named": d.decode_u16(at + 4), "fronts": d.decode_u16(at + 6)}
		var n := d.decode_u8(at + 2)
		var ring := PackedVector2Array()
		at += 12
		for i in n:
			ring.append(Vector2(k) * T + Vector2(d.decode_s16(at) * 0.0625, d.decode_s16(at + 2) * 0.0625))
			at += 4
		var r := Rect2(ring[0], Vector2.ZERO)
		for p in ring:
			r = r.expand(p)
		b.ring = ring
		b.box = r
		out.append(b)
	walls[k] = out
	return out


## does this spot lie inside a building?
static func built_on(world: Node, p: Vector2) -> bool:
	var c := Vector2i(floori(p.x / T), floori(p.y / T))
	for k: Vector2i in [c, c + Vector2i(-1 if p.x - c.x * T < T * 0.5 else 1, 0), c + Vector2i(0, -1 if p.y - c.y * T < T * 0.5 else 1)]:
		for b: Dictionary in built(world, k):
			if b.box.has_point(p) and Geometry2D.is_point_in_polygon(p, b.ring):
				return true
	return false


## how high the ground floor lies (the same rule as tile.gd)
static func base_of(b: Dictionary) -> float:
	if not b.has("base"):
		var high := -1e9
		for p: Vector2 in b.ring:
			high = maxf(high, Geo.height(p.x, p.y))
		b.base = high + (0.35 if b.kind != 3 else 0.1)
	return b.base


## buildings whose walls are within r metres: [[distance, building, side], ...], nearest first
static func buildings_near(world: Node, p: Vector2, r: float) -> Array:
	var out := []
	var c := Vector2i(floori(p.x / T), floori(p.y / T))
	for z in range(-1, 2):
		for x in range(-1, 2):
			var k := c + Vector2i(x, z)
			if absf(p.x - clampf(p.x, k.x * T, k.x * T + T)) > r + 40.0 or absf(p.y - clampf(p.y, k.y * T, k.y * T + T)) > r + 40.0:
				continue
			for b: Dictionary in built(world, k):
				if not b.box.grow(r).has_point(p):
					continue
				var best := 1e9
				var side := 0
				for i in b.ring.size():
					var d := Geometry2D.get_closest_point_to_segment(p, b.ring[i], b.ring[(i + 1) % b.ring.size()]).distance_to(p)
					if d < best:
						best = d
						side = i
				if best < r:
					out.append([best, b, side])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out


## how many shops stand within r metres
static func busy(world: Node, p: Vector2, r := 45.0) -> int:
	var n := 0
	var c := Vector2i(floori(p.x / T), floori(p.y / T))
	for z in range(-1, 2):
		for x in range(-1, 2):
			for q in shops_in(world, c + Vector2i(x, z)):
				if q.distance_squared_to(p) < r * r:
					n += 1
	return n


static func _key(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x / 1.5), roundi(p.y / 1.5))


## ways that begin or end where this one stops: [[way, 0 if we enter at its start else 1]]
static func onward(p: Vector2, not_way: Dictionary) -> Array:
	var out := []
	var c := _key(p)
	for z in range(-1, 2):
		for x in range(-1, 2):
			for e in ends.get(c + Vector2i(x, z), []):
				if not is_same(e[0], not_way):
					out.append(e)
	return out


## the closest street: {way, d (distance), p (point), dir, seg}
static func near(world: Node, x: float, z: float, most := 6, rings := 1) -> Dictionary:
	var p := Vector2(x, z)
	var c := Vector2i(floori(x / T), floori(z / T))
	var best := {"d": 1e9}
	for r in range(0, rings + 1):
		for j in range(-r, r + 1):
			for i in range(-r, r + 1):
				if maxi(absi(i), absi(j)) != r:
					continue
				for w in tile(world, c + Vector2i(i, j)):
					if w.kind > most:
						continue
					for s in w.p.size() - 1:
						var q := Geometry2D.get_closest_point_to_segment(p, w.p[s], w.p[s + 1])
						var d := q.distance_to(p)
						if d < best.d:
							best = {"way": w, "d": d, "p": q, "dir": (w.p[s + 1] - w.p[s]).normalized(), "seg": s}
		if best.d < r * T:
			break
	return best


## names of where you are: [quarter or village, street]
static func where(world: Node, x: float, z: float) -> Array:
	var best := 1e9
	var name_ := ""
	for a in places:
		if a[2] == "place" and a[3] != "city":
			var reach: float = {"town": 2.2, "suburb": 1.3, "village": 1.4}.get(a[3], 1.0)
			var d := Vector2(a[0] - x, a[1] - z).length() / reach
			if d < best:
				best = d
				name_ = a[4] if a[4] != "" else a[5]
	var stones := 0                                     # out of town: what lies around you
	var trees := 0
	for i in 8:
		var q := Vector2(x, z) + Vector2.from_angle(TAU * i / 8.0) * 45.0
		var c := Geo.ground(q.x, q.y)
		stones += 1 if c == Geo.CLASS.GRAVEL or c == Geo.CLASS.WATER else 0
		trees += 1 if c == Geo.CLASS.FOREST else 0
	if stones > 4:
		name_ = "Gaula river bed" if x > 2000.0 and x < 4600.0 and z > -5500.0 else "River bed"
	elif trees > 5:
		name_ = ("Forest near %s" % name_) if best < 2500.0 else "Forest"
	var s := near(world, x, z, 6)
	return [name_, names[s.way.name] if s.d < 14.0 and s.way.name > 0 else ""]


## the streets round a town as a graph, for people who walk somewhere: {astar, r, at}
static func graph(world: Node, at: Vector2, r := 340.0) -> AStar2D:
	var g := AStar2D.new()
	var ids := {}
	var c := Vector2i(floori(at.x / T), floori(at.y / T))
	var n := int(r / T) + 1
	for z in range(-n, n + 1):
		for x in range(-n, n + 1):
			for w: Dictionary in tile(world, c + Vector2i(x, z)):
				var last := -1
				for p: Vector2 in w.p:
					var k := _key(p)
					if not ids.has(k):
						ids[k] = ids.size()
						g.add_point(ids[k], p)
					if last >= 0 and last != ids[k]:
						g.connect_points(last, ids[k])
					last = ids[k]
	return g


## corners of the way from a to b along the streets, kept to their left edge
static func route(g: AStar2D, a: Vector2, b: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	if g == null or g.get_point_count() < 2 or a.distance_to(b) < 14.0:
		return out
	var p := g.get_point_path(g.get_closest_point(a), g.get_closest_point(b))
	for i in p.size():
		var d := (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]).normalized()
		out.append(p[i] + Vector2(d.y, -d.x) * 1.9)
	# don't walk back to the first corner if it lies behind
	while out.size() > 1 and a.distance_to(out[1]) < out[0].distance_to(out[1]):
		out.remove_at(0)
	return out
