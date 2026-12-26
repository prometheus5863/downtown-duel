extends SceneTree
## Runs the world from 1834 to today, prints how it went, and writes data/history.json (yearly benchmarks + a snapshot
## of every age, for time hops):  godot --headless --path . -s tools/build_history.gd [-- dry]
const Data := preload("res://scripts/data.gd")
const Sim := preload("res://scripts/sim/sim.gd")
const NOW := 2026

func _init() -> void:
	var seed_value := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 7
	var sim = Sim.new()
	sim.start(seed_value)
	var t0 := Time.get_ticks_msec()
	var shots := {}
	var age := -1
	var cost := {}
	for i in (NOW - Sim.START_YEAR) * 12:
		if i < 2200:
			sim.step()
		else:                                   # the last years: time each part, with today's population
			sim.begin()
			for part in Sim.PARTS:
				var t1 := Time.get_ticks_usec()
				sim.run(part)
				cost[part] = cost.get(part, 0.0) + (Time.get_ticks_usec() - t1) / 1000.0
		if sim.s.age != age and (age >= 0 or i > 24):
			age = sim.s.age
			shots[str(sim.year())] = {"age": age, "data": sim.pack()}
			print("%d  %s begins, %d people" % [sim.year(), Sim.AGES[age], sim.s.people.size()])
	var ms := Time.get_ticks_msec() - t0
	shots[str(NOW)] = {"age": sim.s.age, "data": sim.pack()}
	print("year  people age  ", "  ".join(Sim.BENCH))
	for r in sim.s.hist:
		if int(r[0]) % 240 == 0 or r == sim.s.hist[-1]:
			print("%d  %4d  %d   " % [Sim.START_YEAR + int(r[0]) / 12, r[1], r[2]], "  ".join(r.slice(3).map(func(x): return "%5.1f" % x)))
	print("towns ", " ".join(sim.s.towns.keys().map(func(t): return "%s:%d" % [t, sim.folk(t).size()])))
	var jobs := {}
	var fam := 0
	for id in sim.s.people:
		var p = sim.s.people[id]
		jobs[p.job] = jobs.get(p.job, 0) + 1
		fam += int(p.sp > 0)
	print("jobs ", jobs, " married ", fam, " arcs ", sim.s.arcs.size(), " deals ", sim.s.deals.size())
	print("ms per month %.2f, snapshot %d KB" % [float(ms) / ((NOW - Sim.START_YEAR) * 12), shots[str(NOW)].data.length() / 1024])
	print("ms by part, today: ", " ".join(cost.keys().map(func(k): return "%s %.1f" % [k, cost[k] / ((NOW - Sim.START_YEAR) * 12 - 2200)])))
	var owned := {}
	var old := 0
	var count := 0
	for h in sim.s.homes.values():
		for it in h.items:
			owned[it[0]] = owned.get(it[0], 0) + 1
			old += int(it[3] != "")
			count += 1
	var gens := {}
	for id in sim.s.people:
		gens[sim.s.people[id].gen] = gens.get(sim.s.people[id].gen, 0) + 1
	print("homes %d, things %d (%d kinds, %d with a story), generations %s" % [sim.s.homes.size(), count, owned.size(), old, gens])
	for id in sim.s.people:
		var p = sim.s.people[id]
		var h = Sim.Homes.home_of(sim, p)
		if sim.age_of(p) in range(50, 60) and h and h.items.size() > 7:
			print("%s, %d, %s, %s of %s, traits %s" % [p.name, sim.age_of(p), p.mbti, p.job, p.town, p.tr.map(func(x): return snappedf(x, 0.1))])
			for l in p.log:
				print("    %d  %s" % [Sim.START_YEAR + l[0] / 12, l[1]])
			for it in h.items:
				print("    · %s (%d) %s %s" % [Data.table("assets")[it[0]].name, Sim.START_YEAR + it[1] / 12, it[4], "from " + it[3] if it[3] else ""])
			break
	for n in sim.s.news.slice(0, 14):
		print("  - ", n.t)
	if not "dry" in OS.get_cmdline_user_args():
		var f := FileAccess.open(OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "res://data/history.json", FileAccess.WRITE)
		f.store_string(JSON.stringify({"_doc": "Written by tools/build_history.gd: the world from 1834 to today without a player.", "hist": sim.s.hist, "chron": sim.s.chron, "ages": shots}))
	quit()
