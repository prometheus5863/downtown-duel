extends RefCounted
## The browser version: its tiles are built by site/town.js, on threads of the browser's own and with the same sums as tile.gd. This asks the page for
## them (site/start.js, planner.town) and turns the bytes that come back into meshes and plants for world.gd.

const FORMAT := Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_INDEX | 1 << 35           # the last: version 2 of the layout, normals behind the corners
const OWN := {"walls": Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2 | Mesh.ARRAY_FORMAT_CUSTOM0 | (Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT),
	"roofs": Mesh.ARRAY_FORMAT_COLOR, "signs": Mesh.ARRAY_FORMAT_TEX_UV, "roads": Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2, "wires": Mesh.ARRAY_FORMAT_TEX_UV}
var town: JavaScriptObject


## null where no page does this: on Windows and in tests
static func find() -> RefCounted:
	if not OS.has_feature("web"):
		return null
	var p := JavaScriptBridge.get_interface("planner")
	if p == null or p.town == null:
		return null
	var b := new()
	b.town = p.town
	return b


func ask(k: Vector2i, level: int) -> void:
	town.ask(k.x, k.y, level)


## the whole map in place of its middle: the page fetches it and gives it to its threads. call(its bytes), with nothing in it if it can't be had
func whole(path: String, tree: SceneTree, call: Callable) -> void:
	town.all(path)
	while String(town.state()) == "coming":
		await tree.process_frame
	call.call(JavaScriptBridge.js_buffer_to_packed_byte_array(town.map()) if String(town.state()) == "there" else PackedByteArray())


## the next finished tile, {} = none yet
func take() -> Dictionary:
	var r = town.next()
	return {} if r == null else read(Vector2i(int(r.x), int(r.z)), int(r.level), String(r.head), JavaScriptBridge.js_buffer_to_packed_byte_array(r.bytes))


## head: {"shapes": {name: [corners, indices, where the corners begin, their own numbers, the indices, end, box from (3), to (3)]},
## "many": {name: [how many, where]}, "plants": [[kind, how many, where]]}. A plant has 20 numbers: place (12), white (4), its own (4), see shade.gd many()
static func read(k: Vector2i, level: int, head: String, b: PackedByteArray) -> Dictionary:
	var h: Dictionary = JSON.parse_string(head)
	var out := {"k": k, "level": level, "plants": []}
	for n: String in h.shapes:
		var s: Array = h.shapes[n]
		var low := Vector3(s[6], s[7], s[8])
		var m := ArrayMesh.new()
		m.set("_surfaces", [{"primitive": Mesh.PRIMITIVE_TRIANGLES, "format": FORMAT | OWN[n], "vertex_count": int(s[0]), "vertex_data": b.slice(int(s[2]), int(s[3])), "attribute_data": b.slice(int(s[3]), int(s[4])),
			"index_count": int(s[1]), "index_data": b.slice(int(s[4]), int(s[4]) + int(s[1]) * (2 if s[0] <= 65536 else 4)), "aabb": AABB(low, Vector3(s[9], s[10], s[11]) - low)}])
		out[n] = m
	for n: String in h.many:
		out[n] = b.slice(int(h.many[n][1]), int(h.many[n][1]) + int(h.many[n][0]) * 48).to_float32_array()
	for p: Array in h.plants:
		out.plants.append([int(p[0]), b.slice(int(p[2]), int(p[2]) + int(p[1]) * 80).to_float32_array()])
	return out
