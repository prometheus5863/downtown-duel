extends SceneTree
## Turns the town's people (assets/people, scripts/twin/person.gd) into crowd figures for scripts/plan/crowd.gd: assets/plan/figures.res
## with one mesh per outfit and level of detail, and all motions as a texture of bone matrices. Run after changing those people:
##   godot --headless --path . -s tools/plan/make_figures.gd
const Person := preload("res://scripts/twin/person.gd")
const FPS := 18.0
## outfit: [body, clothes, hair]
const OUTFITS := [
	["man", [], ["Hair_SimpleParted"]],
	["man", [], ["Hair_Buzzed", "Hair_Beard"]],
	["man", ["Kurta"], ["Hair_SimpleParted"]],
	["woman", ["Saree", "Pallu"], ["Hair_Buns"]],
	["woman", ["Kameez", "Dupatta"], ["Hair_Long"]],
	["man", [], ["Hair_Buzzed"]],                               # boy
	["woman", ["Kameez"], ["Hair_Buns"]],                       # girl
	["man", ["Kurta", "Lungi", "Gamchha"], ["Hair_Buzzed", "Hair_Beard"]],
	["woman", ["Saree", "Pallu"], ["Hair_Long"]],
]
const CLIPS := ["Walk", "Walk_Formal", "Jog_Fwd", "Idle", "Idle_Talking", "Sitting_Idle", "Dance"]
const TRIS := [5200, 1300, 300]


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	Person.setup()
	var m: Node3D = Person.rig.instantiate()
	root.add_child(m)
	await process_frame
	var skel: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var bones := skel.get_bone_count()
	var bind: Array[Transform3D] = []                       # inverse rest of the rig
	for b in bones:
		bind.append(skel.get_bone_global_rest(b).affine_inverse())
	var out := Resource.new()
	# motions
	var rows := PackedFloat32Array()
	var clips := {}
	var at := 0
	var to_root := m.global_transform.affine_inverse() * skel.global_transform
	for c: String in CLIPS:
		if not ap.has_animation(c):
			print("no motion ", c)
			continue
		var l := ap.get_animation(c).length
		var k := maxi(int(round(l * FPS)), 1)
		clips[c] = [at, k, l]
		ap.play(c)
		for f in k:
			ap.seek(l * f / k, true)
			ap.advance(0.0)
			var pose: Array[Transform3D] = []
			for b in bones:
				pose.append(skel.get_bone_global_pose(b))
			if c == "Idle":
				_relax(skel, pose)
			for b in bones:
				var t := to_root * pose[b] * bind[b]
				for r in 3:
					rows.append_array([t.basis.x[r], t.basis.y[r], t.basis.z[r], t.origin[r]])
			at += 1
	var img := Image.create_from_data(bones * 3, at, false, Image.FORMAT_RGBAF, rows.to_byte_array())
	img.convert(Image.FORMAT_RGBAH)
	out.set_meta("bones", img)
	out.set_meta("clips", clips)
	print(bones, " bones, ", at, " poses")
	var meshes := []
	for o: Array in OUTFITS:
		var all := {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "c": PackedColorArray(), "b": PackedInt32Array(), "w": PackedFloat32Array(), "i": PackedInt32Array()}
		var body: Node = Person.src[o[0]].instantiate()
		for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			if String(mi.name) in ["Body", "Eyes", "Eyebrows"] + o[1]:
				if String(mi.name) in ["Eyes", "Eyebrows"]:
					continue
				_add(all, mi, skel, bind, -1.0)
		body.free()
		for h: String in o[2]:
			var s: Node = Person.src[h].instantiate()
			for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
				_add(all, mi, skel, bind, 1.0)
			s.free()
		var lods := []
		for tris: int in TRIS.slice(1):
			lods.append(_mesh(all, _thin(all, tris * 3)))
		body = Person.src[o[0]].instantiate()               # only the closest level has a face
		for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			if String(mi.name) in ["Eyes", "Eyebrows"]:
				_add(all, mi, skel, bind, 0.9 if mi.name == "Eyes" else 0.96, false)
		body.free()
		lods.push_front(_mesh(all, _thin(all, TRIS[0] * 3)))
		lods.append(_far(skel, o))
		var n := []
		for q: ArrayMesh in lods:
			n.append(q.surface_get_array_index_len(0) / 3)
		print(o[0], " ", o[1], " ", o[2], "  triangles ", n)
		meshes.append(lods)
	out.set_meta("meshes", meshes)
	print("saved: ", ResourceSaver.save(out, "res://assets/plan/figures.res", ResourceSaver.FLAG_COMPRESS))
	quit()


## the library's idle stance is a fighter's: put the feet together and let the arms hang
func _relax(skel: Skeleton3D, pose: Array[Transform3D]) -> void:
	for s: float in [-1.0, 1.0]:
		var e := "_l" if s > 0 else "_r"
		for q: Array in [["thigh", "foot", 0.095, 0.4], ["upperarm", "hand", 0.255, 0.55]]:
			var top := skel.find_bone(q[0] + e)
			var end := pose[skel.find_bone(q[1] + e)].origin
			var from := pose[top].origin
			var side := signf(from.x)
			var want := Vector3(side * q[2], end.y, end.z * q[3])
			want.y = from.y - sqrt(maxf(from.distance_squared_to(end) - Vector2(want.x - from.x, want.z - from.z).length_squared(), 0.0))
			var r := Quaternion((end - from).normalized(), (want - from).normalized())
			var t := Transform3D(Basis(), from) * Transform3D(Basis(r), Vector3.ZERO) * Transform3D(Basis(), -from)
			for b in skel.get_bone_count():
				var p := b
				while p >= 0 and p != top:
					p = skel.get_bone_parent(p)
				if p == top:
					pose[b] = t * pose[b]


func _add(all: Dictionary, mi: MeshInstance3D, skel: Skeleton3D, bind: Array[Transform3D], piece: float, puff := true) -> void:
	for s in mi.mesh.get_surface_count():
		var a: Array = mi.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var col = a[Mesh.ARRAY_COLOR]
		var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var per := bo.size() / v.size()
		# which bone of the rig each bind means, and how its rest pose differs from the rig's
		var bone := PackedInt32Array()
		var fix: Array[Transform3D] = []
		for k in mi.skin.get_bind_count():
			var b := skel.find_bone(mi.skin.get_bind_name(k)) if mi.skin.get_bind_name(k) != &"" else mi.skin.get_bind_bone(k)
			bone.append(maxi(b, 0))
			fix.append(bind[maxi(b, 0)].affine_inverse() * mi.skin.get_bind_pose(k))
		var o: int = all.v.size()
		var soft := {}                                       # one direction per place, so that seams stay closed when hair is moved
		if piece > 0.95 and puff:
			for i in v.size():
				var key := (v[i] * 5000.0).round()
				soft[key] = soft.get(key, Vector3.ZERO) + fix[bo[i * per]].basis * nn[i]
		for i in v.size():
			var p := Vector3.ZERO
			var n := Vector3.ZERO
			var best := []
			for k in per:
				if we[i * per + k] > 0.001:
					best.append([we[i * per + k], bo[i * per + k]])
			best.sort_custom(func(x, y): return x[0] > y[0])
			best = best.slice(0, 4)
			var sum := 0.0
			for q in best:
				sum += q[0]
			for q in best:
				p += fix[q[1]] * v[i] * (q[0] / sum)
				n += fix[q[1]].basis * nn[i] * (q[0] / sum)
			var part: float = piece if piece >= 0.0 else (col[i].b if col != null and col.size() > i else 0.0)
			if part > 0.95 and p.y > 1.45 and puff:                     # hair stands off the head, else the scalp shows through when there are fewer triangles
				p += Vector3(soft[(v[i] * 5000.0).round()]).normalized() * 0.007
			elif part < 0.05 and p.y > 1.60 and (p.y > 1.70 or p.z < 0.01) and absf(p.x) < 0.075:
				p = Vector3(0, 1.62, 0.0) + (p - Vector3(0, 1.62, 0.0)) * 0.90
			elif part > 0.55 and part < 0.85 and p.y < 0.95:   # a saree falls straight down
				var k := lerpf(1.0, 0.66, clampf((0.95 - p.y) / 0.85, 0.0, 1.0))
				p.x *= k
				p.z = (p.z - 0.01) * lerpf(1.0, k, 0.75) + 0.01
			all.v.append(p)
			all.n.append(n.normalized())
			all.uv.append(uv[i] if uv.size() > 0 else Vector2.ZERO)
			all.c.append(Color(clampf(p.z * 2.5 + 0.5, 0, 1), 0.0, part))
			for k in 4:
				all.b.append(bone[best[k][1]] if k < best.size() else 0)
				all.w.append(best[k][0] / sum if k < best.size() else 0.0)
		for i in a[Mesh.ARRAY_INDEX]:
			all.i.append(o + i)


## fewer triangles
func _thin(all: Dictionary, target: int) -> PackedInt32Array:
	if all.i.size() <= target:
		return all.i
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = all.v
	a[Mesh.ARRAY_NORMAL] = all.n
	a[Mesh.ARRAY_INDEX] = all.i
	var st := SurfaceTool.new()
	st.create_from_arrays(a)
	var best: PackedInt32Array = all.i
	for e: float in [0.02, 0.06, 0.15, 0.4, 1.0]:
		var got := st.generate_lod(e, target)
		if got.size() > 0 and got.size() < best.size():
			best = got
		if best.size() <= target * 1.2:
			break
	return best


func _mesh(all: Dictionary, idx: PackedInt32Array) -> ArrayMesh:
	var map := {}
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c := PackedColorArray()
	var bo := PackedByteArray()
	var we := PackedByteArray()
	var out := PackedInt32Array()
	for i in idx:
		if not map.has(i):
			map[i] = v.size()
			v.append(all.v[i])
			n.append(all.n[i])
			uv.append(all.uv[i])
			uv2.append(Vector2(all.v[i].x, all.v[i].y))
			c.append(all.c[i])
			var left := 255
			for k in 4:
				var w := mini(roundi(all.w[i * 4 + k] * 255.0), left)
				left -= w
				bo.append(all.b[i * 4 + k])
				we.append(w)
			we[we.size() - 4] += left
		out.append(map[i])
	return _pack(v, n, uv, uv2, c, bo, we, out)


func _pack(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, uv2: PackedVector2Array, c: PackedColorArray, bo: PackedByteArray, we: PackedByteArray, idx: PackedInt32Array) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_CUSTOM0] = bo
	a[Mesh.ARRAY_CUSTOM1] = we
	a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	return m


## a handful of boxes for people far away: torso, head, legs, arms, and a skirt for long clothes
func _far(skel: Skeleton3D, o: Array) -> ArrayMesh:
	var q := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "b": PackedByteArray(), "w": PackedByteArray(), "i": PackedInt32Array(), "s": skel}
	var long: bool = o[1].size() > 0
	var saree: bool = "Saree" in o[1] or "Lungi" in o[1]
	_tube(q, [[Vector3(0, 0.90, 0), 0.155, 0.10, "pelvis"], [Vector3(0, 1.12, 0), 0.135, 0.095, "spine_02"], [Vector3(0, 1.40, 0), 0.185, 0.10, "spine_03"], [Vector3(0, 1.50, 0), 0.07, 0.06, "neck_01"]], 0.4 if long else 0.0, 6, false)
	_tube(q, [[Vector3(0, 1.50, 0.01), 0.05, 0.06, "Head"], [Vector3(0, 1.58, 0.02), 0.075, 0.09, "Head"], [Vector3(0, 1.66, 0.015), 0.08, 0.095, "Head"]], 0.0, 5, false)
	_tube(q, [[Vector3(0, 1.655, 0.0), 0.085, 0.10, "Head"], [Vector3(0, 1.74, -0.005), 0.055, 0.065, "Head"]], 1.0, 5, true)
	for s: float in [-1.0, 1.0]:
		var e := "_l" if s > 0 else "_r"
		_tube(q, [[Vector3(s * 0.09, 0.92, 0), 0.085, 0.09, "thigh" + e], [Vector3(s * 0.10, 0.48, 0), 0.06, 0.065, "calf" + e], [Vector3(s * 0.105, 0.05, 0.03), 0.045, 0.075, "calf" + e]], 0.0, 4, false)
		_arm(q, s, e)
	if long:
		_tube(q, [[Vector3(0, 1.02, 0), 0.15, 0.11, "pelvis"], [Vector3(0, 0.62, 0), 0.17, 0.14, "legs"], [Vector3(0, 0.08 if saree else 0.45, 0), 0.175 if saree else 0.20, 0.15, "legs"]], 0.8 if saree else 0.4, 6, false)
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	for p: Vector3 in q.v:
		uv2.append(Vector2(p.x, p.y))
		uv.append(Vector2(0.5, 0.5))
	return _pack(q.v, q.n, uv, uv2, q.c, q.b, q.w, q.i)


func _bone(q: Dictionary, name_: String, s: float) -> Array:
	if name_ == "legs":                                      # a skirt follows both legs
		return [[_bone(q, "thigh_l", s)[0][0], 128 if s >= 0 else 60], [_bone(q, "thigh_r", s)[0][0], 60 if s >= 0 else 128], [_bone(q, "pelvis", s)[0][0], 67]]
	var b: int = q.s.find_bone(name_)
	if b < 0:
		push_error("no bone " + name_)
	return [[maxi(b, 0), 255]]


func _tube(q: Dictionary, rings: Array, piece: float, k: int, cap: bool) -> void:
	var first: int = q.v.size()
	for r: Array in rings:
		for i in k:
			var a := TAU * (i + 0.5) / k
			var p: Vector3 = r[0] + Vector3(sin(a) * r[1], 0, cos(a) * r[2])
			q.v.append(p)
			q.n.append(Vector3(sin(a) / r[1], 0.0, cos(a) / r[2]).normalized())
			q.c.append(Color(clampf(p.z * 2.5 + 0.5, 0, 1), 0, piece))
			var w := _bone(q, r[3], p.x)
			for j in 4:
				q.b.append(w[j][0] if j < w.size() else 0)
				q.w.append(w[j][1] if j < w.size() else 0)
	for j in rings.size() - 1:
		for i in k:
			var a := first + j * k + i
			var b := first + j * k + (i + 1) % k
			q.i.append_array([a, a + k, b, b, a + k, b + k])
	if cap:
		var t := first + (rings.size() - 1) * k
		for i in range(1, k - 1):
			q.i.append_array([t, t + i + 1, t + i])


func _arm(q: Dictionary, s: float, e: String) -> void:
	var first: int = q.v.size()
	for r: Array in [[0.17, 0.055, "upperarm"], [0.44, 0.042, "lowerarm"], [0.76, 0.03, "hand"]]:
		for c: Vector2 in [Vector2(0, 1), Vector2(0.87, -0.5), Vector2(-0.87, -0.5)]:
			var p := Vector3(s * r[0], 1.40 + c.x * r[1], c.y * r[1])
			q.v.append(p)
			q.n.append(Vector3(0, c.x, c.y))
			q.c.append(Color(clampf(p.z * 2.5 + 0.5, 0, 1), 0, 0.0))
			var w := _bone(q, r[2] + e, s)
			for j in 4:
				q.b.append(w[j][0] if j < w.size() else 0)
				q.w.append(w[j][1] if j < w.size() else 0)
	for j in 2:
		for i in 3:
			var a := first + j * 3 + i
			var b := first + j * 3 + (i + 1) % 3
			q.i.append_array([a, a + 3, b, b, a + 3, b + 3] if s < 0 else [a, b, a + 3, b, b + 3, a + 3])
