"""Everyday people for the streets: takes the CC0 Universal Base Characters bodies, smooths and loosens them where cloth goes, and adds
kurta skirts, saree skirts and a pallu, all on the same 65 bones. -> assets/people/{man,woman}.gltf. Colours, hems, sleeves, checks come from
shaders/twin/people.gdshader, which reads UV2 = rest position (x, y) and COLOR = z * 2.5 + 0.5, 1, piece."""
import json, os, struct, numpy as np
A = os.path.join(os.path.dirname(__file__), "..", "..", "assets"); CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}; NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
def acc(g, b, i):
    a = g["accessors"][i]; v = g["bufferViews"][a["bufferView"]]; t = CT[a["componentType"]]; n = NC[a["type"]]; off = v.get("byteOffset", 0) + a.get("byteOffset", 0); st = v.get("byteStride", 0)
    if st and st != n * np.dtype(t).itemsize: return np.stack([np.frombuffer(b, t, n, off + k * st) for k in range(a["count"])])
    return np.frombuffer(b, t, n * a["count"], off).reshape(-1, n)
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def make(src, out, body_node, woman):
    g = json.load(open(f"{A}/characters/{src}.gltf")); b = open(f"{A}/characters/{src}.bin", "rb").read(); node = {n.get("name"): n for n in g["nodes"]}; me = g["meshes"][node[body_node]["mesh"]]["primitives"][0]; at = me["attributes"]
    P, N, UV, J, W = (acc(g, b, at[k]).astype(np.float64) for k in ("POSITION", "NORMAL", "TEXCOORD_0", "JOINTS_0", "WEIGHTS_0")); J = J.astype(int); W = W / W.sum(1, keepdims=True); I = acc(g, b, me["indices"]).reshape(-1, 3).astype(int)
    names = [g["nodes"][j]["name"] for j in g["skins"][0]["joints"]]; cls = np.array([1.0 if any(k in n for k in ("arm", "hand", "index", "middle", "pinky", "ring", "thumb")) else 0.5 if any(k in n for k in ("thigh", "calf", "foot", "ball")) else 0.25 if n in ("Head", "neck_01") else 0.0 for n in names])
    part = cls[J[np.arange(len(P)), W.argmax(1)]]; x, y, z = P.T; key = np.unique(np.round(P, 4), axis=0, return_inverse=True)[1].ravel(); m = key.max() + 1
    def weld(q): s = np.zeros((m, q.shape[1])); np.add.at(s, key, q); return s / np.bincount(key, minlength=m)[:, None]
    Q = weld(P); E = np.unique(np.sort(np.concatenate([key[I[:, [0, 1]]], key[I[:, [1, 2]]], key[I[:, [2, 0]]]]), axis=1), axis=0); deg = np.bincount(E.ravel(), minlength=m)[:, None]; qp = weld(part[:, None])[:, 0]
    def lap(q): s = np.zeros_like(q); np.add.at(s, E[:, 0], q[E[:, 1]]); np.add.at(s, E[:, 1], q[E[:, 0]]); return s / np.maximum(deg, 1)
    def normals(q): f = key[I]; c = np.cross(q[f[:, 1]] - q[f[:, 0]], q[f[:, 2]] - q[f[:, 0]]); s = np.zeros_like(q); [np.add.at(s, f[:, k], c) for k in range(3)]; return s / np.maximum(np.linalg.norm(s, axis=1, keepdims=True), 1e-9)
    qx, qy = np.abs(Q[:, 0]), Q[:, 1].copy(); neck = (1.465 if woman else 1.525) - 0.6 * Q[:, 2]          # the collar is a plane tilted forward
    ay, az = (1.418, -0.055) if woman else (1.455, -0.067); arm = (qx > (0.165 if woman else 0.215)) & (qy > 1.25)
    cloth = np.where(arm, 1 - ss(0.56, 0.63, qx), np.where(qy < 0.95, ss(0.07, 0.13, qy), np.where(qx < 0.15, ss(0.0, 0.035, neck - qy), 1.0)))
    for _ in range(26 if not woman else 12): Q = Q + (lap(Q) - Q) * 0.6 * cloth[:, None]
    # hang: shirt straight from the chest, trousers as wide tubes
    t = ~arm; chest = np.abs(Q[t & (abs(qy - 1.28) < 0.03) & (qx < 0.2), 0]).max()
    for yy in np.arange(0.86, 1.26, 0.01):
        s = t & (abs(qy - yy) < 0.0051)
        if s.sum() > 4: k = max(1.0, (0.97 if not woman else 0.80) * chest / max(np.abs(Q[s, 0]).max(), 0.05)); zc = (Q[s, 2].max() + Q[s, 2].min()) / 2; Q[s, 0] *= k; Q[s, 2] = zc + (Q[s, 2] - zc) * min(1.0 + (k - 1) * 0.7, 1.25)
    for side in (1, -1):
        for yy in np.arange(0.06, 0.86, 0.01):
            s = (qp > 0.4) & (qp < 0.6) & (abs(qy - yy) < 0.0051) & (Q[:, 0] * side > 0)
            if s.sum() > 4: c = np.array([(Q[s, 0].max() + Q[s, 0].min()) / 2, (Q[s, 2].max() + Q[s, 2].min()) / 2]); d = Q[s][:, [0, 2]] - c; r = np.hypot(*d.T); want = np.interp(yy, [0.06, 0.5, 0.86], [0.076, 0.084, 0.098] if not woman else [0.070, 0.078, 0.10]); f = np.clip(r, want, want * 1.10) if yy > 0.09 else r; f = f + (r - f) * ss(0.76, 0.86, yy); Q[np.where(s)[0][:, None], [0, 2]] = c + d * (f / np.maximum(r, 1e-4))[:, None]
    # sleeves: tubes round the arm bone, sloping shoulders
    d = Q[:, 1:] - [ay, az]; r = np.hypot(*d.T); hi = np.interp(qx, [0.20, 0.30, 0.45, 0.60, 0.66], [0.080, 0.062, 0.054, 0.047, 0.043] if not woman else [0.068, 0.050, 0.044, 0.038, 0.036]); f = np.clip(r, hi * 0.86, hi); s = arm & (qx < 0.62)
    Q[s, 1:] = ([ay, az] + d * (f / np.maximum(r, 1e-4))[:, None])[s]
    line = np.interp(np.abs(Q[:, 0]), [0.08, 0.15, 0.22, 0.30, 0.6], [1.575, 1.532, 1.505, 1.497, 1.49] if not woman else [1.51, 1.478, 1.458, 1.45, 1.445]); s = (cloth > 0.3) & (Q[:, 1] > line); Q[s, 1] = line[s]
    for _ in range(5): Q = Q + (lap(Q) - Q) * 0.5 * cloth[:, None]
    n = normals(Q); infl = np.where(arm, 0.010, np.where(qy < 0.95, 0.008, 0.013)); Q = Q + n * (infl * cloth)[:, None]; n = normals(Q)
    P2 = Q[key]; N2 = np.where((cloth[key] > 0.02)[:, None], n[key], N); front = (N[:, 2] > 0).astype(float); prim = [dict(name="Body", P=P2, N=N2, UV=UV, U2=P2[:, :2], C=np.c_[np.clip(P2[:, 2] * 2.5 + 0.5, 0, 1), np.ones_like(x), np.zeros_like(x), np.ones_like(x)], J=J, W=W, I=I, mat=0)]
    ji = {k: i for i, k in enumerate(names)}
    def near(q, k=6):
        d = ((q[:, None] - P2[None]) ** 2).sum(2); i = np.argpartition(d, k, axis=1)[:, :k]; w = 1 / (np.take_along_axis(d, i, 1) + 1e-4); return i, w / w.sum(1, keepdims=True)
    def bones(rows):                                    # list of {bone: weight} -> 4 joints
        j = np.zeros((len(rows), 4), int); w = np.zeros((len(rows), 4))
        for r, d in enumerate(rows):
            for c, (k, v) in enumerate(sorted(d.items(), key=lambda a: -a[1])[:4]): j[r, c] = ji[k]; w[r, c] = v
        return j, w / w.sum(1, keepdims=True)
    def skirt(name, y0, y1, flare, pleats, piece):
        rows, seg = 15, 48; ph = np.arange(seg + 1) / seg * 2 * np.pi; V, U = [], []
        def ext(yy): s = (np.abs(P2[:, 0]) < 0.23) & (abs(P2[:, 1] - yy) < 0.02); return np.abs(P2[s, 0]).max(), P2[s, 2].max(), P2[s, 2].min()
        ref = [ext(v) for v in np.linspace(y0, max(y0 - 0.28, y1), 6)]; a0, zf, zb = (max(r[0] for r in ref), max(r[1] for r in ref), min(r[2] for r in ref))
        for r in range(rows):
            t = r / (rows - 1); yy = y0 + (y1 - y0) * t; e = ext(yy) if yy > 0.86 else None; k = min(t * (y0 - y1) / (y0 - 0.90), 1.0) ** 1.5; aa = (e[0] if e and k < 1 else a0) * (1 - k) + a0 * k; ff = (e[1] if e and k < 1 else zf) * (1 - k) + zf * k; bb = (e[2] if e and k < 1 else zb) * (1 - k) + zb * k
            w = 1 + flare * t; pl = pleats * t * (0.5 + 0.5 * np.cos(ph * 14)) * np.exp(-((ph - np.pi / 2) / 0.55) ** 2) + pleats * 0.35 * t * np.sin(ph * 9 + 1)
            c, s = np.cos(ph), np.sin(ph); g_ = 0.004 + 0.014 * min(t * 5, 1.0); X = (aa + g_) * w * np.sign(c) * abs(c) ** 0.9 * (1 + pl); Z = np.where(s > 0, (ff + g_) * s, -(bb - g_) * s) * w * (1 + pl); V.append(np.c_[X, np.full(seg + 1, yy), Z]); U.append(np.c_[ph / 6.2832, np.full(seg + 1, t)])
        V, U = np.concatenate(V), np.concatenate(U); tri = [];
        for r in range(rows - 1):
            for s in range(seg): a = r * (seg + 1) + s; tri += [[a, a + 1, a + seg + 1], [a + 1, a + seg + 2, a + seg + 1]]
        tri = np.array(tri); nn = np.zeros_like(V); c = np.cross(V[tri[:, 1]] - V[tri[:, 0]], V[tri[:, 2]] - V[tri[:, 0]]); [np.add.at(nn, tri[:, k], c) for k in range(3)]
        nn[np.arange(0, len(V), seg + 1)] += nn[np.arange(seg, len(V), seg + 1)]; nn[np.arange(seg, len(V), seg + 1)] = nn[np.arange(0, len(V), seg + 1)]; nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9)
        if (nn * (V * [1, 0, 1])).sum() < 0: nn = -nn; tri = tri[:, ::-1]
        w = []
        for q in V:
            s = float(ss(-0.10, 0.10, q[0])); k = float(ss(0.98, 0.72, q[1])) * 0.92; kn = float(ss(0.55, 0.30, q[1])) * 0.75; up = float(ss(0.99, 1.12, q[1])); w.append({"spine_01": up * (1 - k), "pelvis": (1 - up) * (1 - k) + 1e-3, "thigh_l": k * s * (1 - kn) + kn * 0.0, "thigh_r": k * (1 - s) * (1 - kn), "calf_l": k * s * kn, "calf_r": k * (1 - s) * kn})
        j, wt = bones(w); prim.append(dict(name=name, P=V, N=nn, UV=U, U2=V[:, :2], C=np.c_[np.clip(V[:, 2] * 2.5 + 0.5, 0, 1), np.ones(len(V)), np.full(len(V), piece), np.ones(len(V))], J=j, W=wt, I=tri, mat=0))
    def strip(name, pts, wide, piece, lift=0.02):      # cloth laid over the body along a path
        pts = np.array(pts, float); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]; n_ = 40; t = np.linspace(0, d[-1], n_); C = np.c_[[np.interp(t, d, pts[:, k]) for k in range(3)]].T; m_ = 9; V, U = [], []
        for i in range(n_):
            tan = C[min(i + 1, n_ - 1)] - C[max(i - 1, 0)]; tan /= np.linalg.norm(tan); out_ = np.array([C[i][0] * 0.6, 0.15, C[i][2]]); out_ /= np.linalg.norm(out_); sd = np.cross(tan, out_); sd /= np.linalg.norm(sd)
            for s in range(m_): V.append(C[i] + sd * (s / (m_ - 1) - 0.5) * wide * (1.0 if piece != 0.6 else 0.8 + 0.3 * i / n_)); U.append((s / (m_ - 1), t[i] / d[-1]))
        V = np.array(V); idx, w = near(V, 8); base = (P2[idx] * w[..., None]).sum(1); nn = (N2[idx] * w[..., None]).sum(1); nn /= np.linalg.norm(nn, axis=1, keepdims=True); V = base + nn * lift; V[:, 1] = V[:, 1]; G = V.reshape(n_, m_, 3)
        for _ in range(4): G[1:-1] = G[1:-1] * 0.5 + (G[:-2] + G[2:]) * 0.25; G[:, 1:-1] = G[:, 1:-1] * 0.6 + (G[:, :-2] + G[:, 2:]) * 0.2
        V = G.reshape(-1, 3) + nn * 0.006; tri = []
        for i in range(n_ - 1):
            for s in range(m_ - 1): a = i * m_ + s; tri += [[a, a + 1, a + m_], [a + 1, a + m_ + 1, a + m_]]
        tri = np.array(tri); jj = np.zeros((len(V), len(names))); [np.add.at(jj, (np.arange(len(V)), J[idx[:, k], c]), w[:, k] * W[idx[:, k], c]) for k in range(idx.shape[1]) for c in range(4)]; o = np.argsort(-jj, axis=1)[:, :4]; wt = np.take_along_axis(jj, o, 1); wt /= wt.sum(1, keepdims=True)
        prim.append(dict(name=name, P=V, N=nn, UV=np.array(U), U2=V[:, :2], C=np.c_[np.clip(V[:, 2] * 2.5 + 0.5, 0, 1), np.ones(len(V)), np.full(len(V), piece), np.ones(len(V))], J=o, W=wt, I=tri, mat=0))
    if woman:
        skirt("Saree", 0.985, 0.035, 0.10, 0.09, 0.8); skirt("Kameez", 1.10, 0.50, 0.14, 0.03, 0.4); strip("Pallu", [(-0.13, 0.95, 0.10), (-0.05, 1.10, 0.12), (0.05, 1.25, 0.13), (0.10, 1.38, 0.07), (0.11, 1.43, 0.0), (0.11, 1.38, -0.08), (0.09, 1.20, -0.12), (0.08, 1.0, -0.11), (0.08, 0.86, -0.12)], 0.21, 0.6)
        strip("Dupatta", [(-0.11, 0.98, 0.11), (-0.10, 1.25, 0.13), (-0.08, 1.40, 0.06), (-0.06, 1.42, -0.05), (0.0, 1.40, -0.08), (0.06, 1.42, -0.05), (0.08, 1.40, 0.06), (0.10, 1.25, 0.13), (0.11, 0.98, 0.11)], 0.10, 0.6)
    else: skirt("Kurta", 1.10, 0.50, 0.08, 0.02, 0.4); skirt("Lungi", 0.985, 0.14, 0.02, 0.03, 0.8); strip("Gamchha", [(-0.12, 1.12, 0.13), (-0.10, 1.35, 0.11), (-0.08, 1.47, 0.03), (0.0, 1.47, -0.08), (0.08, 1.47, 0.03), (0.10, 1.35, 0.11), (0.12, 1.12, 0.13)], 0.11, 0.6)
    # write: keep skeleton, eyes, brows; replace the body
    for nm in ("Eyes", "Eyebrows"):
        q = g["meshes"][node[nm]["mesh"]]["primitives"][0]; aa = q["attributes"]; prim.append(dict(name=nm, P=acc(g, b, aa["POSITION"]).astype(float), N=acc(g, b, aa["NORMAL"]).astype(float), UV=acc(g, b, aa["TEXCOORD_0"]).astype(float), J=acc(g, b, aa["JOINTS_0"]).astype(int), W=acc(g, b, aa["WEIGHTS_0"]).astype(float), I=acc(g, b, q["indices"]).reshape(-1, 3), mat=1 if nm == "Eyes" else 2))
    ibm = acc(g, b, g["skins"][0]["inverseBindMatrices"]).astype(np.float32); buf = bytearray(); views, accs = [], []
    def put(a, ty, tgt=None):
        while len(buf) % 4: buf.append(0)
        a = np.ascontiguousarray(a); v = {"buffer": 0, "byteOffset": len(buf), "byteLength": a.nbytes}; tgt and v.update(target=tgt); views.append(v); buf.extend(a.tobytes()); d = {"bufferView": len(views) - 1, "componentType": {np.dtype(np.float32): 5126, np.dtype(np.uint8): 5121, np.dtype(np.uint16): 5123}[a.dtype], "count": len(a) if ty != "SCALAR" else a.size, "type": ty}
        if ty == "VEC3": d.update(min=a.min(0).tolist(), max=a.max(0).tolist())
        accs.append(d); return len(accs) - 1
    keep = [n for n in g["nodes"] if "mesh" not in n]; new = {id(n): i for i, n in enumerate(keep)}; old = [id(n) for n in g["nodes"]]; nodes = []
    for n_ in keep:
        n2 = dict(n_); ch = [new[old[c]] for c in n_.get("children", []) if old[c] in new]; n2.pop("children", None)
        if ch: n2["children"] = ch
        nodes.append(n2)
    root = next(i for i, q in enumerate(nodes) if q.get("name") == "Armature"); meshes = []
    for p in prim:
        a = {"POSITION": put(p["P"].astype(np.float32), "VEC3", 34962), "NORMAL": put(p["N"].astype(np.float32), "VEC3", 34962), "TEXCOORD_0": put(p["UV"].astype(np.float32), "VEC2", 34962)}
        if "U2" in p: a["TEXCOORD_1"] = put(p["U2"].astype(np.float32), "VEC2", 34962); a["COLOR_0"] = put(p["C"].astype(np.float32), "VEC4", 34962)
        a["JOINTS_0"] = put(p["J"].astype(np.uint8), "VEC4", 34962); a["WEIGHTS_0"] = put((p["W"] / p["W"].sum(1, keepdims=True)).astype(np.float32), "VEC4", 34962)
        meshes.append({"name": p["name"], "primitives": [{"attributes": a, "indices": put(p["I"].astype(np.uint16).ravel(), "SCALAR", 34963), "material": p["mat"]}]}); nodes.append({"name": p["name"], "mesh": len(meshes) - 1, "skin": 0}); nodes[root].setdefault("children", []).append(len(nodes) - 1)
    skin = {"joints": [new[old[j]] for j in g["skins"][0]["joints"]], "inverseBindMatrices": put(ibm, "MAT4")}
    json.dump({"asset": {"version": "2.0", "generator": "tools/twin/make_people.py"}, "scene": 0, "scenes": [{"nodes": [root]}], "nodes": nodes, "meshes": meshes, "skins": [skin], "materials": [{"name": "MI_Cloth"}, {"name": "MI_PeopleEyes"}, {"name": "MI_PeopleBrows"}], "accessors": accs, "bufferViews": views, "buffers": [{"uri": out + ".bin", "byteLength": len(buf)}]}, open(f"{A}/people/{out}.gltf", "w")); open(f"{A}/people/{out}.bin", "wb").write(buf); print(out, {p["name"]: (len(p["P"]), len(p["I"])) for p in prim}, "%.1f MB" % (len(buf) / 1e6))
make("Superhero_Male_FullBody", "man", "SuperHero_Male", False); make("Superhero_Female_FullBody", "woman", "Superhero_Female", True)
