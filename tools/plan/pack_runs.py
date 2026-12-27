"""The recorded events (tools/plan/record.gd, export/runs/<event>/*.raw) as small files for the browser version, read by scripts/plan/replay.gd.
  <event>.run       all but the film: length of the head (u32), the head (JSON: people, metres, pictures, files {name: [from, bytes, bytes unpacked]}), the files
  <event>-a-0.film  the film in pieces of 64 pictures (the last one of a piece is the first one of the next), -b- = the evacuation test
A piece is a picture of 2048 points a row, RGBA, packed with zstd: 32 people with 64 moments each; upper half = x, z (1/16 m, low bytes), direction, place
in the step; lower half = x, z (high bytes), what they are doing, how full it is around them.   python tools/plan/pack_runs.py [out folder] [events ...]"""
import json, os, struct, sys
from concurrent.futures import ThreadPoolExecutor
from compression import zstd
import numpy as np
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
MANY, LONG = 32, 64
HOLD = 0.15                                                # metres: whoever moves less than this from picture to picture stays where they were drawn last
pack = lambda b: zstd.compress(bytes(b), 19)


def film(raw, n, m, name, out, pool):
    a = np.memmap(raw, np.uint32, "r").reshape(-1, 2, n); k_all = len(a); rows = -(-n // MANY); jobs = []; last = None
    for piece, k0 in enumerate(range(0, max(k_all - 1, 1), LONG - 1)):
        b = np.array(a[k0:k0 + LONG]); p, w = b[:, 0], b[:, 1]; s = (w >> 16 & 7).astype(np.uint8); here = np.isin(s, (1, 2, 3, 5))
        x = np.round((p & 0xffff) / 65535.0 * m * 16).astype(np.int32); z = np.round((p >> 16) / 65535.0 * m * 16).astype(np.int32)
        f = ((w & 255) // 8 * 8 + 4).astype(np.uint8); g = ((w >> 8 & 255) // 16 * 16 + 8).astype(np.uint8); d = np.minimum((w >> 24) // 8 * 8 + 4, 255).astype(np.uint8)
        if last is not None: x[0], z[0], f[0], g[0] = last      # the same picture as at the end of the piece before
        for k in range(1, len(b)):
            q = here[k] & here[k - 1] & (np.hypot(x[k] - x[k - 1], z[k] - z[k - 1]) < HOLD * 16)
            for v in (x, z, f, g): v[k][q] = v[k - 1][q]
        last = [v[-1].copy() for v in (x, z, f, g)]
        t = np.zeros((2, rows * MANY, LONG, 4), np.uint8); o = here.T[..., None]
        lo = np.stack([(x & 255).T, (z & 255).T, f.T, g.T], -1) * o; hi = np.stack([(x >> 8).T, (z >> 8).T, s.T * here.T, d.T], -1) * o
        for h, v in ((0, lo), (1, hi)): t[h, :n, :len(b)] = v; t[h, :n, len(b):] = v[:, -1:]
        file = "%s/%s-%d.film" % (out, name, piece)
        jobs.append(pool.submit(lambda b, file: (open(file, "wb").write(pack(b))), t.tobytes(), file))
    sizes = [j.result() for j in jobs]
    return k_all, len(sizes), sum(sizes), max(sizes)


def heat(raw, m):
    """four numbers a square metre in one byte each, as heat.gdshaderinc reads them: people per m2 (average, highest) / 12, seconds too tight, person seconds (both by size)"""
    a = np.fromfile(raw, np.float32).reshape(m, m, 4); o = np.zeros((m, m, 4), np.uint8); r = lambda v: np.clip(np.round(v * 255), 0, 255).astype(np.uint8)
    o[..., 0] = r(a[..., 0] / 12); o[..., 1] = r(a[..., 1] / 12); o[..., 2] = r(np.log2(1 + a[..., 2]) / 13); o[..., 3] = r(np.log2(1 + a[..., 3] / 20) / 9); return o


def half(raw, n, use):
    """marks or ways in cells of half a metre -> of one metre, enough for a tint"""
    a = np.fromfile(raw, np.uint8); c = len(a) // (n * n); assert c * n * n == len(a), (len(a), n); a = a.reshape(n // 2, 2, n // 2, 2, c)
    a = a[:, 0, :, 0, :3].copy(); a[..., [k for k in range(3) if k not in use]] = 0; return a


def event(e, out, pool):
    d = "export/runs/%s/" % e; n = os.path.getsize(d + "who.raw") // 16; m = round((os.path.getsize(d + "ground_a.raw") // 16) ** 0.5)
    for f in os.listdir(out):
        if f.startswith(e + "-") or f == e + ".run": os.remove(out + "/" + f)
    head = {"people": n, "metres": m, "rows": -(-n // MANY)}; files = {"head": open(d + "head.raw", "rb").read(), "who": open(d + "who.raw", "rb").read()}; say = []
    for l in "ab":
        k, many, total, top = film(d + "film_%s.raw" % l, n, m, "%s-%s" % (e, l), out, pool); head[l] = k; say.append("%d pictures in %d pieces, %.1f MB, largest %d KB" % (k, many, total / 1e6, top / 1e3))
        files["heat_" + l] = heat(d + "ground_%s.raw" % l, m).tobytes()
    for q, use in (("marks", (0, 2)), ("ways", (2,))): files[q] = half(d + q + ".raw", 2 * m, use).tobytes()                    # what heat.gdshaderinc looks at
    table, body = {}, b""
    for q, b in files.items(): p = pack(b); table[q] = [len(body), len(p), len(b)]; body += p
    head["files"] = table; h = json.dumps(head, separators=(",", ":")).encode(); open("%s/%s.run" % (out, e), "wb").write(struct.pack("<I", len(h)) + h + body)
    print("%s: %d people, %d m, %.2f MB (%s)\n   film %s\n   test %s" % (e, n, m, (len(h) + len(body)) / 1e6, " ".join("%s %d KB" % (q, v[1] / 1e3) for q, v in table.items()), *say), flush=True)


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "export/site/app/runs"; os.makedirs(out, exist_ok=True)
    with ThreadPoolExecutor(12) as pool:
        for e in sys.argv[2:] or sorted(os.listdir("export/runs")): event(e, out, pool)
