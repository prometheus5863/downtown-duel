extends RefCounted
## From metres on the map to latitude and longitude and back (UTM zone 44 N, WGS 84; the same frame as tools/twin/common.py),
## so that a gate of a plan can be found with a phone, and a position from a phone can be found on the map.

const E0 := 355463.0                           ## where 0,0 of the map lies
const N0 := 3233087.0
const K := 0.9996
const A := 6367449.145823415                   ## radius of the rectifying sphere
const N := 0.0016792203863837047               ## third flattening
const LON := 81.0                              ## the middle of the zone
const FORTH := [0.0008377318188192541, 7.608496958699166e-07, 1.2034877875966646e-09]      ## series after Krüger, to a few millimetres
const BACK := [0.000837732164082144, 5.906110863719917e-08, 1.6769911794379754e-10]
const LAT := [0.003356551448628875, 6.571913193172695e-06, 1.76774599620756e-08]


## [latitude, longitude] in degrees of a point on the map
static func position(p: Vector2) -> Array:
	var xi := (N0 - p.y) / (K * A)
	var eta := (E0 + p.x - 500000.0) / (K * A)
	var x := xi
	var y := eta
	for j in 3:
		var k := 2.0 * (j + 1)
		x -= BACK[j] * sin(k * xi) * cosh(k * eta)
		y -= BACK[j] * cos(k * xi) * sinh(k * eta)
	var chi := asin(sin(x) / cosh(y))
	var lat := chi
	for j in 3:
		lat += LAT[j] * sin(2.0 * (j + 1) * chi)
	return [rad_to_deg(lat), LON + rad_to_deg(atan2(sinh(y), cos(x)))]


static func from_position(lat: float, lon: float) -> Vector2:
	var s := sin(deg_to_rad(lat))
	var c := 2.0 * sqrt(N) / (1.0 + N)
	var t := sinh(atanh(s) - c * atanh(c * s))
	var l := deg_to_rad(lon - LON)
	var xi := atan2(t, cos(l))
	var eta := atanh(sin(l) / sqrt(1.0 + t * t))
	var x := eta
	var y := xi
	for j in 3:
		var k := 2.0 * (j + 1)
		x += FORTH[j] * cos(k * xi) * sinh(k * eta)
		y += FORTH[j] * sin(k * xi) * cosh(k * eta)
	return Vector2(500000.0 + K * A * x - E0, N0 - K * A * y)


static func text(p: Vector2) -> String:
	var q := position(p)
	return "%.5f, %.5f" % q


## "29.2146, 79.5303", also with ° N and ° E, as phones and web maps copy it; null = something else
static func read(t: String) -> Variant:
	var e := RegEx.create_from_string("^\\s*(\\d{1,2}[.]\\d+)\\s*°?\\s*N?\\s*[,; ]\\s*(\\d{1,3}[.]\\d+)\\s*°?\\s*E?\\s*$")
	var m := e.search(t)
	return from_position(float(m.get_string(1)), float(m.get_string(2))) if m else null
