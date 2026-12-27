// Builds tiles with the browser's builder, for test_web_town.gd:  node tests/web_town.cjs <map.town> <out> x,z,level ...
// out: for every tile the length of its head (u32), the head, the length of its bytes (u32), the bytes
const fs = require("fs"), path = require("path"), town = require(path.join(__dirname, "..", "site", "town.js"));
(async () => {
  const [, , map, out, ...tiles] = process.argv, b = fs.readFileSync(map), parts = [];
  await town.open(b.buffer.slice(b.byteOffset, b.byteOffset + b.byteLength));
  const n = v => { const u = Buffer.alloc(4); u.writeUInt32LE(v); return u; };
  for (const t of tiles) { const r = town.tile(...t.split(",").map(Number)), h = Buffer.from(r.head); parts.push(n(h.length), h, n(r.bytes.byteLength), Buffer.from(r.bytes)); }
  fs.writeFileSync(out, Buffer.concat(parts));
})();
