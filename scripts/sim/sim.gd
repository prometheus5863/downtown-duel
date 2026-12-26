extends RefCounted
## The living world, as data: towns, people, goods, creatures, stories and karma. One instance = one dimension.
## No nodes in here, so tests and tools/build_history.gd can run centuries of it headless.
##   step()  = one month: harvest, eat, prices, trade, meet, marry, move, die, stories, forest, knowledge.
## Chance is a hash of (seed, month, who, what) instead of a running stream. Two worlds with the same seed therefore
## roll the same dice, and differ only because of what the player did: that is how "the world without you" works.

const Data := preload("res://scripts/data.gd")
const Minds := preload("res://scripts/sim/minds.gd")          ## personality and choices
const Homes := preload("res://scripts/sim/homes.gd")          ## households and what they own
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const AGES := ["Age of Clearings", "Age of Rails", "Age of Motors", "Age of Power", "Age of Circuits", "Age of Neon"]
const AGE_AT := [0.0, 11.0, 27.0, 46.0, 70.0, 112.0]          ## average knowledge that opens each age
const BENCH := ["Food", "Wealth", "Fairness", "Health", "Peace", "Bonds", "Nature", "Knowledge"]
const START_YEAR := 1834                                     ## Haldwani's market town was founded that year
const YOU := "you"
const LIFE_PARTS := 3
## A month in small steps, so that the game can spread it over several frames.
const PARTS := ["_events", "_harvest", "_eat", "_prices", "_trade", "_life:0", "_life:1", "_life:2", "_homes", "_stories", "_nature", "_know", "_deals", "_measure"]

var s := {}                            ## the whole state: plain Dictionaries / Arrays, saved as it is
var goods: Dictionary = Data.rows("goods")
var towns: Dictionary = Data.table("world").towns
var book: Dictionary = Data.table("people")
var jobs: Dictionary = book.jobs
var roads := {}                        ## town -> [neighbour towns]
var _by_town := {}
var _pub := {}
var _row := {}                         ## good -> [base, food, need, stock wanted per head, keeps]: the hot loops read these
var _foods: Array[String] = []
var _used: Array[String] = []          ## goods people use up besides food
var _open: Array[String] = []          ## goods known in this age
var _open_age := -1
var _worth := {}                       ## town -> job -> value of taking up that job there, kept for the month
var _gives := {}                       ## species -> goods


func _init() -> void:
	for g in goods:
		var G: Dictionary = goods[g]
		var food: bool = G.cat == "food"
		_row[g] = [float(G.base), float(G.get("food", 0.0)), 0.0 if food else float(G.get("need", 0.0)),
			(0.9 if g == "wheat" or g == "rice" else 0.28) if food else maxf(float(G.get("need", 0.03)) * 6.0, 0.22),
			0.985 if g in ["wheat", "rice", "honey"] else 0.86, G.get("season", [])]
		if food:
			_foods.append(g)
		elif G.has("need"):
			_used.append(g)
	for sp in Data.creatures():
		if not sp.begins_with("_"):
			_gives[sp] = Data.creature(sp).get("gives", [])
	for r in Data.table("world").roads:
		for k in [[r[0], r[1]], [r[1], r[0]]]:
			if not roads.has(k[0]):
				roads[k[0]] = []
			roads[k[0]].append(k[1])


# ------------------------------------------------------------------ chance and small helpers

func rnd(a: int, b: int) -> float:
	var h: int = (int(s.seed) * 73856093) ^ (int(s.month) * 19349663) ^ (a * 83492791) ^ (b * 1640531513)
	h = ((h ^ ((h >> 13) & 0x7ffffffff)) * 1274126177) & 0x7fffffffffff
	h = ((h ^ (h >> 16)) * 2654435761) & 0x7fffffffffff
	return float((h >> 9) & 0xffffff) / 16777216.0


func year() -> int:
	return START_YEAR + int(s.month) / 12


func date() -> String:
	return "%s %d" % [MONTHS[int(s.month) % 12], year()]


func age_of(p: Dictionary) -> int:
	return (int(s.month) - int(p.born)) / 12


func person(id: int) -> Dictionary:
	return s.people.get(id, {})


func town_name(t: String) -> String:
	return towns[t].name


func folk(t: String) -> Array:
	if not _by_town.has(t):
		_index()
	return _by_town.get(t, [])


func _index() -> void:
	if _open_age != int(s.age):
		_open_age = int(s.age)
		_open.clear()
		for g in goods:
			if int(goods[g].get("age", 0)) <= _open_age:
				_open.append(g)
	_worth = {}
	_by_town = {}
	for t in s.towns:
		_by_town[t] = []
	for id in s.people:
		_by_town[s.people[id].town].append(id)


func price(t: String, g: String) -> float:
	return s.towns[t].price[g]


func tier(t: String) -> int:
	var n := folk(t).size()
	return 0 if n < 7 else 1 if n < 11 else 2 if n < 18 else 3 if n < 30 else 4


func news(text: String, kind := "life", town := "") -> void:
	s.news.push_front({"m": s.month, "t": text, "k": kind, "town": town})
	if s.news.size() > 60:
		s.news.resize(60)


func diary(p: Dictionary, text: String) -> void:
	p.log.append([s.month, text])
	if p.log.size() > 9:
		p.log.remove_at(1)                      # keep the birth line


# ------------------------------------------------------------------ a new world

func start(seed_value: int, people := 74) -> void:
	s = {"seed": seed_value, "month": 0, "next": 1, "age": 0, "people": {}, "towns": {}, "news": [], "chron": [], "hist": [],
		"arcs": [], "deals": [], "deeds": [], "karma": [], "species": {}, "flows": {}, "bench": [50, 30, 60, 60, 60, 40, 90, 0],
		"past": {}, "homes": {}, "fame": 0.0}
	for t in towns:
		var land: Dictionary = towns[t].land
		var st := {}
		var pr := {}
		for g in goods:
			st[g] = 6.0 if goods[g].cat == "food" else 2.0
			pr[g] = float(goods[g].base)
		st.wheat = 30.0
		st.rice = 16.0
		s.towns[t] = {"stock": st, "price": pr, "coins": 40.0, "know": 0.0, "forest": clampf(0.35 + float(land.wood), 0.0, 1.0),
			"peace": 60.0, "karma": 0.0, "fed": 1.0, "herd": {}, "tooled": 0.2, "fair": 0.0, "fever": 0.0, "variety": 0.5}
	for sp in Data.creatures():
		if not sp.begins_with("_"):
			s.species[sp] = {"n": 1.0, "might": 1.0, "speed": 1.0, "wits": 1.0, "calm": 1.0, "gen": 0}
	# creatures that live beside each town, from what they give and what the land offers
	var sp_list: Array = s.species.keys()
	var i := 0
	for t in towns:
		for k in 5:
			var sp: String = sp_list[int(rnd(900 + i, k) * sp_list.size())]
			s.towns[t].herd[sp] = 1.0
		i += 1
	var share := {}
	for t in towns:
		share[t] = 2.2 if t == "haldwani" else 1.4 if t in ["motahaldu", "mandi"] else 0.9
	var order: Array = towns.keys()
	for n in people / 2:                         # couples first, so there are children from the start
		var t: String = _weighted(order, share, rnd(n, 1))
		var a := _new_person("m", t, -12 * int(19 + rnd(n, 2) * 26), [])
		var b := _new_person("f", t, -12 * int(18 + rnd(n, 3) * 24), [])
		if rnd(n, 4) < 0.75:
			_marry(a, b, true)
			Homes.join(self, b, Homes.found(self, a))
		else:
			Homes.found(self, a)
			Homes.found(self, b)
	_index()
	for id in s.people:
		_pick_job(s.people[id])
	_prices()


func _weighted(keys: Array, w: Dictionary, r: float) -> String:
	var total := 0.0
	for k in keys:
		total += float(w[k])
	r *= total
	for k in keys:
		r -= float(w[k])
		if r <= 0.0:
			return k
	return keys[-1]


func _new_person(sex: String, t: String, born: int, parents: Array) -> Dictionary:
	var id: int = s.next
	s.next = id + 1
	var names: Array = book.men if sex == "m" else book.women
	var type := ""
	var tr := []
	if parents.size() == 2:
		tr = Minds.inherit(self, id, parents[0].tr, parents[1].tr)
		type = Minds.letters(tr)
	else:
		var r := rnd(id, 16) * 100.4
		for m in book.mbti:
			r -= float(book.mbti[m].freq)
			if r <= 0.0:
				type = m
				break
		if type == "":
			type = "ISFJ"
		tr = Minds.from_letters(type, self, id)
	var last: String = String(parents[0].name).get_slice(" ", 1) if parents else book.last[int(rnd(id, 17) * book.last.size())]
	var first := int(rnd(id, 18) * names.size())
	for k in 3:                                      # not a parent's or a big brother's name
		if parents.any(func(q): return String(q.name).begins_with(names[first] + " ") or q.ch.any(func(c): return s.people.has(c) and String(s.people[c].name).begins_with(names[first] + " "))):
			first = (first + 7) % names.size()
	var p := {"id": id, "name": "%s %s" % [names[first], last], "sex": sex, "born": born, "town": t, "mbti": type, "tr": tr, "home": 0, "pn": parents.map(func(q): return q.name), "gen": 1 + (maxi(parents[0].gen, parents[1].gen) if parents else 0),
		"job": "", "skill": 0.4 + rnd(id, 19) * 0.8, "wealth": 30.0 + rnd(id, 20) * 60.0, "hap": 60.0, "hp": 85.0, "sp": 0,
		"pa": [], "ch": [], "fr": {}, "rep": 0.0, "k": 0.0, "look": int(rnd(id, 21) * 1000.0), "log": [], "pay": 0.0}
	s.people[id] = p
	return p


func _marry(a: Dictionary, b: Dictionary, quiet := false) -> void:
	a.sp = b.id
	b.sp = a.id
	a.fr[b.id] = 80.0
	b.fr[a.id] = 80.0
	if quiet:
		return
	for x in [[a, b], [b, a]]:
		diary(x[0], "Married %s." % x[1].name)
		Minds.mark(self, x[0], Minds.ORDER, 0.05)
		x[0].hap = minf(x[0].hap + 20.0, 100.0)
	if a.town != b.town:                             # one of them moves
		var mover: Dictionary = b if _town_score(a, a.town) + _town_score(b, a.town) > _town_score(a, b.town) + _town_score(b, b.town) else a
		_move(mover, a.town if mover == b else b.town, "to live with %s" % (a.name if mover == b else b.name))
	Homes.married(self, a, b)
	news("%s and %s were married in %s." % [a.name, b.name, town_name(a.town)], "love", a.town)
	_ripple(a, b, "a wedding")


# ------------------------------------------------------------------ one month

func step() -> void:
	begin()
	for part in PARTS:
		run(part)


func begin() -> void:
	s.month = int(s.month) + 1
	_index()


func run(part: String) -> void:
	if ":" in part:
		call(part.get_slice(":", 0), int(part.get_slice(":", 1)))
	else:
		call(part)


func _events() -> void:
	var m: int = int(s.month) % 12
	for t in s.towns:
		s.towns[t].fever = maxf(float(s.towns[t].fever) - 0.34, 0.0)
	s["rain"] = float(s.get("rain", 1.0))
	if m == 6:                                         # the monsoon sets the year's harvest
		var r := rnd(1, 700)
		s.rain = 0.55 if r < 0.09 else 0.78 if r < 0.22 else 1.25 if r > 0.9 else 1.0
		if s.rain < 0.6:
			news("The monsoon failed. Fields crack from Motahaldu to Pantnagar.", "world")
			s.chron.append([s.month, "The monsoon failed"])
		elif s.rain > 1.2:
			news("The heaviest rains in years. The Gaula is over its banks.", "world")
			s.chron.append([s.month, "The Gaula flooded"])
			for t in ["gaulapar", "motahaldu", "lalkuan"]:
				for g in ["wheat", "rice", "vegetables"]:
					s.towns[t].stock[g] *= 0.6
	if m == 8 and rnd(2, 701) < 0.16:
		var list: Array = s.towns.keys()
		var t: String = list[int(rnd(3, 702) * list.size())]
		s.towns[t].fever = 1.0
		news("Fever after the rains in %s." % town_name(t), "world", t)
	if m == 0:
		for id in s.people:                             # the winter fair at Ranibagh: people from everywhere meet
			if rnd(id, 703) < 0.16:
				var o: Dictionary = person(_any(id, 704))
				if o and o.id != id and age_of(o) > 14 and age_of(s.people[id]) > 14:
					_like(s.people[id], o, 8.0 + 18.0 * Minds.compat(s.people[id].tr, o.tr))
	if m in [10, 11, 0, 1]:                                # Bhotia traders come down before the passes close
		var road := 1.0 if s.age < 3 else 0.7
		s.towns.bhotia.stock.salt += 7.0 * road
		s.towns.bhotia.stock.wool += 9.0 * road


func _any(a: int, b: int) -> int:
	var ids: Array = s.people.keys()
	return ids[int(rnd(a, b) * ids.size())]


# ------------------------------------------------------------------ work

func _tech(t: String) -> float:
	return (1.0 + float(s.towns[t].know) * 0.019) * (0.82 + 0.36 * float(s.towns[t].tooled))


## What one worker brings in this month, or {} (no season, nothing to work with).
func _output(p: Dictionary, t: String, take := true) -> Dictionary:
	var job: Dictionary = jobs.get(p.job, {})
	if job.is_empty() or job.goods.is_empty():
		return {}
	var T: Dictionary = s.towns[t]
	var land: Dictionary = towns[t].land
	var m: int = int(s.month) % 12
	var best := ""
	var best_v := 0.0
	var qty := 0.0
	for g in job.goods:
		var G: Dictionary = goods[g]
		if int(G.get("age", 0)) > int(s.age):
			continue
		var q := 0.0
		var v := 0.0
		if G.has("make"):
			q = 3.4
			var cost := 0.0
			for i in G.make:
				q = minf(q, float(T.stock[i]) * 0.5 / float(G.make[i]))
				cost += float(G.make[i]) * float(T.price[i])
			v = q * (float(T.price[g]) - cost * 0.9)
		elif G.has("land"):
			var y := float(land[G.land])
			if g == "wood" or g == "herbs" or g == "mushroom":
				y = maxf(y, 0.15) * float(T.forest) * 1.3
			q = 3.5 * y * float(G.season[m])
			if job.name == "Farmer":
				q *= float(s.rain)
			v = q * float(T.price[g])
		else:
			q = 1.7 * (0.6 + 0.4 * float(T.get("calm", 1.0))) * float(G.season[m]) * _herd(t, g)
			v = q * float(T.price[g])
		if v > best_v:
			best_v = v
			best = g
			qty = q
	if best == "":
		return {}
	qty *= 1.0 + minf(float(Homes.home_of(self, p).get("fill", {}).get("work", 0.0)) * 0.03, 0.15)
	qty *= (0.55 + 0.45 * float(p.skill)) * _tech(t) * (0.55 + 0.45 * float(p.hp) / 100.0)
	return {"g": best, "q": qty, "v": best_v}


## How well the creatures around a town supply a good (0 = none of the right kind live here).
func _herd(t: String, g: String) -> float:
	var key := t + g
	if _worth.has(key):
		return _worth[key]
	var sum := 0.0
	var H: Dictionary = s.towns[t].herd
	for sp in H:
		if g in _gives[sp]:
			sum += float(H[sp]) * float(s.species[sp].calm)
	_worth[key] = minf(sum * 0.5, 2.5)
	return _worth[key]


func _harvest() -> void:
	_pub = {}
	for t in s.towns:
		_pub[t] = {"teacher": 0.0, "healer": 0.0, "warden": 0.0, "trader": 0.0, "work": 0}
	for id in s.people:
		var p: Dictionary = s.people[id]
		if p.job == "":
			p.pay = 0.0
			continue
		var t: String = p.town
		var T: Dictionary = s.towns[t]
		var P: Dictionary = _pub[t]
		P.work += 1
		if P.has(p.job):
			P[p.job] += 0.5 + 0.5 * float(p.skill)
			p.pay = minf(float(T.coins) * 0.12, 9.0 + 3.0 * float(p.skill)) if p.job != "trader" else p.pay * 0.6
			if p.job != "trader":
				T.coins -= p.pay
				p.wealth += p.pay
		else:
			var o := _output(p, t)
			var pay := 0.0
			if o:
				var G: Dictionary = goods[o.g]
				var cost := 0.0
				if G.has("make"):
					for i in G.make:
						var used: float = minf(float(G.make[i]) * o.q, float(T.stock[i]))
						T.stock[i] -= used
						cost += used * float(T.price[i])
				T.stock[o.g] += o.q
				if o.g == "wood":
					T.forest = maxf(float(T.forest) - 0.0011 * o.q, 0.02)
				pay = maxf(o.q * float(T.price[o.g]) * 0.85 - cost, 0.0)
				T.coins += o.q * float(T.price[o.g]) * 0.12
				p.skill = minf(float(p.skill) + 0.004, 3.0)
				p["made"] = o.g
			p.wealth += pay
			p.pay = lerpf(float(p.pay), pay, 0.2)
	# creatures give a little without being asked, if there are any and they are calm
	var month: int = int(s.month) % 12
	for t in s.towns:
		var T: Dictionary = s.towns[t]
		var stock: Dictionary = T.stock
		for sp in T.herd:
			var gives: Array = _gives[sp]
			for g in gives:
				if g in _open:
					var R: Array = _row[g]
					var q: float = 0.34 * float(T.herd[sp]) * float(s.species[sp].calm) / gives.size() * (float(R[5][month]) if R[5] else 1.0)
					stock[g] += q * (10.0 / maxf(R[0], 6.0))
					T.coins += q * 0.8


func _eat() -> void:
	for t in s.towns:
		var T: Dictionary = s.towns[t]
		var ids: Array = _by_town[t]
		var want := 0.0
		for id in ids:
			want += 0.6 if age_of(s.people[id]) < 12 else 1.0
		var stock: Dictionary = T.stock
		var pr: Dictionary = T.price
		var have := 0.0
		for g in _foods:
			have += float(stock[g]) * _row[g][1]
		var use := minf(want, have * 0.55) / maxf(have, 0.01)
		T.fed = clampf(have * 0.55 / maxf(want, 0.1), 0.0, 1.0)
		var cost := 0.0
		var kinds := 0
		for g in _foods:
			var R: Array = _row[g]
			var q := float(stock[g]) * use
			kinds += int(q * R[1] > want * 0.05)
			stock[g] = (float(stock[g]) - q) * R[4]
			cost += q * float(pr[g])
		for g in stock:                                # raw goods don't pile up for ever: rust, rot, borrowed tools
			if _row[g][1] == 0.0 and stock[g] > 12.0:
				stock[g] = 12.0 + (stock[g] - 12.0) * 0.97
		for g in _used:
			var need: float = _row[g][2] * ids.size()
			var q := minf(need, float(stock[g]) * 0.5)
			stock[g] -= q
			cost += q * float(pr[g])
			if g == "tools":
				T.tooled = lerpf(float(T.tooled), q / maxf(need, 0.01), 0.12)
			elif g == "medicine":
				T["cured"] = lerpf(float(T.get("cured", 0.0)), q / maxf(need, 0.01), 0.12)
		T.variety = lerpf(float(T.variety), clampf(kinds / 5.0, 0.0, 1.0), 0.25)
		T.coins = minf(float(T.coins) + cost * 0.03, 60.0 + ids.size() * 25.0)
		cost /= maxf(ids.size(), 1.0)
		T["living"] = cost
		var help: float = float(T.coins) * 0.1 if T.peace > 40.0 else 0.0
		for id in ids:
			var p: Dictionary = s.people[id]
			var bill := cost * (0.4 if age_of(p) < 14 else 1.0)
			var fed: float = T.fed
			if p.wealth < bill:
				if p.job == "" or help > bill:             # family and neighbours feed the young and the old
					help -= bill * 0.5
					fed *= 0.92
				else:
					fed *= 0.65
				p.wealth = 0.0
			else:
				p.wealth -= bill
				p.wealth -= maxf(p.wealth - 120.0, 0.0) * 0.022        # the well-off spend more
			var goal := 20.0 + 34.0 * fed + 12.0 * float(T.variety) - 34.0 * float(T.fever) + minf(float(_pub[t].healer) * 40.0 / (ids.size() + 4.0), 9.0) + 9.0 * float(T.get("cured", 0.0)) + minf(float(T.know) * 0.17, 15.0)
			p.hp = clampf(lerpf(float(p.hp), goal - maxf(age_of(p) - 60, 0) * 0.7, 0.12), 0.0, 100.0)
			var joy: float = 26.0 + 26.0 * fed + 0.16 * float(T.peace) + (12.0 if p.sp else 0.0) + minf(p.fr.size() * 2.0, 10.0) + minf(p.wealth * 0.06, 12.0) + 12.0 * clampf(p.k, -1.0, 1.0)
			var nest: Dictionary = Homes.home_of(self, p).get("fill", {})
			joy += minf(nest.get("comfort", 0.0) + nest.get("beauty", 0.0) + nest.get("meaning", 0.0), 8.0) - 3.0
			p.hap = clampf(lerpf(float(p.hap), joy, 0.08), 0.0, 100.0)


func _prices() -> void:
	for t in s.towns:
		var T: Dictionary = s.towns[t]
		var n: float = _by_town[t].size() + 2.0
		var stock: Dictionary = T.stock
		var pr: Dictionary = T.price
		for g in _open:
			var R: Array = _row[g]
			pr[g] = lerpf(pr[g], R[0] * clampf(sqrt(n * R[3] / maxf(stock[g], 0.05)), 0.45, 2.6), 0.45)


# ------------------------------------------------------------------ trade: bargaining, and the choice to cheat

## How long someone can wait for a better price (discount factor). Judging types and the well-off wait longer.
func patience(p: Dictionary) -> float:
	return clampf(0.79 + 0.09 * p.tr[3] + 0.03 * p.tr[2] + minf(float(p.wealth) / 2500.0, 0.08), 0.6, 0.97)


## Rubinstein's alternating offers: the share of the gain the first to speak gets, given both sides' patience.
static func first_share(d1: float, d2: float) -> float:
	return (1.0 - d2) / (1.0 - d1 * d2)


## Chance that p deals honestly with someone of that name and that friendship. Warm people forgive, hard heads keep
## score, orderly people guard their own name.
func honesty(p: Dictionary, name: float, bond: float) -> float:
	var head: float = p.tr[2] * 0.5 + 0.5
	var c: float = 0.77 - 0.09 * p.tr[2] + 0.07 * p.tr[3]
	c += clampf(bond, -100.0, 100.0) * lerpf(0.0020, 0.0038, head)
	c += name * lerpf(0.08, 0.26, head)                              # indirect reciprocity: your name travels ahead of you
	c += clampf(float(p.k), -1.0, 1.0) * 0.14 - (0.14 if p.wealth < 8.0 else 0.0)
	c += (float(s.towns[p.town].peace) - 55.0) * 0.002
	return clampf(c, 0.04, 0.985)


func _trade() -> void:
	for k in s.flows.keys():
		s.flows[k].v = float(s.flows[k].v) * 0.8
		if s.flows[k].v < 0.5:
			s.flows.erase(k)
	# the outside world, down the railway at Lalkuan: keeps prices from running away
	var L: Dictionary = s.towns.lalkuan
	for g in _open:
		if L.price[g] < goods[g].base * 0.62 and L.stock[g] > 6.0:
			var q: float = L.stock[g] * 0.2
			L.stock[g] -= q
			L.coins += q * goods[g].base * 0.1
		elif L.price[g] > goods[g].base * 1.9 and s.age >= 1:
			L.stock[g] += 2.0
	for id in s.people:
		var p: Dictionary = s.people[id]
		if p.job != "trader":
			continue
		var A: Dictionary = s.towns[p.town]
		var best := ""
		var to := ""
		var gain := 0.6
		var sell: Dictionary = A.stock
		var here: Dictionary = A.price
		for n in roads[p.town]:
			var there_pr: Dictionary = s.towns[n].price
			for g in _open:
				if sell[g] > 1.5:
					var d: float = (there_pr[g] * 0.94 - here[g] - 0.25) * minf(sell[g] * 0.35, 8.0)
					if d > gain:
						gain = d
						best = g
						to = n
		if best == "":
			p.pay *= 0.9
			if folk(p.town).size() and rnd(id, 60) < 0.02:
				_move(p, roads[p.town][int(rnd(id, 61) * roads[p.town].size())], "looking for better markets")
			continue
		var B2: Dictionary = s.towns[to]
		var there: Array = folk(to)
		if there.is_empty():
			continue
		# the partner: whoever they know best over there, else a stranger
		var q: Dictionary = {}
		var bond := -999.0
		for o in there:
			var f := float(p.fr.get(o, 0.0)) + (6.0 if s.people[o].job == "trader" else 0.0) + rnd(id * 31 + o, 62) * 6.0
			if f > bond and age_of(s.people[o]) > 16:
				bond = f
				q = s.people[o]
		if q.is_empty():
			continue
		var amount: float = minf(float(A.stock[best]) * 0.35, (3.0 + 2.5 * float(p.skill)) * (1.0 + 0.35 * s.age))
		var margin: float = (float(B2.price[best]) * 0.94 - float(A.price[best])) * amount
		var share := first_share(patience(p), patience(q))
		var pc := rnd(id, 63) < honesty(p, q.rep, p.fr.get(q.id, 0.0))
		var qc := rnd(q.id, 64 + id) < honesty(q, p.rep, q.fr.get(p.id, 0.0))
		if not pc and not qc:
			amount *= 0.25                                       # both cheat: the deal mostly falls through
			margin *= 0.1
		A.stock[best] -= amount
		B2.stock[best] += amount
		var pay := margin * share + (margin * 0.35 if pc != qc and qc else 0.0) - (margin * 0.35 if pc and not qc else 0.0)
		var got := margin * (1.0 - share) * 0.5 + (margin * 0.35 if pc and not qc else 0.0) - (margin * 0.35 if qc and not pc else 0.0)
		p.wealth = maxf(p.wealth + pay, 0.0)
		q.wealth = maxf(q.wealth + got, 0.0)
		p.pay = lerpf(float(p.pay), pay, 0.3)
		p.skill = minf(float(p.skill) + 0.005, 3.0)
		_like(p, q, 5.0 if qc else -26.0, 5.0 if pc else -26.0)
		p.rep = clampf(float(p.rep) * 0.97 + (0.03 if pc else -0.16), -1.0, 1.0)
		q.rep = clampf(float(q.rep) * 0.97 + (0.03 if qc else -0.16), -1.0, 1.0)
		for x in [[p, pc, q], [q, qc, p]]:
			if not x[1]:
				s.towns[x[0].town].peace = maxf(float(s.towns[x[0].town].peace) - 21.0 / (folk(x[0].town).size() + 4.0), 0.0)      # talk of the town in a hamlet, lost in a city
				Minds.mark(self, x[2], Minds.HEAD, 0.02)
				if rnd(x[0].id, 65) < 0.12:
					diary(x[2], "Cheated by %s over %s." % [x[0].name, goods[best].name.to_lower()])
			if absf(x[0].k) > 0.15 and (x[0].k > 0.0) == x[1]:
				_ripple(x[0], x[2], "an honest deal" if x[1] else "a bad deal")
		var key: String = p.town + ">" + to
		if not s.flows.has(key):
			s.flows[key] = {"v": 0.0, "g": best}
		s.flows[key].v += amount
		s.flows[key].g = best


## The town posts what it's short of and what it has too much of. The player can take these (world_state.gd times them).
func _deals() -> void:
	s.deals = s.deals.filter(func(d): return int(d.until) > int(s.month) and s.people.has(int(d.who)))
	for t in s.towns:
		if rnd(t.hash() & 0xffff, 80) > 0.34 or folk(t).is_empty():
			continue
		var T: Dictionary = s.towns[t]
		var best := ""
		var score := 1.35
		var buy := true
		for g in _open:
			var r := float(T.price[g]) / float(goods[g].base) * (0.8 + 0.4 * rnd(g.hash() & 0xffff, t.hash() & 0xffff))
			if r > score or (1.0 / r > score and T.stock[g] > 8.0):
				score = maxf(r, 1.0 / r)
				buy = r > 1.0
				best = g
		if best == "":
			continue
		var who := 0
		for id in folk(t):
			if age_of(s.people[id]) > 17 and (who == 0 or s.people[id].job == "trader"):
				who = id
		if who == 0:
			continue
		var n := 2 + int(rnd(who, 81) * 6.0)
		if not buy:
			n = mini(n, int(T.stock[best] * 0.5))
		if n < 1:
			continue
		s.deals.push_front({"id": int(s.month) * 100 + s.deals.size(), "town": t, "who": who, "g": best, "n": n, "buy": buy,
			"unit": snappedf(float(T.price[best]) * (1.18 if buy else 0.8), 0.1), "until": int(s.month) + 2 + int(rnd(who, 82) * 3.0), "rounds": 0})
	if s.deals.size() > 14:
		s.deals.resize(14)


# ------------------------------------------------------------------ people

func _like(a: Dictionary, b: Dictionary, da: float, db := INF) -> void:
	for x in [[a, b, da], [b, a, da if db == INF else db]]:
		var fr: Dictionary = x[0].fr
		fr[x[1].id] = clampf(float(fr.get(x[1].id, 0.0)) + x[2], -100.0, 100.0)
		if fr.size() > 9:
			var weakest := 0
			var w := 999.0
			for k in fr:
				if absf(fr[k]) < w and k != x[0].sp and k != x[1].id:
					w = absf(fr[k])
					weakest = k
			fr.erase(weakest)


func _life(part: int) -> void:
	if part == 0:
		_arrive()
	var m: int = s.month
	var cap := 100.0 + 42.0 * float(s.age)
	var fert := clampf(1.75 - s.people.size() / cap, 0.05, 1.5)
	for id in s.people.keys():
		if id % LIFE_PARTS != part or not s.people.has(id):
			continue
		var p: Dictionary = s.people[id]
		var age := age_of(p)
		var T: Dictionary = s.towns[p.town]
		var here: Array = _by_town.get(p.town, [])
		# --- death
		var risk := 0.00003 * exp(0.088 * age) * pow(2.0 - float(p.hp) / 100.0, 2.4) + (0.004 if p.hp < 20.0 else 0.0)
		if rnd(id, 30) < risk:
			_die(p)
			continue
		var birthday: bool = (m - int(p.born)) % 12 == 0
		if birthday:
			Minds.grow(self, p)
		if age < 15:
			continue
		if birthday and p.sp == 0 and age >= 23 and p.wealth > 70.0 and p.job != "":      # time to leave the parents' house
			var h := Homes.home_of(self, p)
			if h and p.pa.any(func(x): return x in h.who):
				var bring := Homes.gift(self, p, h)
				Homes.found(self, p, bring)
				diary(p, "Set up house in %s%s." % [town_name(p.town), ", with a %s from home" % Data.table("assets")[bring[0][0]].name.to_lower() if bring else ""])
		# --- meeting people: extraverts meet two a month, introverts one
		if here.size() > 1:
			for k in 2 if p.tr[0] > 0.0 else 1:
				var o: Dictionary = person(here[int(rnd(id, 31 + k) * here.size())])
				if o and o.id != id and age_of(o) > 14:
					_like(p, o, Minds.compat(p.tr, o.tr) * 6.0 - 0.6 + (rnd(id, 33 + k) - 0.5) * 5.0)
					if p.k > 0.25 and rnd(id, 35) < 0.05:
						_ripple(p, o, "a kindness passed on")
		# --- marriage
		if p.sp == 0 and age >= 19 and age < 58:
			for oid in p.fr:
				var o: Dictionary = person(oid)
				if o and o.sp == 0 and o.sex != p.sex and p.fr[oid] > 38.0 and age_of(o) >= 19 and absi(age_of(o) - age) < 13 \
						and not _related(p, o) and rnd(mini(id, oid), 36 + maxi(id, oid)) < 0.11 + 0.1 * Minds.compat(p.tr, o.tr):
					_marry(p, o)
					break
		# --- children
		if p.sex == "f" and p.sp and age < 43 and s.people.has(p.sp) and s.people[p.sp].town == p.town:
			if rnd(id, 37) < 0.030 * fert * float(T.fed) * maxf(1.0 - 0.16 * p.ch.size(), 0.1):
				var dad: Dictionary = s.people[p.sp]
				var c := _new_person("m" if rnd(id, 38) < 0.51 else "f", p.town, m, [dad, p])
				c.pa = [dad.id, p.id]
				c.wealth = 0.0
				c.born = m
				diary(c, "Born in %s to %s and %s." % [town_name(p.town), p.name, dad.name])
				p.ch.append(c.id)
				dad.ch.append(c.id)
				_by_town[p.town].append(c.id)
				Homes.born(self, c, p)
				Minds.mark(self, p, Minds.ORDER, 0.04)
				Minds.mark(self, dad, Minds.ORDER, 0.04)
				news("%s and %s have a %s: %s." % [p.name, dad.name, "son" if c.sex == "m" else "daughter", String(c.name).get_slice(" ", 0)], "birth", p.town)
		# --- work
		if p.job == "" and age >= 16 and age < 68:
			_pick_job(p)
			diary(p, "Started work as a %s in %s." % [jobs[p.job].name.to_lower(), town_name(p.town)])
		elif age >= 70 and p.job != "" and birthday:
			p.job = ""
			diary(p, "Put down the tools at %d." % age)
		elif birthday and p.job != "" and float(p.pay) < float(T.get("living", 5.0)) * 0.9 and rnd(id, 39) < (0.38 - 0.16 * p.tr[3]):
			var old: String = p.job
			_pick_job(p)
			if p.job != old:
				p.skill = maxf(float(p.skill) * 0.5, 0.4)
				diary(p, "Gave up being a %s, became a %s." % [jobs[old].name.to_lower(), jobs[p.job].name.to_lower()])
		# --- moving away
		if p.job != "" and rnd(id, 40) < (0.04 - 0.017 * p.tr[3] + 0.006 * p.tr[1]) * (1.6 if age < 32 else 0.7):
			var to: Array = [p.town] + roads[p.town]
			var forces: Array = to.map(func(n): return _town_score(p, n) * 0.045)
			forces[0] += 0.75 + 0.2 * p.tr[3]             # home has a pull of its own
			var best: String = to[Minds.choose(self, p, forces, 270)]
			if best != p.town:
				_move(p, best, "for better pay" if s.towns[best].get("living", 5.0) >= T.get("living", 5.0) else "for a quieter life")


## People arrive from outside: a trickle, and many more once the railway comes (1884 in real life).
func _arrive() -> void:
	var pull: float = (0.05 + 0.10 * minf(float(s.age), 4.0)) * clampf(1.3 - s.people.size() / (110.0 + 45.0 * float(s.age)), 0.0, 1.0) * (0.3 + 0.7 * float(s.bench[4]) / 70.0)
	if rnd(5, 710) >= pull:
		return
	var t := ""
	var least := 9.0
	for k in s.towns:                               # where there is work and room
		var v: float = folk(k).size() / (44.0 if k == "haldwani" else 15.0) + rnd(k.hash() & 0xffff, 711) * 0.5 - (0.3 if k == "lalkuan" and s.age > 0 else 0.0)
		if v < least:
			least = v
			t = k
	var p := _new_person("m" if rnd(5, 712) < 0.5 else "f", t, int(s.month) - 12 * int(19 + rnd(5, 713) * 16), [])
	_by_town[t].append(p.id)
	Homes.found(self, p)
	_pick_job(p)
	diary(p, "Came to %s from far away, to work as a %s." % [town_name(t), jobs[p.job].name.to_lower()])
	news("%s has come to live in %s." % [p.name, town_name(t)], "move", t)


func _related(a: Dictionary, b: Dictionary) -> bool:
	if a.id in b.pa or b.id in a.pa:
		return true
	for x in a.pa:
		if x in b.pa:
			return true
	return false


func _town_score(p: Dictionary, t: String) -> float:
	var T: Dictionary = s.towns[t]
	var n := folk(t).size()
	var room := (44.0 if t == "haldwani" else 15.0) * (0.75 + 0.2 * float(s.age))
	var v: float = 30.0 * float(T.fed) + 0.25 * float(T.peace) + 26.0 * _job_room(p, t) * (1.2 + 0.25 * p.tr[2]) - 26.0 * maxf(float(n) / room - 0.8, 0.0) + 8.0 * float(T.variety)
	v += 14.0 if n < 6 else 0.0                       # empty houses, cheap land
	if t == "haldwani":
		v += 6.0 + 7.0 * p.tr[0]                          # city lights: a pull for outgoing people, a push for quiet ones
	for f in p.fr:
		if s.people.has(f) and s.people[f].town == t:
			v += float(p.fr[f]) * (0.09 - 0.04 * p.tr[2])
	return v


## 0..1.5: how much this person's work is worth in a town.
func _job_room(p: Dictionary, t: String) -> float:
	if p.job == "":
		return 0.3
	return _job_value(p.job, t) * _apt(p, p.job)


## 0.6 .. 1.6: how well a kind of work suits someone (data/people.json jobs.like is its pull on the four traits).
func _apt(p: Dictionary, job: String) -> float:
	return clampf(1.0 + 0.45 * Minds.pull(p.tr, jobs[job].like), 0.6, 1.6)


func _job_value(job: String, t: String) -> float:
	var W: Dictionary = _worth.get(t, {})
	if W.is_empty():
		_worth[t] = W
	if not W.has(job):
		W[job] = _value_job(job, t)
	return W[job]


func _value_job(job: String, t: String) -> float:
	var T: Dictionary = s.towns[t]
	var land: Dictionary = towns[t].land
	var n := 0
	for id in folk(t):
		n += int(s.people[id].job == job)
	var size := maxf(folk(t).size(), 4.0)
	match job:
		"teacher": return 1.1 - 12.0 * n / size
		"healer": return 0.95 - 15.0 * n / size + 0.4 * float(T.fever)
		"warden": return 0.8 - 22.0 * n / size + 0.5 * (1.0 - float(T.forest))
		"trader": return 1.15 - 6.0 * n / size
	var best := 0.0
	for g in jobs[job].goods:
		var G: Dictionary = goods[g]
		if int(G.get("age", 0)) > int(s.age):
			continue
		var worth := float(T.price[g]) / 8.0
		if G.has("make"):
			var ok := 0.75
			for i in G.make:
				ok = minf(ok, float(T.stock[i]) / 6.0)
			best = maxf(best, ok * float(T.price[g]) / (float(G.base) * 1.0))
		elif G.has("land"):
			best = maxf(best, float(land[G.land]) * minf(worth, 2.5) * 1.6)
		else:
			best = maxf(best, _herd(t, g) * minf(worth, 2.0) * 0.8)
	return minf(best, 1.6) - 1.5 * n / size + (0.35 if job == "farmer" and T.fed < 0.98 else 0.0)


func _pick_job(p: Dictionary) -> void:
	var names: Array = jobs.keys()
	var forces := []
	for j in names:
		var v: float = 1.5 * _job_value(j, p.town) * _apt(p, j)
		for par in p.pa:                                # children know their parents' trade
			if s.people.has(par) and s.people[par].job == j:
				v += 0.25 + 0.15 * p.tr[3]
		forces.append(v)
	p.job = names[Minds.choose(self, p, forces, 250)]
	_worth.erase(p.town)


func _move(p: Dictionary, to: String, why: String) -> void:
	var from: String = p.town
	if from == to or not s.towns.has(to):
		return
	var going := [p]
	if p.sp and s.people.has(p.sp) and s.people[p.sp].town == from:
		going.append(s.people[p.sp])
	for c in p.ch:
		if s.people.has(c) and age_of(s.people[c]) < 17 and s.people[c].town == from:
			going.append(s.people[c])
	for x in going:
		_relocate(x, to)
	Homes.moved(self, p, going)
	diary(p, "Moved to %s, %s." % [town_name(to), why])
	news("%s left %s for %s, %s." % [p.name + (" and family" if going.size() > 1 else ""), town_name(from), town_name(to), why], "move", to)


func _relocate(x: Dictionary, to: String) -> void:
	if _by_town.has(x.town):
		_by_town[x.town].erase(x.id)
		_by_town[to].append(x.id)
	x.town = to


func _homes() -> void:
	Homes.month(self)


func _die(p: Dictionary) -> void:
	var age := age_of(p)
	news("%s of %s has died at %d." % [p.name, town_name(p.town), age], "death", p.town)
	if p.sp and s.people.has(p.sp):
		var w: Dictionary = s.people[p.sp]
		w.sp = 0
		w.hap = maxf(w.hap - 30.0, 0.0)
		w.wealth += p.wealth
		diary(w, "Lost %s." % p.name)
	elif not p.ch.is_empty():
		for c in p.ch:
			if s.people.has(c):
				s.people[c].wealth += p.wealth / p.ch.size()
	for c in p.ch:
		if s.people.has(c):
			diary(s.people[c], "Lost %s." % p.name)
			Minds.mark(self, s.people[c], Minds.OUT, -0.05)
	Homes.passed(self, p)
	if p.ch or p.sp or absf(p.k) > 0.05 or s.karma.any(func(e): return str(e.b) == str(p.id) or str(e.a) == str(p.id)):
		s.past[p.id] = p.name                              # the name lives on in family trees and on the karma graph
	s.people.erase(p.id)
	if _by_town.has(p.town):
		_by_town[p.town].erase(p.id)


# ------------------------------------------------------------------ stories

func _stories() -> void:
	var busy := {}
	for a in s.arcs:
		for w in a.who:
			busy[w] = true
	for a in s.arcs.duplicate():
		var alive := true
		for w in a.who:
			alive = alive and s.people.has(w)
		if not alive:
			s.arcs.erase(a)
			continue
		var tpl: Dictionary = book.stories[a.tpl]
		var ch: Dictionary = tpl.chapters[a.ch]
		if a.helped or int(s.month) - int(a.since) >= int(ch.wait):
			_turn(a, tpl, ch)
	if s.arcs.size() < 6 + s.people.size() / 40 and s.people.size() > 10:
		for k in 9:
			var i := int(rnd(k, 90) * book.stories.size())
			var p: Dictionary = person(_any(k, 91))
			if p and not busy.has(p.id):
				var who := _cast(book.stories[i], p, busy)
				if who.size() > 0:
					s.arcs.append({"id": int(s.month) * 10 + k, "tpl": i, "who": who, "ch": 0, "since": s.month, "helped": false})
					diary(p, fill(book.stories[i].chapters[0].text, s.arcs[-1]))
					p["did"] = p.get("did", []) + [i]
					break


func _cast(tpl: Dictionary, p: Dictionary, busy: Dictionary) -> Array:
	var need: Dictionary = tpl.need
	var age := age_of(p)
	if book.stories.find(tpl) in p.get("did", []):      # nobody lives the same story twice
		return []
	if age < int(need.min) or age > int(need.max) or need.has("single") and p.sp or need.has("poor") and p.wealth > 45.0 \
			or need.has("letter") and not String(need.letter) in p.mbti or need.has("job") and p.job != need.job:
		return []
	if tpl.cast == "none":
		return [p.id]
	if tpl.cast == "child":
		for c in p.ch:
			if s.people.has(c) and s.people[c].town != p.town and age_of(s.people[c]) > 17 and not busy.has(c):
				return [p.id, c]
		return []
	var far: bool = tpl.cast == "far"
	var pool: Array = []
	for t in (roads[p.town] if far else [p.town]):
		pool.append_array(folk(t))
	var best := 0
	var top := -999.0
	for id in pool:
		var o: Dictionary = s.people[id]
		if id == p.id or busy.has(id) or age_of(o) < 19 or id == p.sp:
			continue
		if far and (o.sp or o.sex == p.sex or absi(age_of(o) - age) > 10):
			continue
		var v := rnd(id, 92) * 30.0 + float(p.fr.get(id, 0.0)) * (-1.0 if tpl.cast == "rival" else 1.0)
		if v > top:
			top = v
			best = id
	return [p.id, best] if best else []


## End of a chapter: the good ending when the player helped, otherwise it depends on who they are.
func _turn(a: Dictionary, tpl: Dictionary, ch: Dictionary) -> void:
	var p: Dictionary = person(a.who[0])
	var luck := 0.30 + 0.12 * float(p.skill) + (float(p.hap) - 55.0) * 0.004 + 0.15 * float(p.rep) + (float(s.towns[p.town].peace) - 55.0) * 0.003
	var good: bool = a.helped or rnd(a.who[0], 95) < luck
	var end: Dictionary = ch.good if good else ch.bad
	var text := fill(end.text, a)
	for w in a.who:
		if s.people.has(w):
			diary(s.people[w], text)
	news(text, "story" if good else "sad", p.town)
	_effects(end.fx, a)
	a.ch += 1
	a.since = s.month
	a.helped = false
	if a.ch >= tpl.chapters.size() or (not good and rnd(a.who[0], 96) < 0.5) or not s.people.has(a.who[0]):
		s.arcs.erase(a)


func _effects(fx: Dictionary, a: Dictionary) -> void:
	var p: Dictionary = person(a.who[0])
	var q: Dictionary = person(a.who[1]) if a.who.size() > 1 else {}
	var T: Dictionary = s.towns[p.town]
	for k in fx:
		var v = fx[k]
		match k:
			"aff": _like(p, q, v)
			"marry":
				if p.sp == 0 and q.sp == 0:
					_marry(p, q)
			"b_home": _move(q, p.town, "back home")
			"a_job": p.job = v if age_of(p) < 70 else p.job
			"t_peace": T.peace = clampf(float(T.peace) + v, 0.0, 100.0)
			"t_know": T.know = float(T.know) + v * 0.35
			"t_forest": T.forest = clampf(float(T.forest) + v, 0.02, 1.0)
			"t_fair": T.fair = clampf(float(T.fair) + v, 0.0, 30.0)
			"t_food": T.stock.wheat = maxf(float(T.stock.wheat) + v, 0.0)
			"t_wood": T.stock.wood += v
			"t_tools": T.stock.tools += v
			"t_mithai": T.stock.mithai += v
			"t_health":
				T.fever = maxf(float(T.fever) - 0.6, 0.0) if v > 0 else float(T.fever) + 0.3
				for id in folk(p.town):
					s.people[id].hp = clampf(float(s.people[id].hp) + v, 0.0, 100.0)
			"t_herd":
				for sp in T.herd:
					T.herd[sp] = clampf(float(T.herd[sp]) + v * 0.4, 0.0, 6.0)
			"a_skill": p.skill = minf(float(p.skill) + v, 3.0)
			"a_rep": p.rep = clampf(float(p.rep) + v, -1.0, 1.0)
			"b_rep": q.rep = clampf(float(q.rep) + v, -1.0, 1.0)
			_:
				var x: Dictionary = p if k.begins_with("a_") else q
				var f: String = k.substr(2)
				x[f] = clampf(float(x[f]) + v, 0.0, 100.0 if f != "wealth" else 99999.0)


func fill(text: String, a: Dictionary) -> String:
	var p: Dictionary = person(a.who[0])
	var q: Dictionary = person(a.who[1]) if a.who.size() > 1 else {}
	return text.format({"a": p.get("name", "Someone"), "b": q.get("name", "someone"), "t": town_name(p.town) if p else "town", "u": town_name(q.town) if q else ""})


## The story a person is in right now, or {}.
func story_of(id: int) -> Dictionary:
	for a in s.arcs:
		if id in a.who:
			return a
	return {}


func chapter(a: Dictionary) -> Dictionary:
	return book.stories[a.tpl].chapters[a.ch]


## The player did what a chapter asked. The good ending follows with the next month.
func help(a: Dictionary, weight := 0.5) -> void:
	a.helped = true
	deed("help", int(a.who[0]), weight, "helped with \"%s\"" % book.stories[a.tpl].title)


# ------------------------------------------------------------------ land, creatures, knowledge

func _nature() -> void:
	var green := 0.0
	for t in s.towns:
		var T: Dictionary = s.towns[t]
		var w: float = _pub[t].warden
		# fields, houses and roads take their share; wardens and regrowth give some back
		T.forest = clampf(float(T.forest) + 0.0030 * float(T.forest) * (1.0 - float(T.forest)) + 0.0008 * w - 0.000035 * folk(t).size() * (1.0 + 0.35 * float(s.age)), 0.02, 1.0)
		green += float(T.forest)
		var hunger := 1.0 - float(T.fed)
		var goal := 58.0 + 5.0 * minf(w, 3.0) - 60.0 * hunger + 10.0 * clampf(float(T.karma) * 0.3, -1.0, 1.0) + float(T.fair) * 0.4
		T.peace = clampf(lerpf(float(T.peace), goal, 0.05), 0.0, 100.0)
		T.karma = float(T.karma) * 0.985
		var calm := 0.0
		for sp in T.herd:
			var S: Dictionary = s.species[sp]
			T.herd[sp] = clampf(float(T.herd[sp]) + 0.010 * (float(T.forest) - 0.32) + 0.004 * w + 0.006 * (float(S.calm) - 1.0), 0.05, 6.0)
			calm += float(S.calm)
		T["calm"] = calm / maxf(T.herd.size(), 1.0)
	green /= s.towns.size()
	var i := 0
	for sp in s.species:                                  # slow drift; the player's deeds push much harder (see press())
		var S: Dictionary = s.species[sp]
		i += 1
		S.n = clampf(float(S.n) + 0.01 * (green - 0.4) + 0.02 * (1.0 - float(S.n)), 0.1, 2.0)
		for k in ["might", "speed", "wits", "calm"]:
			S[k] = clampf(float(S[k]) + (rnd(i, 100 + k.length() * 3 + k.unicode_at(0)) - 0.5) * 0.008 + (1.0 - float(S[k])) * 0.002, 0.6, 1.7)
		if int(s.month) % 24 == 0:
			S.gen = int(S.gen) + 1


## Evolution under pressure from the player: what you hunt grows fast and wary, what you feed grows calm.
func press(sp: String, kind: String) -> void:
	if not s.species.has(sp):
		return
	var S: Dictionary = s.species[sp]
	match kind:
		"hunt":
			S.speed = minf(float(S.speed) + 0.035, 1.7)
			S.might = minf(float(S.might) + 0.02, 1.7)
			S.calm = maxf(float(S.calm) - 0.045, 0.6)
			S.n = maxf(float(S.n) - 0.05, 0.1)
		"spare":
			S.calm = minf(float(S.calm) + 0.03, 1.7)
			S.wits = minf(float(S.wits) + 0.02, 1.7)
		"friend":
			S.calm = minf(float(S.calm) + 0.06, 1.7)
			S.wits = minf(float(S.wits) + 0.035, 1.7)
			S.n = minf(float(S.n) + 0.03, 2.0)


func _know() -> void:
	var sum := 0.0
	var n := 0
	for t in s.towns:
		var T: Dictionary = s.towns[t]
		var teach: float = _pub[t].teacher
		var bright := 0.0
		for id in folk(t):
			var p: Dictionary = s.people[id]
			if p.job != "" and p.tr[1] > 0.0:
				bright += p.tr[1] * (1.6 if p.job in ["teacher", "artisan"] else 1.0)
		var paper := minf(float(T.stock.paper) * 0.04, 0.5) if s.age >= 1 else 0.0
		T.know = minf(float(T.know) + (0.0045 * sqrt(teach) + 0.0046 * sqrt(bright)) * (1.0 + paper) * (0.4 + 0.6 * float(T.fed)) * (1.35 - float(T.know) * 0.0045), 130.0)
		var near := 0.0
		for o in roads[t]:
			near = maxf(near, float(s.towns[o].know))
		T.know += maxf(near - float(T.know), 0.0) * 0.008
		sum += float(T.know) * folk(t).size()
		n += folk(t).size()
	s["know"] = sum / maxf(n, 1)
	var age := 0
	for i in AGE_AT.size():
		if s.know >= AGE_AT[i]:
			age = i
	if age > int(s.age):
		s.age = age
		news("A new age: the %s." % AGES[age], "age")
		s.chron.append([s.month, "The %s began" % AGES[age]])


# ------------------------------------------------------------------ how is the world doing?

func _measure() -> void:
	if int(s.month) % 3:                                  # once a season is enough
		return
	var n := maxf(s.people.size(), 1.0)
	var wealth: Array = []
	var hp := 0.0
	var pals := 0.0
	var real := 0.0
	var grown := 0
	for id in s.people:
		var p: Dictionary = s.people[id]
		hp += float(p.hp)
		if age_of(p) >= 18:
			grown += 1
			wealth.append(float(p.wealth) + 10.0)
			var good := 0
			for f in p.fr:
				good += int(p.fr[f] > 25.0) - int(p.fr[f] < -25.0)
			pals += clampf(good * 9.0, -20.0, 60.0) + (28.0 if p.sp else 0.0)
			real += float(p.pay) / maxf(float(s.towns[p.town].get("living", 5.0)), 1.0)
	wealth.sort()
	var cum := 0.0
	var tot := 0.0
	for i in wealth.size():
		cum += wealth[i] * (i + 1)
		tot += wealth[i]
	var gini := (2.0 * cum / maxf(wealth.size() * tot, 1.0) - (wealth.size() + 1.0) / maxf(wealth.size(), 1.0)) if wealth else 0.0
	var fed := 0.0
	var vary := 0.0
	var peace := 0.0
	var green := 0.0
	var fair := 0.0
	var alive := 0.0
	for t in s.towns:
		var T: Dictionary = s.towns[t]
		var k := folk(t).size() / n
		fed += float(T.fed) * k
		vary += float(T.variety) * k
		peace += float(T.peace) * k
		green += float(T.forest) / s.towns.size()
		fair += float(T.fair) * k
	for sp in s.species:
		alive += float(s.species[sp].n) / s.species.size()
	var now := [100.0 * (0.72 * fed + 0.28 * vary), 100.0 * (1.0 - exp(-0.16 * real / maxf(grown, 1) * (0.6 + 0.14 * float(s.age)))), 118.0 * (1.0 - gini) - 12.0 + fair, hp / n * 1.06, peace * 1.15,
		1.35 * pals / maxf(grown, 1), 100.0 * (0.8 * green + 0.2 * minf(alive, 1.0)), float(s.know)]
	for i in 8:
		s.bench[i] = clampf(lerpf(float(s.bench[i]), now[i], 0.45), 0.0, 100.0)
	if int(s.month) % 12 == 0:
		var row := [int(s.month), s.people.size(), int(s.age)]
		for b in s.bench:
			row.append(snappedf(b, 0.1))
		s.hist.append(row)


# ------------------------------------------------------------------ karma

## Something the player did. `who` = a person id, or a town / species id. weight -1..1.
func deed(kind: String, who, weight: float, text: String) -> void:
	s.deeds.push_front({"m": s.month, "k": kind, "who": who, "w": weight, "t": text})
	if s.deeds.size() > 80:
		s.deeds.resize(80)
	_edge(YOU, who, weight, text)
	if who is int and s.people.has(who):
		var p: Dictionary = s.people[who]
		p.k = clampf(float(p.k) + weight, -1.5, 1.5)
		Minds.mark(self, p, Minds.HEAD, -0.05 * weight)
		Minds.mark(self, p, Minds.OUT, 0.03 * weight)
		p.hap = clampf(float(p.hap) + weight * 20.0, 0.0, 100.0)
		s.towns[p.town].karma = float(s.towns[p.town].karma) + weight * 0.5
	elif who is String and s.towns.has(who):
		s.towns[who].karma = float(s.towns[who].karma) + weight
		s.towns[who].peace = clampf(float(s.towns[who].peace) + weight * 4.0, 0.0, 100.0)


## The player's name in a town, -1..1. Decides prices, patience and whether people deal straight with you.
func standing(t: String) -> float:
	var sum := float(s.towns[t].karma) * 0.35
	for d in s.deeds:
		sum += float(d.w) * 0.03
	sum += float(s.get("fame", 0.0))
	return clampf(sum, -1.0, 1.0)


## What you did to someone travels on: they pass part of it to whoever they deal with next.
func _ripple(a: Dictionary, b: Dictionary, text: String) -> void:
	if absf(a.k) < 0.12:
		return
	var w: float = clampf(a.k * 0.5, -1.0, 1.0)
	_edge(a.id, b.id, w, text)
	b.k = clampf(float(b.k) + w * 0.6, -1.5, 1.5)
	a.k = float(a.k) * 0.8


func _edge(a, b, w: float, text: String) -> void:
	for e in s.karma:
		if typeof(e.a) == typeof(a) and typeof(e.b) == typeof(b) and e.a == a and e.b == b:
			e.w = clampf(float(e.w) + w, -3.0, 3.0)
			e.t = text
			e.m = s.month
			return
	s.karma.append({"a": a, "b": b, "w": w, "m": s.month, "t": text})
	if s.karma.size() > 140:                               # forget the faintest
		var i := 0
		for k in s.karma.size():
			if absf(s.karma[k].w) + (0.4 if typeof(s.karma[k].a) == TYPE_STRING else 0.0) < absf(s.karma[i].w):
				i = k
		s.karma.remove_at(i)


func karma_name(x) -> String:
	if x is String:
		return "You" if x == YOU else town_name(x) if s.towns.has(x) else Data.creature(x).get("name", x)
	return s.people[x].name if s.people.has(x) else s.past.get(x, "Someone gone")


# ------------------------------------------------------------------ copies and saving

func copy():
	var c = get_script().new()
	c.s = s.duplicate(true)
	return c


func pack() -> String:
	return Marshalls.raw_to_base64(var_to_bytes(s).compress(FileAccess.COMPRESSION_DEFLATE))


func unpack(text: String) -> bool:
	var raw := Marshalls.base64_to_raw(text).decompress_dynamic(-1, FileAccess.COMPRESSION_DEFLATE)
	var d = bytes_to_var(raw) if raw.size() > 0 else null
	if not (d is Dictionary) or not d.has("people"):
		return false
	s = d
	_by_town = {}
	return true
