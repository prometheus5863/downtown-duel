extends SceneTree
## The browser version builds its houses, streets and trees with site/town.js, the program for Windows with scripts/twin/tile.gd: it must be the same town.
## Needs node, and the map of the browser version (python tools/plan/pack_town.py); without them there is nothing to compare.
const Harness := preload("res://tests/harness.gd")
const Geo := preload("res://scripts/twin/geo.gd")
const World := preload("res://scripts/twin/world.gd")
const Builder := preload("res://scripts/twin/builder.gd")
const Shade := preload("res://scripts/twin/shade.gd")
## tiles with everything in them: bazaar, stadium, a road with a divider, the river, villages, hills; near, middle, far
const TILES := ["6,1,0", "6,1,1", "6,1,2", "5,0,0", "5,1,1", "7,2,0", "8,-1,0", "9,0,1", "-2,4,0", "3,-6,0", "0,0,0", "0,0,2", "12,-8,1", "4,9,0", "14,6,0", "-4,-7,1", "10,10,2"]
var t: Harness


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	t = Harness.new(self, 100.0)
	var out := ProjectSettings.globalize_path("user://web_town.bin")
	var said := []
	if not FileAccess.file_exists(Geo.WEB) or OS.execute("node", ["--version"], said) != 0:
		print("SKIP the browser's town: no node or no ", Geo.WEB)
		quit()
		return
	OS.execute("node", [ProjectSettings.globalize_path("res://tests/web_town.cjs"), ProjectSettings.globalize_path(Geo.WEB), out] + TILES, said, true)
	var b := FileAccess.get_file_as_bytes(out)
	t.ok(b.size() > 1000, "the browser's builder runs", "\n".join(said).left(400))
	Geo.web = true
	World.solid = false
	Shade.on = false
	var w: Node3D = World.new()
	w.set_process(false)
	root.add_child(w)
	var at := 0
	for q: String in TILES:
		if at >= b.size():
			break
		var k := q.split(",")
		var n := b.decode_u32(at)
		var head := b.slice(at + 4, at + 4 + n).get_string_from_utf8()
		at += 4 + n
		n = b.decode_u32(at)
		var theirs: Dictionary = Builder.read(Vector2i(int(k[0]), int(k[1])), int(k[2]), head, b.slice(at + 4, at + 4 + n))
		at += 4 + n
		w.done.clear()
		w._make(Vector2i(int(k[0]), int(k[1])), int(k[2]))
		_compare(q, w.done[0], theirs)
	DirAccess.remove_absolute(out)
	w.free()
	quit(1 if t.failed > 0 else 0)


func _compare(q: String, ours: Dictionary, theirs: Dictionary) -> void:
	var said := PackedStringArray()
	var all := 0
	for n: String in ["walls", "roofs", "signs", "roads", "wires"]:
		var a := _corners(ours.get(n))
		var b := _corners(theirs.get(n))
		all += a.size()
		if a.size() != b.size():
			said.append("%s: %d and %d corners" % [n, a.size(), b.size()])
			continue
		var worst := [0.0, 0.0, 0.0, 0.0]
		for i in a.size():
			for j in 4:
				worst[j] = maxf(worst[j], _far(a[i][j], b[i][j]))
		if worst[0] > 0.004 or worst[1] > 0.02 or worst[2] > 0.012 or worst[3] > 0.003:
			said.append("%s: up to %.4f m, normal %.3f, colour %.3f, own numbers %.4f apart" % ([n] + worst))
	for n: String in ["tanks", "poles", "arms", "masts"]:
		var a := PackedFloat32Array()
		for x: Transform3D in ours.get(n, []):
			a.append_array([x.basis.x.x, x.basis.y.x, x.basis.z.x, x.origin.x, x.basis.x.y, x.basis.y.y, x.basis.z.y, x.origin.y, x.basis.x.z, x.basis.y.z, x.basis.z.z, x.origin.z])
		_numbers(n, a, theirs.get(n, PackedFloat32Array()), said)
	var plants := {}
	for p: Array in ours.get("trees", []):
		plants[p[0]] = plants.get(p[0], PackedFloat32Array()) + _bare(p[2], 16)
	for n: String in ["hedges", "bushes"]:
		if ours.get(n, PackedFloat32Array()).size() > 0:
			plants[4] = plants.get(4, PackedFloat32Array()) + _bare(ours[n], 16)
	var theirs_ := {}
	for p: Array in theirs.plants:
		theirs_[p[0]] = theirs_.get(p[0], PackedFloat32Array()) + _bare(p[1], 20)
	for kind in plants:
		_numbers("plants %d" % kind, plants[kind], theirs_.get(kind, PackedFloat32Array()), said)
		all += plants[kind].size() / 16
	if theirs_.size() != plants.size():
		said.append("%d and %d kinds of plants" % [plants.size(), theirs_.size()])
	t.ok(said.is_empty(), "tile %s is the same, %d corners and plants" % [q, all], "; ".join(said))


## every corner of every triangle: [place, normal, colour, its other numbers]
func _corners(m) -> Array:
	var out := []
	if m == null:
		return out
	var a: Array = m.surface_get_arrays(0)
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	for j in (ix.size() if ix.size() > 0 else a[Mesh.ARRAY_VERTEX].size()):
		var i: int = ix[j] if ix.size() > 0 else j
		var c: Color = a[Mesh.ARRAY_COLOR][i] if a[Mesh.ARRAY_COLOR] != null else Color.WHITE
		var u: Vector2 = a[Mesh.ARRAY_TEX_UV][i] if a[Mesh.ARRAY_TEX_UV] != null else Vector2.ZERO
		var v: Vector2 = a[Mesh.ARRAY_TEX_UV2][i] if a[Mesh.ARRAY_TEX_UV2] != null else Vector2.ZERO
		var o: float = a[Mesh.ARRAY_CUSTOM0][i] if a[Mesh.ARRAY_CUSTOM0] != null else 0.0
		out.append([a[Mesh.ARRAY_VERTEX][i], a[Mesh.ARRAY_NORMAL][i] if a[Mesh.ARRAY_NORMAL] != null else Vector3.UP, c, [u.x, u.y, v.x, v.y, o]])
	return out


static func _far(a: Variant, b: Variant) -> float:
	if a is Vector3:
		return a.distance_to(b)
	if a is Color:
		return maxf(maxf(absf(a.r - b.r), absf(a.g - b.g)), maxf(absf(a.b - b.b), absf(a.a - b.a)))
	var d := 0.0
	for i in a.size():
		d = maxf(d, absf(a[i] - b[i]) / maxf(absf(a[i]), 1.0))
	return d


## the first numbers of each plant: its place; and its colour, which stands last
static func _bare(b: PackedFloat32Array, wide: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in range(0, b.size(), wide):
		out.append_array(b.slice(i, i + 12))
		out.append_array(b.slice(i + wide - 4, i + wide))
	return out


func _numbers(n: String, a: PackedFloat32Array, b: PackedFloat32Array, said: PackedStringArray) -> void:
	if a.size() != b.size():
		said.append("%s: %d and %d numbers" % [n, a.size(), b.size()])
		return
	var d := 0.0
	for i in a.size():
		d = maxf(d, absf(a[i] - b[i]))
	if d > 0.004:
		said.append("%s: %.4f apart" % [n, d])
