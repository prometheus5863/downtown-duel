extends SceneTree
## Writes the example plans in data/plans/. The places are real, every event in them is invented.
##   godot --headless --path . -s tools/plan/make_examples.gd          (then look at them: tools/plan/check.gd, tools/plan/ground.gd)
const Plan := preload("res://scripts/plan/plan.gd")


func _init() -> void:
	_ramlila()
	_stadium()
	_bazaar()
	_river()
	quit()


func _save(p: Dictionary, name_: String) -> void:
	Plan.fit(p)
	print(name_, " ", Plan.save(Plan.tidy(p), "res://data/plans/%s.json" % name_), " ", p.items.size(), " things")


func _ramlila() -> void:
	var p := Plan.blank(Vector2(1678, 432), "Festival evening at the Ramlila Ground")
	p.note = "An invented example on the real ground: 2,500 people come to a stage show that ends at half past eight. The ways in are a little too slow for them: run it, then give the West gate more lanes and compare."
	p.people.merge({"count": 2500, "from": 17.5, "to": 19.0, "end": 20.5, "within": 12.0}, true)
	p.start = 17.5
	p.hours = 3.5
	Plan.add(p, "area", [[1662, 378], [1709, 378], [1709, 452], [1696.5, 453.5], [1692, 486], [1634, 486], [1632.5, 480], [1642, 460], [1652, 420]], {"name": "Ramlila Ground"})
	Plan.add(p, "stage", [[1685, 425]], {"a": 0.0})
	Plan.add(p, "place", [[1657, 437], [1700, 437], [1700, 444.5], [1691, 449.5], [1687, 460], [1682.5, 469], [1676, 469], [1650, 467], [1650, 452]], {"name": "Audience"})
	Plan.add(p, "stall", [[1682, 386], [1674, 410]], {"name": "Food stalls", "sell": "food", "side": 1, "pull": 1.2})
	Plan.add(p, "gate", [[1646.5, 442], [1641.8, 460.5]], {"name": "West gate", "mode": "both", "lanes": 3, "check": "bag"})
	Plan.add(p, "gate", [[1709, 442.5], [1709, 449]], {"name": "East gate", "mode": "both", "lanes": 3, "check": "bag"})
	Plan.add(p, "gate", [[1690, 486], [1680, 486]], {"name": "South exit", "mode": "out"})
	Plan.add(p, "gate", [[1664, 378], [1674, 378]], {"name": "North exit", "mode": "alarm"})
	Plan.add(p, "home", [[1595, 508]], {"share": 2.0, "name": "Bazaar side"})
	Plan.add(p, "home", [[1665, 340]], {"share": 1.0, "name": "Bus station side"})
	Plan.add(p, "home", [[1752, 405]], {"share": 1.0, "name": "Railway station side"})
	Plan.add(p, "home", [[1702, 521]], {"share": 1.5, "name": "Railway bazaar side"})
	Plan.add(p, "route", [[1711, 486.5], [1698, 486.9], [1692, 488.2], [1685, 488], [1685.5, 474], [1690, 462], [1694, 452], [1703, 446], [1705.5, 436], [1697, 424]], {"name": "Ambulance way", "w": 3.5})
	Plan.add(p, "tent", [[1693, 441.5]], {"w": 11.0, "d": 8.0, "name": "Guests"})
	Plan.add(p, "service", [[1661, 394]], {"kind": "toilet", "a": 1.805, "n": 12})
	Plan.add(p, "service", [[1657.5, 409]], {"kind": "water", "a": 1.8})
	Plan.add(p, "service", [[1647, 474]], {"kind": "firstaid", "a": 0.0, "n": 6})
	Plan.add(p, "service", [[1679, 479]], {"kind": "ambulance", "a": 1.57})
	Plan.add(p, "service", [[1652, 433]], {"kind": "police", "a": -1.4})
	Plan.add(p, "service", [[1655, 471]], {"kind": "tower"})
	Plan.add(p, "service", [[1701, 418]], {"kind": "control", "a": 0.0})
	Plan.add(p, "service", [[1639, 481]], {"kind": "info", "a": 0.0})
	Plan.add(p, "service", [[1653.5, 440]], {"kind": "light", "a": 0.0})
	Plan.add(p, "service", [[1706.5, 451]], {"kind": "light", "a": 3.0})
	Plan.add(p, "service", [[1693, 420]], {"kind": "power"})
	Plan.add(p, "service", [[1702, 504]], {"kind": "fire", "a": 1.35})
	Plan.add(p, "service", [[1681, 372]], {"kind": "assembly", "name": "Assembly point, DK Park"})
	_save(p, "ramlila-evening")


## The ground of the stadium lies askew: u metres along its north-east wall from the north corner, v metres into the ground
func _st(u: float, v_: float) -> Array:
	var q := Vector2(1398, 106) + u * Vector2(0.889, 0.4576) + v_ * Vector2(-0.4576, 0.889)
	return [q.x, q.y]


func _stadium() -> void:
	var p := Plan.blank(Vector2(1450, 204), "Football final at the District Stadium")
	p.note = "An invented example: the ground is real, the gates and stands are guesses. 5,000 people watch a final and all leave after the last whistle. The evacuation test takes about eight minutes, the most the guide allows. Draw an emergency exit in the west wall, towards Badripura Road, and compare."
	p.people.merge({"count": 5000, "from": 14.0, "to": 15.5, "end": 17.25, "within": 6.0, "early": 0.05}, true)
	p.start = 14.0
	p.hours = 4.0
	Plan.add(p, "area", [[1390.6, 109.5], [1398.2, 105.6], [1471.9, 145.9], [1536, 177.4], [1569.9, 194], [1541.5, 256], [1520.2, 302.5], [1447.8, 256], [1435.9, 248.4], [1414.3, 238.2], [1397.4, 228.8], [1377.6, 218.4], [1355.6, 204.2], [1329.7, 187.8], [1365.4, 146.3]], {"name": "District Sports Stadium", "walls": true})
	Plan.add(p, "fence", [_st(32, 14.5), _st(132, 14.5), _st(132, 75), _st(32, 75), _st(32, 14.5)], {"name": "Around the pitch"})
	var mid := _st(82, 44)
	Plan.add(p, "place", [_st(26, 3), _st(126, 3), _st(126, 12), _st(26, 12)], {"name": "North stand", "pull": 5.0, "look": mid})
	Plan.add(p, "place", [_st(26, 77.5), _st(126, 77.5), _st(126, 86), _st(26, 86)], {"name": "South stand", "pull": 5.0, "look": mid})
	Plan.add(p, "place", [_st(13, 18), _st(30, 18), _st(30, 66), _st(20, 66), _st(13, 48)], {"name": "West end", "pull": 2.5, "look": mid})
	Plan.add(p, "gate", [[1407, 110.4], [1411.4, 112.8]], {"name": "Gate 1, Badripura Road", "mode": "both", "lanes": 5, "check": "ticket"})
	Plan.add(p, "gate", [[1517.5, 168.3], [1522, 170.5]], {"name": "Gate 2, north side", "mode": "both", "lanes": 5, "check": "ticket"})
	Plan.add(p, "gate", [[1468.5, 269.3], [1472.7, 272]], {"name": "Gate 3, south side", "mode": "both", "lanes": 5, "check": "ticket"})
	Plan.add(p, "home", [[1346, 92]], {"share": 1.0, "name": "Badripura Road"})
	Plan.add(p, "home", [[1513, 336]], {"share": 2.0, "name": "Nainital Road, town side"})
	Plan.add(p, "home", [[1572, 210]], {"share": 1.0, "name": "Nainital Road, north"})
	Plan.add(p, "home", [[1424, 322]], {"share": 1.0, "name": "Car park side"})
	Plan.add(p, "route", [[1466, 278], [1470.6, 270.6], [1481, 246], _st(134.4, 74), _st(134.4, 22)], {"name": "Ambulance way", "w": 3.4})
	Plan.add(p, "service", [_st(139.3, 44)], {"kind": "firstaid", "a": 2.05, "n": 6})
	Plan.add(p, "service", [_st(140, 58)], {"kind": "ambulance", "a": 2.05})
	Plan.add(p, "service", [_st(-4, 44)], {"kind": "toilet", "a": 2.2, "n": 14, "name": "Toilets, west"})
	Plan.add(p, "service", [_st(142, 20)], {"kind": "toilet", "a": 2.05, "n": 14, "name": "Toilets, east"})
	Plan.add(p, "service", [_st(5, 38)], {"kind": "water", "a": 2.05})
	Plan.add(p, "service", [_st(141, 31)], {"kind": "water", "a": 2.05, "name": "Drinking water, east"})
	Plan.add(p, "service", [_st(4, 56)], {"kind": "control", "a": 2.05})
	Plan.add(p, "service", [_st(22, 7)], {"kind": "info", "a": 0.475})
	Plan.add(p, "service", [_st(9, 12)], {"kind": "police", "a": 0.475})
	Plan.add(p, "service", [_st(24, 80)], {"kind": "tower"})
	Plan.add(p, "service", [[1452, 272]], {"kind": "fire", "a": 2.05})
	Plan.add(p, "service", [[1405, 290]], {"kind": "assembly", "name": "Assembly point, south"})
	Plan.add(p, "service", [_st(60, -14)], {"kind": "assembly", "name": "Assembly point, north"})
	_save(p, "stadium-final")


## a strip along a street as a place people walk through
func _lane(p: Dictionary, name_: String, line: Array, w: float, more := {}) -> void:
	var a: Array = []
	var b: Array = []
	for k in line.size():
		var d := (Plan.v(line[mini(k + 1, line.size() - 1)]) - Plan.v(line[maxi(k - 1, 0)])).normalized()
		var s := Vector2(-d.y, d.x) * w * 0.5
		var q := Plan.v(line[k])
		a.append([q.x + s.x, q.y + s.y])
		b.push_front([q.x - s.x, q.y - s.y])
	var i := {"kind": "shop", "name": name_}
	i.merge(more, true)
	Plan.add(p, "place", a + b, i)


func _bazaar() -> void:
	var p := Plan.blank(Vector2(1580, 490), "Bazaar on the evening before Diwali")
	p.note = "An invented example in the real lanes: 9,000 people come for shopping between half past four and nine. The streets are closed to traffic. Where does it get too full?"
	p.people.merge({"count": 9000, "from": 16.5, "to": 20.5, "rush": 0.6, "leave": "stay", "stay": [35, 90], "end": 21.5, "within": 20.0, "kids": 0.14, "families": 0.7}, true)
	p.start = 16.5
	p.hours = 6.0
	Plan.add(p, "area", [[1466, 452], [1562, 380], [1662, 380], [1640, 440], [1622, 498], [1706, 506], [1700, 532], [1600, 575], [1500, 600], [1470, 560]], {"name": "Bazaar", "fenced": false})
	Plan.add(p, "street", [[1468, 466.5], [1532, 489], [1590, 510], [1700, 523]], {"w": 12.0, "name": "Bazaar road"})
	_lane(p, "Clothes lane", [[1571, 406], [1555, 445], [1538, 482]], 5.0)
	_lane(p, "Jewellers' lane", [[1585.3, 411], [1568.3, 452], [1554, 487]], 4.4)
	_lane(p, "Lamps and sweets lane", [[1601.3, 416], [1584, 455], [1565, 493]], 5.0, {"pull": 2.0})
	_lane(p, "Utensils lane", [[1559, 512], [1547, 541], [1535, 568]], 5.0)
	_lane(p, "Toys lane", [[1597, 520], [1590.5, 536], [1581.5, 560]], 5.0, {"pull": 1.2})
	Plan.add(p, "stall", [[1612.5, 514.2], [1667, 520.9]], {"name": "Food stalls", "sell": "food", "side": 1, "d": 2.5, "pull": 1.5})
	Plan.add(p, "oneway", [[1587, 405], [1551, 493]], {"w": 6.0, "name": "Jewellers' lane, southwards"})
	Plan.add(p, "home", [[1463, 463]], {"share": 3.0, "name": "Nainital Road"})
	Plan.add(p, "home", [[1581, 378]], {"share": 2.0, "name": "Bus station side"})
	Plan.add(p, "home", [[1706, 525]], {"share": 2.0, "name": "Railway station side"})
	Plan.add(p, "home", [[1500, 641]], {"share": 2.0, "name": "Bareilly Road side"})
	Plan.add(p, "home", [[1651, 384]], {"share": 1.0, "name": "Ramlila Ground side"})
	Plan.add(p, "route", [[1470, 468], [1494, 476], [1542, 495], [1590, 510.5], [1614, 516], [1644, 520.3], [1668, 524], [1700, 525.5]], {"name": "Ambulance way", "w": 3.0})
	Plan.add(p, "service", [[1625, 488]], {"kind": "firstaid", "a": 0.0, "n": 6})
	Plan.add(p, "service", [[1641, 487.3]], {"kind": "ambulance", "a": 0.0})
	Plan.add(p, "service", [[1613, 496]], {"kind": "police", "a": 0.0})
	Plan.add(p, "service", [[1613, 500.5]], {"kind": "info", "a": 0.0})
	Plan.add(p, "service", [[1573, 494]], {"kind": "tower"})
	Plan.add(p, "service", [[1645, 470]], {"kind": "water", "a": 0.1})
	Plan.add(p, "service", [[1645.5, 478.2]], {"kind": "toilet", "a": 0.1, "n": 24})
	Plan.add(p, "service", [[1648, 460]], {"kind": "control", "a": 0.1})
	Plan.add(p, "service", [[1692, 491]], {"kind": "fire", "a": 0.0})
	Plan.add(p, "service", [[1670, 445]], {"kind": "assembly", "name": "Assembly point, Ramlila Ground"})
	_save(p, "bazaar-diwali")


func _river() -> void:
	var p := Plan.blank(Vector2(2240, -10), "Flood exercise beside the Gaula")
	p.note = "An invented exercise on the real map: 1,400 people are in the lanes by the river when the siren goes. Move the time line to the siren, press Evacuation test and see how long it takes until everybody is behind the line."
	p.people.merge({"count": 1400, "from": 5.0, "to": 5.1, "inside": 1.0, "leave": "end", "end": 6.0, "within": 15.0, "kids": 0.25, "old": 0.14, "families": 0.9}, true)
	p.start = 5.0
	p.hours = 1.5
	Plan.add(p, "area", [[2226, -130], [2322, -130], [2318, -40], [2286, 60], [2288, 134], [2196, 134], [2191, 96], [2204, 50], [2222, 0], [2220, -60]], {"name": "Riverside", "fenced": false})
	Plan.add(p, "fence", [[2224, -133], [2324, -133], [2320, -40], [2288, 60], [2290, 138], [2196, 138]], {"name": "Water's edge"})
	Plan.add(p, "place", [[2262, -100], [2300, -100], [2300, -92], [2262, -92]], {"name": "Upper lanes", "kind": "rest", "stay": [600, 600], "pull": 1.5})
	Plan.add(p, "place", [[2251, -62], [2256, -64], [2271, -50], [2252, -12], [2246, -14], [2262, -48]], {"name": "Middle lane", "kind": "rest", "stay": [600, 600], "pull": 1.5})
	Plan.add(p, "place", [[2284, -40], [2300, -40], [2280, 30], [2262, 30]], {"name": "By the river", "kind": "rest", "stay": [600, 600], "pull": 1.5})
	Plan.add(p, "place", [[2222, 100], [2262, 84], [2262, 130], [2222, 130]], {"name": "Lower lanes", "kind": "rest", "stay": [600, 600], "pull": 1.2})
	Plan.add(p, "home", [[2170, 76]], {"share": 1.0, "name": "Up to the town"})
	Plan.add(p, "home", [[2196, -112]], {"share": 1.0, "name": "Northern street"})
	Plan.add(p, "home", [[2160, -51]], {"share": 1.0, "name": "Field road"})
	Plan.add(p, "route", [[2134, -51], [2171, -53.5], [2171.5, -46], [2170.4, -28], [2190, -16]], {"name": "Ambulance way", "w": 3.4})
	for q: Array in [["assembly", 2192, 4, 0.0], ["firstaid", 2180, -30, 0.0], ["ambulance", 2179, -16.5, 0.0], ["water", 2187, -32, 0.0], ["toilet", 2193.3, -33.3, 0.0, 8], ["control", 2180, -9, 0.0], ["info", 2188, -25, 0.0], ["fire", 2177, -40, 1.57]]:
		Plan.add(p, "service", [[q[1], q[2]]], {"kind": q[0], "a": q[3]}.merged({"n": q[4]} if q.size() > 4 else {}))
	_save(p, "gaula-flood")
