extends RefCounted
## Things that tell you where you are: temple towers, mosque and gurdwara domes, petrol pumps, place name boards, real names on buildings.
## Positions and names come from OpenStreetMap (data/twin/signs.json); the shapes are ours.

const Geo := preload("res://scripts/twin/geo.gd")
const Tile := preload("res://scripts/twin/tile.gd")
const Shade := preload("res://scripts/twin/shade.gd")
static var font: SystemFont
static var cache := {}


static func setup() -> void:
	if font:
		return
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Nirmala UI", "Noto Sans Devanagari", "Arial"])
	font.font_weight = 700
	for k in ["temple", "mosque", "gurdwara", "church", "fuel", "board"]:
		cache[k] = _build(k)


static func _build(k: String) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := Color(0.74, 0.71, 0.65)
	var gold := Color(0.75, 0.52, 0.12)
	match k:
		"temple":
			var saff := Color(0.76, 0.34, 0.10)
			_ring(s, [[2.3, 0.0], [2.3, 0.5], [2.0, 0.5], [2.0, 3.6], [2.35, 3.6], [2.35, 3.9]], 4, white)
			_ring(s, [[2.0, 3.9], [2.02, 4.8], [1.85, 6.0], [1.5, 7.3], [1.0, 8.4], [0.55, 9.0]], 12, saff, 0.10)
			_ring(s, [[0.75, 9.0], [0.85, 9.2], [0.7, 9.4], [0.2, 9.5], [0.34, 9.75], [0.24, 10.0], [0.05, 10.2], [0.02, 10.8]], 12, gold)
			_flag(s, 10.8, Color(0.85, 0.30, 0.05))
		"mosque":
			_ring(s, [[1.9, 0.0], [1.9, 4.6], [2.3, 5.2], [2.35, 6.0], [1.9, 7.0], [1.1, 7.7], [0.2, 8.2], [0.05, 9.2]], 16, Color(0.72, 0.76, 0.70))
			for q in [Vector3(3.4, 0, 3.4), Vector3(-3.4, 0, 3.4)]:
				_ring(s, [[0.5, 0.0], [0.45, 10.0], [0.75, 10.1], [0.75, 10.6], [0.4, 10.7], [0.4, 12.0], [0.5, 12.4], [0.02, 13.6]], 10, Color(0.70, 0.74, 0.68), 0.0, q)
		"gurdwara":
			_ring(s, [[2.6, 0.0], [2.6, 5.0], [2.9, 5.2], [2.2, 5.3], [2.5, 6.2], [2.4, 7.2], [1.6, 8.3], [0.5, 9.0], [0.2, 9.6], [0.02, 10.4]], 16, white)
			for q in [Vector3(3.2, 0, 3.2), Vector3(-3.2, 0, 3.2), Vector3(3.2, 0, -3.2), Vector3(-3.2, 0, -3.2)]:
				_ring(s, [[0.7, 0.0], [0.7, 6.0], [0.8, 6.8], [0.5, 7.5], [0.02, 8.2]], 10, white, 0.0, q)
			_ring(s, [[0.10, 0.0], [0.07, 16.0]], 8, Color(0.80, 0.45, 0.08), 0.0, Vector3(5.5, 0, 0))
		"church":
			_ring(s, [[1.6, 0.0], [1.6, 8.0], [1.8, 8.0], [0.05, 12.0]], 4, white)
			_box(s, Vector3(0, 12.0, 0), Vector3(0.08, 1.6, 0.08), Color(0.3, 0.3, 0.3))
			_box(s, Vector3(0, 12.9, 0), Vector3(0.45, 0.15, 0.08), Color(0.3, 0.3, 0.3))
		"fuel":
			for q in [Vector3(-3.6, 0, 0), Vector3(3.6, 0, 0)]:
				_box(s, q, Vector3(0.25, 5.0, 0.25), white)
				_box(s, q + Vector3(0, 0, 0), Vector3(0.8, 0.18, 2.4), Color(0.45, 0.44, 0.42))
				for z in [-1.3, 1.3]:
					_box(s, q + Vector3(0, 0.18, z), Vector3(0.4, 1.7, 0.28), Color(0.60, 0.10, 0.08))
					_box(s, q + Vector3(0.0, 1.1, z), Vector3(0.42, 0.45, 0.2), Color(0.06, 0.07, 0.08))
			_box(s, Vector3(0, 5.0, 0), Vector3(6.4, 0.9, 4.4), white)
			_box(s, Vector3(0, 5.1, 0), Vector3(6.45, 0.35, 4.45), Color(0.62, 0.16, 0.08))
		"board":
			for x in [-1.0, 1.0]:
				_box(s, Vector3(x, -0.3, 0), Vector3(0.05, 3.2, 0.05), Color(0.45, 0.45, 0.46))
			_box(s, Vector3(0, 1.9, 0.07), Vector3(1.35, 1.0, 0.03), Color(0.02, 0.22, 0.10))
	s.generate_normals()
	return s.commit()


static func _ring(s: SurfaceTool, prof: Array, n: int, c: Color, ribs := 0.0, o := Vector3.ZERO) -> void:
	for i in prof.size() - 1:
		for j in n:
			var a0 := TAU * (j + 0.5) / n
			var a1 := TAU * (j + 1.5) / n
			var k0 := 1.0 + ribs * (1.0 if j % 2 else -1.0)
			var k1 := 1.0 - ribs * (1.0 if j % 2 else -1.0)
			var p := [Vector3(cos(a0) * prof[i][0] * k0, prof[i][1], sin(a0) * prof[i][0] * k0), Vector3(cos(a1) * prof[i][0] * k1, prof[i][1], sin(a1) * prof[i][0] * k1),
				Vector3(cos(a1) * prof[i + 1][0] * k1, prof[i + 1][1], sin(a1) * prof[i + 1][0] * k1), Vector3(cos(a0) * prof[i + 1][0] * k0, prof[i + 1][1], sin(a0) * prof[i + 1][0] * k0)]
			s.set_smooth_group(-1)
			s.set_color(c)
			for q in [0, 1, 2, 0, 2, 3]:
				s.add_vertex(p[q] + o)


static func _box(s: SurfaceTool, o: Vector3, h: Vector3, c: Color) -> void:
	var p := []
	for y in [0.0, h.y]:
		for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			p.append(o + Vector3(q.x * h.x, y, q.y * h.z))
	s.set_smooth_group(-1)
	s.set_color(c)
	for f in [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [4, 5, 6, 7], [0, 3, 2, 1]]:
		for q in [0, 1, 2, 0, 2, 3]:
			s.add_vertex(p[f[q]])


static func _flag(s: SurfaceTool, y: float, c: Color) -> void:
	s.set_smooth_group(-1)
	s.set_color(c)
	for q in [Vector3(0, y, 0), Vector3(1.0, y - 0.25, 0), Vector3(0, y - 0.6, 0), Vector3(0, y, 0), Vector3(0, y - 0.6, 0), Vector3(1.0, y - 0.25, 0)]:
		s.add_vertex(q)


const LOOK := {"bank": [0x123f8c, 0xffffff], "atm": [0x123f8c, 0xffffff], "pharmacy": [0x0c6b3c, 0xffffff], "hospital": [0xf4f4f4, 0xb31414], "clinic": [0xf4f4f4, 0x0c5a8c], "doctors": [0xf4f4f4, 0x0c5a8c], "school": [0xf0d64a, 0x7a1414],
	"college": [0x14305c, 0xffffff], "university": [0x14305c, 0xffffff], "restaurant": [0x9c1c14, 0xffe9a0], "fast_food": [0xd4541a, 0xffffff], "hotel": [0x2a1a3c, 0xf4d47a], "fuel": [0xe8e4da, 0xb3261e], "place_of_worship": [0xc45a14, 0xffffff],
	"police": [0x9c1414, 0xffffff], "government": [0x1c4a2a, 0xffffff]}


static var board_mat: ShaderMaterial
static var dark := false                              ## after nightfall the names shine (light.gd)


## Everything named in a tile. close = with lettering
static func place(n: Node3D, k: Vector2i, close: bool, mat: Material) -> void:
	var here: Dictionary = Geo.signs.get(k, {})
	for a in here.get("signs", []):
		var yaw := deg_to_rad(a[2])
		var out := Vector3(sin(yaw), 0, cos(yaw))
		var base := Geo.height(a[8], a[9]) + 0.35
		var p := Vector3(a[0] - k.x * 256.0, base, a[1] - k.y * 256.0)
		var type: String = a[7]
		if type == "fuel" and a[4] == 0:
			_put(n, "fuel", p + out * 9.0 - Vector3(0, 0.3, 0), yaw, mat)
		elif type == "place_of_worship":
			_put(n, {"muslim": "mosque", "sikh": "gurdwara", "christian": "church"}.get(a[10], "temple"), p - out * 3.2 - Vector3(0, 0.6, 0), yaw, mat)
		if not close:
			continue
		var c: Array = LOOK.get(type, [[0xb3261e, 0xffffff], [0x14408f, 0xffe25a], [0xf2c21a, 0x8c1414], [0x0f7a86, 0xffffff], [0xffffff, 0x14408f], [0x7a1650, 0xffe9a8]][hash(a[5]) % 6])
		var w := maxf(a[3], 1.6)
		var h := 0.8 if type != "school" and type != "hospital" else 1.0
		var air := Tile.balcony(int(a[11]), int(a[12]), int(a[13]), a[14], a[15])
		var off := 0.08                                     # on the wall, on the edge of the shade over the shutters, or on the front of a balcony
		if air.x > 0.0 and a[16] < air.y and a[4] + 1 < a[13]:
			off = air.x + 0.12
		elif int(a[12]) == 1 and a[4] == 0:
			off = 1.04
		var o := p + out * off + Vector3(0, 2.84 + a[4] * 3.1, 0)
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w, h, 0.08)
		b.mesh = bm
		if board_mat == null:
			board_mat = ShaderMaterial.new()
			board_mat.shader = load("res://shaders/twin/board.gdshader")
		b.material_override = board_mat
		b.set_instance_shader_parameter("paint", Color.hex(c[0] << 8 | 0xff).darkened(0.12))
		b.position = o + Vector3(0, h * 0.5, 0)
		b.rotation.y = yaw
		b.visibility_range_end = 260.0
		n.add_child(b)
		var two: bool = a[6] != "" and a[6] != a[5]
		_text(n, a[5], o + out * 0.05 + Vector3(0, h * (0.66 if two else 0.5), 0), yaw, w * 0.94, h * (0.5 if two else 0.7), Color.hex(c[1] << 8 | 0xff))
		if two:
			_text(n, a[6], o + out * 0.05 + Vector3(0, h * 0.24, 0), yaw, w * 0.9, h * 0.34, Color.hex(c[1] << 8 | 0xff))
	if close:
		for a in here.get("boards", []):
			var yaw := deg_to_rad(a[2])
			var p := Vector3(a[0] - k.x * 256.0, Geo.height(a[0], a[1]), a[1] - k.y * 256.0)
			_put(n, "board", p, yaw, mat)
			var out := Vector3(sin(yaw), 0, cos(yaw))
			var two: bool = a[4] != "" and a[4] != a[3]
			_text(n, a[3], p + out * 0.105 + Vector3(0, 2.62 if two else 2.4, 0), yaw, 2.5, 0.36, Color.WHITE)
			if two:
				_text(n, a[4], p + out * 0.105 + Vector3(0, 2.18, 0), yaw, 2.5, 0.36, Color.WHITE)


static func _put(n: Node3D, kind: String, p: Vector3, yaw: float, mat: Material) -> void:
	var i := MeshInstance3D.new()
	i.mesh = cache[kind]
	i.material_override = mat
	i.position = p
	i.rotation.y = yaw
	n.add_child(i)
	Shade.cast(i)


static func _text(n: Node3D, t: String, p: Vector3, yaw: float, w: float, h: float, c: Color) -> void:
	var l := Label3D.new()
	l.text = t
	l.font = font
	l.font_size = 48
	l.outline_size = 0
	l.modulate = c
	l.shaded = not dark and not Shade.on
	l.add_to_group("twin_text")
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var s := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 48)
	l.pixel_size = minf(w / maxf(s.x, 1.0), h / s.y * 1.25)
	l.position = p
	l.rotation.y = yaw
	l.visibility_range_end = 110.0
	n.add_child(l)
