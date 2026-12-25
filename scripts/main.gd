extends Node3D
## Apex Vanta GP — main controller.
## Third-person arcade motorcycle racing on a rural circuit that blends the
## golden wheat plains (Ref 1) into forested hills (Ref 2).  Vulkan/mobile
## renderer (see project.godot) — OpenGL ES is never used.

const GOLD := Color(1.0, 0.84, 0.45)
const CREAM := Color(0.97, 0.94, 0.86)

var track: TrackData
var bike_root: Node3D
var lean_node: Node3D
var steer_node: Node3D
var front_wheel: Node3D
var rear_wheel: Node3D
var rider: Node3D
var stand_pivot: Node3D
var sun: DirectionalLight3D
var camera: Camera3D
var veg_root: Node3D

var started := false
var title_open := true
var mounted := false
var heading := 0.0
var speed := 0.0
var steer_current := 0.0
var wheel_spin := 0.0
var rpm01 := 0.25
var offroad := false
var cam_transition := 1.0
var trans_from_pos := Vector3.ZERO
var trans_from_look := Vector3.ZERO
var bike_xf_prev := Transform3D.IDENTITY
var bike_xf_curr := Transform3D.IDENTITY
var _xf_init := false
var _xf_snap := false
var cam_snap := true
var cam_pos := Vector3.ZERO
var cam_look := Vector3.ZERO
var orbit_angle := 0.8
var intro_t := 0.0
var shake := 0.0

var last_idx := 0
var unwrapped := 0.0
var prev_unwrapped := 0.0
var wrong_timer := 0.0
var race_started := false
var race_start_ms := 0
var lap_start_ms := 0
var best_lap_ms := 0

var touch_throttle := false
var touch_brake := false
var touch_left := false
var touch_right := false
var touch_zones: Dictionary = {}
var pad_left: Button
var pad_right: Button
var pad_brake: Button
var pad_throttle: Button
var _hud_speed := -1
var _hud_gear := ""
var _hud_lap := -1
var _hud_tenth := -1
var _hud_best := -1
var _dyn_scale := 0.5
var _refresh_target := 60.0
var _dyn_timer := 0.0

var obstacle_hash: Dictionary = {}
var engine_player: AudioStreamPlayer
var wind_player: AudioStreamPlayer
var dust: GPUParticles3D
var exhaust_p: GPUParticles3D
var muted := false

# HUD refs
var load_label: Label
var title_root: Control
var play_button: Button
var hud_root: Control
var speed_label: Label
var gear_label: Label
var rpm_bar: ProgressBar
var lap_label: Label
var time_label: Label
var best_label: Label
var fps_label: Label
var msg_label: Label
var msg_time := 0.0
var prompt_button: Button
var prompt_hint: Label
var fps_timer := 0.0


func _ready() -> void:
	Engine.max_fps = 0  # unlimited: run at the display's refresh rate (90/120 Hz)
	_build_environment()
	_build_hud()
	await get_tree().process_frame
	_set_load_text("Carving the Golden Mile…")
	await get_tree().process_frame
	track = TrackData.new()
	_set_load_text("Seeding wheat fields & pine forest…")
	await get_tree().process_frame
	var veg := VegetationBuilder.new().build(track)
	veg_root = veg["root"]
	add_child(veg_root)
	await get_tree().process_frame
	_set_load_text("Rolling the asphalt…")
	await get_tree().process_frame
	var world := WorldBuilder.new().build(track)
	add_child(world["root"])
	await get_tree().process_frame
	_set_load_text("Starting the twin…")
	await get_tree().process_frame
	var bike_mats := BikeFactory.make_materials()
	var parts := BikeFactory.build(bike_mats)
	bike_root = parts["root"]
	lean_node = parts["lean"]
	steer_node = parts["steer"]
	front_wheel = parts["front_wheel"]
	rear_wheel = parts["rear_wheel"]
	rider = parts["rider"]
	stand_pivot = parts["stand"]
	add_child(bike_root)
	_place_bike()
	_build_obstacles((veg["obstacles"] as Array) + (world["obstacles"] as Array))
	_build_audio()
	_build_particles()
	_set_load_text("Ready — press PLAY")
	play_button.disabled = false
	play_button.text = "PLAY"
	_apply_perf_profile()
	_snap_camera()
	speed_label.text = "0"


# --------------------------------------------------------------- environment
func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.44, 0.72)
	sky_mat.sky_horizon_color = Color(0.92, 0.79, 0.56)
	sky_mat.sky_curve = 0.12
	sky_mat.sky_energy_multiplier = 0.82
	sky_mat.ground_bottom_color = Color(0.38, 0.30, 0.16)
	sky_mat.ground_horizon_color = Color(0.85, 0.73, 0.50)
	sky_mat.ground_curve = 0.08
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.06
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.98
	env.ambient_light_energy = 0.75
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.04
	env.fog_enabled = true
	env.fog_light_color = Color(0.92, 0.85, 0.68)
	env.fog_density = 0.00075
	env.fog_sky_affect = 0.35
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 10)
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.light_energy = 1.08
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	sun.shadow_bias = 0.06
	add_child(sun)

	camera = Camera3D.new()
	camera.fov = 62.0
	camera.near = 0.08
	camera.far = 3200.0
	camera.current = true
	add_child(camera)

	# soft billboard clouds for the hazy afternoon sky of Ref 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var cloud_tex := load("res://textures/soft_circle.png") as Texture2D
	for i in 20:
		var sp := Sprite3D.new()
		sp.texture = cloud_tex
		sp.pixel_size = 0.01
		var a := rng.randf_range(0, TAU)
		var dist := rng.randf_range(550.0, 900.0)
		sp.position = Vector3(cos(a) * dist, rng.randf_range(140.0, 230.0), sin(a) * dist)
		sp.scale = Vector3(rng.randf_range(110.0, 230.0), rng.randf_range(26.0, 48.0), 1)
		sp.modulate = Color(1.0, 0.985, 0.95, rng.randf_range(0.5, 0.78))
		sp.shaded = false
		add_child(sp)


func _place_bike() -> void:
	var idx := 24
	var pt: Vector3 = track.points[idx]
	var right: Vector3 = track.rights[idx]
	var tang: Vector3 = track.tangents[idx]
	var pos := pt + right * 3.1
	bike_root.position = Vector3(pos.x, track.surface_height(pos), pos.z)
	heading = atan2(-tang.x, -tang.z) + 0.10
	bike_root.rotation = Vector3(0, heading, 0)
	bike_xf_curr = bike_root.global_transform
	bike_xf_prev = bike_xf_curr
	_xf_init = true
	lean_node.rotation.z = deg_to_rad(-4.0)
	last_idx = idx
	unwrapped = float(idx)
	prev_unwrapped = float(idx)
	orbit_angle = heading + PI * 0.55


func _build_obstacles(list: Array) -> void:
	obstacle_hash = {}
	for ob in list:
		var p: Vector3 = ob["pos"]
		var key := Vector2i(floori(p.x / 8.0), floori(p.z / 8.0))
		if not obstacle_hash.has(key):
			obstacle_hash[key] = []
		(obstacle_hash[key] as Array).append(ob)


func _build_audio() -> void:
	var eng := load("res://audio/engine_loop.wav") as AudioStreamWAV
	if eng != null:
		eng.loop_mode = AudioStreamWAV.LOOP_FORWARD
		eng.loop_begin = 0
		eng.loop_end = 44100
	engine_player = AudioStreamPlayer.new()
	engine_player.stream = eng
	engine_player.volume_db = -22.0
	add_child(engine_player)
	var wind := load("res://audio/wind_loop.wav") as AudioStreamWAV
	if wind != null:
		wind.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wind.loop_begin = 0
		wind.loop_end = 44100
	wind_player = AudioStreamPlayer.new()
	wind_player.stream = wind
	wind_player.volume_db = -40.0
	add_child(wind_player)


func _particle_mat(col: Color, size: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	m.albedo_texture = load("res://textures/soft_circle.png")
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = false
	return m


func _make_particles(amount: int, lifetime: float, vel_min: float, vel_max: float,
		dir: Vector3, col: Color, quad_size: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.explosiveness = 0.0
	p.randomness = 0.65
	var pm := ParticleProcessMaterial.new()
	pm.direction = dir
	pm.spread = 32.0
	pm.initial_velocity_min = vel_min
	pm.initial_velocity_max = vel_max
	pm.gravity = Vector3(0, 0.55, 0)
	pm.damping_min = 1.2
	pm.damping_max = 2.2
	pm.scale_min = 0.7
	pm.scale_max = 1.4
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.16
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(quad_size, quad_size)
	quad.material = _particle_mat(col, quad_size)
	p.draw_pass_1 = quad
	p.emitting = false
	return p


func _build_particles() -> void:
	dust = _make_particles(56, 0.85, 1.0, 2.6, Vector3(0, 0.45, 1), Color(0.78, 0.66, 0.46, 0.32), 0.5)
	dust.position = Vector3(0, 0.22, 0.80)
	bike_root.add_child(dust)
	exhaust_p = _make_particles(26, 0.55, 1.6, 3.4, Vector3(0, 0.30, 1), Color(0.75, 0.75, 0.75, 0.20), 0.22)
	exhaust_p.position = Vector3(0.165, 0.42, 0.82)
	bike_root.add_child(exhaust_p)


# ----------------------------------------------------------------------- HUD
func _style(bg: Color, radius: int = 14, border: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	if border.a > 0.0:
		s.set_border_width_all(2)
		s.border_color = border
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s


func _mk_label(parent: Control, text: String, size: int, col: Color,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = align
	parent.add_child(l)
	return l


func _mk_button(parent: Control, text: String, min_size: Vector2, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_stylebox_override("normal", _style(Color(0.05, 0.06, 0.09, 0.62), 18, Color(1, 1, 1, 0.25)))
	b.add_theme_stylebox_override("hover", _style(Color(0.12, 0.13, 0.18, 0.75), 18, Color(1, 0.84, 0.45, 0.8)))
	b.add_theme_stylebox_override("pressed", _style(Color(0.78, 0.30, 0.06, 0.85), 18, Color(1, 1, 1, 0.4)))
	b.add_theme_color_override("font_color", CREAM)
	parent.add_child(b)
	return b


func _place(c: Control, al: float, at: float, ar: float, ab: float,
		ol: float, ot: float, orr: float, ob: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = ol
	c.offset_top = ot
	c.offset_right = orr
	c.offset_bottom = ob


func _set_load_text(t: String) -> void:
	if load_label != null:
		load_label.text = t


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.visible = false
	layer.add_child(hud_root)

	# timing panel (top-left)
	var tp := PanelContainer.new()
	tp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tp.add_theme_stylebox_override("panel", _style(Color(0.04, 0.05, 0.08, 0.55), 14))
	_place(tp, 0, 0, 0, 0, 16, 14, 250, 132)
	hud_root.add_child(tp)
	var tv := VBoxContainer.new()
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_theme_constant_override("separation", 1)
	tp.add_child(tv)
	_mk_label(tv, "APEX VANTA GP", 20, GOLD)
	lap_label = _mk_label(tv, "LAP 1", 30, CREAM)
	time_label = _mk_label(tv, "0:00.0", 26, CREAM)
	best_label = _mk_label(tv, "BEST —", 16, Color(0.8, 0.85, 0.9))

	# fps + system buttons (top-right)
	var fps_panel := PanelContainer.new()
	fps_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_panel.add_theme_stylebox_override("panel", _style(Color(0.04, 0.05, 0.08, 0.5), 12))
	_place(fps_panel, 1, 0, 1, 0, -190, 14, -16, 54)
	hud_root.add_child(fps_panel)
	fps_label = _mk_label(fps_panel, "— FPS", 18, Color(0.75, 0.95, 0.8), HORIZONTAL_ALIGNMENT_RIGHT)
	var sys_row := HBoxContainer.new()
	sys_row.add_theme_constant_override("separation", 8)
	_place(sys_row, 1, 0, 1, 0, -232, 64, -16, 110)
	hud_root.add_child(sys_row)
	var snd_btn := _mk_button(sys_row, "SOUND ON", Vector2(108, 46), 16)
	snd_btn.pressed.connect(func() -> void: toggle_mute(snd_btn))
	var rst_btn := _mk_button(sys_row, "RESET", Vector2(88, 44), 16)
	rst_btn.pressed.connect(func() -> void: reset_to_track())

	# centred message
	msg_label = _mk_label(hud_root, "", 38, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_place(msg_label, 0.5, 0, 0.5, 0, -420, 90, 420, 150)
	msg_label.modulate.a = 0.0

	# speed cluster (bottom-centre)
	var sp := PanelContainer.new()
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp.add_theme_stylebox_override("panel", _style(Color(0.04, 0.05, 0.08, 0.58), 16, Color(1, 0.84, 0.45, 0.35)))
	_place(sp, 0.5, 1, 0.5, 1, -150, -196, 150, -84)
	hud_root.add_child(sp)
	var sv := VBoxContainer.new()
	sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sv.add_theme_constant_override("separation", 2)
	sp.add_child(sv)
	speed_label = _mk_label(sv, "0", 54, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var sub := HBoxContainer.new()
	sub.alignment = BoxContainer.ALIGNMENT_CENTER
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sv.add_child(sub)
	_mk_label(sub, "km/h", 18, GOLD)
	gear_label = _mk_label(sub, "  N", 22, CREAM)
	rpm_bar = ProgressBar.new()
	rpm_bar.min_value = 0
	rpm_bar.max_value = 100
	rpm_bar.value = 0
	rpm_bar.custom_minimum_size = Vector2(240, 13)
	rpm_bar.show_percentage = false
	rpm_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rpm_bar.add_theme_stylebox_override("background", _style(Color(0.1, 0.1, 0.12, 0.9), 6))
	rpm_bar.add_theme_stylebox_override("fill", _style(Color(0.92, 0.34, 0.06), 6))
	sv.add_child(rpm_bar)

	# touch controls — large pads driven by raw multi-touch tracking in
	# _input (see _assign_touch_zone): Button mouse emulation only tracks a
	# single touch, which broke simultaneous throttle + steering.
	pad_left = _mk_button(hud_root, "◀", Vector2(124, 140), 46)
	_place(pad_left, 0, 1, 0, 1, 18, -206, 142, -66)
	pad_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad_right = _mk_button(hud_root, "▶", Vector2(124, 140), 46)
	_place(pad_right, 0, 1, 0, 1, 154, -206, 278, -66)
	pad_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad_brake = _mk_button(hud_root, "BRAKE", Vector2(128, 134), 21)
	_place(pad_brake, 1, 1, 1, 1, -288, -200, -160, -66)
	pad_brake.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad_throttle = _mk_button(hud_root, "THROTTLE", Vector2(132, 186), 21)
	_place(pad_throttle, 1, 1, 1, 1, -148, -252, -16, -66)
	pad_throttle.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# mount prompt
	prompt_button = _mk_button(hud_root, "RIDE", Vector2(190, 62), 28)
	_place(prompt_button, 0.5, 1, 0.5, 1, -95, -282, 95, -220)
	prompt_button.visible = false
	prompt_button.pressed.connect(func() -> void: toggle_mount())
	prompt_hint = _mk_label(hud_root, "F / TAP RIDE — cockpit view", 18, CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	_place(prompt_hint, 0.5, 1, 0.5, 1, -160, -322, 160, -290)
	prompt_hint.visible = false

	_build_title(layer)


func _build_title(layer: CanvasLayer) -> void:
	title_root = ColorRect.new()
	title_root.color = Color(0.015, 0.025, 0.045, 0.62)
	title_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(title_root)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_root.add_child(center)
	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 10)
	center.add_child(vbox)
	var title := _mk_label(vbox, "APEX VANTA GP", 72, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	title.add_theme_constant_override("outline_size", 14)
	_mk_label(vbox, "GOLDEN MILE  •  Wheatland Plains → Pinewood Forest", 24, CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	_mk_label(vbox, "A realistic rural motorcycle racer.\nOptimized for smooth, unlimited-FPS gameplay on high-refresh displays.", 17, Color(0.82, 0.86, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
	play_button = _mk_button(vbox, "LOADING…", Vector2(300, 68), 32)
	play_button.disabled = true
	play_button.custom_minimum_size = Vector2(300, 68)
	_mk_label(vbox, "Hold THROTTLE and steer at the same time — full multi-touch.\nKeyboard:  WASD or arrows  •  SPACE handbrake  •  F ride  •  R reset  •  M mute", 16, Color(0.75, 0.8, 0.85), HORIZONTAL_ALIGNMENT_CENTER)
	load_label = _mk_label(vbox, "", 16, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	play_button.pressed.connect(func() -> void: _on_play())


func _on_play() -> void:
	title_open = false
	started = true
	title_root.visible = false
	hud_root.visible = true
	_snap_camera()
	show_msg("F TO MOUNT — GOLDEN MILE", 3.2)


# ------------------------------------------------------------------ gameplay
func toggle_mount() -> void:
	if not started or title_open:
		return
	mounted = not mounted
	if mounted:
		if not race_started:
			race_started = true
			race_start_ms = Time.get_ticks_msec()
			lap_start_ms = race_start_ms
		show_msg("COCKPIT VIEW — RIDE!", 1.6)
		_begin_cockpit_transition()
	else:
		speed *= 0.15
		touch_zones.clear()
		_refresh_touch_flags()
		show_msg("DISMOUNTED", 1.4)


func _begin_cockpit_transition() -> void:
	trans_from_pos = cam_pos
	trans_from_look = cam_look
	cam_transition = 0.0
	cam_snap = false


# ------------------------------------------------------------ multi-touch pads
## Raw multi-touch zone tracking: each finger (by touch index) is assigned to
## the pad under it, so throttle + steering (and brake) can be held at once.
## GUI Button mouse-emulation tracks only one touch and dropped the second.
func _assign_touch_zone(touch_id: int, pos: Vector2) -> void:
	if not started or title_open or not hud_root.visible:
		touch_zones.erase(touch_id)
		return
	var pads: Array = [[pad_left, "left"], [pad_right, "right"],
		[pad_brake, "brake"], [pad_throttle, "throttle"]]
	for entry in pads:
		var btn: Button = entry[0]
		if btn != null and btn.get_global_rect().has_point(pos):
			touch_zones[touch_id] = entry[1]
			return
	touch_zones.erase(touch_id)


func _refresh_touch_flags() -> void:
	var acts: Array = touch_zones.values()
	touch_left = acts.has("left")
	touch_right = acts.has("right")
	touch_brake = acts.has("brake")
	touch_throttle = acts.has("throttle")


func toggle_mute(btn: Button = null) -> void:
	muted = not muted
	AudioServer.set_bus_mute(0, muted)
	if btn != null:
		btn.text = "SOUND OFF" if muted else "SOUND ON"


func _snap_camera() -> void:
	cam_snap = true
	cam_transition = 1.0
	_xf_snap = true


func reset_to_track() -> void:
	if track == null or bike_root == null or not started:
		return
	var near := track.nearest_global(bike_root.position)
	var pt: Vector3 = near["point"]
	var tang: Vector3 = near["tangent"]
	bike_root.position = Vector3(pt.x, track.surface_height(pt), pt.z)
	bike_root.reset_physics_interpolation()
	heading = atan2(-tang.x, -tang.z)
	speed = 6.0 if mounted else 0.0
	last_idx = int(near["idx"])
	var n := float(track.idx_count())
	var base: float = floor(unwrapped / n) * n
	var best: float = base + float(last_idx)
	for cand in [base - n + float(last_idx), base + float(last_idx), base + n + float(last_idx)]:
		if absf(cand - unwrapped) < absf(best - unwrapped):
			best = cand
	unwrapped = best
	prev_unwrapped = best
	_snap_camera()
	show_msg("BACK ON TRACK", 1.4)


## Single optimized profile: same models, textures and vegetation counts
## as before, with the fastest shadow settings (256px directional shadow,
## hard filter — see project.godot) — performance
## comes from spatial chunking of the instanced vegetation (frustum
## culling actually culls), cheaper physics lookups and an uncapped frame
## rate, not from cutting visuals.  Internal 3D resolution is rendered at
## 82% and upscaled, which is visually near-identical on phone panels.
func _apply_perf_profile() -> void:
	var rr := DisplayServer.screen_get_refresh_rate()
	_refresh_target = clampf(rr, 60.0, 144.0) if rr > 1.0 else 60.0
	if get_viewport() != null:
		get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		get_viewport().scaling_3d_scale = _dyn_scale
	if sun != null:
		sun.shadow_enabled = true
	if dust != null:
		dust.amount_ratio = 1.0


func show_msg(text: String, dur: float = 2.0) -> void:
	if msg_label == null:
		return
	msg_label.text = text
	msg_time = dur
	msg_label.modulate.a = 1.0


func _fmt_ms(ms: int) -> String:
	if ms <= 0:
		return "—"
	var s := float(ms) / 1000.0
	var m := int(s) / 60
	var sec := s - float(m * 60)
	if sec < 10.0:
		return "%d:%04.1f" % [m, sec]
	return "%d:%.1f" % [m, sec]


func _gear_for(v: float) -> String:
	if v < -0.5:
		return "R"
	var av := absf(v)
	if av < 0.4:
		return "N"
	if av < 12.0:
		return "1"
	if av < 24.0:
		return "2"
	if av < 38.0:
		return "3"
	if av < 52.0:
		return "4"
	return "5"


func _yaw_from_forward(f: Vector3) -> float:
	return atan2(-f.x, -f.z)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.canceled or not st.pressed:
			touch_zones.erase(st.index)
		else:
			_assign_touch_zone(st.index, st.position)
		_refresh_touch_flags()
		return
	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_assign_touch_zone(sd.index, sd.position)
		_refresh_touch_flags()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_F:
			toggle_mount()
		elif k == KEY_R:
			reset_to_track()
		elif k == KEY_M:
			toggle_mute()
		elif k == KEY_ESCAPE and started and not title_open:
			title_open = true
			title_root.visible = true
			hud_root.visible = false
		elif k == KEY_ENTER or k == KEY_KP_ENTER:
			if title_open and started == false and play_button != null and not play_button.disabled:
				_on_play()
			elif title_open and started:
				title_open = false
				title_root.visible = false
				hud_root.visible = true


func _read_inputs() -> Dictionary:
	var thr := 0.0
	var brk := 0.0
	var steer := 0.0
	var hand := false
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		thr = 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		brk = 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		steer -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		steer += 1.0
	if Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_SHIFT):
		hand = true
	if touch_throttle:
		thr = 1.0
	if touch_brake:
		brk = 1.0
	if touch_left:
		steer -= 1.0
	if touch_right:
		steer += 1.0
	if Input.get_connected_joypads().size() > 0:
		thr = maxf(thr, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT))
		brk = maxf(brk, Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT))
		var jx := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
		if absf(jx) > 0.15:
			steer = jx
	return {"thr": clampf(thr, 0.0, 1.0), "brk": clampf(brk, 0.0, 1.0),
		"steer": clampf(steer, -1.0, 1.0), "hand": hand}


func _physics_process(dt: float) -> void:
	if bike_root == null or track == null:
		return
	var inp := _read_inputs()
	var thr := 0.0
	var brk := 0.0
	var steer_t := 0.0
	var hand := false
	if mounted and not title_open:
		thr = inp["thr"]
		brk = inp["brk"]
		steer_t = inp["steer"]
		hand = inp["hand"]
	steer_current = move_toward(steer_current, steer_t, dt * 8.0)

	# longitudinal model
	if mounted:
		var engine := 0.0
		if speed >= 0.0:
			engine = thr * 13.5 * clampf(1.0 - pow(speed / 68.0, 2.0), 0.0, 1.0)
		else:
			engine = thr * 7.0
		if offroad:
			engine *= 0.5
		speed += engine * dt
		if brk > 0.0:
			if speed > 0.4:
				speed -= 13.0 * brk * dt
			else:
				speed -= 5.5 * brk * dt
		if hand:
			speed = move_toward(speed, 0.0, 11.0 * dt)
	else:
		speed = move_toward(speed, 0.0, 7.0 * dt)
	speed -= (0.18 * signf(speed) + 0.0012 * speed * absf(speed)) * dt
	if offroad and absf(speed) > 0.1:
		speed -= signf(speed) * absf(speed) * 0.55 * dt
	speed = clampf(speed, -6.0, 62.0)
	if not mounted and absf(speed) < 0.05:
		speed = 0.0

	# steering + lean
	var grip := 1.85 / (1.0 + absf(speed) * 0.042)
	if hand and mounted:
		grip *= 1.55
	var yaw_rate := steer_current * grip * clampf(absf(speed) / 6.0, 0.0, 1.0) * signf(speed if absf(speed) > 0.001 else 0.0)
	heading -= yaw_rate * dt
	var fwd := Vector3(-sin(heading), 0, -cos(heading))
	if absf(speed) > 0.01:
		bike_root.position += fwd * speed * dt
		_resolve_collisions()
	wheel_spin += speed * dt
	if front_wheel != null:
		front_wheel.rotation.x = -wheel_spin / 0.33
		rear_wheel.rotation.x = -wheel_spin / 0.345
	steer_node.rotation.y = -steer_current * 0.42
	var lean_target := -steer_current * clampf(absf(speed) / 46.0, 0.0, 1.0) * 0.60
	if not mounted:
		lean_target = deg_to_rad(-4.0)
	lean_node.rotation.z = lerpf(lean_node.rotation.z, lean_target, clampf(dt * 7.0, 0.0, 1.0))
	if rider != null and rider.visible:
		rider.rotation.z = -lean_target * 0.18
	if stand_pivot != null:
		var stand_target := -1.15 if mounted else 0.0
		stand_pivot.rotation.x = lerpf(stand_pivot.rotation.x, stand_target, clampf(dt * 6.0, 0.0, 1.0))

	# ground alignment + track progress: ONE nearest-track lookup per tick;
	# front/back heights reuse it (no per-tick global hash searches x3).
	var pos := bike_root.position
	var near := track.nearest_window(pos, last_idx, 48)
	var h_front := _surf_at(pos + fwd * 0.75, near)
	var h_back := _surf_at(pos - fwd * 0.75, near)
	var pitch := atan2(h_front - h_back, 1.5)
	bike_root.rotation = Vector3(pitch, heading, 0)
	bike_root.position.y = _surf_at(pos, near)
	if _xf_init:
		bike_xf_prev = bike_xf_curr
	bike_xf_curr = bike_root.global_transform
	_xf_init = true
	if _xf_snap:
		bike_xf_prev = bike_xf_curr
		_xf_snap = false
	last_idx = int(near["idx"])
	var n := track.idx_count()
	var delta := int(near["idx"]) - last_idx_from_prev(prev_unwrapped, n)
	if delta > n / 2:
		delta -= n
	elif delta < -n / 2:
		delta += n
	prev_unwrapped = unwrapped
	unwrapped += float(delta)
	offroad = absf(float(near["side"])) > 6.3 and float(near["dist"]) < 40.0
	if delta < 0 and absf(speed) > 2.0:
		wrong_timer += dt
	else:
		wrong_timer = maxf(wrong_timer - dt * 2.0, 0.0)
	if mounted and race_started:
		_check_gates(prev_unwrapped, unwrapped, n)

	# rpm / gear visuals
	var g := _gear_for(speed)
	var gear_min := 0.0
	var gear_max := 12.0
	match g:
		"1": gear_min = 0.0; gear_max = 12.0
		"2": gear_min = 12.0; gear_max = 24.0
		"3": gear_min = 24.0; gear_max = 38.0
		"4": gear_min = 38.0; gear_max = 52.0
		"5": gear_min = 52.0; gear_max = 62.0
		_: gear_min = 0.0; gear_max = 30.0
	var local := clampf((absf(speed) - gear_min) / maxf(gear_max - gear_min, 0.1), 0.0, 1.0)
	var rpm_target := 0.28 + 0.62 * local + (0.12 * thr if mounted else 0.0)
	rpm01 = lerpf(rpm01, clampf(rpm_target, 0.0, 1.0), clampf(dt * 6.0, 0.0, 1.0))

	# particles + audio state
	var slipping := mounted and thr > 0.4 and absf(speed) < 4.0
	dust.emitting = mounted and not title_open and ((offroad and absf(speed) > 3.0) or slipping)
	exhaust_p.emitting = mounted and not title_open and thr > 0.12
	if engine_player != null:
		if mounted and not title_open and not engine_player.playing:
			engine_player.play()
		elif (not mounted or title_open) and engine_player.playing:
			engine_player.stop()
		engine_player.pitch_scale = 0.62 + rpm01 * 1.9
		engine_player.volume_db = -20.0 + thr * 7.0
	if wind_player != null:
		var wv := clampf(absf(speed) / 58.0, 0.0, 1.0)
		if started and not title_open and wv > 0.06 and not wind_player.playing:
			wind_player.play()
		elif (wv <= 0.06 or title_open) and wind_player.playing:
			wind_player.stop()
		wind_player.pitch_scale = 0.65 + wv * 1.0
		wind_player.volume_db = -30.0 + wv * 19.0


## Surface height at p reusing an existing nearest-track result (side/dist
## recomputed locally against the same sample — no spatial hash search).
func _surf_at(p: Vector3, near: Dictionary) -> float:
	var pt: Vector3 = near["point"]
	var right: Vector3 = near["right"]
	var off := Vector3(p.x - pt.x, 0, p.z - pt.z)
	var near2 := near.duplicate()
	near2["side"] = off.dot(right)
	near2["dist"] = off.length()
	return track.surface_height_with_near(p, near2)


func last_idx_from_prev(p: float, n: int) -> int:
	var m := int(round(p)) % n
	return (m + n) % n


func _check_gates(prev_u: float, new_u: float, n: int) -> void:
	if new_u <= prev_u:
		return
	var gates: Array = [[0, "START / FINISH"], [n / 4, "CHECKPOINT — PINEWOOD"], [n / 2, "CHECKPOINT — GOLDEN MILE"], [3 * n / 4, "CHECKPOINT — LAKEVIEW"]]
	for gate in gates:
		var base := float(gate[0])
		for k in [-1, 0, 1, 2]:
			var b := base + float(k * n)
			if prev_u < b and new_u >= b:
				if int(gate[0]) == 0:
					if lap_start_ms > 0 and race_started and k >= 0:
						var lap_ms: int = Time.get_ticks_msec() - lap_start_ms
						lap_start_ms = Time.get_ticks_msec()
						if lap_ms > 4000:
							if best_lap_ms == 0 or lap_ms < best_lap_ms:
								best_lap_ms = lap_ms
							show_msg("LAP %d — %s  (BEST %s)" % [int(new_u / float(n)) + 1, _fmt_ms(lap_ms), _fmt_ms(best_lap_ms)], 3.4)
						else:
							show_msg("START / FINISH", 2.0)
				else:
					show_msg(str(gate[1]), 2.0)


func _resolve_collisions() -> void:
	var pos := bike_root.position
	var cell := Vector2i(floori(pos.x / 8.0), floori(pos.z / 8.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var key := Vector2i(cell.x + dx, cell.y + dz)
			if not obstacle_hash.has(key):
				continue
			for ob in (obstacle_hash[key] as Array):
				var op: Vector3 = ob["pos"]
				var rr: float = float(ob["r"]) + 0.42
				var d := Vector2(pos.x - op.x, pos.z - op.z)
				var dist := d.length()
				if dist < rr and dist > 0.001:
					var push := d / dist * (rr - dist)
					pos.x += push.x
					pos.z += push.y
					speed *= 0.45
					shake = minf(shake + 0.5, 1.0)
	bike_root.position.x = pos.x
	bike_root.position.z = pos.z


func _process(dt: float) -> void:
	if bike_root == null:
		return
	intro_t += dt
	if not started or title_open or not mounted:
		# cinematic parked-bike orbit (Refs 1-2 hero framing)
		if started and not title_open and not mounted:
			orbit_angle += dt * 0.10
		else:
			orbit_angle += dt * 0.16
		var target := bike_root.position + Vector3(0, 0.85, 0)
		var radius := 3.6
		var hgt := 1.15 + sin(intro_t * 0.45) * 0.22
		var desired := bike_root.position + Vector3(sin(orbit_angle) * radius, hgt, cos(orbit_angle) * radius)
		if cam_snap:
			cam_pos = desired
			cam_look = target
			cam_snap = false
		else:
			cam_pos = cam_pos.lerp(desired, clampf(dt * 3.5, 0.0, 1.0))
			cam_look = cam_look.lerp(target, clampf(dt * 5.0, 0.0, 1.0))
	else:
		# Cockpit-only camera, rigidly attached to the bike: the front
		# fairing, handlebars and windscreen stay in frame, no rider model.
		var xf := bike_root.global_transform
		if _xf_init:
			xf = bike_xf_prev.interpolate_with(bike_xf_curr,
					Engine.get_physics_interpolation_fraction())
		var desired2 := xf * Vector3(0, 1.58, 0.62)
		var look2 := xf * Vector3(0, 0.70, -14.0)
		if cam_snap or cam_transition >= 1.0:
			cam_pos = desired2
			cam_look = look2
			cam_snap = false
			cam_transition = 1.0
		else:
			cam_transition = minf(cam_transition + dt / 0.85, 1.0)
			var k := cam_transition * cam_transition * (3.0 - 2.0 * cam_transition)
			cam_pos = trans_from_pos.lerp(desired2, k)
			cam_look = trans_from_look.lerp(look2, k)
		orbit_angle = atan2(cam_pos.x - bike_root.position.x, cam_pos.z - bike_root.position.z)
	camera.global_position = cam_pos
	if cam_pos.distance_squared_to(cam_look) > 0.01:
		camera.look_at(cam_look, Vector3.UP)
	var fov_target := 62.0 + clampf(absf(speed) / 58.0, 0.0, 1.0) * 13.0
	camera.fov = lerpf(camera.fov, fov_target, clampf(dt * 3.5, 0.0, 1.0))
	shake = maxf(shake - dt * 2.2, 0.0)
	var bump := (0.012 if offroad and absf(speed) > 4.0 else 0.0) + shake * 0.05
	if bump > 0.0:
		camera.h_offset = randf_range(-bump, bump)
		camera.v_offset = randf_range(-bump, bump)
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0

	# Dynamic resolution scaling: hold the display refresh rate by adapting
	# only the internal render scale (0.50..1.00, FSR-upscaled). Models,
	# textures, shadows and vegetation are never reduced.
	if started and not title_open:
		_dyn_timer -= dt
		var warm := true
		if race_started and Time.get_ticks_msec() - race_start_ms < 2500:
			warm = false
		if warm and _dyn_timer <= 0.0:
			_dyn_timer = 0.4
			var fps_now := float(Engine.get_frames_per_second())
			if fps_now > 1.0:
				var changed := false
				if fps_now < _refresh_target * 0.92 and _dyn_scale > 0.5:
					_dyn_scale = maxf(0.5, _dyn_scale - 0.06)
					changed = true
				elif fps_now > _refresh_target * 0.99 and _dyn_scale < 1.0:
					_dyn_scale = minf(1.0, _dyn_scale + 0.03)
					changed = true
				if changed:
					get_viewport().scaling_3d_scale = _dyn_scale

	# HUD refresh
	if hud_root.visible:
		# cached text updates only when the displayed value changes
		var spd := int(round(absf(speed) * 3.6))
		if spd != _hud_speed:
			_hud_speed = spd
			speed_label.text = str(spd)
		var gr := _gear_for(speed)
		if gr != _hud_gear:
			_hud_gear = gr
			gear_label.text = "  " + gr
		rpm_bar.value = rpm01 * 100.0
		var lap_num := int(floor(unwrapped / float(track.idx_count()))) + 1
		if lap_num != _hud_lap:
			_hud_lap = lap_num
			lap_label.text = "LAP %d" % maxi(lap_num, 1)
		var tenth := -1
		if race_started:
			tenth = int((Time.get_ticks_msec() - race_start_ms) / 100)
		if tenth != _hud_tenth:
			_hud_tenth = tenth
			time_label.text = _fmt_ms(Time.get_ticks_msec() - race_start_ms) if race_started else "0:00.0"
		if best_lap_ms != _hud_best:
			_hud_best = best_lap_ms
			best_label.text = "BEST " + (_fmt_ms(best_lap_ms) if best_lap_ms > 0 else "—")
		if pad_left != null:
			pad_left.modulate = Color(1.45, 1.3, 0.85) if touch_left else Color.WHITE
			pad_right.modulate = Color(1.45, 1.3, 0.85) if touch_right else Color.WHITE
			pad_brake.modulate = Color(0.8, 1.1, 1.5) if touch_brake else Color.WHITE
			pad_throttle.modulate = Color(1.5, 0.95, 0.7) if touch_throttle else Color.WHITE
		fps_timer -= dt
		if fps_timer <= 0.0:
			fps_timer = 0.3
			fps_label.text = "%d FPS" % Engine.get_frames_per_second()
		if msg_time > 0.0:
			msg_time -= dt
			msg_label.modulate.a = clampf(msg_time, 0.0, 1.0)
		elif wrong_timer > 0.8 and mounted:
			msg_label.text = "WRONG WAY!"
			msg_label.modulate.a = 0.95
		elif msg_label.modulate.a > 0.0:
			msg_label.modulate.a = maxf(msg_label.modulate.a - dt * 1.6, 0.0)
		show_prompt(not mounted and not title_open)
	if prompt_hint != null and prompt_hint.visible and wrong_timer > 0.8 and mounted:
		prompt_hint.visible = false


func show_prompt(show_it: bool) -> void:
	if prompt_button == null:
		return
	prompt_button.visible = show_it
	prompt_hint.visible = show_it
	if show_it:
		prompt_button.text = "RIDE"
