extends SceneTree
## The living world in the running game: homes, personality choices, residents, markets, deals, stories, evolution,
## ages, dimensions, the atlas and saving all of it.

const Harness := preload("res://tests/harness.gd")
const Sim := preload("res://scripts/sim/sim.gd")
const Homes := preload("res://scripts/sim/homes.gd")
const Minds := preload("res://scripts/sim/minds.gd")
const Data := preload("res://scripts/data.gd")


func _init() -> void:
	var t := Harness.new(self, 110.0)
	await process_frame
	var A := Data.table("assets")

	# ---- people and homes, without the game ----
	var sim = Sim.new()
	sim.unpack(Data.table("history").ages["2026"].data)
	sim._index()
	var bad := 0
	var plots := {}
	var heir := 0
	for h in sim.s.homes.values():
		for w in h.who:
			bad += int(not sim.s.people.has(w) or sim.s.people[w].home != h.id or sim.s.people[w].town != h.t)
		for it in h.items:
			bad += int(not A.has(it[0]) or it[2] <= 0.0 or it[2] > 1.0)
			heir += int(it[3] != "")
		if h.plot >= 0:
			bad += int(plots.has([h.t, h.plot]))
			plots[[h.t, h.plot]] = true
	t.ok(bad == 0, "every home is lived in by the people who say so, one family per plot", str(bad))
	t.ok(heir > 30, "things are handed down", str(heir))
	t.ok(sim.s.people.values().filter(func(p): return p.gen >= 4).size() > 40, "families go back generations")
	t.eq(sim.s.people.values().filter(func(p): return p.mbti != Minds.letters(p.tr)).size(), 0, "the type letters follow the traits")

	# choices are forces: a tidy, practical person and a loose dreamer furnish differently
	var tidy := {"id": 1, "tr": [-0.4, -0.9, 0.4, 0.95]}
	var loose := {"id": 2, "tr": [0.4, 0.9, -0.4, -0.95]}
	var same := [0, 0]
	for i in 400:
		same[0] += int(Minds.choose(sim, tidy, [0.5, 0.2, 0.0], 5000 + i * 31) == 0)
		same[1] += int(Minds.choose(sim, loose, [0.5, 0.2, 0.0], 5000 + i * 31) == 0)
	t.ok(same[0] > same[1] + 40 and same[1] > 100, "orderly people take the strongest pull more often", str(same))
	var kid := [0.0, 0.0]
	for i in 300:
		kid[0] += Minds.inherit(sim, 9000 + i, [0.8, 0.8, 0.8, 0.8], [0.8, 0.8, 0.8, 0.8])[1] / 300.0
		kid[1] += Minds.inherit(sim, 9000 + i, [-0.8, -0.8, -0.8, -0.8], [-0.8, -0.8, -0.8, -0.8])[1] / 300.0
	t.ok(kid[0] > kid[1] + 0.5, "children take after their parents", str(kid))
	var spread := [0.0, 0.0]
	for j in 2:
		var who: Dictionary = sim.s.people.values().filter(func(p): return sim.age_of(p) > 30)[j]
		var keep: Array = who.tr
		who.tr = [tidy, loose][j].tr
		var h := {"id": 77, "t": who.town, "plot": 0, "who": [who.id], "items": [], "fill": {}, "since": 0, "age": 4}
		for id in ["table", "chair", "chair", "barrel", "crate", "stool"]:
			h.items.append([id, 0, 1.0, "", ""])
		for spot in Homes.layout(sim, h):
			spread[j] += absf(sin(2.0 * spot[4]))
			t.ok(absf(spot[1]) <= 4.0 and spot[3] >= Homes.BACK - 0.1 and spot[3] <= 3.4, "%s stays on the plot" % spot[0], str(spot))
		who.tr = keep
	t.ok(spread[0] <= spread[1] + 0.01, "tidy people line their things up", str(spread))

	# ---- in the game ----
	var arena: Node = await t.world()
	var p: Node = arena.get_node("Player")
	var hud: Node = arena.get_node("HUD")
	var w: Node = arena.get_node("Game").world
	t.ok(w != null and w.sim.year() == 2026, "the world starts today")
	var town := "kusumkhera"
	var T: Dictionary = w.sim.towns[town]
	p.global_position = Vector3(T.walk[0][0], 1.1, T.walk[0][1])
	for i in 150:
		await process_frame
	var res: Node = get_first_node_in_group("residents")
	var yards: Node = get_first_node_in_group("yards")
	t.ok(res._out.size() >= 6, "residents are out", str(res._out.size()))
	t.ok(yards._yards.size() >= 5, "homes stand in the town", str(yards._yards.size()))
	var shown := 0
	for y in yards._yards.values():
		shown += y.get_child_count()
	t.ok(shown > yards._yards.size() * 4, "with their belongings", str(shown))
	var look: Dictionary = yards._yards.values().filter(func(y): return y.can_interact())[0].talk_begin()
	t.ok(look.text.length() > 30 and look.title.begins_with("The ") or look.title.contains("'"), "a home tells its story", str(look))

	# people walk, and not through walls
	var at := {}
	for c in res._out.values():
		at[c] = c.global_position
	for i in 240:
		await physics_frame
	var moved := 0
	for c in at:
		if is_instance_valid(c):
			moved += int(c.global_position.distance_to(at[c]) > 0.5)
	t.ok(moved >= 2, "they go about their day", str(moved))

	# talking and helping
	var arc: Dictionary = {}
	for a in w.sim.s.arcs:
		if w.sim.chapter(a).ask.kind == "goods":
			arc = a
	if arc.is_empty():
		arc = w.sim.s.arcs[0]
	var who2: Dictionary = w.sim.person(int(arc.who[0]))
	var c2: Node = res.Citizen.new()
	c2.id = who2.id
	c2.world = w
	c2.crowd = res
	c2.player = p
	c2.rig = res.rig
	c2.look = res.look_of(w.sim, who2)
	res.add_child(c2)
	hud.menus.open_for(c2)
	t.ok(hud.menus.is_open and hud.menus._buttons.size() >= 5, "a conversation opens")
	for o in ["Who are you?", "Your family?", "What do you need?", "What's going on?"]:
		t.ok(String(c2.talk_choose(o).text).length() > 8, "they answer: " + o)
	var ask: Dictionary = w.sim.chapter(arc).ask
	if ask.kind == "goods":
		p.add_item(ask.id, int(ask.n))
		var had: int = p.item_count(ask.id)
		c2.talk_choose(c2._story_options(arc)[0])
		t.eq(p.item_count(ask.id), had - int(ask.n), "the goods change hands")
	else:
		p.coins += 200
		w.sim.help(arc)
	t.ok(arc.helped and w.sim.standing(who2.town) > 0.0, "helping counts, and your name grows")
	hud.menus.close()
	c2.leave()

	# the market
	p.coins = 5000
	var g: String = w.open_goods(town)[0]
	var before: float = w.sim.price(town, g)
	var stock: float = w.sim.s.towns[town].stock[g]
	w.buy(town, g, 3)
	t.ok(p.item_count(g) >= 1 and p.coins < 5000 and w.sim.s.towns[town].stock[g] < stock, "buying takes from the shelf")
	t.ok(w.sim.price(town, g) > before, "and drives the price up")
	t.ok(w.sell_price(town, g) < w.buy_price(town, g), "no free money in buying and selling back", "%d %d" % [w.buy_price(town, g), w.sell_price(town, g)])
	var seller: int = w.sim.folk(town).filter(func(id): return w.sim.age_of(w.sim.s.people[id]) > 20)[0]
	var deal := {"id": 5, "town": town, "who": seller, "g": "wood", "n": 5, "buy": true, "unit": 8.0, "until": int(w.sim.s.month) + 3, "rounds": 0}
	w.sim.s.deals.push_front(deal)
	w.haggle(deal, 0.02)
	t.ok(deal.unit > 8.0 and deal.unit <= 8.0 * 1.45, "haggling moves the price within reason", str(deal.unit))
	for i in 6:
		if deal in w.sim.s.deals:
			w.haggle(deal, 0.9)
	t.ok(not deal in w.sim.s.deals, "push too far and they walk")
	p.add_item("wood", 20)
	var name_before: float = w.sim.standing(town)
	for cheat in [false, true]:
		var d := {"id": 6, "town": town, "who": seller, "g": "wood", "n": 5, "buy": true, "unit": 8.0, "until": int(w.sim.s.month) + 3, "rounds": 0}
		w.sim.s.deals.push_front(d)
		var coins: int = p.coins
		w.close_deal(d, cheat)
		t.ok(p.coins > coins and not d in w.sim.s.deals, "a deal pays (%s)" % ("short weight" if cheat else "honest"))
		t.ok((w.sim.standing(town) < name_before) == cheat, "and your name %s" % ("suffers" if cheat else "grows"), "%f %f" % [name_before, w.sim.standing(town)])
		name_before = w.sim.standing(town)
	for m in get_nodes_in_group("market"):
		if m.town == town:
			hud.menus.open_for(m)
	for tab in ["food", "goods", "sell", "deals", "gear"]:
		hud.menus.trade.show_tab(tab)
		t.ok(hud.menus.trade._list.get_child_count() > 0, "market page: " + tab)
	hud.menus.close()
	t.ok(not hud.menus.trade.visible, "the market closes")

	# eating, evolution
	p.hp = 20.0
	p.add_item("mango", 2)
	t.ok(p.eat("mango") and p.hp > 20.0, "food heals")
	var egg := ""
	for id in Data.rows("creatures"):
		if Data.creature(id).has("evolves_to") and egg == "":
			egg = id
	var pal: Node = preload("res://scripts/creature_factory.gd").spawn_companion({"species": egg, "name": Data.creature(egg).name, "level": 3, "xp": 0, "hp": -1, "bond": 80, "origin": ""}, p, p.global_position + Vector3(1, 0, 1))
	p.party.append(pal)
	var grown: Node = p.evolve(pal)
	t.ok(grown != null and grown.species == Data.creature(egg).evolves_to and grown in p.party and grown.level >= 3, "a companion evolves and stays with you")

	# the atlas
	hud.atlas.open()
	t.ok(hud.atlas.is_open and paused, "the atlas opens and time stops")
	for tab in ["map", "world", "people", "karma", "time"]:
		hud.atlas.show_tab(tab)
		await process_frame
		t.ok(hud.atlas._page.get_child_count() > 0, "atlas page: " + tab)
	hud.atlas.close()
	t.ok(not paused, "and goes on after")

	# years ahead
	var y0: int = w.sim.year()
	w.hop_ahead(1)
	while not w.hop.is_empty():
		await process_frame
	t.eq(w.sim.year(), y0 + 1, "a year ahead")
	t.eq(w.shadow.year(), y0 + 1, "for the world without you too")

	# saved and loaded as it was
	var game: Node = arena.get_node("Game")
	var people: int = w.sim.s.people.size()
	var karma: int = w.sim.s.karma.size()
	t.ok(game.save(), "saved")
	t.ok(game.load_game(), "loaded")
	t.eq([w.sim.year(), w.sim.s.people.size(), w.sim.s.karma.size()], [y0 + 1, people, karma], "the living world comes back")

	# the past
	var brick: Node = arena.get_node(Data.table("world").eras["2"][0])
	t.ok(brick.visible, "brick buildings stand today")
	w.hop_to("1883")
	await process_frame
	t.ok(w.sim.year() == 1883 and w.dims.size() == 2, "hopping back opens a new dimension")
	t.ok(not brick.visible, "and the city isn't built yet")
	w.sim.deed("gift", "haldwani", 0.5, "a well")
	w.hop_dim(0)
	t.ok(w.sim.year() == y0 + 1 and brick.visible, "home again, as it was left")
	w.hop_dim(1)
	t.ok(w.sim.year() == 1883 and w.sim.s.deeds.size() == 1, "the other dimension remembers")
	await t.drop(arena)
	t.finish()
