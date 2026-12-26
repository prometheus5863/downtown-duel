extends CanvasLayer
## Esc: pause; picture quality, full screen (F11), sound, mouse; save and quit; whose map data this is. Kept in user://options.cfg.
## Until the player picks a quality it goes down a step by itself if this computer is too slow.

const UI := preload("res://scripts/ui_style.gd")
const Graphics := preload("res://scripts/graphics.gd")
const Controls := preload("res://scripts/controls_menu.gd")
const CFG := "user://options.cfg"
const NAMES := ["Low", "Medium", "High"]
## how far (m) things are drawn in detail, plants at your feet, shadows; sharpness of the picture
const TIERS := [
	{"reach": [230.0, 800.0, 2200.0], "verge": 52.0, "shadow": 170.0, "scale": 0.72},
	{"reach": [280.0, 950.0, 3000.0], "verge": 74.0, "shadow": 300.0, "scale": 1.0},
	{"reach": [330.0, 1100.0, 3600.0], "verge": 92.0, "shadow": 420.0, "scale": 1.0}]
const CREDITS := "Streets, names and places: © OpenStreetMap contributors (ODbL).  Buildings: Google Open Buildings (CC BY 4.0), Microsoft building footprints (ODbL).  Land: Copernicus DEM (DLR / Airbus, ESA).  Trees: Meta and WRI canopy heights (CC BY 4.0).  Colours: contains modified Copernicus Sentinel-2 data 2026.  Models: Quaternius (CC0).  People, families, shops without a real name and everything indoors are invented."

var game: Node3D
var tier := 2
var chosen := false
var volume := 0.8
var full := false
var _cam: Node
var _root: Control
var _watch := [0.0, 0]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 40
	visible = false
	var tool := Graphics.forced_tier >= 0 or DisplayServer.get_name() == "headless"
	tier = 2 if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU else 1
	if tool:
		tier = clampi(Graphics.forced_tier, 0, 2)
		chosen = true
	else:
		get_tree().auto_accept_quit = false                  # closing the window goes through leave()
		var c := ConfigFile.new()
		full = OS.has_feature("template")                     # the downloaded game starts in full screen
		if c.load(CFG) == OK:
			chosen = c.has_section_key("picture", "tier")
			tier = clampi(int(c.get_value("picture", "tier", tier)), 0, 2)
			full = c.get_value("picture", "full", full)
			volume = clampf(c.get_value("sound", "volume", volume), 0.0, 1.0)
		if full and not "windowed" in OS.get_cmdline_user_args():      # Haldwani.exe -- windowed
			_screen()
	apply()


func _keep() -> void:
	if Graphics.forced_tier >= 0:
		return
	var c := ConfigFile.new()
	if chosen:
		c.set_value("picture", "tier", tier)
	c.set_value("picture", "full", full)
	c.set_value("sound", "volume", volume)
	c.save(CFG)


func apply() -> void:
	var o: Dictionary = TIERS[tier]
	game.world.reach = o.reach.duplicate()
	var v: Node3D = game.world.verge
	v.reach = o.verge
	v.mat.set_shader_parameter("reach", o.verge)
	v.dense = tier > 0
	var sun: DirectionalLight3D = game.light.sun
	sun.directional_shadow_max_distance = o.shadow
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if tier > 0 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	game.light.env.ssao_enabled = tier > 0
	RenderingServer.directional_shadow_atlas_set_size([4096, 6144, 8192][tier], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][tier])
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if o.scale < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = o.scale
	vp.msaa_3d = Viewport.MSAA_2X if tier == 2 else Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if tier > 0 else Viewport.SCREEN_SPACE_AA_FXAA
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(0, volume <= 0.0)


func _screen() -> void:
	get_window().mode = Window.MODE_FULLSCREEN if full else Window.MODE_WINDOWED


func _process(dt: float) -> void:
	if chosen or tier == 0 or get_tree().paused or game._busy or not get_window().has_focus():
		return
	_watch[0] += dt
	_watch[1] += 1
	if _watch[0] > 6.0:
		if _watch[1] / _watch[0] < 32.0:
			tier -= 1
			apply()
			game.hud.say("Picture: %s, to keep it smooth" % NAMES[tier])
		_watch = [0.0, 0]


func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	if e.keycode == KEY_F11:
		full = not full
		_screen()
		_keep()
		if visible:
			_build()
	elif e.keycode == KEY_ESCAPE and (visible or not (get_tree().paused or game._busy or game.map.visible or game.player.talking)):
		toggle()
	else:
		return
	get_viewport().set_input_as_handled()


func toggle() -> void:
	visible = not visible
	if visible:
		_build()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = visible                                  # the player takes the mouse back when it goes on


func _build() -> void:
	if _root:
		_root.free()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var mid := CenterContainer.new()
	mid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(mid)
	var p := UI.panel(UI.TEAL)
	mid.add_child(p)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 720
	v.add_theme_constant_override("separation", 9)
	p.add_child(v)
	v.add_child(UI.label("Haldwani: Worlds of Karma", 28, UI.TEAL))
	_button(v, "Go on", "Esc", toggle)
	_button(v, "Picture: %s" % NAMES[tier], "", func() -> void:
		tier = (tier + 1) % 3
		chosen = true
		_change())
	_button(v, "Full screen: %s" % ("on" if full else "off"), "F11", func() -> void:
		full = not full
		_screen()
		_change())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var l := UI.label("Sound", 19, UI.GOLD)
	l.custom_minimum_size = Vector2(76, 44)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	for step: float in [-0.1, 0.1]:
		var b := UI.button("-" if step < 0.0 else "+", UI.TEAL, "", 18)
		b.custom_minimum_size = Vector2(48, 44)
		b.pressed.connect(func() -> void:
			volume = clampf(snappedf(volume + step, 0.1), 0.0, 1.0)
			_change())
		row.add_child(b)
		if step < 0.0:
			var n := UI.label("%d %%" % roundi(volume * 100.0), 16)
			n.custom_minimum_size = Vector2(112, 44)
			n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			row.add_child(n)
	if _cam == null:
		_cam = Controls.new()
		_cam.player = game.player
	v.add_child(_cam._camera_options())
	_button(v, "Save and quit", "", leave)
	var c := UI.label(CREDITS, 13, UI.DIM)
	c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c.custom_minimum_size.x = 720
	v.add_child(c)


## the only way out: save, let the threads and the sounds end, then the program
func leave() -> void:
	game.save()
	var t := get_tree()
	game.queue_free()                                            # and this menu with it: nothing here may wait for the timer
	t.create_timer(0.3).timeout.connect(t.quit)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not get_tree().auto_accept_quit:
		leave()


func _change() -> void:
	apply()
	_keep()
	_build.call_deferred()                                       # not while its button is still talking


func _button(to: Node, text: String, key: String, what: Callable) -> void:
	var b := UI.button(text, UI.TEAL, key, 19)
	b.pressed.connect(what)
	to.add_child(b)


func _exit_tree() -> void:
	if _cam:
		_cam.free()
