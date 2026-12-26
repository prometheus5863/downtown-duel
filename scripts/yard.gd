extends Node3D
## One family's plot. Looking at it tells whose things these are, since when, and why they have them.

const Data := preload("res://scripts/data.gd")

var home := 0
var world: Node
var sign := 0
var display_name := ""

var _page := 0


func _ready() -> void:
	add_to_group("interactable")
	display_name = title()


func family() -> Dictionary:
	return world.sim.s.homes.get(home, {})


func title() -> String:
	var h := family()
	if h.is_empty():
		return "an empty plot"
	var names := {}
	for w in h.who:
		if world.sim.s.people.has(w):
			names[String(world.sim.s.people[w].name).get_slice(" ", 1)] = true
	if h.who.size() == 1 and world.sim.s.people.has(h.who[0]):
		return "%s's home" % world.sim.s.people[h.who[0]].name
	return "the %s home" % " & ".join(names.keys().slice(0, 2))


func can_interact() -> bool:
	return not family().is_empty() and not family().items.is_empty()


func talk_begin() -> Dictionary:
	_page = 0
	return _show()


func talk_choose(_o: String) -> Dictionary:
	_page += 1
	return _show()


func talk_end(_r: String) -> void:
	pass


func _show() -> Dictionary:
	var h := family()
	var sim = world.sim
	var A := Data.table("assets")
	var lines: Array[String] = []
	if _page == 0:
		for w in h.who:
			if sim.s.people.has(w):
				var p: Dictionary = sim.s.people[w]
				lines.append("%s, %d · %s" % [p.name, sim.age_of(p), sim.jobs[p.job].name if p.job != "" else "child" if sim.age_of(p) < 16 else "retired"])
		lines.append("")
	var per := 6 if h.who.size() < 3 else 4
	var items: Array = h.items.duplicate()
	items.sort_custom(func(a, b): return int(a[3] != "") > int(b[3] != ""))        # the ones with a story first
	for it in items.slice(_page * per, _page * per + per):
		var a: Dictionary = A[it[0]]
		var from := ""
		if a.spot == "tree":
			from = it[4]
		elif it[3] != "":
			from = "was %s's" % it[3]
		else:
			from = it[4]
		lines.append("%s (%d) · %s%s" % [a.name, sim.START_YEAR + int(it[1]) / 12, from, ", worn" if float(it[2]) < 0.3 else ""])
	var more := items.size() > (_page + 1) * per
	return {"title": title().capitalize() if h.who.size() == 1 else "The " + title().trim_prefix("the "), "text": "\n".join(lines), "options": ["Look at the rest", "Leave"] if more else ["Leave"], "end": ""}
