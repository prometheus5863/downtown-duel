extends RefCounted
## The real-size land: heights, ground classes and satellite colour of 20 x 30 km around Haldwani. Written by tools/twin/.
## x = east, z = south, 1 unit = 1 metre, origin at Haldwani's centre. `height()` is the same smooth surface (quadratic
## B-spline over a 16 m grid) that shaders/twin/terrain.gdshader draws: everything that stands on the ground uses it.

const DIR := "res://data/twin/"
const WEB := "res://data/web/centre.town"
static var web := OS.has_feature("browser") ## the browser version of the planner (tests can set it)
static var _town := PackedByteArray()       ## its map file
static var _from := 0
static var meta: Dictionary = {}
static var h: PackedFloat32Array            ## heights, row by row from the north-west corner
static var w := 0
static var d := 0
static var step := 16.0
static var x0 := 0.0
static var z0 := 0.0
static var cls: PackedByteArray             ## ground class, 4 m grid (see CLASS)
static var cw := 0
static var tex := {}
static var sat: Image                       ## the satellite picture, for the colour of a field
static var roofs: PackedByteArray           ## r5 g6 b5 per building id, from the satellite picture
static var dirs: Array = []
static var signs := {}                      ## tile -> real names on buildings, boards beside the road
enum CLASS { YARD, GRASS, CROP, ORCHARD, FOREST, GRAVEL, WATER, PAVED, SCRUB }


static func has(name: String) -> bool:
	return (meta.size if _town.is_empty() else meta.files).has(name)


static func read(name: String) -> PackedByteArray:
	if _town.is_empty():
		return FileAccess.get_file_as_bytes(DIR + name + ".bin").decompress(int(meta.size[name]), FileAccess.COMPRESSION_DEFLATE)
	var f: Array = meta.files[name]
	var b := _town.slice(_from + int(f[0]), _from + int(f[0]) + int(f[1]))
	return b if f[1] == f[2] else b.decompress(int(f[2]), FileAccess.COMPRESSION_DEFLATE)


static func text(name: String) -> String:
	return FileAccess.get_file_as_string(DIR + name + ".json") if _town.is_empty() else read(name).get_string_from_utf8()


static func picture(name: String) -> Texture2D:
	if _town.is_empty():
		return load(DIR + name + ".png")
	var i := Image.new()
	i.load_webp_from_buffer(read(name))
	i.generate_mipmaps()
	return ImageTexture.create_from_image(i)


## The browser version has its map in one small file: first only the middle of the town, later everything (tools/plan/pack_town.py).
static func open(town: PackedByteArray) -> void:
	_town = town
	_from = 4 + town.decode_u32(0)
	meta = JSON.parse_string(town.slice(4, _from).get_string_from_utf8())
	w = 0
	signs = {}
	setup()


## whoever needed the file has read it
static func close() -> void:
	_town = PackedByteArray()


## all of the map that is there
static func area() -> Rect2:
	return Rect2(meta.area[0], meta.area[1], meta.area[2], meta.area[3])


static func setup() -> void:
	if w > 0:
		return
	if _town.is_empty():
		if web:
			var page := JavaScriptBridge.get_interface("planner") if OS.has_feature("web") else null      # there the page has fetched it (site/start.js)
			open(JavaScriptBridge.js_buffer_to_packed_byte_array(page.town.map()) if page != null else FileAccess.get_file_as_bytes(WEB))
			return
		meta = JSON.parse_string(FileAccess.get_file_as_string(DIR + "twin.json"))
	w = int(meta.w); d = int(meta.d); step = meta.step; x0 = meta.x0; z0 = meta.z0
	var raw := read("ground")
	h = raw.to_float32_array()
	tex.height = ImageTexture.create_from_image(Image.create_from_data(w, d, false, Image.FORMAT_RF, raw))
	if has("far"):
		tex.far_height = ImageTexture.create_from_image(Image.create_from_data(int(meta.far.w), int(meta.far.d), false, Image.FORMAT_RF, read("far")))
		tex.far_sat = picture("far_sat")
	cw = int(meta.cw)
	cls = read("cls")
	tex.cls = ImageTexture.create_from_image(Image.create_from_data(cw, int(meta.cd), false, Image.FORMAT_R8, cls))
	tex.sat = picture("sat")
	sat = tex.sat.get_image()
	if sat.is_compressed():
		sat.decompress()
	roofs = read("roofs")
	dirs = meta.dirs
	var b := PackedByteArray()
	for v in dirs:
		b.append(int(v))
	tex.dirs = ImageTexture.create_from_image(Image.create_from_data(int(meta.dw), b.size() / int(meta.dw), false, Image.FORMAT_R8, b))
	var s: Dictionary = JSON.parse_string(text("signs"))
	for k in ["signs", "boards"]:
		for v in s[k]:
			var t := Vector2i(floori(v[0] / 256.0), floori(v[1] / 256.0))
			if not signs.has(t):
				signs[t] = {"signs": [], "boards": []}
			signs[t][k].append(v)


static func height(x: float, z: float) -> float:
	var u := clampf((x - x0) / step, 1.0, w - 2.001)
	var v := clampf((z - z0) / step, 1.0, d - 2.001)
	var i := int(u + 0.5)
	var j := int(v + 0.5)
	var a := u - i
	var b := v - j
	var ax := 0.5 * (0.5 - a) * (0.5 - a)
	var cx := 0.5 * (0.5 + a) * (0.5 + a)
	var bx := 1.0 - ax - cx
	var az := 0.5 * (0.5 - b) * (0.5 - b)
	var cz := 0.5 * (0.5 + b) * (0.5 + b)
	var k := (j - 1) * w + i - 1
	var m := k + w
	var n := m + w
	return az * (ax * h[k] + bx * h[k + 1] + cx * h[k + 2]) + (1.0 - az - cz) * (ax * h[m] + bx * h[m + 1] + cx * h[m + 2]) \
		+ cz * (ax * h[n] + bx * h[n + 1] + cx * h[n + 2])


static func roof(id: int) -> Color:
	var c := roofs.decode_u16(id * 2) if id * 2 + 1 < roofs.size() else 0x8410
	return Color((c >> 11) / 31.0, (c >> 5 & 63) / 63.0, (c & 31) / 31.0).srgb_to_linear()


static func normal(x: float, z: float) -> Vector3:
	return Vector3(height(x - 2.0, z) - height(x + 2.0, z), 4.0, height(x, z - 2.0) - height(x, z + 2.0)).normalized()


static func ground(x: float, z: float) -> int:
	var i := floori((x - float(meta.area[0])) / 4.0)               # not x0: the height grid begins two cells earlier
	var k := floori((z - float(meta.area[1])) / 4.0) * cw + i
	return cls[k] if i >= 0 and i < cw and k >= 0 and k < cls.size() else 1


static func mixh(a: int, b: int, c: int) -> int:
	var x := ((a & 0xffffffff) * 374761393 + (b & 0xffffffff) * 668265263 + (c & 0xffffffff) * 2246822519) & 0xffffffff
	x = ((x ^ (x >> 13)) * 1274126177) & 0xffffffff
	return x ^ (x >> 16)


## The field plot at a point, the same as shaders/twin/parcel.gdshaderinc: [metres to its border, crop, id, row direction]
## crops: 0 ploughed, 1 ripe paddy, 2 low green crop, 3 sugarcane, 4 stubble
static func parcel(x: float, z: float) -> Array:
	var cx: float = meta.area[0]
	var cz: float = meta.area[1]
	var bx := floori((x - cx) / 512.0)
	var bz := floori((z - cz) / 512.0)
	var hb := mixh(bx, bz, 7)
	var at := bz * int(meta.dw) + bx
	var a := deg_to_rad((dirs[at] if at >= 0 and at < dirs.size() else 0.0) + (90.0 if hb & 1 else 0.0))
	var o := Vector2(cx + (bx + 0.5) * 512.0, cz + (bz + 0.5) * 512.0)
	var ax := Vector2(cos(a), sin(a))
	var ay := Vector2(-ax.y, ax.x)
	var p := Vector2(x, z) - o
	var q := Vector2(p.dot(ax), p.dot(ay))
	var wide := 20.0 + 18.0 * ((hb >> 1) & 255) / 255.0
	var l := 52.0 + 60.0 * ((hb >> 9) & 255) / 255.0
	var row := floori(q.y / wide)
	var off := (mixh(row, hb, 11) & 255) / 255.0 * l
	var c := floori((q.x + off) / l)
	var id := mixh(row, c, hb)
	var u := q.x + off - c * l
	var v := q.y - row * wide
	var edge := minf(minf(minf(u, l - u), minf(v, wide - v)), 256.0 - maxf(absf(p.x), absf(p.y)))
	var m := o + ax * ((c + 0.5) * l - off) + ay * ((row + 0.5) * wide)
	var s := sat.get_pixel(clampi(int((m.x - cx) / float(meta.area[2]) * sat.get_width()), 0, sat.get_width() - 1), clampi(int((m.y - cz) / float(meta.area[3]) * sat.get_height()), 0, sat.get_height() - 1)).srgb_to_linear()
	var g := (s.g - 0.5 * (s.r + s.b)) / (s.r + s.g + s.b + 0.0001)
	var r := (id & 255) / 255.0
	var k := 0
	if g > 0.30:
		k = 3 if r < 0.45 else 2
	elif g > 0.17:
		k = 2 if r < 0.5 else (1 if r < 0.85 else 3)
	elif g > 0.07:
		k = 1 if r < 0.5 else (4 if r < 0.8 else 0)
	else:
		k = 0 if r < 0.6 else 4
	return [edge, k, id, a]


static func inside(x: float, z: float, margin := 0.0) -> bool:
	return x > x0 + margin and z > z0 + margin and x < x0 + (w - 1) * step - margin and z < z0 + (d - 1) * step - margin
