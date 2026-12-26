extends Node
## Runs the living world (scripts/sim/sim.gd) beside the game: a month passes every 45 s, spread over many frames.
## Next to it runs the same world without the player's deeds, for comparison. Also: town markets and deals, deeds and
## karma, dimensions (hopping to another age branches a new one) and showing the age in the scene. Child of game.gd.

signal month_passed
signal news_added(item: Dictionary)
signal changed                                    ## another time or dimension, or a save was loaded: redraw everything

const Sim := preload("res://scripts/sim/sim.gd")
const Data := preload("res://scripts/data.gd")
const Items := preload("res://scripts/items.gd")
const MONTH := 45.0
const TODAY := "2026"
const MAX_DIMS := 6
## zenith, horizon and haze of the sky in each age
const SKIES := [[Color(0.98, 1.04, 1.06), Color(1.04, 1.02, 0.94)], [Color(1.02, 0.98, 0.94), Color(1.05, 0.96, 0.84)], [Color(1.0, 0.97, 0.98), Color(1.04, 0.97, 0.90)],
	[Color(0.97, 0.98, 1.0), Color(1.0, 0.97, 0.95)], [Color.WHITE, Color.WHITE], [Color(0.86, 0.80, 1.18), Color(1.04, 0.86, 1.10)]]

var sim                                           ## the dimension the player is in
var shadow                                        ## the same dimension if they had never come
var dims: Array = []                              ## {name, from, year, age, bench, sim, shadow}; packed worlds, "" for the current one
var cur := 0
var clock := 0.0
var tracked := 0                                  ## a person the player is looking for (shown on the minimap)
var hop := {}                                     ## while travelling ahead: {left, total}
var player: Node3D
var pace := 1.0                                   ## months pass this many times slower than MONTH
var spots := {}                                   ## where the towns stand on the real-size map (data/twin/towns.json); empty = where the simulation has them

var _queue: Array = []
var _base_sky := {}


func _ready() -> void:
	add_to_group("world_state")
	process_mode = Node.PROCESS_MODE_ALWAYS       # time travel runs behind its menu; months wait while paused
	if sim == null:
		_enter(TODAY)
		dims = [{"name": "Home", "from": -1, "year": 2026, "age": sim.s.age, "bench": sim.s.bench.duplicate(), "sim": "", "shadow": ""}]
	_refresh.call_deferred()


func _enter(key: String) -> void:
	sim = Sim.new()
	sim.unpack(Data.table("history").ages[key].data)
	sim._index()
	shadow = sim.copy()
	_queue.clear()
	clock = 0.0


func _process(delta: float) -> void:
	if player == null:
		player = get_tree().get_first_node_in_group("player")
	if not hop.is_empty():
		_travel()
		return
	if get_tree().paused:
		return
	if _queue.is_empty():
		clock += delta
		if clock >= MONTH * pace:
			clock -= MONTH * pace
			for w in [sim, shadow]:
				w.begin()
				for part in Sim.PARTS:
					_queue.append([w, part])
	else:
		var job: Array = _queue.pop_front()
		job[0].run(job[1])
		if _queue.is_empty():
			_month_done()


func _month_done() -> void:
	sim._index()
	shadow._index()
	var fresh: Array = sim.s.news.filter(func(n): return n.m == sim.s.month)
	fresh.reverse()
	for n in fresh:
		news_added.emit(n)
	if int(sim.s.month) % 12 == 0 or not fresh.filter(func(n): return n.k == "age").is_empty():
		_refresh()
	month_passed.emit()


## Finish the month at once (tests, saving).
func settle() -> void:
	while not _queue.is_empty():
		var job: Array = _queue.pop_front()
		job[0].run(job[1])
		if _queue.is_empty():
			_month_done()


func skip_months(n: int) -> void:
	settle()
	for i in n:
		sim.step()
		shadow.step()
	_month_done()


# ------------------------------------------------------------------ places

## position, streets and houses of a town on the map being played
func spot(t: String) -> Dictionary:
	return spots.get(t, sim.towns[t])


func town_at(pos: Vector3, margin := 20.0) -> String:
	var best := ""
	var d := 1e9
	for t in (sim.towns if spots.is_empty() else spots):
		var T: Dictionary = spot(t)
		var k := Vector2(pos.x - T.pos[0], pos.z - T.pos[1]).length() - float(T.r)
		if k < d:
			d = k
			best = t
	return best if d < margin else ""


func nearest_town(pos: Vector3) -> String:
	return town_at(pos, 1e9)


# ------------------------------------------------------------------ markets

func open_goods(t: String) -> Array:
	return sim._open.filter(func(g): return sim.s.towns[t].stock[g] >= 1.0)


func buy_price(t: String, g: String) -> int:
	return maxi(ceili(sim.price(t, g) * (1.14 - 0.10 * sim.standing(t))), 1)


func sell_price(t: String, g: String) -> int:
	return maxi(floori(sim.price(t, g) * (0.84 + 0.10 * sim.standing(t))), 1)


func buy(t: String, g: String, n := 1) -> String:
	var T: Dictionary = sim.s.towns[t]
	n = mini(n, int(T.stock[g]))
	if n < 1:
		return "Sold out."
	var cost := buy_price(t, g) * n
	if not player.spend(cost):
		return "That's %d coins; you have %d." % [cost, player.coins]
	T.stock[g] = float(T.stock[g]) - n
	T.coins = float(T.coins) + cost * 0.5
	T.price[g] = float(T.price[g]) * (1.0 + 0.025 * n)
	player.add_item(g, n)
	return "Bought %d %s for %d." % [n, sim.goods[g].name, cost]


func sell(t: String, g: String, n := 1) -> String:
	var T: Dictionary = sim.s.towns[t]
	n = mini(n, player.item_count(g))
	if n < 1:
		return "You have none."
	var pay := sell_price(t, g) * n
	if not player.remove_item(g, n):
		return "You have none."
	player.coins += pay
	player.progress_changed.emit()
	T.stock[g] = float(T.stock[g]) + n
	T.price[g] = float(T.price[g]) / (1.0 + 0.03 * n)
	if sim.goods[g].cat == "food" and T.fed < 0.9:
		sim.deed("trade", t, 0.03 * n, "brought food when %s was short" % sim.town_name(t))
	return "Sold %d %s for %d." % [n, sim.goods[g].name, pay]


# ------------------------------------------------------------------ deals: a price, a clock and somebody's temper

func seconds_left(d: Dictionary) -> float:
	return (int(d.until) - int(sim.s.month)) * MONTH * pace - clock


func deals_at(t: String) -> Array:
	return sim.s.deals.filter(func(d): return (t == "" or d.town == t) and seconds_left(d) > 0.0 and sim.s.people.has(int(d.who)))


## Ask for a better price. They know their own limit: Rubinstein's split of the gain between two patiences, your side
## helped by your name in town. Asking costs time, and the impatient walk away.
func haggle(d: Dictionary, step: float) -> String:
	var p: Dictionary = sim.person(int(d.who))
	var share := Sim.first_share(clampf(0.80 + 0.12 * sim.standing(d.town), 0.6, 0.95), sim.patience(p))
	if not d.has("top"):
		d["top"] = float(d.unit) * (1.0 + 0.45 * share) if d.buy else float(d.unit) * (1.0 - 0.32 * share)
	var ask: float = float(d.unit) * (1.0 + step) if d.buy else float(d.unit) * (1.0 - step)
	d.rounds = int(d.rounds) + 1
	if ask <= float(d.top) if d.buy else ask >= float(d.top):
		d.unit = snappedf(ask, 0.1)
		return "\"%s\"  %s agrees to %.1f each." % ["All right." if p.tr[2] < 0.0 else "Fair is fair.", p.name, d.unit]
	if d.rounds > 2 + int(p.tr[3] > 0.0) + int(p.tr[2] < 0.0):
		sim.s.deals.erase(d)
		return "%s has had enough and walks off. The deal is gone." % p.name
	d.unit = snappedf(lerpf(float(d.unit), float(d.top), 0.4), 0.1)
	return "\"Not at that price.\"  %s offers %.1f each." % [p.name, d.unit]


## Close a deal. `cheat` keeps back a third of what you owe: more coins now, and a name that goes round.
func close_deal(d: Dictionary, cheat := false) -> String:
	var p: Dictionary = sim.person(int(d.who))
	var n := int(d.n)
	var total := roundi(float(d.unit) * n)
	var T: Dictionary = sim.s.towns[d.town]
	var g: String = d.g
	var nm: String = sim.goods[g].name
	var straight: bool = sim.rnd(p.id, 800) < sim.honesty(p, sim.standing(d.town), float(p.k) * 60.0)
	var text := ""
	if d.buy:
		var give := maxi(ceili(n * 0.67), 1) if cheat else n
		if player.item_count(g) < give:
			return "You need %d %s." % [give, nm]
		player.remove_item(g, give)
		var pay := total if straight or cheat else roundi(total * 0.75)
		player.coins += pay
		T.stock[g] = float(T.stock[g]) + give
		text = "Delivered %d %s for %d coins." % [give, nm, pay]
		if not straight and not cheat:
			text += "  %s paid short and won't meet your eye." % p.name
	else:
		var pay2 := roundi(total * 0.7) if cheat else total
		if not player.spend(pay2):
			return "You need %d coins." % pay2
		var got := n if straight or cheat else maxi(n - maxi(n / 4, 1), 1)
		player.add_item(g, got)
		T.stock[g] = maxf(float(T.stock[g]) - got, 0.0)
		text = "Got %d %s for %d coins." % [got, nm, pay2]
		if got < n:
			text += "  %d short. That's what your name is worth here." % (n - got)
	player.progress_changed.emit()
	sim.s.deals.erase(d)
	if cheat:
		sim.deed("cheat", p.id, -0.45, "short-changed over %s" % nm.to_lower())
		sim.Minds.mark(sim, p, 2, 0.05)
		text += "  %s counts it twice." % p.name
	else:
		sim.deed("trade", p.id, 0.12, "an honest deal in %s" % nm.to_lower())
	return text


# ------------------------------------------------------------------ deeds

func creature_deed(kind: String, species: String) -> void:
	if sim == null or species == "":
		return
	sim.press(species, kind)
	sim._edge("you", species, {"hunt": -0.12, "spare": 0.2, "friend": 0.4}.get(kind, 0.0), {"hunt": "hunted", "spare": "spared", "friend": "befriended"}.get(kind, kind))
	var t := town_at(player.global_position, 60.0) if player else ""
	if t != "" and kind != "hunt":
		sim.s.towns[t].peace = minf(float(sim.s.towns[t].peace) + 0.6, 100.0)


## Leave a stored companion with a town: it settles there and gives what its kind gives.
func settle_creature(t: String, species: String) -> String:
	var H: Dictionary = sim.s.towns[t].herd
	H[species] = minf(float(H.get(species, 0.0)) + 1.0, 6.0)
	sim.deed("gift", t, 0.35, "a %s came to live there" % Data.creature(species).name)
	var gives: Array = Data.creature(species).get("gives", []).map(func(g): return sim.goods[g].name.to_lower())
	return "%s settles in %s. The town gets %s." % [Data.creature(species).name, sim.town_name(t), " and ".join(gives) if gives else "a friend"]


# ------------------------------------------------------------------ time and dimensions

func _store() -> void:
	settle()
	var d: Dictionary = dims[cur]
	d.sim = sim.pack()
	d.shadow = shadow.pack()
	d.year = sim.year()
	d.age = sim.s.age
	d.bench = sim.s.bench.duplicate()


## Into the past (or today) as it was without anyone's help. What you change there makes a dimension of its own.
func hop_to(key: String) -> String:
	if dims.size() >= MAX_DIMS:
		return "Six dimensions are all you can hold. Close one first."
	_store()
	var fame := clampf(_karma_total() * 0.02, -0.4, 0.4)
	dims.append({"name": "Dimension %d" % (dims.size() + 1), "from": cur, "year": int(key), "age": 0, "bench": [], "sim": "", "shadow": ""})
	cur = dims.size() - 1
	_enter(key)
	sim.s.fame = fame                             # people sense what kind of stranger you are
	dims[cur].age = sim.s.age
	dims[cur].bench = sim.s.bench.duplicate()
	_arrive()
	return "It is %s. Nobody here knows you yet." % sim.date()


func hop_dim(i: int) -> String:
	if i == cur or i < 0 or i >= dims.size():
		return ""
	_store()
	cur = i
	_load_dim()
	_arrive()
	return "Back in %s, %s." % [dims[cur].name, sim.date()]


func close_dim(i: int) -> void:
	if i == cur or i == 0:
		return
	dims.remove_at(i)
	cur -= int(cur > i)
	for d in dims:
		d.from = -1 if int(d.from) == i else int(d.from) - int(int(d.from) > i)


func hop_ahead(years: int) -> void:
	settle()
	hop = {"left": years * 12, "total": years * 12}


func _travel() -> void:
	var t := Time.get_ticks_msec()
	while hop.left > 0 and Time.get_ticks_msec() - t < 22:
		sim.step()
		shadow.step()
		hop.left -= 1
	if hop.left <= 0:
		hop = {}
		_arrive()


func _load_dim() -> void:
	sim = Sim.new()
	shadow = Sim.new()
	sim.unpack(dims[cur].sim)
	shadow.unpack(dims[cur].shadow)
	sim._index()
	shadow._index()
	dims[cur].sim = ""
	dims[cur].shadow = ""
	_queue.clear()


func _arrive() -> void:
	clock = 0.0
	tracked = 0
	_refresh()
	changed.emit()
	month_passed.emit()


func _karma_total() -> float:
	var sum := 0.0
	for d in sim.s.deeds:
		sum += float(d.w)
	return sum + float(sim.s.fame) * 50.0


# ------------------------------------------------------------------ the scene follows the simulation

func _refresh() -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	for g in tree.get_nodes_in_group("growth"):
		g.refresh(sim.tier(g.town), int(sim.s.age))
	var eras: Dictionary = Data.table("world").get("eras", {})                  # brick, steel and lamps that didn't exist yet
	var root := get_parent().get_parent()
	for from in eras:
		var on := int(sim.s.age) >= int(from)
		for path in eras[from]:
			var n := root.get_node_or_null(NodePath(path))
			if n and (n.process_mode == Node.PROCESS_MODE_DISABLED) == on:
				n.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
				if n is Node3D:
					n.visible = on
	for f in tree.get_nodes_in_group("forest"):
		f.thin(self)
	for e in tree.get_nodes_in_group("enemy"):
		if e.has_method("apply_nature") and sim.s.species.has(e.get("species")):
			e.apply_nature(sim.s.species[e.species])
	_sky()


func _sky() -> void:
	var we := get_parent().get_parent().get_node_or_null("WorldEnvironment") if get_parent() else null
	if we == null or we.environment == null or we.environment.sky == null:
		return
	var mat = we.environment.sky.sky_material
	if not (mat is ShaderMaterial):
		return
	if _base_sky.is_empty():
		for k in ["zenith", "horizon", "ground"]:
			var v = mat.get_shader_parameter(k)
			_base_sky[k] = v if v != null else {"zenith": Color(0.17, 0.40, 0.68), "horizon": Color(0.86, 0.79, 0.68), "ground": Color(0.74, 0.67, 0.59)}[k]
		_base_sky["fog"] = we.environment.fog_light_color
	var S: Array = SKIES[int(sim.s.age)]
	var smog := clampf((38.0 - float(sim.s.bench[6])) / 40.0, 0.0, 0.7)          # a world without trees has a brown sky
	var brown := Color(0.72, 0.60, 0.46)
	mat.set_shader_parameter("zenith", (_base_sky.zenith * S[0]).lerp(brown * 0.6, smog * 0.6))
	mat.set_shader_parameter("horizon", (_base_sky.horizon * S[1]).lerp(brown, smog))
	mat.set_shader_parameter("ground", (_base_sky.ground * S[1]).lerp(brown * 0.9, smog))
	we.environment.fog_light_color = (_base_sky.fog * S[1]).lerp(brown, smog)


# ------------------------------------------------------------------ saving

func to_save() -> Dictionary:
	settle()
	return {"sim": sim.pack(), "shadow": shadow.pack(), "cur": cur, "clock": clock, "tracked": tracked, "dims": dims.duplicate(true)}


func from_save(d: Dictionary) -> void:
	if not d.has("sim"):
		return
	var a = Sim.new()
	var b = Sim.new()
	if not a.unpack(d.sim) or not b.unpack(d.shadow):
		push_warning("the saved world could not be read; starting from today")
		return
	sim = a
	shadow = b
	sim._index()
	shadow._index()
	dims = d.dims
	for x in dims:                                  # JSON makes every number a float
		x.year = int(x.year)
		x.from = int(x.from)
		x.age = int(x.age)
	cur = int(d.cur)
	clock = float(d.clock)
	tracked = int(d.tracked)
	_queue.clear()
	_refresh()
	changed.emit()
