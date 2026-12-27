"""The map for the browser version, much smaller than data/twin: -> data/web/centre.town (the middle, part of the program) and export/site/app/all.town
(everything, fetched while people already watch). Read by scripts/twin/geo.gd open() and site/town.js.  python tools/plan/pack_town.py [folder of the site's app]
A .town file: length of the head (u32), the head (JSON: twin.json plus files {name: [from, bytes, bytes unpacked]}), then the files, packed with deflate
(the only thing every browser can unpack)."""
import io, json, os, struct, sys, zlib
import numpy as np
from PIL import Image
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
T = "data/twin/"; M = json.load(open(T + "twin.json", encoding="utf8")); T_ = 256
CENTRE = (-1536, -2560, 6144, 6144)          # x, z, width, depth: multiples of 512, the four example events are in the middle of it
EDGE = 512                                   # the last metres of the ground blend into the coarse map of the hills: nothing stands there
raw = lambda n: zlib.decompress(open(T + n + ".bin", "rb").read())


def tiles(n, box):
    """an index of tiles with records behind it -> the same with only the tiles in the box; None = everything"""
    b = raw(n); tw, td = M["tw"], M["td"]; ix = np.frombuffer(b[:4 * (tw * td + 1)], np.uint32); body = b[4 * (tw * td + 1):]
    if box is None: return b
    x0, z0, w, d = [v // T_ for v in box]; out, at = [], [0]
    for z in range(z0, z0 + d):
        for x in range(x0, x0 + w):
            i = (z - M["tz0"]) * tw + x - M["tx0"]; e = EDGE // T_
            if x0 + e <= x < x0 + w - e and z0 + e <= z < z0 + d - e: out.append(body[ix[i]:ix[i + 1]])
            else: out.append(b"")
            at.append(at[-1] + len(out[-1]))
    return np.array(at, np.uint32).tobytes() + b"".join(out)


def pack(box, path, quality, far):
    m = json.loads(json.dumps(M)); f = {}
    a = box or m["area"]; m["area"] = list(a)
    if box: m.update(tx0=a[0] // T_, tz0=a[1] // T_, tw=a[2] // T_, td=a[3] // T_)
    for n in ["lines", "buildings", "trees", "walls"]: f[n] = tiles(n, box)
    # heights to 1/16 m: the same land to the eye, a third of the bytes; two more samples all round for the smooth surface
    g = np.frombuffer(raw("ground"), np.float32).reshape(M["d"], M["w"]); s = M["step"]
    i, j = (a[0] - M["area"][0]) // s, (a[1] - M["area"][1]) // s; w, d = a[2] // s + 5, a[3] // s + 5
    g = g[j:j + d, i:i + w]; m.update(w=g.shape[1], d=g.shape[0], x0=M["x0"] + i * s, z0=M["z0"] + j * s)
    f["ground"] = (np.round(g * 16) / 16).astype(np.float32).tobytes()
    c = np.frombuffer(raw("cls"), np.uint8).reshape(M["cd"], M["cw"])[(a[1] - M["area"][1]) // 4:, (a[0] - M["area"][0]) // 4:][:a[3] // 4, :a[2] // 4]
    m.update(cw=c.shape[1], cd=c.shape[0]); f["cls"] = c.tobytes()
    q = np.array(M["dirs"]).reshape(-1, M["dw"])[(a[1] - M["area"][1]) // 512:, (a[0] - M["area"][0]) // 512:][:-(-a[3] // 512), :-(-a[2] // 512)]
    m.update(dirs=q.ravel().tolist(), dw=q.shape[1])
    if box:                                  # 65,000 roof colours are enough for the middle: number the houses anew
        b = bytearray(f["buildings"]); n = 4 * (m["tw"] * m["td"] + 1); r = np.frombuffer(raw("roofs"), np.uint16); new = {}; at = n
        f["ids"] = b""
        while at < len(b):
            k, = struct.unpack_from("<I", b, at + 8); new.setdefault(k, len(new)); at += 12 + b[at + 2] * 4
        ids = np.fromiter(new, np.uint32); print("houses", len(new), "numbers up to", int(ids.max()))
        del f["ids"]; lut = np.full(len(r), 0x8410, np.uint16); lut[ids] = r[ids]; f["roofs"] = lut.tobytes()
    else: f["roofs"] = raw("roofs")
    s_ = json.load(open(T + "signs.json", encoding="utf8"))
    if box:
        for k in ["signs", "boards"]: s_[k] = [v for v in s_[k] if a[0] + EDGE <= v[0] < a[0] + a[2] - EDGE and a[1] + EDGE <= v[1] < a[1] + a[3] - EDGE]
    f["signs"] = json.dumps(s_, ensure_ascii=False, separators=(",", ":")).encode()
    im = Image.open(T + "sat.png").convert("RGB"); k = im.width / M["area"][2]
    im = im.crop([round(v * k) for v in (a[0] - M["area"][0], a[1] - M["area"][1], a[0] - M["area"][0] + a[2], a[1] - M["area"][1] + a[3])])
    def webp(i, q): o = io.BytesIO(); i.save(o, "WEBP", quality=q, method=6); return o.getvalue()
    f["sat"] = webp(im, quality)
    if far:
        h = np.frombuffer(raw("far"), np.float32); f["far"] = (np.round(h * 2) / 2).astype(np.float32).tobytes(); i = Image.open(T + "far_sat.png").convert("RGB"); i.thumbnail((1536, 1536), Image.LANCZOS); f["far_sat"] = webp(i, 74)
        f["places"] = open(T + "places.json", "rb").read()
    head, body, at, total = {}, b"", 0, 0
    for n, b in f.items():
        p = b if n in ("sat", "far_sat") else zlib.compress(b, 9); head[n] = [at, len(p), len(b)]; body += p; at += len(p); total += len(b)
    m["files"] = head; m.pop("size", None); h = json.dumps(m, separators=(",", ":")).encode()
    os.makedirs(os.path.dirname(path), exist_ok=True); open(path, "wb").write(struct.pack("<I", len(h)) + h + body)
    print("%s: %.2f MB (%.1f unpacked)   %s" % (path, os.path.getsize(path) / 1e6, total / 1e6, "  ".join("%s %.2f" % (n, v[1] / 1e6) for n, v in head.items())))


pack(CENTRE, "data/web/centre.town", 82, True)
pack(None, (sys.argv[1] if len(sys.argv) > 1 else "export/site/app") + "/all.town", 74, False)
