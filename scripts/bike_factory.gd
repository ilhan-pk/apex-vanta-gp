class_name BikeFactory
extends RefCounted
## Detailed adventure motorcycle built entirely from custom swept/lathed/
## revolved/extruded meshes (MeshKit) — articulated front fork steering and
## spinning spoked wheels with tread knobs.  Forward is -Z, ground is y=0.

static func _mat(col: Color, rough: float = 0.6, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func make_materials() -> Dictionary:
	var paint := _mat(Color(0.78, 0.08, 0.06), 0.28, 0.25)
	var paint_white := _mat(Color(0.92, 0.92, 0.90), 0.35, 0.15)
	var black := _mat(Color(0.08, 0.08, 0.09), 0.72, 0.1)
	var dark_metal := _mat(Color(0.16, 0.16, 0.18), 0.45, 0.85)
	var steel := _mat(Color(0.62, 0.64, 0.66), 0.32, 0.95)
	var rubber := _mat(Color(0.05, 0.05, 0.055), 0.98, 0.0)
	var seat_m := _mat(Color(0.07, 0.07, 0.08), 0.85, 0.0)
	var engine_m := _mat(Color(0.30, 0.30, 0.32), 0.42, 0.9)
	var exhaust_m := _mat(Color(0.55, 0.56, 0.58), 0.28, 1.0)
	var amber := _mat(Color(1.0, 0.55, 0.08), 0.3, 0.0)
	amber.emission_enabled = true
	amber.emission = Color(1.0, 0.45, 0.05)
	amber.emission_energy_multiplier = 0.7
	var tail_m := _mat(Color(0.8, 0.05, 0.05), 0.25, 0.0)
	tail_m.emission_enabled = true
	tail_m.emission = Color(1.0, 0.06, 0.06)
	tail_m.emission_energy_multiplier = 1.4
	var head_m := _mat(Color(1.0, 0.97, 0.88), 0.15, 0.0)
	head_m.emission_enabled = true
	head_m.emission = Color(1.0, 0.95, 0.82)
	head_m.emission_energy_multiplier = 1.2
	var screen_m := _mat(Color(0.65, 0.75, 0.82, 0.38), 0.08, 0.4)
	screen_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var visor_m := _mat(Color(0.04, 0.05, 0.08), 0.12, 0.6)
	var jacket := _mat(Color(0.10, 0.10, 0.13), 0.8, 0.0)
	var jacket_red := _mat(Color(0.62, 0.07, 0.06), 0.75, 0.0)
	var pants := _mat(Color(0.09, 0.10, 0.16), 0.9, 0.0)
	return {"paint": paint, "paint_white": paint_white, "black": black,
		"dark_metal": dark_metal, "steel": steel, "rubber": rubber, "seat": seat_m,
		"engine": engine_m, "exhaust": exhaust_m, "amber": amber, "tail": tail_m,
		"head": head_m, "screen": screen_m, "visor": visor_m,
		"jacket": jacket, "jacket_red": jacket_red, "pants": pants}


static func _mi(surfs: Array, mats: Array, nm: String) -> MeshInstance3D:
	return MeshKit.instance(MeshKit.build_mesh(surfs, mats), null, nm)


static func _wheel(mats: Dictionary, tyre_w: float, tyre_h: float, rim_r: float, knobs: int) -> Node3D:
	var pivot := Node3D.new()
	var s_tyre := MeshKit.new_surf()
	MeshKit.add_torus_x(s_tyre, Transform3D.IDENTITY, rim_r + tyre_h * 0.55, tyre_w, tyre_h, 36, 14)
	# tread knobs: three staggered rows of small blocks following the tyre
	for i in knobs:
		var a := TAU * float(i) / float(knobs)
		var radial := Vector3(0, cos(a), sin(a))
		var tang := Vector3(0, -sin(a), cos(a))
		var rows := [-tyre_w * 0.62, 0.0, tyre_w * 0.62]
		for r_i in rows.size():
			var aa := a + (0.5 / float(knobs) if r_i == 1 else 0.0)
			var rad2 := Vector3(0, cos(aa), sin(aa))
			var tang2 := Vector3(0, -sin(aa), cos(aa))
			var pos: Vector3 = rad2 * (rim_r + tyre_h * 1.02) + Vector3.RIGHT * float(rows[r_i])
			var basis := Basis(Vector3.RIGHT, rad2, tang2)
			var sz := Vector3(tyre_w * 0.52, tyre_h * 0.34, (rim_r + tyre_h) * 0.16)
			MeshKit.add_box(s_tyre, Transform3D(basis, pos), sz, Color.WHITE, 0.3)
	pivot.add_child(_mi([s_tyre], [mats["rubber"]], "Tyre"))
	# rim + hub + brake disc + spokes
	var s := MeshKit.new_surf()
	MeshKit.add_torus_x(s, Transform3D.IDENTITY, rim_r, 0.030, 0.034, 32, 8)
	var hub_profile: Array = [Vector2(0.002, -0.058), Vector2(0.046, -0.058), Vector2(0.057, -0.02),
		Vector2(0.057, 0.02), Vector2(0.046, 0.058), Vector2(0.002, 0.058)]
	var hub_xf := Transform3D(Basis(Vector3.BACK, -PI / 2.0), Vector3.ZERO)
	MeshKit.add_lathe(s, hub_profile, 16, hub_xf)
	var disc_profile: Array = [Vector2(0.055, -0.008), Vector2(0.132, -0.008), Vector2(0.132, 0.008), Vector2(0.055, 0.008)]
	MeshKit.add_lathe(s, disc_profile, 28,
			Transform3D(Basis(Vector3.BACK, -PI / 2.0), Vector3(-0.052, 0, 0)))
	for i in 24:
		var a := TAU * float(i) / 24.0
		var rim_pt := Vector3((0.02 if i % 2 == 0 else -0.02), cos(a) * (rim_r - 0.01), sin(a) * (rim_r - 0.01))
		var hub_pt := Vector3((-0.035 if i % 2 == 0 else 0.035), cos(a + 0.45) * 0.05, sin(a + 0.45) * 0.05)
		MeshKit.add_tube(s, [hub_pt, rim_pt], 0.0055, 0.004, 4)
	pivot.add_child(_mi([s], [mats["steel"]], "Rim"))
	return pivot


static func build(mats: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "Bike"
	var lean := Node3D.new()
	lean.name = "Lean"
	root.add_child(lean)

	# ------------------------------------------------------------- rear wheel
	var rear := _wheel(mats, 0.075, 0.078, 0.20, 30)
	rear.position = Vector3(0, 0.345, 0.66)
	rear.name = "RearWheel"
	lean.add_child(rear)

	# ------------------------------------------- steering head + fork group
	var steer := Node3D.new()
	steer.name = "Steer"
	steer.position = Vector3(0, 0.98, -0.38)
	lean.add_child(steer)
	var fork_tilt := Node3D.new()
	fork_tilt.rotation.x = deg_to_rad(27.0)
	steer.add_child(fork_tilt)
	var s_fork := MeshKit.new_surf()
	for sx in [-0.085, 0.085]:
		MeshKit.add_tube(s_fork, [Vector3(sx, 0.10, 0), Vector3(sx, -0.30, 0.012), Vector3(sx, -0.72, 0)],
				0.024, 0.019, 10)
		MeshKit.add_tube(s_fork, [Vector3(sx, -0.28, 0.012), Vector3(sx, -0.72, 0)], 0.030, 0.026, 10)
	fork_tilt.add_child(_mi([s_fork], [mats["steel"]], "ForkTubes"))
	var front := _wheel(mats, 0.058, 0.070, 0.195, 28)
	front.position = Vector3(0, -0.72, 0)
	front.name = "FrontWheel"
	fork_tilt.add_child(front)
	var s_fend := MeshKit.new_surf()
	MeshKit.add_arc_panel(s_fend, Vector3(0, -0.72, 0), 0.315, 0.085, -1.25, 0.85, 10)
	fork_tilt.add_child(_mi([s_fend], [mats["paint"]], "FrontFender"))
	# triple clamp + headlight bucket + lens (steer space)
	var s_head := MeshKit.new_surf()
	MeshKit.add_box(s_head, Transform3D(Basis.IDENTITY, Vector3(0, 0.02, -0.02)), Vector3(0.24, 0.055, 0.10))
	MeshKit.add_box(s_head, Transform3D(Basis.IDENTITY, Vector3(0, -0.16, -0.05)), Vector3(0.22, 0.05, 0.09))
	var bucket_profile: Array = [Vector2(0.02, -0.06), Vector2(0.075, -0.01), Vector2(0.092, 0.05),
		Vector2(0.096, 0.10), Vector2(0.080, 0.12)]
	MeshKit.add_lathe(s_head, bucket_profile, 20,
			Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, -0.05, -0.10)))
	steer.add_child(_mi([s_head], [mats["steel"]], "HeadlightBucket"))
	var s_lens := MeshKit.new_surf()
	var lens_c := Vector3(0, -0.05, -0.215)
	for i in 16:
		var a0 := TAU * float(i) / 16.0
		var a1 := TAU * float(i + 1) / 16.0
		MeshKit.add_tri(s_lens, lens_c, lens_c + Vector3(cos(a0) * 0.078, sin(a0) * 0.078, 0),
				lens_c + Vector3(cos(a1) * 0.078, sin(a1) * 0.078, 0))
	steer.add_child(_mi([s_lens], [mats["head"]], "HeadlightLens"))
	# handlebar, grips, mirrors, signals, screen
	var s_bar := MeshKit.new_surf()
	var bar_path: Array = [Vector3(-0.35, 0.09, 0.03), Vector3(-0.27, 0.12, -0.02), Vector3(-0.10, 0.13, -0.045),
		Vector3(0.10, 0.13, -0.045), Vector3(0.27, 0.12, -0.02), Vector3(0.35, 0.09, 0.03)]
	MeshKit.add_tube(s_bar, bar_path, 0.014, 0.014, 8)
	var s_grip := MeshKit.new_surf()
	for sx in [-1.0, 1.0]:
		MeshKit.add_tube(s_grip, [Vector3(sx * 0.27, 0.12, -0.02), Vector3(sx * 0.37, 0.085, 0.035)], 0.021, 0.021, 8)
	steer.add_child(_mi([s_bar], [mats["steel"]], "Handlebar"))
	steer.add_child(_mi([s_grip], [mats["rubber"]], "Grips"))
	var s_mir := MeshKit.new_surf()
	for sx in [-1.0, 1.0]:
		MeshKit.add_tube(s_mir, [Vector3(sx * 0.24, 0.12, -0.02), Vector3(sx * 0.30, 0.24, 0.03)], 0.008, 0.008, 6)
		var mp: Array = [Vector2(0.002, -0.008), Vector2(0.048, -0.008), Vector2(0.052, 0.006),
			Vector2(0.040, 0.014), Vector2(0.002, 0.014)]
		MeshKit.add_lathe(s_mir, mp, 14, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(sx * 0.31, 0.26, 0.04)))
	steer.add_child(_mi([s_mir], [mats["black"]], "Mirrors"))
	var s_sig_f := MeshKit.new_surf()
	for sx in [-1.0, 1.0]:
		MeshKit.add_tube(s_sig_f, [Vector3(sx * 0.10, -0.06, -0.10), Vector3(sx * 0.19, -0.06, -0.13)], 0.009, 0.009, 6)
		var sp: Array = [Vector2(0.004, -0.028), Vector2(0.024, -0.012), Vector2(0.026, 0.018), Vector2(0.010, 0.030)]
		MeshKit.add_lathe_elliptical(s_sig_f, sp, 10,
				Transform3D(Basis(Vector3.BACK, -PI / 2.0), Vector3(sx * 0.215, -0.06, -0.135)), 1.0, 1.0)
	steer.add_child(_mi([s_sig_f], [mats["amber"]], "FrontSignals"))
	var s_screen := MeshKit.new_surf()
	var scr_cols := 4
	var scr_rows := 3
	var scr_grid: Array = []
	for r_i in scr_rows + 1:
		var row: Array = []
		var v := float(r_i) / float(scr_rows)
		for c_i in scr_cols + 1:
			var u := float(c_i) / float(scr_cols) * 2.0 - 1.0
			row.append(Vector3(u * 0.17, 0.14 + v * 0.26, -0.16 - v * 0.09 - (1.0 - absf(u)) * -0.03 - absf(u) * absf(u) * 0.05))
		scr_grid.append(row)
	for r_i in scr_rows:
		for c_i in scr_cols:
			MeshKit.add_quad(s_screen, scr_grid[r_i][c_i], scr_grid[r_i][c_i + 1],
					scr_grid[r_i + 1][c_i + 1], scr_grid[r_i + 1][c_i])
	steer.add_child(_mi([s_screen], [mats["screen"]], "Windscreen"))

	# --------------------------------------------------------------- tank/seat
	var s_tank := MeshKit.new_surf()
	var tank_profile: Array = [Vector2(0.012, -0.32), Vector2(0.115, -0.24), Vector2(0.165, -0.12),
		Vector2(0.185, 0.02), Vector2(0.175, 0.16), Vector2(0.135, 0.26), Vector2(0.05, 0.32)]
	MeshKit.add_lathe_elliptical(s_tank, tank_profile, 28,
			Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 0.90, -0.02)), 1.02, 0.72)
	lean.add_child(_mi([s_tank], [mats["paint"]], "Tank"))
	var s_cap := MeshKit.new_surf()
	MeshKit.add_lathe(s_cap, [Vector2(0.030, -0.012), Vector2(0.034, 0.0), Vector2(0.030, 0.014)], 14,
			Transform3D(Basis.IDENTITY, Vector3(0, 1.005, -0.10)))
	lean.add_child(_mi([s_cap], [mats["black"]], "TankCap"))
	# white tank graphics (thin extruded diagonal flashes, both sides)
	var s_tankg := MeshKit.new_surf()
	var tg_profile: Array = [Vector2(-0.30, 0.85), Vector2(0.10, 0.945), Vector2(0.20, 0.905), Vector2(-0.18, 0.805)]
	MeshKit.add_extrude_zy(s_tankg, tg_profile, 0.150, 0.183)
	MeshKit.add_extrude_zy(s_tankg, tg_profile, -0.183, -0.150)
	lean.add_child(_mi([s_tankg], [mats["paint_white"]], "TankGraphics"))
	var s_seat := MeshKit.new_surf()
	var seat_profile: Array = [Vector2(-0.30, 0.78), Vector2(-0.30, 0.90), Vector2(-0.05, 0.885),
		Vector2(0.18, 0.915), Vector2(0.34, 0.965), Vector2(0.56, 0.955), Vector2(0.66, 0.90), Vector2(0.64, 0.78)]
	MeshKit.add_extrude_zy(s_seat, seat_profile, -0.105, 0.105)
	lean.add_child(_mi([s_seat], [mats["seat"]], "Seat"))

	# ------------------------------------------------------- fairings/radiator
	var s_fair := MeshKit.new_surf()
	var fair_profile: Array = [Vector2(-0.50, 0.62), Vector2(-0.46, 0.84), Vector2(-0.28, 0.93),
		Vector2(0.05, 0.90), Vector2(0.16, 0.78), Vector2(0.05, 0.58), Vector2(-0.25, 0.52)]
	MeshKit.add_extrude_zy(s_fair, fair_profile, 0.105, 0.165)
	MeshKit.add_extrude_zy(s_fair, fair_profile, -0.165, -0.105)
	lean.add_child(_mi([s_fair], [mats["paint"]], "SideFairings"))
	var s_fairg := MeshKit.new_surf()
	var fg_profile: Array = [Vector2(-0.44, 0.68), Vector2(-0.06, 0.77), Vector2(0.08, 0.72), Vector2(-0.30, 0.60)]
	MeshKit.add_extrude_zy(s_fairg, fg_profile, 0.165, 0.178)
	MeshKit.add_extrude_zy(s_fairg, fg_profile, -0.178, -0.165)
	lean.add_child(_mi([s_fairg], [mats["paint_white"]], "FairingGraphics"))
	var s_headfair := MeshKit.new_surf()
	var hf_profile: Array = [Vector2(-0.54, 0.86), Vector2(-0.46, 1.02), Vector2(-0.30, 1.06),
		Vector2(-0.26, 0.94), Vector2(-0.38, 0.82)]
	MeshKit.add_extrude_zy(s_headfair, hf_profile, -0.115, 0.115)
	lean.add_child(_mi([s_headfair], [mats["paint"]], "HeadFairing"))
	var rad_group := Node3D.new()
	rad_group.position = Vector3(0, 0.64, -0.40)
	rad_group.rotation.x = deg_to_rad(-16.0)
	lean.add_child(rad_group)
	var s_rad := MeshKit.new_surf()
	MeshKit.add_box(s_rad, Transform3D.IDENTITY, Vector3(0.30, 0.32, 0.055))
	for i in 5:
		MeshKit.add_box(s_rad, Transform3D(Basis.IDENTITY, Vector3(0, -0.11 + i * 0.055, -0.033)),
				Vector3(0.26, 0.018, 0.008))
	rad_group.add_child(_mi([s_rad], [mats["dark_metal"]], "Radiator"))

	# -------------------------------------------------------------- engine etc
	var s_eng := MeshKit.new_surf()
	MeshKit.add_box(s_eng, Transform3D(Basis.IDENTITY, Vector3(0, 0.375, 0.02)), Vector3(0.34, 0.29, 0.44))
	for i in 5:
		MeshKit.add_box(s_eng, Transform3D(Basis.IDENTITY, Vector3(0, 0.52 + i * 0.045, -0.16)),
				Vector3(0.27, 0.022, 0.26))
	MeshKit.add_box(s_eng, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(18.0)), Vector3(0, 0.60, -0.17)),
				Vector3(0.25, 0.24, 0.24))
	lean.add_child(_mi([s_eng], [mats["engine"]], "Engine"))
	var s_cov := MeshKit.new_surf()
	var cov_profile: Array = [Vector2(0.01, -0.030), Vector2(0.085, -0.028), Vector2(0.112, -0.006),
		Vector2(0.112, 0.010), Vector2(0.07, 0.030), Vector2(0.01, 0.032)]
	for sx in [-1.0, 1.0]:
		MeshKit.add_lathe(s_cov, cov_profile, 22,
				Transform3D(Basis(Vector3.BACK, -PI / 2.0 * sx), Vector3(sx * 0.172, 0.37, 0.06)))
	lean.add_child(_mi([s_cov], [mats["dark_metal"]], "EngineCovers"))
	var s_frame := MeshKit.new_surf()
	var frame_paths: Array = [
		[Vector3(0, 0.97, -0.37), Vector3(0, 0.80, -0.26), Vector3(0, 0.58, -0.12)],
		[Vector3(0, 0.96, -0.36), Vector3(0.12, 0.72, -0.18), Vector3(0.14, 0.42, 0.02)],
		[Vector3(0, 0.96, -0.36), Vector3(-0.12, 0.72, -0.18), Vector3(-0.14, 0.42, 0.02)],
		[Vector3(0, 0.93, -0.30), Vector3(0, 0.90, 0.20), Vector3(0, 0.88, 0.50)],
		[Vector3(0.13, 0.80, 0.45), Vector3(0.15, 0.55, 0.42), Vector3(0.14, 0.38, 0.30)],
		[Vector3(-0.13, 0.80, 0.45), Vector3(-0.15, 0.55, 0.42), Vector3(-0.14, 0.38, 0.30)],
	]
	for fp in frame_paths:
		MeshKit.add_tube(s_frame, fp, 0.027, 0.027, 8)
	lean.add_child(_mi([s_frame], [mats["black"]], "Frame"))
	var s_swing := MeshKit.new_surf()
	for sx in [-1.0, 1.0]:
		MeshKit.add_tube(s_swing, [Vector3(sx * 0.13, 0.37, 0.14), Vector3(sx * 0.10, 0.345, 0.66)], 0.034, 0.030, 8)
	lean.add_child(_mi([s_swing], [mats["dark_metal"]], "Swingarm"))
	var s_per := MeshKit.new_surf()
	for sx in [-1.0, 1.0]:
		MeshKit.add_box(s_per, Transform3D(Basis.IDENTITY, Vector3(sx * 0.25, 0.30, 0.08)), Vector3(0.13, 0.025, 0.065))
		MeshKit.add_box(s_per, Transform3D(Basis.IDENTITY, Vector3(sx * 0.25, 0.318, 0.08)), Vector3(0.13, 0.012, 0.05))
	MeshKit.add_box(s_per, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(10.0)), Vector3(0, 0.17, -0.02)),
			Vector3(0.31, 0.045, 0.46))
	lean.add_child(_mi([s_per], [mats["black"]], "PegsAndSkid"))
	# chain run (left side)
	var s_chain := MeshKit.new_surf()
	MeshKit.add_tube(s_chain, [Vector3(-0.145, 0.43, 0.06), Vector3(-0.12, 0.405, 0.40), Vector3(-0.10, 0.385, 0.64)], 0.016, 0.016, 6)
	MeshKit.add_tube(s_chain, [Vector3(-0.145, 0.31, 0.06), Vector3(-0.12, 0.315, 0.40), Vector3(-0.10, 0.32, 0.64)], 0.016, 0.016, 6)
	lean.add_child(_mi([s_chain], [mats["dark_metal"]], "Chain"))

	# ---------------------------------------------------------------- exhaust
	var s_exh := MeshKit.new_surf()
	MeshKit.add_tube(s_exh, [Vector3(0.08, 0.50, -0.26), Vector3(0.16, 0.31, -0.16),
		Vector3(0.175, 0.285, 0.12), Vector3(0.165, 0.36, 0.38)], 0.034, 0.042, 10)
	var muff_profile: Array = [Vector2(0.030, -0.03), Vector2(0.058, 0.02), Vector2(0.068, 0.14),
		Vector2(0.066, 0.26), Vector2(0.052, 0.33), Vector2(0.030, 0.35)]
	MeshKit.add_lathe(s_exh, muff_profile, 18,
			Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0.165, 0.42, 0.40)))
	lean.add_child(_mi([s_exh], [mats["exhaust"]], "Exhaust"))
	var s_tip := MeshKit.new_surf()
	MeshKit.add_lathe(s_tip, [Vector2(0.012, -0.012), Vector2(0.030, 0.0), Vector2(0.012, 0.012)], 14,
			Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0.165, 0.42, 0.752)))
	lean.add_child(_mi([s_tip], [mats["black"]], "ExhaustTip"))

	# ---------------------------------------------------- tail, rack, panniers
	var s_tail := MeshKit.new_surf()
	var tail_profile: Array = [Vector2(0.42, 0.80), Vector2(0.50, 0.93), Vector2(0.66, 0.94),
		Vector2(0.74, 0.88), Vector2(0.70, 0.79)]
	MeshKit.add_extrude_zy(s_tail, tail_profile, -0.10, 0.10)
	lean.add_child(_mi([s_tail], [mats["paint"]], "Tail"))
	var s_rfend := MeshKit.new_surf()
	MeshKit.add_arc_panel(s_rfend, Vector3(0, 0.345, 0.66), 0.365, 0.088, 0.15, 1.45, 8)
	lean.add_child(_mi([s_rfend], [mats["paint"]], "RearFender"))
	var s_rack := MeshKit.new_surf()
	MeshKit.add_tube(s_rack, [Vector3(-0.15, 1.00, 0.54), Vector3(-0.15, 1.01, 0.80),
		Vector3(0.15, 1.01, 0.80), Vector3(0.15, 1.00, 0.54)], 0.016, 0.016, 8)
	for i in 3:
		var zz := 0.60 + i * 0.09
		MeshKit.add_tube(s_rack, [Vector3(-0.15, 1.005, zz), Vector3(0.15, 1.005, zz)], 0.012, 0.012, 6)
	for sx in [-1.0, 1.0]:
		MeshKit.add_tube(s_rack, [Vector3(sx * 0.15, 1.0, 0.56), Vector3(sx * 0.17, 0.82, 0.50)], 0.014, 0.014, 6)
	lean.add_child(_mi([s_rack], [mats["black"]], "LuggageRack"))
	var s_pan := MeshKit.new_surf()
	for sx in [-1.0, 1.0]:
		var pb := Basis.IDENTITY
		MeshKit.add_box(s_pan, Transform3D(pb, Vector3(sx * 0.255, 0.62, 0.56)), Vector3(0.11, 0.30, 0.40))
		MeshKit.add_box(s_pan, Transform3D(pb, Vector3(sx * 0.258, 0.79, 0.56)), Vector3(0.118, 0.045, 0.41))
		MeshKit.add_box(s_pan, Transform3D(pb, Vector3(sx * 0.263, 0.62, 0.56)), Vector3(0.02, 0.31, 0.055))
	lean.add_child(_mi([s_pan], [mats["black"]], "Panniers"))
	var s_tailbits := MeshKit.new_surf()
	MeshKit.add_box(s_tailbits, Transform3D(Basis.IDENTITY, Vector3(0, 0.875, 0.735)), Vector3(0.13, 0.055, 0.03))
	MeshKit.add_box(s_tailbits, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(14.0)), Vector3(0, 0.66, 0.76)),
			Vector3(0.17, 0.21, 0.016))
	for sx in [-1.0, 1.0]:
		MeshKit.add_tube(s_tailbits, [Vector3(sx * 0.11, 0.80, 0.55), Vector3(sx * 0.20, 0.80, 0.62)], 0.009, 0.009, 6)
		var sp2: Array = [Vector2(0.004, -0.026), Vector2(0.022, -0.010), Vector2(0.024, 0.016), Vector2(0.009, 0.028)]
		MeshKit.add_lathe_elliptical(s_tailbits, sp2, 10,
				Transform3D(Basis(Vector3.BACK, -PI / 2.0), Vector3(sx * 0.225, 0.80, 0.63)), 1.0, 1.0)
	lean.add_child(_mi([s_tailbits], [mats["tail"]], "TailLightPlate"))
	# (amber rear signal caps share the tail material mesh next render pass)
	var s_sig_r := MeshKit.new_surf()
	for sx in [-1.0, 1.0]:
		var sp3: Array = [Vector2(0.004, -0.026), Vector2(0.022, -0.010), Vector2(0.024, 0.016), Vector2(0.009, 0.028)]
		MeshKit.add_lathe_elliptical(s_sig_r, sp3, 10,
				Transform3D(Basis(Vector3.BACK, -PI / 2.0), Vector3(sx * 0.225, 0.80, 0.63)), 1.0, 1.0)
	lean.add_child(_mi([s_sig_r], [mats["amber"]], "RearSignals"))

	# --------------------------------------------------------------- side stand
	var stand_pivot := Node3D.new()
	stand_pivot.name = "StandPivot"
	stand_pivot.position = Vector3(-0.16, 0.34, 0.16)
	lean.add_child(stand_pivot)
	var s_stand := MeshKit.new_surf()
	MeshKit.add_tube(s_stand, [Vector3(0, 0, 0), Vector3(-0.09, -0.20, 0.01), Vector3(-0.13, -0.315, 0.02)], 0.017, 0.015, 8)
	MeshKit.add_box(s_stand, Transform3D(Basis.IDENTITY, Vector3(-0.14, -0.325, 0.03)), Vector3(0.07, 0.018, 0.09))
	stand_pivot.add_child(_mi([s_stand], [mats["dark_metal"]], "SideStand"))

	# ------------------------------------------------------------------- rider
	var rider := _build_rider(mats)
	lean.add_child(rider)

	return {"root": root, "lean": lean, "steer": steer, "front_wheel": front,
		"rear_wheel": rear, "rider": rider, "stand": stand_pivot}


static func _build_rider(mats: Dictionary) -> Node3D:
	var rider := Node3D.new()
	rider.name = "Rider"
	rider.visible = false
	# torso: elliptical sweep along the spine, shoulders hunched to the bars
	var s_torso := MeshKit.new_surf()
	var spine: Array = [Vector3(0, 0.92, 0.33), Vector3(0, 1.07, 0.15), Vector3(0, 1.20, -0.02), Vector3(0, 1.26, -0.10)]
	MeshKit.add_tube(s_torso, spine, 0.175, 0.155, 14, 1.0, Color.WHITE, Vector2(1.05, 0.72))
	rider.add_child(_mi([s_torso], [mats["jacket"]], "Torso"))
	# chest stripe + shoulder armour
	var s_chest := MeshKit.new_surf()
	MeshKit.add_tube(s_chest, [Vector3(0, 1.22, -0.155), Vector3(0, 1.10, -0.045), Vector3(0, 0.98, 0.10)],
			0.055, 0.045, 8, 1.0, Color.WHITE, Vector2(1.4, 0.4))
	for sx in [-1.0, 1.0]:
		MeshKit.add_lathe_elliptical(s_chest, [Vector2(0.02, -0.05), Vector2(0.075, -0.02),
			Vector2(0.085, 0.03), Vector2(0.05, 0.07)], 12,
			Transform3D(Basis.IDENTITY, Vector3(sx * 0.205, 1.25, -0.03)), 1.0, 1.0)
	rider.add_child(_mi([s_chest], [mats["jacket_red"]], "ChestAndShoulders"))
	# arms to the grips
	var s_arms := MeshKit.new_surf()
	for sx in [-1.0, 1.0]:
		var shoulder := Vector3(sx * 0.20, 1.24, -0.03)
		var elbow := Vector3(sx * 0.305, 1.06, -0.14)
		var hand := Vector3(sx * 0.315, 1.075, -0.395)
		MeshKit.add_tube(s_arms, [shoulder, elbow], 0.062, 0.052, 10)
		MeshKit.add_tube(s_arms, [elbow, hand], 0.050, 0.042, 10)
	rider.add_child(_mi([s_arms], [mats["jacket"]], "Arms"))
	var s_gloves := MeshKit.new_surf()
	for sx in [-1.0, 1.0]:
		MeshKit.add_lathe_elliptical(s_gloves, [Vector2(0.01, -0.055), Vector2(0.045, -0.02),
			Vector2(0.05, 0.02), Vector2(0.03, 0.055), Vector2(0.01, 0.06)], 12,
			Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(sx * 0.315, 1.075, -0.40)), 1.0, 1.25)
	rider.add_child(_mi([s_gloves], [mats["black"]], "Gloves"))
	# legs: thigh + shin sweeps, knee armour, extruded boots on the pegs
	var s_legs := MeshKit.new_surf()
	for sx in [-1.0, 1.0]:
		var hip := Vector3(sx * 0.13, 0.96, 0.27)
		var knee := Vector3(sx * 0.245, 0.79, -0.04)
		var ankle := Vector3(sx * 0.245, 0.36, 0.09)
		MeshKit.add_tube(s_legs, [hip, knee], 0.078, 0.062, 10)
		MeshKit.add_tube(s_legs, [knee, ankle], 0.056, 0.045, 10)
	rider.add_child(_mi([s_legs], [mats["pants"]], "Legs"))
	var s_knee := MeshKit.new_surf()
	for sx in [-1.0, 1.0]:
		MeshKit.add_lathe_elliptical(s_knee, [Vector2(0.01, -0.055), Vector2(0.055, -0.02),
			Vector2(0.06, 0.025), Vector2(0.03, 0.06)], 12,
			Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(sx * 0.245, 0.79, -0.075)), 1.0, 1.1)
	rider.add_child(_mi([s_knee], [mats["paint"]], "KneeArmour"))
	var s_boot := MeshKit.new_surf()
	var boot_profile: Array = [Vector2(-0.17, 0.28), Vector2(-0.06, 0.27), Vector2(0.06, 0.29),
		Vector2(0.09, 0.37), Vector2(0.03, 0.42), Vector2(-0.09, 0.40), Vector2(-0.15, 0.34)]
	for sx in [-1.0, 1.0]:
		var x0: float = sx * 0.20
		var x1: float = sx * 0.29
		MeshKit.add_extrude_zy(s_boot, boot_profile, minf(x0, x1), maxf(x0, x1))
	rider.add_child(_mi([s_boot], [mats["black"]], "Boots"))
	# helmet: elliptical lathed shell, red band, peak, dark visor
	var helmet := Node3D.new()
	helmet.position = Vector3(0, 1.42, -0.12)
	helmet.rotation.x = deg_to_rad(14.0)
	rider.add_child(helmet)
	var s_helm := MeshKit.new_surf()
	var helm_profile: Array = [Vector2(0.012, -0.155), Vector2(0.10, -0.135), Vector2(0.15, -0.07),
		Vector2(0.165, 0.0), Vector2(0.155, 0.07), Vector2(0.12, 0.13), Vector2(0.06, 0.165), Vector2(0.012, 0.175)]
	MeshKit.add_lathe_elliptical(s_helm, helm_profile, 24, Transform3D.IDENTITY, 0.93, 1.16)
	helmet.add_child(_mi([s_helm], [mats["paint_white"]], "Helmet"))
	var s_band := MeshKit.new_surf()
	MeshKit.add_lathe_elliptical(s_band, [Vector2(0.166, -0.028), Vector2(0.172, 0.008), Vector2(0.164, 0.042)],
			24, Transform3D.IDENTITY, 0.945, 1.175)
	helmet.add_child(_mi([s_band], [mats["paint"]], "HelmetBand"))
	var s_peak := MeshKit.new_surf()
	MeshKit.add_box(s_peak, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-10.0)), Vector3(0, 0.075, -0.22)),
			Vector3(0.17, 0.016, 0.15))
	helmet.add_child(_mi([s_peak], [mats["paint"]], "HelmetPeak"))
	var s_visor := MeshKit.new_surf()
	var vcols := 8
	var vpts: Array = []
	for ci in vcols + 1:
		var phi := lerpf(-0.85, 0.85, float(ci) / float(vcols))
		var dir_pt := Vector3(sin(phi) * 0.158, 0, -cos(phi) * 0.198)
		vpts.append([dir_pt + Vector3(0, -0.030, 0), dir_pt + Vector3(0, 0.085, 0)])
	for ci in vcols:
		MeshKit.add_quad(s_visor, vpts[ci][0], vpts[ci + 1][0], vpts[ci + 1][1], vpts[ci][1])
	helmet.add_child(_mi([s_visor], [mats["visor"]], "Visor"))
	return rider
