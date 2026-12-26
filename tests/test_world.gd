extends SceneTree
## The big map: every building can really be walked into (and up to its loft), doors, residents, graphics tiers,
## sprinting, the indoor camera and the hero's animation graph.

const Harness := preload("res://tests/harness.gd")

var t: RefCounted
var p: CharacterBody3D


func _init() -> void:
	t = Harness.new(self)
	_run()


## Pushes the player in a straight line (no waiting for frames); returns where they end up.
func walk(from: Vector3, to: Vector3) -> Vector3:
	p.global_position = from
	p.velocity = Vector3.ZERO
	var dir := to - from
	dir.y = 0.0
	var fall := 0.0
	for i in int(dir.length() / 0.1) + 25:
		var left := to - p.global_position
		left.y = 0.0
		if left.length() < 0.1:
			break
		fall = -1.0 if p.is_on_floor() else fall - 0.33        # pressed to the ground, or a slope stops it
		p.velocity = left.normalized() * 6.0 + Vector3.UP * fall
		p.move_and_slide()
	return p.global_position


func _run() -> void:
	var arena: Node = await t.world()
	for g in get_nodes_in_group("growth"):              # check every building, also those the towns still have to grow into
		g.refresh(4, 5)
	await physics_frame
	p = arena.get_node("Player")
	var hud: Node = arena.get_node("HUD")
	var gfx: Node = arena.get_node("Graphics")
	var land: Node = get_first_node_in_group("terrain")

	# ---- buildings
	p.set_physics_process(false)
	var mask := p.collision_mask
	p.collision_mask = 1 | 4                       # walls and furniture, not creatures
	var doors := get_nodes_in_group("door")
	var shut: Array[String] = []
	var no_door := 0
	await physics_frame                            # move_and_slide takes the step of the frame it is called in
	for i in get_nodes_in_group("interior"):
		var mine: Node3D = null
		for d in doors:
			if d.get_parent() == i:
				mine = d
		if mine:
			var gap: Vector3 = mine.to_global(mine.opening) + Vector3.UP * 1.1
			var out: Vector3 = mine.global_basis.z
			var from := gap + out * 4.0
			from.y = land.height_at(from.x, from.z) + 1.1       # hill towns stand on plateaus
			var at := walk(from, gap - out * 1.6)
			if not i.contains(at) or (at - gap).dot(-out) < 0.8:
				shut.append("%s at %s: got to %s" % [i.get_path(), gap, at])
		else:                                      # open halls: some way out from the middle
			no_door += 1
			var ways := 0                              # from a grid of spots in the hall, in every direction
			for spot in [Vector2.ZERO, Vector2(1.5, 0), Vector2(-1.5, 0), Vector2(0, 1.5), Vector2(0, -1.5)]:
				for a in 16:
					var mid: Vector3 = i.center + Vector3(spot.x, 1.1, spot.y)
					var at := walk(mid, mid + Vector3.FORWARD.rotated(Vector3.UP, a * TAU / 16) * (maxf(i.half.x, i.half.z) + 5.0))
					ways += int(not i.contains(at))
			print("     %s: %d of 80 straight lines lead out" % [i.get_path(), ways])
			if ways == 0:
				shut.append("%s has no way out" % i.get_path())
	t.ok(get_nodes_in_group("interior").size() >= 40, "the map has enterable buildings", str(get_nodes_in_group("interior").size()))
	var inside := get_nodes_in_group("interior")
	for a in inside.size():
		for b in range(a + 1, inside.size()):
			var gap2 := Vector2(inside[a].center.x - inside[b].center.x, inside[a].center.z - inside[b].center.z).length()
			if gap2 < minf(inside[a].half.x, inside[a].half.z) + minf(inside[b].half.x, inside[b].half.z):
				shut.append("%s overlaps %s" % [inside[a].get_path(), inside[b].get_path()])
	t.ok(shut.is_empty(), "every building can be walked into", "\n".join(shut))
	print("     (%d interiors, %d without a door leaf)" % [get_nodes_in_group("interior").size(), no_door])
	var stuck: Array[String] = []
	var lofts := 0
	for s in arena.find_children("Stairs*", "StaticBody3D", true, false):
		lofts += 1
		var g: Node3D = s.get_parent()
		var shape: CollisionShape3D = s.find_children("*", "CollisionShape3D", true, false)[0]
		var long: float = shape.shape.size.z
		var mid := shape.global_position
		var up := -g.global_basis.z.normalized()
		var at := walk(Vector3(mid.x, mid.y - 0.2, mid.z) - up * (long * 0.5 + 0.7), mid + up * (long * 0.5 + 1.0))
		if at.y < mid.y + 1.5:
			stuck.append("%s: %s, stairs middle %s" % [g.get_path(), at, mid])
	t.ok(lofts > 10 and stuck.is_empty(), "every loft can be reached by its stairs", "%d lofts\n%s" % [lofts, "\n".join(stuck)])
	# city shells without an interior would be fakes
	var fake: Array[String] = []
	for b in arena.get_node("World").find_children("Building_*", "Node3D", true, false):
		if b.scene_file_path != "" and b.get_node_or_null("Stairs") == null:
			fake.append(str(b.get_path()))
	t.ok(fake.is_empty(), "no building is a solid block", "\n".join(fake))
	p.collision_mask = mask

	# ---- doors
	var door: Node3D = doors[0]
	p.global_position = door.to_global(door.opening) + Vector3.UP + door.global_basis.z * 1.5
	await create_timer(0.8).timeout
	t.ok(door.is_open, "a door opens for the player")
	p.global_position += door.global_basis.z * 8.0
	await create_timer(0.5).timeout
	t.ok(not door.is_open, "and closes behind them")

	# ---- the land
	t.ok(land.height_at(-235, -420) > 30.0 and land.height_at(0, 0) == 0.0 and land.height_at(-60, 306) == 0.0, "Nainital is up in the hills, Haldwani and the farm on the plain")
	await physics_frame                            # move_and_slide takes the step of the frame it is called in
	p.collision_mask = 1
	var up := walk(Vector3(-45, land.height_at(-45, -300) + 1.2, -300), Vector3(-120, 0, -335))
	t.ok(Vector2(up.x + 120, up.z + 335).length() < 1.0 and absf(up.y - 1.0 - land.height_at(up.x, up.z)) < 0.5, "the hill road can be walked", str(up))
	p.collision_mask = mask
	var kinds := {}
	for f in get_nodes_in_group("resource_field"):
		kinds[f.kind] = true
		for q in f.points:
			if absf(land.height_at(q.x, q.z) - q.y) > 0.35:
				t.ok(false, "deposits stand on the ground", "%s %s" % [f.get_path(), q])
	t.ok(kinds.size() >= 18, "eighteen kinds of resource on the map", str(kinds.size()))

	# ---- map
	t.eq(hud.ZONES.size(), 22, "twenty-two zones on the map")
	var bare: Array[String] = []
	for z in hud.ZONES:
		var near := 0
		for e in get_nodes_in_group("enemy"):
			near += int(Vector2(e.global_position.x, e.global_position.z).distance_to(z[1]) < z[2] + 6.0)
		if near == 0:
			bare.append(z[0])
	t.ok(bare.is_empty(), "every zone has creatures", str(bare))
	var folk := get_nodes_in_group("townsfolk")
	t.ok(folk.size() >= 10, "residents live in the world", str(folk.size()))
	var talk: Dictionary = folk[0].talk_begin()
	t.ok(talk.get("text", "") != "" and talk.get("options", []).size() > 0, "residents talk")
	folk[0].talk_end("leave")
	var lake := Vector3(-205, 1.1, 76)
	p.collision_mask = 1 | 4
	var shore := walk(lake + Vector3(0, 0, -46), lake)
	t.ok(shore.distance_to(lake) > 8.0, "the lake can't be walked into", str(shore))
	p.collision_mask = mask

	# ---- graphics tiers (headless has no real renderer: this checks they switch cleanly)
	for i in gfx.names().size():
		gfx.set_tier(i)
		await process_frame
	t.eq(gfx.tier, gfx.names().size() - 1, "all graphics tiers switch")
	t.ok(gfx.label() != "", "the tier has a name")
	gfx.set_tier(0)

	# ---- moving
	p.set_physics_process(true)
	p.global_position = Vector3(0, 1.1, 60)
	p.can_control = true
	Input.action_press("move_forward")
	await t.frames(40)
	var jog := Vector2(p.velocity.x, p.velocity.z).length()
	Input.action_press("sprint")
	await t.frames(40)
	var run := Vector2(p.velocity.x, p.velocity.z).length()
	t.ok(run > jog * 1.4, "Shift sprints", "%.1f -> %.1f m/s" % [jog, run])
	t.ok(p.hero.tree.get("parameters/loco/blend_position") > 2.2, "the run blends into a sprint", str(p.hero.tree.get("parameters/loco/blend_position")))
	p.hero.act("Punch_Cross", 1.6, true)
	await t.frames(3)
	t.ok(p.hero.tree.get("parameters/upper/active"), "attacks play on the upper body while running")
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await t.frames(40)
	t.ok(Vector2(p.velocity.x, p.velocity.z).length() < 0.1, "and stops")
	p.hero.use("pick")
	t.ok(p.hero._tools["pick"].visible and not p.hero._tools["axe"].visible, "the pickaxe is in the hand while mining")
	await create_timer(1.2).timeout
	t.ok(not p.hero._tools["pick"].visible, "and put away afterwards")

	# ---- camera indoors
	var room: Node = doors[0].get_parent()
	p.spring_arm.spring_length = 8.0
	p.global_position = room.center + Vector3.UP * 1.2
	await create_timer(1.2).timeout
	t.ok(p.indoors == room and p.spring_arm.spring_length < 5.0, "the camera comes closer indoors", str(p.spring_arm.spring_length))
	p.global_position = Vector3(0, 1.1, 60)
	await create_timer(1.2).timeout
	t.ok(p.indoors == null and is_equal_approx(p.spring_arm.spring_length, 8.0), "and goes back outside", str(p.spring_arm.spring_length))

	# ---- dying and coming back
	p.hero.die()
	await t.frames(5)
	t.ok(not p.hero.tree.active and p.hero._anim.current_animation == "Death01", "the death pose is held")
	p.hero.revive()
	t.ok(p.hero.tree.active, "and the graph resumes")
	await t.drop(arena)
	t.finish()
