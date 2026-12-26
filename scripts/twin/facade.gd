extends RefCounted
## Where the doors, windows and shutters of a house wall are. The same sums as shaders/twin/facade.gdshader, so what is drawn outside
## and what is built inside (inside.gd) agree. k = the building's paint seed (0..65535).

const Geo := preload("res://scripts/twin/geo.gd")
const STOREY := 3.1
const NARROW := 1.2                                   ## a street front needs this much for a door
enum { WINDOW, DOOR, OPEN, SHUT }
static var slot := 19                                 ## half hours since midnight (light.gd)


## is a shop front open? r = its dice. Closing time differs from shop to shop, some never close. (night.gdshaderinc does the same sum)
static func open_at(r: float, s: int) -> bool:
	var a := fmod(r * 173.0, 1.0)
	var b := fmod(r * 311.0, 1.0)
	return r > 0.42 and (b > 0.93 or (s >= int(13.0 + 6.0 * a) and s < int(40.0 + 5.0 * b)))


static func hk(k: int, c: int) -> float:
	return float(Geo.mixh(k, c, 5) & 0xffff) / 65535.0


## colour of doors and window frames
static func wood(k: int) -> Color:
	var c := Color(0.30, 0.17, 0.09) if hk(k, 11) < 0.45 else (Color(0.75, 0.74, 0.70) if hk(k, 12) < 0.75 else Color(0.16, 0.30, 0.30))
	return (c * 0.85).linear_to_srgb()


static func seed_of(id: int) -> int:
	var x := ((id * 7 + 3) * 1103515245 + 12345) & 0x7fffffff
	x = ((x >> 13) ^ x) * 1274126177 & 0x7fffffff
	return (x >> 7) & 0xffff


## openings of a wall l metres long on a floor: [[x0, x1, y0, y1, type, bay], ...]. front = the side with the house door.
static func side(l: float, tall: float, k: int, shop: bool, front: bool, floor_i: int, shed := false, when := 26) -> Array:
	var out := []
	if shed:
		if front and l > NARROW and floor_i == 0:
			var h := minf(1.3, l * 0.5 - 0.2)
			out.append([l * 0.5 - h, l * 0.5 + h, 0.02, 2.62, DOOR, 0])
		return out
	shop = shop and floor_i == 0
	var bay := 3.0 if shop else lerpf(2.7, 3.6, hk(k, 1))
	var bays := floorf(l / bay)
	if l < 2.2 or bays < 0.5:
		if front and l > NARROW and floor_i == 0:              # a narrow front: just the door
			var w := minf(1.05, l - 0.3)
			out.append([(l - w) * 0.5, (l + w) * 0.5, 0.05, 2.2, DOOR, 0])
		return out
	bay = l / bays
	for bi in int(bays):
		var r := hk(k, 100 + bi + floor_i * 64)
		if shop and r < 0.86:
			out.append([bi * bay + 0.22, (bi + 1) * bay - 0.22, 0.12, 2.35, OPEN if open_at(r, when) else SHUT, bi])
			continue
		var door := floor_i == 0 and bi == int(bays * 0.5) and front
		if r > 0.80 and not door:
			continue
		var w := 1.05 if door else lerpf(1.0, 1.7, hk(k, 4))
		var h := 2.15 if door else lerpf(1.15, 1.4, hk(k, 7))
		var y0 := 0.05 if door else 0.95
		if floor_i * STOREY + y0 + h > tall - 0.5:
			continue
		out.append([(bay - w) * 0.5 + bi * bay, (bay + w) * 0.5 + bi * bay, y0, y0 + h, DOOR if door else WINDOW, bi])
	return out
