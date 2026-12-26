extends SceneTree
## The world simulation (scripts/sim/sim.gd), without a scene: same dice for two worlds, the player's deeds as the only
## difference, bargaining maths, stories, marriages and moves, prices, saving.

const Sim := preload("res://scripts/sim/sim.gd")
const Data := preload("res://scripts/data.gd")
var fails := 0
var passes := 0


func ok(c: bool, what: String, got := "") -> void:
	print("%s %s%s" % ["PASS" if c else "FAIL", what, "" if c else "  -> " + got])
	passes += int(c)
	fails += int(not c)


func _init() -> void:
	var hist: Dictionary = Data.table("history")
	ok(hist.ages.has("2026") and hist.hist.size() == 192, "192 years of history ship with the game", str(hist.hist.size()))
	var a = Sim.new()
	ok(a.unpack(hist.ages["2026"].data), "today's world loads")
	ok(a.year() == 2026 and a.s.people.size() > 150, "it is 2026 and people live here", "%d, %d people" % [a.year(), a.s.people.size()])

	# --- game theory
	ok(is_equal_approx(Sim.first_share(0.8, 0.8), 1.0 / 1.8), "equal patience: the first to speak gets 1/(1+d)")
	ok(Sim.first_share(0.95, 0.7) > 0.8 and Sim.first_share(0.7, 0.95) < 0.2, "the patient side gets more")
	var f: Dictionary = a.person(a.s.people.keys()[0]).duplicate(true)
	f.merge({"tr": [-0.5, -0.5, -0.6, 0.6], "k": 0.0, "wealth": 50.0}, true)
	var warm: float = a.honesty(f, 0.0, 0.0)
	f.tr = [0.5, -0.5, 0.6, -0.6]
	var cold: float = a.honesty(f, 0.0, 0.0)
	ok(warm > cold + 0.1, "types differ in how they deal with strangers", "%.2f %.2f" % [warm, cold])
	ok(a.honesty(f, 0.8, 0.0) > a.honesty(f, -0.8, 0.0) + 0.2, "a good name is worth honest deals")
	ok(Sim.Minds.compat([.5, .6, -.5, -.5], [-.5, .6, .5, -.5]) > Sim.Minds.compat([.5, -.6, .5, .5], [-.5, .6, -.5, -.5]), "like minds get on")

	# --- a world without the player, rolled with the same dice
	var b = a.copy()
	for i in 6:
		a.step()
		b.step()
	ok(var_to_str(a.s) == var_to_str(b.s), "same seed, same deeds: the same world")
	var town := "motahaldu"
	for id in a.folk(town):
		a.deed("help", id, 0.6, "helped out")
	for sp in a.s.towns[town].herd:
		for i in 6:
			a.press(sp, "friend")
	var kin: int = a.s.people.keys()[5]
	for i in 6:
		b.press("Blob/GreenBlob", "hunt")
	var moved := 0
	var wed := 0
	var helped := 0
	var lived := {}
	for id in a.s.people:
		lived[id] = [a.s.people[id].town, a.s.people[id].sp]
	for i in 48:
		for arc in a.s.arcs:                       # help everybody who asks
			if not arc.helped and i % 3 == 0:
				a.help(arc)
				helped += 1
		a.step()
		b.step()
	for id in a.s.people:
		if lived.has(id):
			moved += int(a.s.people[id].town != lived[id][0])
			wed += int(a.s.people[id].sp != lived[id][1] and a.s.people[id].sp > 0)
	ok(moved > 5, "people move to other towns", str(moved))
	ok(wed >= 2, "people marry", str(wed))
	ok(helped > 10, "there are stories to help with", str(helped))
	print("     with you    ", a.s.bench.map(func(x): return snappedf(x, 0.1)))
	print("     without you ", b.s.bench.map(func(x): return snappedf(x, 0.1)))
	var better := 0
	for i in 8:
		better += int(a.s.bench[i] >= b.s.bench[i])
	ok(better >= 5 and a.s.bench[4] > b.s.bench[4], "helping leaves a better world than doing nothing", str(better))
	var second := 0
	for e in a.s.karma:
		second += int(e.a is int)
	ok(second > 5, "karma travels on from the people you helped", str(second))
	ok(a.s.species["Blob/GreenBlob"].calm > b.s.species["Blob/GreenBlob"].calm, "hunted creatures grow warier")
	ok(b.s.species["Blob/GreenBlob"].speed > a.s.species["Blob/GreenBlob"].speed, "and faster")

	# --- markets
	var p0: float = a.price(town, "bread")
	a.s.towns[town].stock.bread += 80.0
	a._prices()
	a._prices()
	ok(a.price(town, "bread") < p0 or p0 <= 3.3, "selling a lot lowers the price", "%.2f %.2f" % [p0, a.price(town, "bread")])
	ok(a.s.deals.size() > 3, "towns post deals", str(a.s.deals.size()))
	ok(a.s.flows.size() > 3, "goods travel between towns", str(a.s.flows.size()))
	var clean := true
	for t in a.s.towns:
		for g in a.goods:
			clean = clean and a.s.towns[t].stock[g] >= 0.0 and a.s.towns[t].stock[g] < 5000.0 and is_finite(a.s.towns[t].price[g])
	ok(clean, "stocks and prices stay sane")
	var c = Sim.new()
	ok(c.unpack(a.pack()) and var_to_str(c.s) == var_to_str(a.s), "a world survives saving")
	ok(kin > 0, "ids stay numbers")
	print("%s: %d passed, %d failed" % ["OK" if fails == 0 else "FAILED", passes, fails])
	quit(1 if fails else 0)
