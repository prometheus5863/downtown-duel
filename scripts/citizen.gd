extends Node3D
## One person of the simulation, walking about. They move by forces: a pull towards what they want next (home, work,
## the market, a friend: chosen by minds.gd), a push from anyone inside their personal space (wide for quiet people),
## a pull towards friends, a push from people they can't stand, and a push from walls. Talk to them about their life.

const Avatar := preload("res://scripts/avatar.gd")
const Data := preload("res://scripts/data.gd")
const Minds := preload("res://scripts/sim/minds.gd")
const Homes := preload("res://scripts/sim/homes.gd")

var id := 0
var world: Node
var crowd: Node
var land: Node
var player: Node3D
var rig: PackedScene
var look := {}
var talking := false
var display_name := ""
var still := false                                 ## at home: stays where they are
var rest := "Idle"                                 ## what they do between talks when at home
var place: Node3D                                  ## the house they're in (real-size map)

var _p := {}
var _model: Node3D
var _anim: AnimationPlayer
var _tag: Label3D
var _v := Vector3.ZERO
var _goal := Vector3.ZERO
var _path := PackedVector2Array()                  ## corners on the way there (real-size map)
var _why := ""
var _wait := 0.0
var _stuck := 0.0
var _side := 1.0
var _wall := Vector3.ZERO
var _ray_t := 0.0
var _pace := 1.2
var _roll := 0
var _with := 0                                     ## the friend they're chatting with
var _age := 30
var _asked := false


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("citizen")
	_p = world.sim.s.people[id]
	_age = world.sim.age_of(_p)
	display_name = _p.name
	_model = rig.instantiate()
	add_child(_model)
	if crowd and crowd.dresser.is_valid():
		crowd.dresser.call(_model, _p, _age)
	else:
		Avatar.dress(_model, look)
	for ap in _model.find_children("*", "AnimationPlayer", true, false):
		_anim = ap
	var grown := clampf(0.42 + _age * 0.034, 0.5, 1.0)
	_model.scale = Vector3.ONE * grown * (0.95 + 0.08 * world.sim.rnd(id, 411)) * (0.95 if _p.sex == "f" else 1.0)
	_pace = (1.25 + 0.25 * _p.tr[0]) * (0.7 if _age > 62 else 1.0)
	_side = 1.0 if id % 2 else -1.0
	_tag = Label3D.new()
	_tag.font_size = 44
	_tag.outline_size = 10
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.position.y = 2.15 * grown
	_tag.visibility_range_begin = 3.8                 # not a wall of letters when they stand by the camera
	_tag.visibility_range_end = 22.0
	add_child(_tag)
	update_tag()
	_play(rest)
	if _anim:
		_anim.seek(randf(), true)


func update_tag() -> void:
	var story: bool = not world.sim.story_of(id).is_empty() and not world.sim.story_of(id).helped
	_tag.text = ("!  " if story else "") + String(_p.name).get_slice(" ", 0)
	_tag.modulate = Color(1.0, 0.82, 0.38) if story else Color(0.92, 0.93, 0.96)
	if id == int(world.tracked):
		_tag.text = "▼  " + _p.name
		_tag.modulate = Color(0.4, 0.95, 1.0)


func _exit_tree() -> void:
	if still and crowd and crowd.home.get(id) == self:
		crowd.home.erase(id)


func leave() -> void:
	if not crowd.dresser.is_valid():
		Avatar.undress(_model)                       # drops the tinted materials before the meshes go
	queue_free()


func _town() -> Dictionary:
	return world.spot(_p.town)


func _ground(at: Vector2) -> Vector3:
	return Vector3(at.x, (land.height_at(at.x, at.y) if land else 0.0) + 0.03, at.y)


func _home_spot() -> Vector2:
	var h: Dictionary = Homes.home_of(world.sim, _p)
	if h.is_empty() or h.plot < 0:
		var w: Array = _town().walk
		var q: Array = w[id % w.size()]
		return Vector2(q[0], q[1])
	var plot: Array = _town().plots[h.plot]
	var f := Vector2(sin(plot[2]), cos(plot[2]))
	return Vector2(plot[0], plot[1]) + f * (3.4 + 0.5 * (id % 3)) + f.orthogonal() * (id % 5 - 2) * 0.8


func start_spot() -> Vector3:
	if world.sim.rnd(id, 412) < 0.5:
		return _ground(_home_spot())
	var w: Array = _town().walk
	var q: Array = w[(id + int(world.sim.s.month)) % w.size()]
	return _ground(Vector2(q[0], q[1]) + Vector2(id % 7 - 3, id % 4 - 1.5) * 0.5)


# ------------------------------------------------------------------ what next

func _decide() -> void:
	_roll += 1
	_with = 0
	var spots := [_home_spot(), Vector2(_town().market[0], _town().market[1]) + Vector2(id % 5 - 2, 2.5 + id % 3)]
	var why := ["home", "market"]
	var forces := [0.35 - 0.45 * _p.tr[0] + (0.4 if _age > 62 else 0.0), 0.35 + 0.45 * _p.tr[0]]
	if _p.job == "trader":
		forces[1] += 0.8
	for q in _town().walk:
		spots.append(Vector2(q[0], q[1]))
		why.append("walk")
		forces.append(0.2 + 0.25 * _p.tr[1] - 0.15 * _p.tr[3])
	for c in crowd.others():                          # friends pull, warm people more
		var b := float(_p.fr.get(c.id, 0.0))
		if c != self and is_instance_valid(c) and b > 20.0:
			spots.append(Vector2(c.global_position.x, c.global_position.z) + Vector2.from_angle(id) * 1.2)
			why.append("friend")
			forces.append(b * 0.012 * (1.0 - 0.4 * _p.tr[2]) + 0.3 * _p.tr[0])
			if _roll % 2 == 0:
				break
	var i := Minds.choose(world.sim, _p, forces, 420 + _roll * 13)
	_goal = _ground(spots[i])
	_why = why[i]
	_path = crowd.router.call(Vector2(global_position.x, global_position.z), spots[i]) if crowd.router.is_valid() else PackedVector2Array()
	_stuck = 0.0


func _process(delta: float) -> void:
	var to_player := player.global_position - global_position
	var d2 := to_player.length_squared()
	var near := d2 < 80.0 * 80.0
	visible = near
	if _anim:
		_anim.active = d2 < 55.0 * 55.0
	if not near:
		return
	if talking or still:
		if d2 < 9.0 and not rest.begins_with("Sitting"):
			_turn(to_player, delta * (6.0 if talking else 3.0))
		return
	if _wait > 0.0:
		_wait -= delta
		if d2 < 9.0 and _p.tr[0] > -0.4:
			_turn(to_player, delta * 3.0)              # most people look up when you come by
		elif _with and is_instance_valid(crowd.citizen(_with)):
			_turn(crowd.citizen(_with).global_position - global_position, delta * 4.0)
		if _wait <= 0.0:
			_decide()
		return
	if _goal == Vector3.ZERO:
		_wait = 0.2 + fposmod(id * 0.37, 2.0)
		return
	var to := _goal - global_position
	while not _path.is_empty():                       # along the streets, corner by corner
		to = Vector3(_path[0].x, 0, _path[0].y) - global_position
		if Vector2(to.x, to.z).length() > 1.0:
			break
		_path.remove_at(0)
		to = _goal - global_position
	to.y = 0.0
	if _path.is_empty() and to.length() < 0.9:
		_arrived()
		return
	var f := to.normalized()
	var room: float = 0.9 - 0.45 * _p.tr[0]                                    # personal space
	for c in crowd.others():
		if c == self or not is_instance_valid(c):
			continue
		var away: Vector3 = global_position - c.global_position
		away.y = 0.0
		var gap := away.length()
		if gap > 7.0 or gap < 0.01:
			continue
		var b := float(_p.fr.get(c.id, 0.0))
		if gap < 0.7 + room:
			f += away / gap * (0.7 + room - gap) * 1.4
		if b < -12.0:
			f += away / gap * (7.0 - gap) * 0.12                                # crosses the street
		elif b > 25.0 and gap < 1.9 and _why != "chat" and not c.talking:
			_chat(c)
			return
	if d2 < 2.2:                                                                 # makes way for you
		f -= to_player.normalized() * (1.5 - sqrt(d2)) * 1.6
	_ray_t -= delta
	if _ray_t <= 0.0:
		_ray_t = 0.18 + (id % 5) * 0.01
		_feel(f.normalized())
	f += _wall
	f.y = 0.0
	_v = _v.lerp(f.limit_length(1.0) * _pace, minf(delta * 4.0, 1.0))
	if _wall != Vector3.ZERO and _v.dot(_wall) < 0.0:
		_v -= _wall.normalized() * _v.dot(_wall.normalized())                      # never into the wall
	var step := _v * delta
	_stuck += delta if step.dot(to.normalized()) < _pace * delta * 0.25 else -delta * 0.5
	_stuck = maxf(_stuck, 0.0)
	if _stuck > 5.0:
		_side = -_side
		_decide()
	var next := global_position + step
	next.y = (land.height_at(next.x, next.z) if land else 0.0) + 0.03
	global_position = next
	if _v.length() > 0.15:
		_turn(_v, delta * 6.0)
		_play("Walk", _v.length() / 1.35)
	else:
		_play("Idle")


## A feeler at hip height: walls push back and turn people along them.
func _feel(dir: Vector3) -> void:
	_wall = Vector3.ZERO
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 0.7
	for a in [0.0, 0.6, -0.6]:
		var q := PhysicsRayQueryParameters3D.create(from, from + dir.rotated(Vector3.UP, a) * 1.5, 1)
		q.exclude = [player.get_rid()]
		var hit := space.intersect_ray(q)
		if hit and not hit.collider is CharacterBody3D:
			var n: Vector3 = hit.normal
			n.y = 0.0
			var k: float = 1.5 - from.distance_to(hit.position)
			_wall += n.normalized() * k * 0.9 + n.cross(Vector3.UP).normalized() * _side * k * 0.9


func _arrived() -> void:
	_v = Vector3.ZERO
	_wait = 3.0 + 9.0 * world.sim.rnd(id, 413 + _roll) + (3.0 if _age > 62 else 0.0)
	_play({"market": "Idle_Talking", "friend": "Idle_Talking"}.get(_why, "Idle"))


func _chat(c: Node3D) -> void:
	_why = "chat"
	_with = c.id
	_wait = 5.0 + 5.0 * maxf(_p.tr[0], 0.0)
	_v = Vector3.ZERO
	_play("Idle_Talking")
	c.join_chat(id, _wait)


func join_chat(with: int, t: float) -> void:
	if talking or _why == "chat":
		return
	_why = "chat"
	_with = with
	_wait = t
	_v = Vector3.ZERO
	_play("Idle_Talking")


func _turn(dir: Vector3, w: float) -> void:
	if Vector2(dir.x, dir.z).length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(w, 0.0, 1.0))


func _play(n: String, speed := 1.0) -> void:
	if _anim == null or not _anim.has_animation(n):
		return
	_anim.speed_scale = speed
	if _anim.current_animation != n:
		_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		_anim.play(n, 0.3)


# ------------------------------------------------------------------ talking

func can_interact() -> bool:
	return visible and world.sim.s.people.has(id)


func talk_begin() -> Dictionary:
	talking = true
	_asked = false
	_play("Idle_Talking" if rest == "Idle" else "Sitting_Talking")
	var sim = world.sim
	var hello := ""
	var st: float = sim.standing(_p.town) + float(_p.k) * 0.5
	if st < -0.35:
		hello = "\"%s\"" % (["You. I've heard about you.", "Keep your hands where I can see them."][id % 2])
	elif float(_p.k) > 0.35:
		hello = "\"%s! I haven't forgotten what you did.\"" % ("Friend" if _p.tr[2] < 0.0 else "Good to see you")
	else:
		var set_: Array = Data.table("people").voice[_voice()]
		hello = "\"%s\"" % set_[(id + int(sim.s.month)) % set_.size()]
	return _say(hello)


func _voice() -> String:
	if _p.tr[1] > 0.0:
		return "NT" if _p.tr[2] > 0.0 else "NF"
	return "SJ" if _p.tr[3] > 0.0 else "SP"


func talk_end(_r: String) -> void:
	talking = false
	_wait = 1.0
	_play(rest)
	update_tag()


## For the menu header: [[text, colour], ...]
func chips() -> Array:
	var c := [["%s, %d" % [world.sim.jobs[_p.job].name if _p.job != "" else "Child" if _age < 16 else "Retired", _age], Color(0.66, 0.68, 0.74)],
		["%s · %s" % [_p.mbti, Data.table("people").mbti[_p.mbti].role], Color(0.55, 0.75, 1.0)]]
	if float(_p.k) > 0.2:
		c.append(["owes you", Color(0.45, 0.95, 0.55)])
	elif float(_p.k) < -0.2:
		c.append(["wronged", Color(1.0, 0.45, 0.4)])
	return c


func _say(text: String, extra: Array = []) -> Dictionary:
	var o: Array = extra.duplicate()
	var arc: Dictionary = world.sim.story_of(id)
	if arc and not arc.helped:
		if not _asked:
			o.append("What's going on?")
		else:
			o.append_array(_story_options(arc))
	o.append_array(["Who are you?", "Your family?", "What do you need?"])
	if _best_gift() != "":
		o.append("Give %s" % world.sim.goods[_best_gift()].name)
	if _age > 16 and _p.wealth > 12.0:
		o.append("Hand it over (threaten)")
	o.append("Leave")
	return {"title": _p.name, "text": text, "options": o, "end": ""}


func _story_options(arc: Dictionary) -> Array:
	var ask: Dictionary = world.sim.chapter(arc).ask
	match String(ask.kind):
		"goods":
			var g: String = ask.id
			return ["Give %d %s (you have %d)" % [ask.n, world.sim.goods[g].name, player.item_count(g)]]
		"coins":
			return ["Give %d coins (you have %d)" % [ask.n, player.coins]]
	return ["I'll do it"] if _target(arc) == id else ["Where is %s?" % world.sim.karma_name(_target(arc))]


## Who has to be talked to in a "talk" chapter.
func _target(arc: Dictionary) -> int:
	var t: String = world.sim.chapter(arc).ask.text
	return int(arc.who[1]) if arc.who.size() > 1 and t.contains("{b}") else int(arc.who[0])


func _best_gift() -> String:
	var best := ""
	var top := -1.0
	for g in player.inventory:
		if world.sim.goods.has(g) and int(player.inventory[g]) > 0:
			var v: float = float(world.sim.s.towns[_p.town].price[g]) / float(world.sim.goods[g].base) + float(world.sim.goods[g].base) * 0.02 + (0.5 if world.sim.goods[g].cat == "food" else 0.0)
			if v > top:
				top = v
				best = g
	return best


func talk_choose(o: String) -> Dictionary:
	var sim = world.sim
	if not sim.s.people.has(id):
		return {"title": display_name, "text": "...", "options": ["Leave"], "end": ""}
	var arc: Dictionary = sim.story_of(id)
	if o == "What's going on?" and arc:
		_asked = true
		return _say("%s\n%s" % [sim.fill(sim.chapter(arc).text, arc), sim.fill(sim.chapter(arc).ask.text, arc)])
	if o.begins_with("Where is ") and arc:
		var who := _target(arc)
		world.tracked = who
		crowd.refresh()
		return _say("\"%s lives in %s. You'll know them when you see them.\"\n%s is marked on your map." % [sim.karma_name(who), sim.town_name(sim.s.people[who].town), sim.karma_name(who)])
	if arc and not arc.helped and (o == "I'll do it" or o.begins_with("Give ") and "(you have" in o):
		return _help(arc)
	if o == "Who are you?":
		return _say(_about())
	if o == "Your family?":
		return _say(_family())
	if o == "What do you need?":
		return _say(_wants())
	if o.begins_with("Hand it over"):
		var take := mini(int(_p.wealth * 0.4), 60)
		_p.wealth -= take
		player.coins += take
		player.progress_changed.emit()
		sim.deed("threat", id, -0.6, "took %d coins by force" % take)
		Minds.mark(sim, _p, Minds.OUT, -0.08)
		return _say("%s empties a purse into your hand and doesn't look at you again.  +%d coins\nBy evening the whole street will know." % [String(_p.name).get_slice(" ", 0), take])
	if o.begins_with("Give "):
		var g := _best_gift()
		if g == "" or not player.remove_item(g, 1):
			return _say("Your bag is empty.")
		var w := clampf(0.08 + float(sim.goods[g].base) * 0.012, 0.1, 0.4)
		sim.deed("gift", id, w, "gave them %s" % String(sim.goods[g].name).to_lower())
		_p.wealth += float(sim.s.towns[_p.town].price[g]) * 0.5
		return _say("\"%s\"" % ("For me? People like you make a town." if _p.tr[2] < 0.0 else "What do you want for it? ... Nothing? Then I owe you one."))
	return _say("...")


func _help(arc: Dictionary) -> Dictionary:
	var sim = world.sim
	var ask: Dictionary = sim.chapter(arc).ask
	if ask.kind == "goods" and not player.remove_item(ask.id, int(ask.n)):
		return _say("You don't have that yet. %s" % _where(ask.id))
	if ask.kind == "coins" and not player.spend(int(ask.n)):
		return _say("You don't have %d coins." % int(ask.n))
	sim.help(arc)
	player.reward(40, 0, "")
	if int(world.tracked) == id:
		world.tracked = 0
	return _say("\"%s\"\nWhat comes of it will show within the month." % ["Then it can still work.", "I won't forget this.", "I'll see that it's done right.", "You didn't have to do that."][(id + arc.ch) % 4])


## Where a good is cheap: how people really answer "do you know where I can get some?"
func _where(g: String) -> String:
	var sim = world.sim
	var best := ""
	var low := 1e9
	for t in sim.s.towns:
		if float(sim.s.towns[t].stock[g]) >= 3.0 and sim.price(t, g) < low:
			low = sim.price(t, g)
			best = t
	return "%s has the cheapest %s right now." % [sim.town_name(best), String(sim.goods[g].name).to_lower()] if best != "" else "Nobody has any to sell at the moment."


func _about() -> String:
	var sim = world.sim
	var lines := []
	var likes := []
	for i in 4:
		if absf(_p.tr[i]) > 0.35:
			likes.append(Minds.LIKES[i][int(_p.tr[i] > 0.0)])
	lines.append("%s, %d. %s%s." % [_p.name, _age, String(sim.jobs[_p.job].name) if _p.job != "" else "No work at the moment" if _age > 16 else "Still growing up", "; " + ", ".join(likes) if likes else ""])
	for l in _p.log.slice(-4):
		lines.append("%d  %s" % [sim.START_YEAR + int(l[0]) / 12, l[1]])
	return "\n".join(lines)


func _family() -> String:
	var sim = world.sim
	var lines := []
	if _p.sp and sim.s.people.has(_p.sp):
		lines.append("Married to %s." % sim.s.people[_p.sp].name)
	var folks: Array = _p.get("pn", [])
	if folks:
		lines.append("Child of %s, generation %d here." % [" and ".join(folks), int(_p.gen)])
	var kids: Array = _p.ch.filter(func(c): return sim.s.people.has(c)).map(func(c): return "%s (%d)" % [String(sim.s.people[c].name).get_slice(" ", 0), sim.age_of(sim.s.people[c])])
	if kids:
		lines.append("Children: %s." % ", ".join(kids))
	for it in Homes.home_of(sim, _p).get("items", []):
		if it[3] != "" and not it[0] in Homes.TREES:
			lines.append("At home: the %s that was %s's." % [String(Data.table("assets")[it[0]].name).to_lower(), it[3]])
			break
	var pal := 0
	for f in _p.fr:
		if sim.s.people.has(f) and f != _p.sp and not f in _p.ch and not f in _p.pa and (pal == 0 or _p.fr[f] > _p.fr[pal]):
			pal = f
	if pal and _p.fr[pal] > 15.0:
		lines.append("Closest friend: %s." % sim.s.people[pal].name)
	return "\n".join(lines) if lines else "\"There's only me.\""


func _wants() -> String:
	var sim = world.sim
	var need: Dictionary = Minds.needs(sim, _p, Homes.home_of(sim, _p))
	var top := "comfort"
	for k in need:
		if need[k] > need[top]:
			top = k
	var said: String = {"comfort": "A warm room and something soft to sit on.", "company": "Someone to talk to. It gets quiet.", "work": "Proper tools. I can't do it with my hands alone.",
		"beauty": "Something nice to look at. Is that silly?", "meaning": "I'd like to have done something that lasts.", "food": "To eat properly. We've been short."}[top]
	var T: Dictionary = sim.s.towns[_p.town]
	var worst := ""
	var r := 1.3
	for g in sim._open:
		if float(T.price[g]) / float(sim.goods[g].base) > r:
			r = float(T.price[g]) / float(sim.goods[g].base)
			worst = g
	return "\"%s\"%s" % [said, "\n\"And %s costs a fortune here. %s\"" % [String(sim.goods[worst].name).to_lower(), _where(worst)] if worst != "" else ""]
