// Haldwani Crowd Planner, browser version: builds the houses, streets and trees of the town, tile by tile, on threads of its own.
// The same sums as scripts/twin/tile.gd and _trees() in world.gd, which do this on Windows: whoever changes one changes the other
// (tests/test_web_town.gd compares them). In a browser Godot's own script would need a minute for what this does in two seconds.
//   in:  { town: ArrayBuffer }  the map (a .town file, tools/plan/pack_town.py)      { x, z, level, era }  a tile, 256 m to a side; era = of which map
//   out: { x, z, level, era, head, bytes }  head = what lies where in bytes; read by scripts/twin/builder.gd
"use strict";
const T = 256, TAU = Math.PI * 2, HOUSE = 0, SHOP = 1, BRICK = 2, SHED = 3, { abs, min, max, floor, ceil, sqrt, trunc, fround, hypot } = Math;
const PAINT = [[0.80, 0.77, 0.70], [0.78, 0.70, 0.52], [0.76, 0.60, 0.36], [0.72, 0.50, 0.42], [0.55, 0.66, 0.55], [0.50, 0.62, 0.70], [0.74, 0.56, 0.56], [0.62, 0.60, 0.55], [0.80, 0.78, 0.76], [0.70, 0.62, 0.68], [0.82, 0.68, 0.44], [0.58, 0.56, 0.52]];
const clamp = (v, a, b) => v < a ? a : v > b ? b : v, lerp = (a, b, t) => a + (b - a) * t, sign = v => v > 0 ? 1 : v < 0 ? -1 : 0;
const round = v => v < 0 ? -floor(-v + 0.5) : floor(v + 0.5);
const single = (a, b, t) => fround(fround(a) + fround(fround(fround(b) - fround(a)) * fround(t)));       // as Vector2.lerp() does it, where a whole number hangs on it
const mix = (a, b, t) => [lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t)];
const byte = v => { v = fround(v) * 255; return v <= 0 ? 0 : v >= 255 ? 255 : v | 0; };
const colour = (c, a) => (byte(c[0]) | byte(c[1]) << 8 | byte(c[2]) << 16 | byte(a) << 24) >>> 0;
const many = (a, k) => a.map(v => v * k);

// ------------------------------------------------------------------ the map

let M, H, W, D, STEP, X0, Z0, roofs, files = {}, signs;

async function open(town) {
  const n = new DataView(town).getUint32(0, true); M = JSON.parse(new TextDecoder().decode(new Uint8Array(town, 4, n)));
  const read = async name => {
    const [at, size, full] = M.files[name], b = new Uint8Array(town, 4 + n + at, size);
    return size === full ? b : new Uint8Array(await new Response(new Blob([b]).stream().pipeThrough(new DecompressionStream("deflate"))).arrayBuffer());
  };
  const [ground, roof, text, ...rest] = await Promise.all(["ground", "roofs", "signs", "lines", "buildings", "trees", "walls"].map(read));
  H = new Float32Array(ground.buffer); W = M.w; D = M.d; STEP = M.step; X0 = M.x0; Z0 = M.z0; roofs = new DataView(roof.buffer, roof.byteOffset, roof.byteLength);
  ["lines", "buildings", "trees", "walls"].forEach((name, i) => { files[name] = new DataView(rest[i].buffer, rest[i].byteOffset, rest[i].byteLength); });
  signs = new Map();
  for (const v of JSON.parse(new TextDecoder().decode(text)).signs) { const k = floor(v[0] / T) + "," + floor(v[1] / T); (signs.get(k) || signs.set(k, []).get(k)).push(v); }
}

function span(name, x, z) {
  x -= M.tx0; z -= M.tz0; if (x < 0 || z < 0 || x >= M.tw || z >= M.td) return [0, 0];
  const f = files[name], i = (z * M.tw + x) * 4, head = (M.tw * M.td + 1) * 4; return [f.getUint32(i, true) + head, f.getUint32(i + 4, true) + head];
}

function height(x, z) {                                                    // geo.gd height()
  const u = clamp((x - X0) / STEP, 1, W - 2.001), v = clamp((z - Z0) / STEP, 1, D - 2.001), i = trunc(u + 0.5), j = trunc(v + 0.5), a = u - i, b = v - j;
  const ax = 0.5 * (0.5 - a) * (0.5 - a), cx = 0.5 * (0.5 + a) * (0.5 + a), bx = 1 - ax - cx, az = 0.5 * (0.5 - b) * (0.5 - b), cz = 0.5 * (0.5 + b) * (0.5 + b);
  const k = (j - 1) * W + i - 1, m = k + W, n = m + W;
  return az * (ax * H[k] + bx * H[k + 1] + cx * H[k + 2]) + (1 - az - cz) * (ax * H[m] + bx * H[m + 1] + cx * H[m + 2]) + cz * (ax * H[n] + bx * H[n + 1] + cx * H[n + 2]);
}

const linear = v => v < 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
function roof(id) { const c = id * 2 + 1 < roofs.byteLength ? roofs.getUint16(id * 2, true) : 0x8410; return [linear((c >> 11) / 31), linear((c >> 5 & 63) / 63), linear((c & 31) / 31)]; }

// ------------------------------------------------------------------ dice, the same as in tile.gd and facade.gd

const dice = i => { let x = (Math.imul(i, 1103515245) + 12345) & 0x7fffffff; x = Math.imul((x >> 13) ^ x, 1274126177) & 0x7fffffff; return (x >> 7) & 0xffff; };
const rnd = i => dice(i) / 65535, seedOf = id => dice(id * 7 + 3);
const mixh = (a, b, c) => { let x = (Math.imul(a, 374761393) + Math.imul(b, 668265263) + Math.imul(c, -2048144777)) | 0; x = Math.imul(x ^ (x >>> 13), 1274126177); return (x ^ (x >>> 16)) >>> 0; };
const hk = (k, c) => (mixh(k, c, 5) & 0xffff) / 65535;

// ------------------------------------------------------------------ shapes: corners with a normal and some numbers of their own

const oct = (x, y, z) => {                                                  // a direction in two numbers, as Godot keeps it
  const s = abs(x) + abs(y) + abs(z); if (!(s > 0)) return 0x7fff7fff; x /= s; y /= s; z /= s; let u = x, v = y;
  if (z < 0) { u = (1 - abs(y)) * (x >= 0 ? 1 : -1); v = (1 - abs(x)) * (y >= 0 ? 1 : -1); }
  return (clamp(fround(fround(u * 0.5 + 0.5) * 65535), 0, 65535) | clamp(fround(fround(v * 0.5 + 0.5) * 65535), 0, 65535) << 16) >>> 0;
};
const UP = oct(0, 1, 0);

class Shape {
  constructor(words) { this.words = words; this.most = 8192; this.mostI = 16384; this.p = new Float32Array(this.most * 3); this.q = new Uint32Array(this.most); this.a = new Float32Array(this.most * words); this.u = new Uint32Array(this.a.buffer); this.i = new Uint32Array(this.mostI); this.clear(); }
  clear() { this.n = 0; this.m = 0; }
  room() {
    const big = (o, n) => { const b = new o.constructor(n); b.set(o); return b; };
    if (this.n + 64 > this.most) { this.most *= 2; this.p = big(this.p, this.most * 3); this.q = big(this.q, this.most); this.a = big(this.a, this.most * this.words); this.u = new Uint32Array(this.a.buffer); }
    if (this.m + 256 > this.mostI) { this.mostI *= 2; this.i = big(this.i, this.mostI); }
  }
  put(x, y, z, q) { const n = this.n++, k = n * 3; this.p[k] = x; this.p[k + 1] = y; this.p[k + 2] = z; this.q[n] = q; return n * this.words; }
  tri(a, b, c) { const m = this.m; this.i[m] = a; this.i[m + 1] = b; this.i[m + 2] = c; this.m = m + 3; }
}
const walls = new Shape(6), tops = new Shape(1), boards = new Shape(2), roads = new Shape(4), wires = new Shape(2);     // colour + uv + uv2 + seed | colour | uv | uv + uv2 | uv

/** a house wall or one side of a boundary wall: from a to b, from y0 (a0, b0) up to y1; vy = its lower and upper end as the shader counts them */
function wall(ax, ay0, ay1, az, bx, by0, by1, bz, v0, v1, l, q, c, l2, h2, seed) {
  const s = walls; s.room(); const n = s.n;
  for (let i = 0; i < 4; i++) {
    const far = i === 2 || i === 3, up = i === 1 || i === 2, k = s.put(far ? bx : ax, far ? (up ? by1 : by0) : (up ? ay1 : ay0), far ? bz : az, q);
    s.u[k] = c; s.a[k + 1] = far ? l : 0; s.a[k + 2] = up ? v1 : v0; s.a[k + 3] = l2; s.a[k + 4] = h2; s.a[k + 5] = seed;
  }
  s.tri(n, n + 2, n + 3); s.tri(n, n + 1, n + 2);
}

function quad(ax, ay, az, bx, by, bz, cx, cy, cz, ex, ey, ez, c) {
  const s = tops, ux = cx - ax, uy = cy - ay, uz = cz - az, vx = bx - ax, vy = by - ay, vz = bz - az, x = uy * vz - uz * vy, y = uz * vx - ux * vz, z = ux * vy - uy * vx, l = sqrt(x * x + y * y + z * z) || 1;
  s.room(); const q = oct(x / l, y / l, z / l), n = s.n;
  s.u[s.put(ax, ay, az, q)] = c; s.u[s.put(bx, by, bz, q)] = c; s.u[s.put(cx, cy, cz, q)] = c; s.u[s.put(ex, ey, ez, q)] = c; s.tri(n, n + 1, n + 2); s.tri(n, n + 2, n + 3);
}

/** a box with its own directions r and f (half sizes, level): o = middle of the foot */
function box(ox, oy, oz, rx, rz, fx, fz, up, rgb, under = false) {
  const c = colour(rgb, 1), x = [ox - rx - fx, ox + rx - fx, ox + rx + fx, ox - rx + fx], z = [oz - rz - fz, oz + rz - fz, oz + rz + fz, oz - rz + fz], y = oy + up;
  for (let i = 0; i < 4; i++) { const k = (i + 1) & 3; quad(x[k], oy, z[k], x[k], y, z[k], x[i], y, z[i], x[i], oy, z[i], c); }
  quad(x[0], y, z[0], x[1], y, z[1], x[2], y, z[2], x[3], y, z[3], c);
  if (under) quad(x[0], oy, z[0], x[3], oy, z[3], x[2], oy, z[2], x[1], oy, z[1], colour(many(rgb, 0.8), 0.8));
}

// ------------------------------------------------------------------ polygons, as Godot does them

function area(r) { let a = 0; for (let i = 0, n = r.length; i < n; i++) { const p = r[i], q = r[(i + 1) % n]; a += p[0] * q[1] - p[1] * q[0]; } return a * 0.5; }

function triangles(c) {                                                     // ears cut off one by one
  let n = c.length; const out = []; if (n < 3) return out;
  const v = [...c.keys()]; if (!(area(c) > 0)) v.reverse();
  const inside = (a, b, e, p, loose) => {
    const x = (e[0] - b[0]) * (p[1] - b[1]) - (e[1] - b[1]) * (p[0] - b[0]), y = (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]), z = (a[0] - e[0]) * (p[1] - e[1]) - (a[1] - e[1]) * (p[0] - e[0]);
    return loose ? x > 0 && z > 0 && y > 0 : x >= 0 && z >= 0 && y >= 0;
  };
  const ear = (i, j, k, loose) => {
    const a = c[v[i]], b = c[v[j]], e = c[v[k]];
    if ((loose ? -0.00001 : 0.00001) > (b[0] - a[0]) * (e[1] - a[1]) - (b[1] - a[1]) * (e[0] - a[0])) return false;
    for (let p = 0; p < n; p++) if (p !== i && p !== j && p !== k && inside(a, b, e, c[v[p]], loose)) return false;
    return true;
  };
  let loose = false, count = 2 * n;
  for (let j = n - 1; n > 2;) {
    if (count-- <= 0) { if (loose) return []; count = 2 * n; loose = true; }
    let i = j; if (n <= i) i = 0; j = i + 1; if (n <= j) j = 0; let k = j + 1; if (n <= k) k = 0;
    if (ear(i, j, k, loose)) { out.push(v[i], v[j], v[k]); v.splice(j, 1); n--; count = 2 * n; }
  }
  return out;
}

function within(x, y, r) { let c = false; for (let i = 0, j = r.length - 1; i < r.length; j = i++) if ((r[i][1] > y) !== (r[j][1] > y) && x < (r[j][0] - r[i][0]) * (y - r[i][1]) / (r[j][1] - r[i][1]) + r[i][0]) c = !c; return c; }

// ------------------------------------------------------------------ houses

let ox = 0, oz = 0, real = [], got = {};                                    // corner of the tile, real names on its houses, everything that isn't a shape

function plant(list, w, s, tall, x, y, z, r, g, b) { list.push(w, 0, s, x, 0, tall, 0, y, -s, 0, w, z, 1, 1, 1, 1, r, g, b, 1); }

function buildings(from, to, level) {
  const d = files.buildings; let at = from;
  while (at < to) {
    const kind = d.getUint8(at), floors = d.getUint8(at + 1) & 15, room = (d.getUint8(at + 1) >> 4) * 0.2, corners = d.getUint8(at + 2), fronts = d.getUint16(at + 6, true), id = d.getUint32(at + 8, true);
    at += 12; const ring = [];
    for (let i = 0; i < corners; i++, at += 4) ring.push([d.getInt16(at, true) * 0.0625, d.getInt16(at + 2, true) * 0.0625]);
    let low = 1e9, high = -1e9, mx = 0, mz = 0;
    for (const p of ring) { const y = height(ox + p[0], oz + p[1]); low = min(low, y); high = max(high, y); mx += p[0] / corners; mz += p[1] / corners; }
    const shed = kind === SHED, base = high + (shed ? 0.1 : 0.35), tall = level < 2 ? floors * 3.1 + (shed ? 1.2 : 0.9) : floors * 3.1 + 0.5, top = base + tall, rcol = roof(id);
    let paint = mix(PAINT[trunc(rnd(id * 13 + 1) * PAINT.length) % PAINT.length], [0.72, 0.70, 0.66], rnd(id * 5) * 0.3);
    if (shed) paint = many(mix(rcol, [[0.45, 0.50, 0.54], [0.30, 0.42, 0.56], [0.55, 0.54, 0.50]][id % 3], 0.35), 1.15);
    paint = [paint[0] * 0.78, paint[1] * 0.76, paint[2] * 0.72];
    const c1 = colour(paint, kind * 0.2), c0 = colour(paint, 0), seed = seedOf(id);
    for (let i = 0; i < corners; i++) {
      const a = ring[i], b = ring[(i + 1) % corners], l = hypot(b[0] - a[0], b[1] - a[1]); if (l < 0.05) continue;
      const dn = low - base - 0.6;
      wall(a[0], base + dn, base + tall, a[1], b[0], base + dn, base + tall, b[1], dn, tall, l, oct((b[1] - a[1]) / -l, 0, (a[0] - b[0]) / -l), kind !== SHOP || i === 0 || (i < 16 && fronts >> i & 1) ? c1 : c0, l, tall, seed + (i === 0 ? 65536 : 0));
    }
    const deck = level === 2 || shed ? top : top - 0.9, rc = colour(rcol, shed ? 0 : 1), tri = triangles(ring), s = tops;
    s.room(); while (s.m + tri.length + 64 > s.mostI || s.n + corners + 64 > s.most) { const n = s.n; s.n = s.most; s.room(); s.n = n; const m = s.m; s.m = s.mostI; s.room(); s.m = m; }
    const first = s.n; if (tri.length) for (const p of ring) s.u[s.put(p[0], deck, p[1], UP)] = rc;
    for (let i = 0; i < tri.length; i += 3) {
      const a = ring[tri[i]], b = ring[tri[i + 1]], c = ring[tri[i + 2]], turned = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]) < 0;
      s.tri(first + tri[i], first + tri[turned ? i + 2 : i + 1], first + tri[turned ? i + 1 : i + 2]);
    }
    if (level === 2 || shed) continue;
    parapet(ring, deck, top, paint);
    const size = abs(area(ring));
    if (level === 0) details(ring, id, kind, floors, base, deck, paint, size, fronts, room);
    if (size > 28 && kind !== BRICK) for (let k = 0, n = 1 + (size > 110) + (rnd(id * 19) > 0.6); k < n; k++) {     // water tanks
      const q = ring[(id + k * 2) % corners], x = lerp(mx, q[0], 0.5 + 0.12 * k), z = lerp(mz, q[1], 0.5 + 0.12 * k);
      if (within(x, z, ring)) { const t = rnd(id * 7 + 3) * 6, f = 0.85 + 0.4 * rnd(id * 23 + k), c = Math.cos(t) * f, e = Math.sin(t) * f; got.tanks.push(c, 0, e, x, 0, f, 0, deck + (rnd(id + k) > 0.5 ? 1 : 0), -e, 0, c, z); }
    }
  }
}

function parapet(ring, deck, top, paint) {
  const rgb = mix(paint, [0.5, 0.48, 0.45], 0.35), c = colour(rgb, 1), c9 = colour(many(rgb, 0.9), 0.9), m = ring.length, q = [];
  const way = (a, b) => { const x = b[0] - a[0], y = b[1] - a[1], l = sqrt(x * x + y * y) || 1; return [x / l, y / l]; };
  for (let i = 0; i < m; i++) {
    const d0 = way(ring[(i + m - 1) % m], ring[i]), d1 = way(ring[i], ring[(i + 1) % m]); let x = d0[1] + d1[1], y = -d0[0] - d1[0]; const l = sqrt(x * x + y * y) || 1; x /= l; y /= l;
    const k = 0.13 / max(x * d1[1] - y * d1[0], 0.35); q.push([ring[i][0] + x * k, ring[i][1] + y * k]);
  }
  for (let i = 0; i < m; i++) {
    const a = ring[i], b = ring[(i + 1) % m], e = q[i], f = q[(i + 1) % m];
    quad(a[0], top, a[1], e[0], top, e[1], f[0], top, f[1], b[0], top, b[1], c); quad(e[0], top, e[1], e[0], deck, e[1], f[0], deck, f[1], f[0], top, f[1], c9);
  }
}

/** facade.gd side(): only where the door of the street side is, [from, to] */
function door(l, tall, k, shop) {
  if (l < 2.2 || floor(l / (shop ? 3 : lerp(2.7, 3.6, hk(k, 1)))) < 0.5) { if (l <= 1.2) return null; const w = min(1.05, l - 0.3); return [(l - w) * 0.5, (l + w) * 0.5]; }
  const bays = floor(l / (shop ? 3 : lerp(2.7, 3.6, hk(k, 1)))), bay = l / bays, i = trunc(bays * 0.5), r = hk(k, 100 + i);
  if ((shop && r < 0.86) || 0.05 + 2.15 > tall - 0.5) return null;
  return [(bay - 1.05) * 0.5 + i * bay, (bay + 1.05) * 0.5 + i * bay];
}

function balcony(id, kind, floors, l, room) {
  const wide = l * (rnd(id * 37) > 0.4 ? 0.5 : 0.28);
  return l > 4.5 && floors >= 2 && kind !== BRICK && rnd(id * 29) > 0.25 && room > 1.2 ? [min(0.9 + rnd(id * 31) * 0.4, room - 0.5), wide] : [0, wide];
}

const CONC = [0.60, 0.58, 0.54], IRON = [0.16, 0.16, 0.17];
const slab = (x, y, z, rx, rz, ux, uz, half, deep, thick, c) => box(x + ux * deep * 0.5, y, z + uz * deep * 0.5, rx * half, rz * half, ux * deep * 0.5, uz * deep * 0.5, thick, c, true);

function details(ring, id, kind, floors, base, deck, paint, size, fronts, room) {
  const m = ring.length, a = ring[0], b = ring[1 % m], l = hypot(b[0] - a[0], b[1] - a[1]), k = max(l, 0.1), rx = (b[0] - a[0]) / k, rz = (b[1] - a[1]) / k, ux = (b[1] - a[1]) / -k, uz = (a[0] - b[0]) / -k;
  const mx = (a[0] + b[0]) * 0.5, mz = (a[1] + b[1]) * 0.5; let fx = mx, fz = mz;
  const q = door(l, floors * 3.1 + 0.9, seedOf(id), kind === SHOP); if (q) { fx = a[0] + rx * (q[0] + q[1]) * 0.5; fz = a[1] + rz * (q[0] + q[1]) * 0.5; }
  const tread = clamp(room * 0.45, 0.25, 0.45), half = min(l * 0.3, 1.2);
  box(fx + ux * tread, base - 0.5, fz + uz * tread, rx * half, rz * half, ux * tread, uz * tread, 0.42, CONC);
  const [deep, wide] = balcony(id, kind, floors, l, room);
  if (deep > 0) for (let f = 1; f < floors; f++) {
    slab(mx, base + f * 3.1 - 0.16, mz, rx, rz, ux, uz, wide, deep, 0.16, CONC);
    const x = mx + ux * (deep - 0.04), z = mz + uz * (deep - 0.04), y = base + f * 3.1;
    if (rnd(id * 41) > 0.5) box(x, y, z, rx * wide, rz * wide, ux * 0.05, uz * 0.05, 0.9, paint);
    else {
      const bars = trunc(wide * 2 / 0.35);
      for (let i = 0; i <= bars; i++) { const o = wide * (2 * i / max(bars, 1) - 1); box(x + rx * o, y, z + rz * o, rx * 0.015, rz * 0.015, ux * 0.015, uz * 0.015, 0.9, IRON); }
      box(x, y + 0.9, z, rx * wide, rz * wide, ux * 0.03, uz * 0.03, 0.05, IRON, true);
    }
  }
  if (kind === SHOP) for (let j = 0; j < min(m, 16); j++) if (fronts >> j & 1) shops(ring[j], ring[(j + 1) % m], base, id + j * 101, j === 0 ? deep : 0, wide);
  // stair head on the roof, columns waiting for the next storey
  if (size > 45) {
    let cx = 0, cz = 0; for (const p of ring) { cx += p[0] / m; cz += p[1] / m; }
    const x = lerp(cx, ring[2 % m][0], 0.45), z = lerp(cz, ring[2 % m][1], 0.45);
    if (within(x, z, ring)) { box(x, deck, z, rx * 1.3, rz * 1.3, ux * 1.5, uz * 1.5, 2.3, paint); box(x, deck + 2.3, z, rx * 1.5, rz * 1.5, ux * 1.75, uz * 1.75, 0.12, CONC, true); }
  }
  if (rnd(id * 59) > 0.55) for (const p of ring) {
    const x = lerp(p[0], mx, 0.04), z = lerp(p[1], mz, 0.04);
    for (let i = 0; i < 4; i++) box(x + 0.08 * (i % 2), deck + 0.6, z + 0.08 * (i >> 1), rx * 0.008, rz * 0.008, ux * 0.008, uz * 0.008, 1 + 0.5 * rnd(id + i), [0.30, 0.17, 0.11]);
  }
}

/** shade and boards over the shutters; where there is a balcony, the boards hang on its front */
function shops(a, b, base, id, deep, wide) {
  const l = hypot(b[0] - a[0], b[1] - a[1]); if (l < 2.5) return;
  const rx = (b[0] - a[0]) / l, rz = (b[1] - a[1]) / l, ux = (b[1] - a[1]) / -l, uz = (a[0] - b[0]) / -l;
  slab((a[0] + b[0]) * 0.5, base + 2.72, (a[1] + b[1]) * 0.5, rx, rz, ux, uz, l * 0.5, 1, 0.1, CONC);
  const bays = max(trunc(l / 3), 1);
  for (let i = 0; i < bays; i++) if (rnd(id * 43 + i) < 0.80) {
    const x = l * (i + 0.5) / bays, out = deep > 0 && abs(x - l * 0.5) < wide ? deep + 0.08 : 1, px = a[0] + rx * x + ux * out, pz = a[1] + rz * x + uz * out, y = base + 2.84;
    if (real.some(q => abs(q[0] - ox - px) < 2.6 && abs(q[1] - oz - pz) < 2.6)) continue;
    const half = min(l / bays * 0.47, 2.2); box(px - ux * 0.04, y, pz - uz * 0.04, rx * half, rz * half, ux * 0.03, uz * 0.03, 0.8, [0.22, 0.22, 0.23]);
    board(px, y, pz, rx, rz, ux, uz, half, 0.8, trunc(rnd(id * 47 + i) * 47.99));
  }
}

/** one of the painted signs (assets/generated/shop_signs.png, 4 x 12) */
function board(x, y, z, rx, rz, ux, uz, half, high, pic) {
  const u = (pic % 4) / 4, v = trunc(pic / 4) % 12 / 12, flip = -rz * ux + rx * uz < 0, t = [[u + 0.002, v + 1 / 12 - 0.002], [u + 0.248, v + 1 / 12 - 0.002], [u + 0.248, v + 0.002], [u + 0.002, v + 0.002]];
  const s = boards, q = oct(ux, 0, uz), p = [[-half, 0], [half, 0], [half, high], [-half, high]]; s.room(); const n = s.n;
  for (let i = 0; i < 4; i++) { const k = s.put(x + rx * p[i][0], y + p[i][1], z + rz * p[i][0], q), w = t[flip ? [1, 0, 3, 2][i] : i]; s.a[k] = w[0]; s.a[k + 1] = w[1]; }
  if (flip) { s.tri(n, n + 1, n + 2); s.tri(n, n + 2, n + 3); } else { s.tri(n, n + 2, n + 1); s.tri(n, n + 3, n + 2); }
}

/** boundary walls of house plots, with a gate towards the street */
function plots(from, to, level) {
  const d = files.walls; let at = from;
  while (at < to) {
    const cnt = d.getUint8(at), style = d.getUint8(at + 1), high = d.getUint8(at + 2) * 0.1, id = d.getUint8(at + 3) + cnt * 256, gateAt = d.getUint8(at + 4), sides = cnt - d.getUint8(at + 5); at += 6;
    const q = []; for (let i = 0; i < cnt; i++, at += 4) q.push([d.getInt16(at, true) * 0.0625, d.getInt16(at + 2, true) * 0.0625]);
    let c = PAINT[trunc(rnd(id * 13 + 1) * PAINT.length) % PAINT.length]; c = [c[0] * 0.68, c[1] * 0.66, c[2] * 0.62]; const cw = colour(c, style === 1 ? 0.4 : 1);
    for (let i = 0; i < sides; i++) {
      const a = q[i], b = q[(i + 1) % cnt], l = hypot(b[0] - a[0], b[1] - a[1]); if (l < 0.3) continue;
      if (i !== gateAt) { run(a, b, high, cw, style); continue; }
      const x = (b[0] - a[0]) / l, z = (b[1] - a[1]) / l, gate = l > 5 ? 2.6 : 1.3, g0 = [a[0] + x * (l - gate) * 0.5, a[1] + z * (l - gate) * 0.5], g1 = [g0[0] + x * gate, g0[1] + z * gate];
      run(a, g0, high, cw, style); run(g1, b, high, cw, style); if (level !== 0) continue;
      for (const g of [g0, g1]) box(g[0], height(ox + g[0], oz + g[1]) - 0.3, g[1], x * 0.2, z * 0.2, -z * 0.2, x * 0.2, high + 0.65, c);
      const steel = [[0.06, 0.08, 0.10], [0.10, 0.20, 0.14], [0.22, 0.09, 0.07], [0.30, 0.30, 0.31]][id % 4], open = rnd(id * 3) < 0.3;
      for (const side of [-1, 1]) {
        const g = side < 0 ? g0 : g1, dx = open ? z : -x * side, dz = open ? -x : -z * side, px = g[0] - x * side * 0.2, pz = g[1] - z * side * 0.2, y = height(ox + g[0], oz + g[1]) + 0.12, leaf = gate * 0.5 - 0.22, tx = (open ? x : -z) * 0.02, tz = (open ? z : x) * 0.02;
        box(px + dx * leaf * 0.5, y, pz + dz * leaf * 0.5, dx * leaf * 0.5, dz * leaf * 0.5, tx, tz, high * 0.45, steel);
        const bars = trunc(leaf / 0.14);
        for (let k = 0; k <= bars; k++) { const o = leaf * (k / max(bars, 1)); box(px + dx * o, y + high * 0.45, pz + dz * o, dx * 0.012, dz * 0.012, tx * 0.6, tz * 0.6, high * 0.5, steel); }
        box(px + dx * leaf * 0.5, y + high * 0.95, pz + dz * leaf * 0.5, dx * leaf * 0.5, dz * leaf * 0.5, tx, tz, 0.05, steel);
      }
    }
  }
}

const TOP = colour([0.44, 0.42, 0.38], 1);
function run(a, b, high, c, style) {
  const l = hypot(b[0] - a[0], b[1] - a[1]); if (l < 0.2) return;
  const x = (b[0] - a[0]) / l, z = (b[1] - a[1]) / l, ya = height(ox + a[0], oz + a[1]), yb = height(ox + b[0], oz + b[1]);
  if (style === 2) {
    const n = max(trunc(l / 0.8), 1);
    for (let i = 0; i < n; i++) { const t = (i + 0.5) / n, px = single(a[0], b[0], t), pz = single(a[1], b[1], t), r = rnd(trunc(px * 91) + trunc(pz * 57)); got.hedges.push(1.1, 0, 0.5, px, 0, 1.3 + 0.4 * r, 0, lerp(ya, yb, t), -0.5, 0, 1.1, pz, 1, 1, 1, 1, 0.9 + 0.2 * r, 1, 0.9, 1); }
    return;
  }
  const sx = -z * 0.06, sz = x * 0.06;
  wall(a[0] + sx, ya - 0.4, ya + high, a[1] + sz, b[0] + sx, yb - 0.4, yb + high, b[1] + sz, -0.4, high, l, oct(-z, 0, x), c, l, high, -1);
  wall(b[0] - sx, yb - 0.4, yb + high, b[1] - sz, a[0] - sx, ya - 0.4, ya + high, a[1] - sz, -0.4, high, l, oct(z, 0, -x), c, l, high, -1);
  const ex = sx * 1.7, ez = sz * 1.7; quad(a[0] - ex, ya + high, a[1] - ez, a[0] + ex, ya + high, a[1] + ez, b[0] + ex, yb + high, b[1] + ez, b[0] - ex, yb + high, b[1] - ez, TOP);
}

// ------------------------------------------------------------------ streets

function lines(from, to, level, town) {
  const d = files.lines, recs = [], meet = new Map(); let at = from;
  while (at < to) {
    const kind = d.getUint8(at), flags = d.getUint8(at + 1), wide = kind === 13 ? 2.6 : kind === 14 ? 1.3 : d.getUint16(at + 2, true) * 0.01, cnt = d.getUint16(at + 6, true), s = d.getFloat32(at + 8, true); at += 12;
    if (kind === 12 || kind > 14 || (level > 0 && kind >= 7 && kind !== 10 && kind !== 9) || (level > 1 && kind === 9)) { at += cnt * 4; continue; }
    const pts = [];
    for (let i = 0; i < cnt; i++, at += 4) {
      const x = d.getInt16(at, true), z = d.getInt16(at + 2, true); pts.push([x * 0.0625, z * 0.0625]);
      if (kind <= 6 && level < 2) { const k = x * 65536 + z; (meet.get(k) || meet.set(k, []).get(k)).push([i === 0 || i === cnt - 1 ? 1 : 2, wide * 0.5, recs.length]); }
    }
    recs.push([kind, flags, wide * 0.5, s, pts]);
  }
  recs.forEach(([kind, flags, hw, s, pts], r) => {
    // distances along the line where the ribbon gets a rib: corners, every few metres, and where the paint stops at a junction
    const cum = [0], every = level === 0 ? 8 : 24; let ds = [0];
    for (let i = 0; i < pts.length - 1; i++) { const l = hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]), k = max(ceil(l / every), 1); for (let j = 0; j < k; j++) ds.push(fround(cum[i] + l * (j + 1) / k)); cum.push(fround(cum[i] + l)); }
    const total = cum[cum.length - 1], cuts = [];
    if (kind <= 3 && level < 2) {
      pts.forEach((p, i) => {
        let arms = 0, wide = 0; for (const m of meet.get(round(p[0] * 16) * 65536 + round(p[1] * 16)) || []) { arms += m[0]; if (m[2] !== r) wide = max(wide, m[1]); }
        if (arms > 2) { cuts.push([cum[i], wide + 1]); for (const e of [-wide - 1.4, -wide - 1, wide + 1, wide + 1.4]) if (cum[i] + e > 0 && cum[i] + e < total) ds.push(fround(cum[i] + e)); }
      });
      ds.sort((a, b) => a - b);
    }
    const fine = [], fd = []; let seg = 0;
    for (const e of ds) {
      if (fd.length && e - fd[fd.length - 1] < 0.05) continue;
      while (seg < pts.length - 2 && cum[seg + 1] < e) seg++;
      const t = clamp((e - cum[seg]) / max(cum[seg + 1] - cum[seg], 0.001), 0, 1), p = pts[seg], q = pts[seg + 1]; fd.push(e); fine.push([lerp(p[0], q[0], t), lerp(p[1], q[1], t)]);
    }
    if (fine.length < 2) return;
    const sides = fine.map((_, i) => {
      let a = max(i - 1, 0), b = min(i + 1, fine.length - 1); while (a > 0 && fd[i] - fd[a] < 1) a--; while (b < fine.length - 1 && fd[b] - fd[i] < 1) b++;
      const x = fine[b][0] - fine[a][0], y = fine[b][1] - fine[a][1], l = sqrt(x * x + y * y) || 1; return [-y / l, x / l];
    });
    if (kind === 9) { divider(fine, sides, fd, hw, level); return; }
    const lift = kind < 10 ? 0.13 - 0.008 * kind : kind === 10 ? 0.22 : 0.16, bridge = flags & 2, end = fine[fine.length - 1], ya = height(ox + fine[0][0], oz + fine[0][1]), yb = height(ox + end[0], oz + end[1]), code = kind + (flags & 1) * 32 + (flags >> 2 & 1) * 64, S = roads;
    let first = S.n;
    fine.forEach((f, i) => {
      let bare = 0; for (const c of cuts) if (abs(fd[i] - c[0]) < c[1] + 0.05) bare = 0.4;
      S.room();
      for (const k of [-1, 1]) {
        const x = f[0] + sides[i][0] * (hw + 0.45) * k, z = f[1] + sides[i][1] * (hw + 0.45) * k, y = bridge ? lerp(ya, yb, fd[i] / max(total, 0.1)) + 0.4 : height(ox + x, oz + z), n = S.put(x, y + lift, z, UP);
        S.a[n] = (hw + 0.45) * k; S.a[n + 1] = s + fd[i]; S.a[n + 2] = hw; S.a[n + 3] = code + bare;
      }
      if (i > 0) { const b = first + i * 2; S.tri(b - 2, b, b - 1); S.tri(b - 1, b, b + 1); }
    });
    if (kind === 10 && level === 0) for (const k of [-0.838, 0.838]) {                                       // rails of the broad gauge line
      first = S.n;
      fine.forEach((f, i) => {
        const [tx, tz] = sides[i], x = f[0] + tx * k, z = f[1] + tz * k, y = height(ox + x, oz + z) + lift; S.room();
        for (const [e, up] of [[-0.05, 0], [-0.036, 0.15], [0.036, 0.15], [0.05, 0]]) { const l = sqrt(tx * tx + 0.36 + tz * tz), n = S.put(x + tx * e, y + up, z + tz * e, oct(tx * sign(e) / l, 0.6 / l, tz * sign(e) / l)); S.a[n] = 0; S.a[n + 1] = 0; S.a[n + 2] = 9; S.a[n + 3] = 11; }
        if (i > 0) for (let j = 0; j < 3; j++) { const b = first + i * 4 + j; S.tri(b - 4, b, b - 3); S.tri(b - 3, b, b + 1); }
      });
    }
    if (kind <= 5 && total > 12) cables(fine, hw, s, flags & 4 ? -1 : 1, town, level);
  });
}

/** the raised strip between the two carriageways of a main road: painted kerb, plants, lamp posts with two arms */
function divider(p, sides, fd, hw, level) {
  const HIGH = 0.26, dn = HIGH + 0.4, l = [], r = [], S = roads, put = (x, y, z, q, u, v) => { const n = S.put(x, y, z, q); S.a[n] = u; S.a[n + 1] = v; S.a[n + 2] = hw; S.a[n + 3] = 9; };
  p.forEach((c, i) => {
    const [sx, sz] = sides[i], ax = c[0] - sx * hw, az = c[1] - sz * hw, bx = c[0] + sx * hw, bz = c[1] + sz * hw, y = max(height(ox + ax, oz + az), height(ox + bx, oz + bz)) + 0.13 + HIGH, q0 = oct(-sx, 0, -sz), q1 = oct(sx, 0, sz);
    l.push([ax, y, az]); r.push([bx, y, bz]); S.room(); const f = S.n;
    put(ax, y - dn, az, q0, -hw, fd[i]); put(ax, y, az, q0, -hw, fd[i]); put(ax, y, az, UP, -hw, fd[i]); put(bx, y, bz, UP, hw, fd[i]); put(bx, y, bz, q1, hw, fd[i]); put(bx, y - dn, bz, q1, hw, fd[i]);
    if (i > 0) for (const k of [0, 2, 4]) { S.tri(f - 6 + k, f + k, f - 5 + k); S.tri(f - 5 + k, f + k, f + 1 + k); }
  });
  for (const e of [0, p.length - 1]) {
    const w = e === 0 ? -1 : 1, q = oct(sides[e][1] * w, 0, -sides[e][0] * w), a = l[e], b = r[e]; S.room(); const f = S.n;
    put(a[0], a[1] - dn, a[2], q, 0, 0); put(b[0], b[1] - dn, b[2], q, 0, hw * 2); put(b[0], b[1], b[2], q, 0, hw * 2); put(a[0], a[1], a[2], q, 0, 0); S.tri(f, f + 1, f + 2); S.tri(f, f + 2, f + 3);
  }
  const last = fd[fd.length - 1], between = (i, t, u) => { const a = l[i - 1], b = l[i], c = r[i - 1], e = r[i]; return [0, 1, 2].map(k => lerp(lerp(a[k], b[k], t), lerp(c[k], e[k], t), u)); };
  let next = last > 30 ? 15 : last * 0.5, bush = 1;
  for (let i = 1; i < p.length; i++) {
    const a = fd[i - 1], e = max(fd[i] - a, 0.01);
    while (next <= fd[i]) { const q = between(i, (next - a) / e, 0.5), [sx, sz] = sides[i]; pole(got.masts, sx, sz, q[0], q[1], q[2]); next += 30; }
    if (hw > 0.55 && level === 0) while (bush <= fd[i]) {
      const id = trunc(abs(fround(p[i][0]) * 17 + fround(p[i][1]) * 31 + bush * 7)) + 5, k = rnd(id);
      if (k > 0.35) { const q = between(i, (bush - a) / e, 0.35 + 0.3 * rnd(id + 3)), w = lerp(0.5, 0.95, rnd(id + 7)) * min(hw * 1.1, 1.1); plant(got.bushes, w, w * 0.4, lerp(0.5, 1.15, k), q[0], q[1] - 0.05, q[2], 0.8 + 0.35 * k, 0.95, 0.8); }
      bush += 1.3 + 3.4 * rnd(id + 11);
    }
  }
}

/** something that stands upright and looks along s: the axes are s, up and s x up */
const pole = (list, sx, sz, x, y, z) => list.push(sx, 0, -sz, x, 0, 1, 0, y, sz, 0, sx, z);

/** poles every 38 m along one side of the street, counted from the start of the whole street so that tiles agree. way = 1 right, -1 left */
function cables(p, hw, start, way, town, level) {
  const GAP = 38; if (level > 1) return;
  let run = start, last = null; const n = p.length;
  for (let i = 0; i < n; i++) {
    const a = p[max(i - 1, 0)], b = p[min(i + 1, n - 1)], tx = b[0] - a[0], tz = b[1] - a[1], tl = sqrt(tx * tx + tz * tz) || 1, sx = -tz / tl * way, sz = tx / tl * way, l = i > 0 ? hypot(p[i][0] - p[i - 1][0], p[i][1] - p[i - 1][1]) : 0;
    const border = p[i][0] < 0.2 || p[i][1] < 0.2 || p[i][0] > T - 0.2 || p[i][1] > T - 0.2, here = (x, z) => [x, height(ox + x, oz + z) + 7.2, z, sx, sz];
    if (i === 0 && border) last = here(p[0][0] + sx * (hw + 0.9), p[0][1] + sz * (hw + 0.9));
    if (i > 0) {
      for (let k = ceil(run / GAP); k * GAP < run + l; k++) {
        const t = (k * GAP - run) / l, q = here(lerp(p[i - 1][0], p[i][0], t) + sx * (hw + 0.9), lerp(p[i - 1][1], p[i][1], t) + sz * (hw + 0.9));
        pole(got.poles, sx, sz, q[0], q[1] - 7.2, q[2]); if (town) pole(got.arms, sx, sz, q[0], q[1] - 7.2, q[2]);
        if (last) wire(last, q); last = q;
      }
      run += l;
      if (i === n - 1 && border && last) wire(last, here(p[i][0] + sx * (hw + 0.9), p[i][1] + sz * (hw + 0.9)));
    }
  }
}

function wire(a, b) {
  const l = hypot(b[0] - a[0], b[1] - a[1], b[2] - a[2]), k = max(l, 0.01), q = oct(-(b[2] - a[2]) / k, 0, (b[0] - a[0]) / k), S = wires;
  for (const [out, up] of [[-0.55, 0.12], [0, 0.28], [0.55, 0.12], [0.06, -0.9]]) {
    let px = 0, py = 0, pz = 0;
    for (let i = 0; i < 6; i++) {
      const t = i / 5, x = lerp(a[0], b[0], t) + lerp(a[3], b[3], t) * out, y = lerp(a[1], b[1], t) + up - l * 0.022 * 4 * t * (1 - t), z = lerp(a[2], b[2], t) + lerp(a[4], b[4], t) * out;
      if (i > 0) { S.room(); const n = S.n; for (const [e, u] of [[0, 0], [0, 1], [1, 1], [1, 0]]) { const c = S.put(e ? x : px, e ? y : py, e ? z : pz, q); S.a[c] = u; S.a[c + 1] = 0; } S.tri(n, n + 1, n + 2); S.tri(n, n + 2, n + 3); }
      px = x; py = y; pz = z;
    }
  }
}

// ------------------------------------------------------------------ trees: world.gd _trees()

function trees(from, to, level) {
  const d = files.trees, parts = new Map();
  for (let at = from; at < to; at += 4) {
    const i = at / 4, z = d.getUint8(at + 1) + 0.5, tall = max(d.getUint8(at + 2) * 0.2, 1.6), r = rnd(i * 7 + 1), v = rnd(i * 19 + 5); let x = d.getUint8(at) + 0.5, kind = d.getUint8(at + 3);
    if (kind === 0) kind = tall > 13 ? (v < 0.8 ? 0 : 5) : v < 0.5 ? 5 : 6; else if (kind === 1 && v < 0.45) kind = 7;
    x += rnd(i * 11) * 0.8 - 0.4;
    const key = (level === 0 ? (trunc(z) >> 6) * 4 + (trunc(x) >> 6) : 0) * 8 + kind, wide = tall * lerp(0.85, 1.25, r), t = rnd(i * 13);
    plant(parts.get(key) || parts.set(key, []).get(key), Math.cos(r * TAU) * wide, Math.sin(r * TAU) * wide, tall, x, height(ox + x, oz + z), z, 0.52 + 0.32 * t, 0.56 + 0.22 * rnd(i * 17), 0.70 + 0.40 * t);
  }
  return parts;
}

// ------------------------------------------------------------------ one tile

function tile(x, z, level) {
  ox = x * T; oz = z * T; real = signs.get(x + "," + z) || []; got = { tanks: [], poles: [], arms: [], masts: [], hedges: [], bushes: [] };
  for (const s of [walls, tops, boards, roads, wires]) s.clear();
  const house = span("buildings", x, z), way = span("lines", x, z), wood = span("trees", x, z), plot = span("walls", x, z);
  if (house[1] > house[0]) { buildings(house[0], house[1], level); if (level < 2) plots(plot[0], plot[1], level); }
  if (way[1] > way[0]) lines(way[0], way[1], level, house[1] - house[0] > 1800);
  const parts = wood[1] > wood[0] ? trees(wood[0], wood[1], level) : new Map();
  for (const n of ["hedges", "bushes"]) if (got[n].length) parts.set(n, got[n]);
  const head = { shapes: {}, many: {}, plants: [] }, lay = []; let size = 0;
  const add = a => { const at = size; lay.push([at, a]); size += a.byteLength + 3 & ~3; return at; };
  for (const [name, s] of [["walls", walls], ["roofs", tops], ["signs", boards], ["roads", roads], ["wires", wires]]) {
    if (!s.n) continue;
    const b = [1e9, 1e9, 1e9, -1e9, -1e9, -1e9]; for (let i = 0, p = s.p, e = s.n * 3; i < e; i += 3) for (let k = 0; k < 3; k++) { const v = p[i + k]; if (v < b[k]) b[k] = v; if (v > b[k + 3]) b[k + 3] = v; }
    const v = add(s.p.subarray(0, s.n * 3)); add(s.q.subarray(0, s.n));
    head.shapes[name] = [s.n, s.m, v, add(s.a.subarray(0, s.n * s.words)), add(s.n <= 65536 ? Uint16Array.from(s.i.subarray(0, s.m)) : s.i.subarray(0, s.m)), size, ...b];
  }
  for (const n of ["tanks", "poles", "arms", "masts"]) if (got[n].length) head.many[n] = [got[n].length / 12, add(Float32Array.from(got[n]))];
  for (const [k, b] of parts) head.plants.push([typeof k === "string" ? 4 : k % 8, b.length / 20, add(Float32Array.from(b))]);     // 4: hedges and the bushes between the carriageways are shrubs
  const bytes = new Uint8Array(size); for (const [at, a] of lay) bytes.set(new Uint8Array(a.buffer, a.byteOffset, a.byteLength), at);
  return { x, z, level, head: JSON.stringify(head), bytes: bytes.buffer };
}

if (typeof self !== "undefined" && typeof WorkerGlobalScope !== "undefined") {
  let ready = null;
  self.onmessage = async e => {
    if (e.data.town) { ready = open(e.data.town); await ready; self.postMessage({ ready: true }); return; }
    await ready;
    let r; try { r = tile(e.data.x, e.data.z, e.data.level); } catch (err) { r = { x: e.data.x, z: e.data.z, level: e.data.level, head: "{\"shapes\":{},\"many\":{},\"plants\":[]}", bytes: new ArrayBuffer(4), error: String(err.stack || err) }; }
    r.era = e.data.era; self.postMessage(r, [r.bytes]);
  };
} else module.exports = { open, tile };                                      // node, for the test
