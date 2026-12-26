extends PanelContainer
## A town's market: food, goods, selling, deals with a clock and a haggle, and the merchant's gear. Prices and stock are
## the simulation's (world_state.gd) and go on changing while you look. Opened by menus.gd for scripts/market.gd keepers.

signal closed

const UI := preload("res://scripts/ui_style.gd")
const Data := preload("res://scripts/data.gd")
const Items := preload("res://scripts/items.gd")
const TABS := [["food", "Food"], ["goods", "Goods"], ["sell", "Sell"], ["deals", "Deals"], ["gear", "Gear"]]

var player: Node
var world: Node
var town := ""
var tab := "food"

var _title: Label
var _chips: HBoxContainer
var _status: Label
var _bar: HBoxContainer
var _list: VBoxContainer
var _tabs := {}
var _clocks: Array = []                            ## [Label, deal]
var _t := 0.0


func _ready() -> void:
	add_theme_stylebox_override("panel", UI.panel_box(UI.GOLD))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	_title = UI.label("", 28, UI.GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	var x := UI.button("Leave", UI.DIM, "F", 18)
	x.custom_minimum_size = Vector2(110, 42)
	x.pressed.connect(func(): closed.emit())
	head.add_child(x)
	_chips = HBoxContainer.new()
	_chips.add_theme_constant_override("separation", 6)
	v.add_child(_chips)
	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 6)
	v.add_child(_bar)
	for i in TABS.size():
		var b := UI.button(TABS[i][1], UI.GOLD, "", 17)
		b.custom_minimum_size = Vector2(0, 42)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(show_tab.bind(TABS[i][0]))
		_bar.add_child(b)
		_tabs[TABS[i][0]] = b
	_status = UI.label("", 17, Color(0.85, 0.92, 1.0))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_status)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_list)


func open(t: String) -> void:
	town = t
	var T: Dictionary = world.sim.s.towns[t]
	_status.text = "\"%s\"" % ("We're short of food. Whatever you can spare, we'll buy." if T.fed < 0.75 else "Fresh this morning. Look, don't squeeze."
		if world.sim.standing(t) > -0.3 else "Coins first. Then we talk.")
	show_tab(tab)


func _process(delta: float) -> void:
	if not visible or world == null:
		return
	_t += delta
	for c in _clocks:
		if is_instance_valid(c[0]):
			var left: float = world.seconds_left(c[1])
			c[0].text = "%d:%02d" % [int(left) / 60, int(left) % 60]
			c[0].add_theme_color_override("font_color", UI.BAD if left < 20.0 else UI.DIM)
	if _t > 4.0:                                    # the market moves on its own
		_t = 0.0
		show_tab(tab)


func show_tab(t: String) -> void:
	tab = t
	var sim = world.sim
	_title.text = "%s Market" % sim.town_name(town)
	for c in _chips.get_children():
		_chips.remove_child(c)
		c.queue_free()
	var st: float = sim.standing(town)
	_chips.add_child(UI.chip("%d coins" % player.coins, UI.GOLD))
	_chips.add_child(UI.chip("your name: %s" % ("trusted" if st > 0.4 else "known" if st > 0.08 else "mistrusted" if st < -0.1 else "unknown"), UI.GOOD if st > 0.08 else UI.BAD if st < -0.1 else UI.DIM))
	_chips.add_child(UI.chip(sim.date(), UI.DIM))
	for k in _tabs:
		_tabs[k].add_theme_stylebox_override("normal", UI.card_box(UI.GOLD, k == t))
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_clocks.clear()
	match t:
		"food", "goods":
			_buying(t == "food")
		"sell":
			_selling()
		"deals":
			_deals()
		"gear":
			_gear()


func _done(text: String) -> void:
	_status.text = text
	show_tab(tab)


func _row(col: Color) -> HBoxContainer:
	var card := PanelContainer.new()
	var sb := UI.card_box(col)
	sb.set_content_margin_all(8)
	card.add_theme_stylebox_override("panel", sb)
	_list.add_child(card)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	card.add_child(h)
	return h


func _small(text: String, cb: Callable, col := UI.GOLD, w := 58.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(w, 40)
	b.add_theme_font_size_override("font_size", 16)
	for s in ["normal", "hover", "pressed"]:
		var sb := UI.card_box(col, s != "normal")
		sb.set_content_margin_all(6)
		b.add_theme_stylebox_override(s, sb)
	b.pressed.connect(cb)
	return b


func _name_cell(name: String, note: String, col := UI.TEXT) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	v.add_child(UI.label(name, 19, col))
	v.add_child(UI.label(note, 14, UI.DIM))
	return v


## Price with how it compares to what the good usually costs.
func _price_cell(p: int, g: String, dear_is_bad: bool) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 74
	v.add_theme_constant_override("separation", 0)
	var l := UI.label("%d" % p, 20, UI.GOLD)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(l)
	var d: float = world.sim.price(town, g) / float(world.sim.goods[g].base) - 1.0
	var m := UI.label("%s%d%%" % ["▲ " if d > 0.0 else "▼ ", absi(roundi(d * 100.0))] if absf(d) > 0.08 else "usual", 13,
		UI.DIM if absf(d) <= 0.08 else UI.BAD if (d > 0.0) == dear_is_bad else UI.GOOD)
	m.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(m)
	return v


func _buying(food: bool) -> void:
	var any := false
	for g in world.open_goods(town):
		var G: Dictionary = world.sim.goods[g]
		if (G.cat == "food") != food:
			continue
		any = true
		var h := _row(UI.GOLD)
		var heal := int(Data.table("materials").get(g, {}).get("heal", 0))
		h.add_child(_name_cell(G.name, "%s%d here · you have %d" % ["+%d HP · " % heal if heal else "", int(world.sim.s.towns[town].stock[g]), player.item_count(g)]))
		h.add_child(_price_cell(world.buy_price(town, g), g, true))
		h.add_child(_small("Buy 1", func(): _done(world.buy(town, g, 1))))
		h.add_child(_small("5", func(): _done(world.buy(town, g, 5)), UI.GOLD, 42))
	if not any:
		_note("Empty shelves. That happens when nobody here makes it and no trader comes.")


func _selling() -> void:
	var any := false
	for g in player.inventory:
		if not world.sim.goods.has(g) or int(player.inventory[g]) < 1:
			continue
		any = true
		var h := _row(UI.TEAL)
		h.add_child(_name_cell(world.sim.goods[g].name, "you have %d · %d here" % [player.item_count(g), int(world.sim.s.towns[town].stock[g])]))
		h.add_child(_price_cell(world.sell_price(town, g), g, false))
		h.add_child(_small("Sell 1", func(): _done(world.sell(town, g, 1)), UI.TEAL, 62))
		h.add_child(_small("All", func(): _done(world.sell(town, g, 99)), UI.TEAL, 44))
	if not any:
		_note("Nothing in your bag they'd buy. Gather, mine, or buy low somewhere else.")


func _note(text: String) -> void:
	var l := UI.label(text, 15, UI.DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(l)


func _deals() -> void:
	var list: Array = world.deals_at(town)
	if list.is_empty():
		_note("Nobody is offering anything special right now. Deals come up every month.")
	for d in list:
		var p: Dictionary = world.sim.person(int(d.who))
		var g: String = d.g
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UI.card_box(UI.TEAL if d.buy else UI.GOLD, true))
		_list.add_child(card)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		card.add_child(v)
		var h := HBoxContainer.new()
		v.add_child(h)
		h.add_child(_name_cell("%s %d %s" % ["Wants" if d.buy else "Offers", d.n, world.sim.goods[g].name],
			"%s, %s · market price %.1f · you have %d" % [p.name, "patient" if p.tr[3] > 0.0 else "in a hurry", world.sim.price(town, g), player.item_count(g)]))
		var r := VBoxContainer.new()
		var total := UI.label("%.1f each = %d" % [d.unit, roundi(float(d.unit) * int(d.n))], 18, UI.GOLD)
		total.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.add_child(total)
		var clock := UI.label("", 16, UI.DIM)
		clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.add_child(clock)
		h.add_child(r)
		_clocks.append([clock, d])
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 6)
		v.add_child(bar)
		var sign := "+" if d.buy else "−"
		for b in [["Shake on it", func(): _done(world.close_deal(d)), UI.GOOD], ["Ask %s10%%" % sign, func(): _done(world.haggle(d, 0.10)), UI.GOLD],
				["Ask %s25%%" % sign, func(): _done(world.haggle(d, 0.25)), UI.GOLD], ["Short them", func(): _done(world.close_deal(d, true)), UI.BAD]]:
			var q := _small(b[0], b[1], b[2], 0)
			q.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.add_child(q)
	_note("Dealing straight makes your name; shorting people pays today and costs you everywhere later.")


func _gear() -> void:
	for id in Data.table("treats"):
		var tr: Dictionary = Data.table("treats")[id]
		if int(tr.price) > 0:
			var h := _row(Color(1.0, 0.55, 0.75))
			h.add_child(_name_cell(tr.name, "treat · you have %d" % player.item_count(id)))
			h.add_child(UI.label("%d" % tr.price, 20, UI.GOLD))
			h.add_child(_small("Buy", func():
				if player.spend(int(tr.price)):
					player.add_item(id, 1)
					_done("Bought a %s." % tr.name)
				else:
					_done("Not enough coins."), Color(1.0, 0.55, 0.75)))
	for id in Data.rows("tools"):
		var tl: Dictionary = Data.rows("tools")[id]
		if int(tl.price) > 0 and player.item_count(id) == 0:
			var h := _row(UI.TEAL)
			h.add_child(_name_cell(tl.name, "tool"))
			h.add_child(UI.label("%d" % tl.price, 20, UI.GOLD))
			h.add_child(_small("Buy", func():
				if player.spend(int(tl.price)):
					player.add_item(id, 1)
					_done("Bought a %s." % tl.name)
				else:
					_done("Not enough coins."), UI.TEAL))
	var cap: int = [160, 320, 640, 1200, 99999][world.sim.tier(town)]            # big towns sell better gear
	for id in Items.shop_list([], cap):
		var it: Dictionary = Items.get_item(id)
		var h := _row(UI.GOLD)
		h.add_child(_name_cell(it.name, "%s · %s" % [it.slot, it.desc]))
		if id in player.owned:
			h.add_child(UI.label("owned", 16, UI.GOOD))
		else:
			h.add_child(UI.label("%d" % it.price, 20, UI.GOLD))
			h.add_child(_small("Buy", func(): _done("Bought and equipped: %s." % it.name if player.buy(id) else "Not enough coins.")))
