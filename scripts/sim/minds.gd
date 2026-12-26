extends RefCounted
## Personality as physics. A person's nature is four numbers from -1 to 1 (outgoing, imaginative, head, orderly);
## the MBTI letters are only their signs. Everything they could do pulls on those numbers with some force, and every
## choice in the game (a job, a town, a partner, a chair, where to walk next) goes through choose():
##     chance of an option  ~  exp(force / temperature)          (the logit model of discrete choice)
## Temperature is how impulsive someone is, so an orderly person nearly always takes the strongest pull and a
## spontaneous one often doesn't. Children blend their parents (about half of it), age and events move the numbers.

const OUT := 0
const IMAG := 1
const HEAD := 2
const ORDER := 3
const MEAN := [0.0, -0.18, -0.10, 0.06]        ## the population's average: slightly practical, warm, orderly
const CHANGED := [["quieter", "more outgoing"], ["more practical", "more curious"], ["softer-hearted", "harder-headed"], ["freer", "more settled"]]
const LIKES := [["likes peace and quiet", "likes company"], ["practical", "curious"], ["for the family", "likes things that work"], ["likes a bit of mess", "likes order"]]


static func letters(tr: Array) -> String:
	return ("E" if tr[0] > 0.0 else "I") + ("N" if tr[1] > 0.0 else "S") + ("T" if tr[2] > 0.0 else "F") + ("J" if tr[3] > 0.0 else "P")


static func from_letters(m: String, sim, id: int) -> Array:
	var out := []
	for i in 4:
		var v: float = 0.12 + 0.75 * sim.rnd(id, 210 + i)
		out.append(v if m[i] == "ENTJ"[i] else -v)
	return out


## Normal-ish noise from three hashed rolls.
static func bell(sim, a: int, b: int) -> float:
	return (sim.rnd(a, b) + sim.rnd(a, b + 1000) + sim.rnd(a, b + 2000)) * 2.0 - 3.0


static func inherit(sim, id: int, a: Array, b: Array) -> Array:
	var out := []
	for i in 4:
		out.append(clampf(lerpf(MEAN[i], (a[i] + b[i]) * 0.5, 0.55) + bell(sim, id, 220 + i) * 0.42, -1.0, 1.0))
	return out


## How strongly something with this appeal pulls on someone, about -1.5 .. 1.5.
static func pull(tr: Array, like: Array) -> float:
	return tr[0] * like[0] + tr[1] * like[1] + tr[2] * like[2] + tr[3] * like[3]


static func temperature(tr: Array) -> float:
	return clampf(0.26 - 0.13 * tr[3] + 0.05 * tr[0], 0.08, 0.5)


## Index of the option they take. forces: one number per option, about -2 .. 3.
static func choose(sim, p: Dictionary, forces: Array, salt: int) -> int:
	var best := -1
	var top := -INF
	var heat := temperature(p.tr)
	for i in forces.size():
		var u := clampf(sim.rnd(p.id, salt + i * 7), 0.0001, 0.9999)
		var v: float = forces[i] - heat * log(-log(u))
		if v > top:
			top = v
			best = i
	return best


## An event leaves a mark. Tells the diary when it turns someone into another type.
static func mark(sim, p: Dictionary, axis: int, amount: float) -> void:
	p.tr[axis] = clampf(p.tr[axis] + amount, -1.0, 1.0)
	var now := letters(p.tr)
	if now != p.mbti:
		p.mbti = now
		if sim.age_of(p) >= 18:
			sim.diary(p, "Changed over the years: %s now." % CHANGED[axis][int(p.tr[axis] > 0.0)])


## Once a year. People grow more settled and kinder with age, and a little quieter.
static func grow(sim, p: Dictionary) -> void:
	var age: int = sim.age_of(p)
	if age < 12:
		return
	var i := int(sim.rnd(p.id, 240) * 4.0)
	mark(sim, p, i, bell(sim, p.id, 241) * 0.05)
	mark(sim, p, ORDER, 0.006 if age < 65 else -0.004)
	if age > 30:
		mark(sim, p, HEAD, -0.004)
		mark(sim, p, OUT, -0.003)


## -0.5 .. 1: how easily two people get on. Seeing the world the same way matters most; opposites in energy help.
static func compat(a: Array, b: Array) -> float:
	return 0.86 - 0.60 * absf(a[1] - b[1]) + 0.10 * absf(a[0] - b[0]) + 0.06 * absf(a[2] - b[2]) - 0.14 * absf(a[3] - b[3])


## 0 (content) .. 1 (longing) for each thing a home can give.
static func needs(sim, p: Dictionary, home: Dictionary) -> Dictionary:
	var has: Dictionary = home.get("fill", {})
	var fed: float = sim.s.towns[p.town].fed
	return {
		"comfort": clampf(1.0 - has.get("comfort", 0.0) * 0.22, 0.0, 1.0),
		"company": clampf(0.9 - has.get("company", 0.0) * 0.4 - p.fr.size() * 0.03 + 0.3 * p.tr[0], 0.0, 1.0),
		"work": clampf(0.95 - has.get("work", 0.0) * 0.28, 0.0, 1.0) if p.job != "" else 0.0,
		"beauty": clampf(0.65 - has.get("beauty", 0.0) * 0.2 + p.wealth * 0.0015, 0.0, 1.0),
		"meaning": clampf(0.7 - has.get("meaning", 0.0) * 0.35 + (60.0 - p.hap) * 0.006, 0.0, 1.0),
		"food": clampf(1.25 - fed - has.get("food", 0.0) * 0.12, 0.0, 1.0),
	}
