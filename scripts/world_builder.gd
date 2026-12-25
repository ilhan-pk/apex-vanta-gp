class_name WorldBuilder
extends RefCounted
## Builds terrain, road ribbon, start line, checkpoint gates, utility poles
## with sagging wires, direction signs, farms, fences, hay bales and the
## distant mountain ring.  Everything is custom meshwork (MeshKit); the
## wheat-plain half matches Ref 1, the forested half matches Ref 2.

var track: TrackData
var rng := RandomNumberGenerator.new()
var obstacles: Array = []
var mats: Dictionary = {}


func _std(col: Color, rough: float = 0.9, tex: Texture2D = null) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if tex != null:
		m.albedo_texture = tex
		m.texture_repeat = 1
	return m


func build(p_track: TrackData) -> Dictionary:
	track = p_track
	rng.seed = 31337
	obstacles = []
	mats = {
		"pole": _std(Color(0.30, 0.22, 0.15), 0.95, load("res://textures/bark.png")),
		"wire": _std(Color(0.06, 0.06, 0.07), 0.6),
		"green_sign": _std(Color(0.05, 0.32, 0.16), 0.55),
		"post": _std(Color(0.45, 0.46, 0.48), 0.5),
		"hay": _std(Color(0.78, 0.62, 0.30), 1.0, load("res://textures/ground_detail.png")),
		"wood": _std(Color(0.48, 0.36, 0.24), 0.95, load("res://textures/bark.png")),
		"barn_red": _std(Color(0.52, 0.16, 0.12), 0.85, load("res://textures/ground_detail.png")),
		"roof": _std(Color(0.23, 0.23, 0.26), 0.7),
		"house_white": _std(Color(0.88, 0.86, 0.80), 0.9),
		"silo": _std(Color(0.72, 0.73, 0.74), 0.45),
		"banner": _std(Color(0.06, 0.30, 0.15), 0.6),
		"gate_post": _std(Color(0.85, 0.32, 0.08), 0.5),
		"window": _std(Color(1.0, 0.82, 0.45), 0.3),
	}
	mats["window"].emission_enabled = true
	mats["window"].emission = Color(1.0, 0.78, 0.4)
	mats["window"].emission_energy_multiplier = 0.8

	var root := Node3D.new()
	root.name = "World"
	root.add_child(_build_terrain())
	root.add_child(_build_road())
	root.add_child(_build_start_line())
	for u in [0.25, 0.5, 0.75]:
		root.add_child(_build_gate(u))
	root.add_child(_build_poles())
	root.add_child(_build_signs())
	root.add_child(_build_farms())
	root.add_child(_build_fences())
	root.add_child(_build_hay())
	root.add_child(_build_mountains())
	return {"root": root, "obstacles": obstacles}


# ------------------------------------------------------------------- terrain
func _build_terrain() -> MeshInstance3D:
	var extent := 780.0
	var n := 150
	var step := extent * 2.0 / float(n)
	var heights: Array = []
	var nears: Array = []
	for iz in n + 1:
		var hrow: Array = []
		var nrow: Array = []
		for ix in n + 1:
			var x := -extent + float(ix) * step
			var z := -extent + float(iz) * step
			var near := track.nearest_global(Vector3(x, 0, z))
			hrow.append(track.height_with_track(x, z, near))
			nrow.append(near)
		heights.append(hrow)
		nears.append(nrow)
	var patch := FastNoiseLite.new()
	patch.seed = 9
	patch.frequency = 0.012
	patch.fractal_octaves = 3
	# Green-only landscape: every biome is a shade of green (the golden
	# wheat tufts still read as ripe crops against the green fields).
	var wheat_col := Color(0.30, 0.37, 0.14)
	var plains_green := Color(0.25, 0.34, 0.13)
	var forest_col := Color(0.15, 0.28, 0.10)
	var deep_col := Color(0.08, 0.19, 0.07)
	var dirt_col := Color(0.28, 0.30, 0.17)
	var rock_col := Color(0.32, 0.31, 0.29)
	var snow_col := Color(0.75, 0.80, 0.88)
	var s := MeshKit.new_surf()
	var ids: Array = []
	for iz in n + 1:
		var row_ids: Array = []
		for ix in n + 1:
			var x := -extent + float(ix) * step
			var z := -extent + float(iz) * step
			var h: float = heights[iz][ix]
			var hx0: float = heights[iz][maxi(ix - 1, 0)]
			var hx1: float = heights[iz][mini(ix + 1, n)]
			var hz0: float = heights[maxi(iz - 1, 0)][ix]
			var hz1: float = heights[mini(iz + 1, n)][ix]
			var grad := Vector3((hx1 - hx0) / (2.0 * step), 0, (hz1 - hz0) / (2.0 * step))
			var nrm := (Vector3.UP - grad).normalized()
			var near: Dictionary = nears[iz][ix]
			var wheat: float = near["zone_f"]
			var col := forest_col.lerp(wheat_col, wheat)
			var p := patch.get_noise_2d(x, z) * 0.5 + 0.5
			if wheat > 0.5:
				col = col.lerp(plains_green, smoothstep(0.55, 0.85, p) * 0.55 * wheat)
			else:
				col = col.lerp(deep_col, smoothstep(0.55, 0.9, p) * 0.6 * (1.0 - wheat))
			var slope := grad.length()
			col = col.lerp(rock_col, smoothstep(0.55, 1.1, slope) * 0.8)
			col = col.lerp(snow_col, smoothstep(34.0, 54.0, h) * 0.75)
			var d: float = near["dist"]
			col = col.lerp(dirt_col, (1.0 - smoothstep(6.5, 12.0, d)) * 0.7)
			row_ids.append(s.vtx(Vector3(x, h, z), nrm, Vector2(x, z) / 15.0, col))
		ids.append(row_ids)
	for iz in n:
		for ix in n:
			s.quad(ids[iz][ix], ids[iz][ix + 1], ids[iz + 1][ix + 1], ids[iz + 1][ix])
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_texture = load("res://textures/ground_detail.png")
	ground_mat.texture_repeat = 1
	ground_mat.vertex_color_use_as_albedo = true
	ground_mat.roughness = 0.97
	var mi := MeshKit.instance(MeshKit.build_mesh([s], [ground_mat]), null, "Terrain")
	return mi


# ---------------------------------------------------------------------- road
func _build_road() -> MeshInstance3D:
	var count := track.idx_count()
	var offsets: Array = [-6.5, -4.3, 4.3, 6.5]
	var yofs: Array = [0.015, 0.12, 0.12, 0.015]
	var s := MeshKit.new_surf()
	var rings: Array = []
	for i in count + 1:
		var idx := (i % count)
		var pt: Vector3 = track.points[idx]
		var right: Vector3 = track.rights[idx]
		var tang: Vector3 = track.tangents[idx]
		var pt_next: Vector3 = track.points[(idx + 1) % count]
		var tan3 := (pt_next - pt)
		tan3 = tan3.normalized() if tan3.length() > 0.001 else tang
		var nrm := right.cross(tan3).normalized()
		if nrm.y < 0.0:
			nrm = -nrm
		var arc: float = track.arc_len[idx] if i < count else track.total_length
		var v := arc / 24.0
		var ring: Array = []
		for c_i in offsets.size():
			var off: float = offsets[c_i]
			var pos := pt + right * off + Vector3(0, yofs[c_i], 0)
			var u := (off + 6.5) / 13.0
			ring.append(s.vtx(pos, nrm, Vector2(u, v), Color.WHITE))
		rings.append(ring)
	for i in count:
		for c_i in offsets.size() - 1:
			s.quad(rings[i][c_i], rings[i][c_i + 1], rings[i + 1][c_i + 1], rings[i + 1][c_i])
	var road_mat := StandardMaterial3D.new()
	road_mat.albedo_texture = load("res://textures/road_tile.png")
	road_mat.normal_enabled = true
	road_mat.normal_texture = load("res://textures/road_normal.png")
	road_mat.texture_repeat = 1
	road_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	road_mat.roughness = 0.94
	return MeshKit.instance(MeshKit.build_mesh([s], [road_mat]), null, "Road")


func _checker_texture() -> ImageTexture:
	var img := Image.create(256, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 256:
			var sq := (x / 16 + y / 16) % 2 == 0
			img.set_pixel(x, y, Color(0.92, 0.92, 0.90) if sq else Color(0.05, 0.05, 0.06))
	return ImageTexture.create_from_image(img)


func _build_start_line() -> MeshInstance3D:
	var idx := 0
	var pt: Vector3 = track.points[idx]
	var right: Vector3 = track.rights[idx]
	var tang: Vector3 = track.tangents[idx]
	var y := pt.y + 0.145
	var s := MeshKit.new_surf()
	MeshKit.add_quad(s,
		pt - right * 4.3 - tang * 0.6 + Vector3(0, y - pt.y, 0),
		pt + right * 4.3 - tang * 0.6 + Vector3(0, y - pt.y, 0),
		pt + right * 4.3 + tang * 0.6 + Vector3(0, y - pt.y, 0),
		pt - right * 4.3 + tang * 0.6 + Vector3(0, y - pt.y, 0))
	var m := _std(Color.WHITE, 0.8, _checker_texture())
	return MeshKit.instance(MeshKit.build_mesh([s], [m]), null, "StartLine")


# --------------------------------------------------------------- gates/signs
func _build_gate(u: float) -> Node3D:
	var smp := track.sample_at(u)
	var pt: Vector3 = smp["point"]
	var right: Vector3 = smp["right"]
	var tang: Vector3 = smp["tangent"]
	var g := Node3D.new()
	g.name = "Gate"
	g.transform = Transform3D(Basis.looking_at(-tang, Vector3.UP), pt)
	var s := MeshKit.new_surf()
	for sx in [-5.9, 5.9]:
		MeshKit.add_tube(s, [Vector3(sx, -0.3, 0), Vector3(sx * 0.995, 1.8, 0), Vector3(sx * 0.99, 3.6, 0)],
				0.10, 0.07, 10)
	MeshKit.add_tube(s, [Vector3(-5.9, 3.62, 0), Vector3(0, 3.42, 0), Vector3(5.9, 3.62, 0)], 0.06, 0.06, 8)
	g.add_child(MeshKit.instance(MeshKit.build_mesh([s], [mats["gate_post"]]), null, "GatePosts"))
	var s_top := MeshKit.new_surf()
	MeshKit.add_quad(s_top, Vector3(-5.9, 2.72, -0.03), Vector3(5.9, 2.72, -0.03),
			Vector3(5.9, 3.42, -0.03), Vector3(-5.9, 3.42, -0.03))
	g.add_child(MeshKit.instance(MeshKit.build_mesh([s_top], [mats["banner"]]), null, "GateBanner"))
	var edge_s := MeshKit.new_surf()
	MeshKit.add_box(edge_s, Transform3D(Basis.IDENTITY, Vector3(0, 3.44, -0.03)), Vector3(11.9, 0.07, 0.05))
	MeshKit.add_box(edge_s, Transform3D(Basis.IDENTITY, Vector3(0, 2.70, -0.03)), Vector3(11.9, 0.07, 0.05))
	g.add_child(MeshKit.instance(MeshKit.build_mesh([edge_s], [mats["house_white"]]), null, "GateTrim"))
	var label := Label3D.new()
	label.text = "APEX VANTA GP"
	label.font_size = 110
	label.pixel_size = 0.0075
	label.modulate = Color(1, 0.92, 0.72)
	label.outline_size = 18
	label.outline_modulate = Color(0.04, 0.22, 0.09)
	label.position = Vector3(0, 3.06, -0.06)
	label.rotation.y = PI
	g.add_child(label)
	for sx in [-5.9, 5.9]:
		var wp: Vector3 = pt + right * sx
		obstacles.append({"pos": Vector3(wp.x, pt.y, wp.z), "r": 0.28})
	return g


func _sign_group(idx: int, side_off: float, tex_path: String) -> Node3D:
	var pt: Vector3 = track.points[idx]
	var right: Vector3 = track.rights[idx]
	var tang: Vector3 = track.tangents[idx]
	var pos := pt + right * side_off
	pos.y = track.ground_height(pos.x, pos.z)
	var g := Node3D.new()
	g.transform = Transform3D(Basis.looking_at(-tang, Vector3.UP), pos)
	var s_posts := MeshKit.new_surf()
	for sx in [-1.05, 1.05]:
		MeshKit.add_tube(s_posts, [Vector3(sx, -0.2, 0.02), Vector3(sx, 2.2, 0.02)], 0.05, 0.045, 8)
	MeshKit.add_box(s_posts, Transform3D(Basis.IDENTITY, Vector3(1.05, 2.32, 0.02)), Vector3(0.09, 0.09, 0.09))
	g.add_child(MeshKit.instance(MeshKit.build_mesh([s_posts], [mats["post"]]), null, "SignPosts"))
	var s_back := MeshKit.new_surf()
	MeshKit.add_box(s_back, Transform3D(Basis.IDENTITY, Vector3(0, 2.95, 0.0)), Vector3(3.1, 1.55, 0.08))
	g.add_child(MeshKit.instance(MeshKit.build_mesh([s_back], [mats["green_sign"]]), null, "SignBack"))
	var s_front := MeshKit.new_surf()
	# wound so the texture reads correctly from the driver's side (-Z local)
	MeshKit.add_quad(s_front, Vector3(1.55, 2.175, -0.05), Vector3(-1.55, 2.175, -0.05),
			Vector3(-1.55, 3.725, -0.05), Vector3(1.55, 3.725, -0.05))
	var fm := _std(Color.WHITE, 0.5, load(tex_path))
	g.add_child(MeshKit.instance(MeshKit.build_mesh([s_front], [fm]), null, "SignFace"))
	return g


func _build_signs() -> Node3D:
	var root := Node3D.new()
	root.name = "Signs"
	# sample idx: 48 per control segment
	root.add_child(_sign_group(36, 7.4, "res://textures/sign_start.png"))
	root.add_child(_sign_group(196, -7.4, "res://textures/sign_forest.png"))
	root.add_child(_sign_group(486, 7.4, "res://textures/sign_return.png"))
	return root


# -------------------------------------------------------------- poles + wires
func _pole_mesh() -> ArrayMesh:
	var s := MeshKit.new_surf()
	MeshKit.add_tube(s, [Vector3(0, -0.25, 0), Vector3(0.03, 3.6, 0), Vector3(0.02, 7.3, 0)], 0.115, 0.06, 9, 0.8)
	MeshKit.add_tube(s, [Vector3(-0.98, 6.62, 0), Vector3(0, 6.66, 0), Vector3(0.98, 6.62, 0)], 0.045, 0.045, 7)
	MeshKit.add_tube(s, [Vector3(-0.78, 5.92, 0), Vector3(0, 5.95, 0), Vector3(0.78, 5.92, 0)], 0.04, 0.04, 7)
	return MeshKit.build_mesh([s], [mats["pole"]])


func _build_poles() -> Node3D:
	var root := Node3D.new()
	root.name = "PowerLines"
	var xforms: Array = []
	var tops: Array = []  # [idx, pos3, right3]
	var count := track.idx_count()
	var idx := 150
	var step_idx := 13
	while idx < count - 40:
		if float(track.zone_f[idx]) < 0.55:
			var pt: Vector3 = track.points[idx]
			var right: Vector3 = track.rights[idx]
			var tang: Vector3 = track.tangents[idx]
			var pos := pt + right * -11.5
			pos.y = track.ground_height(pos.x, pos.z)
			var basis := Basis(right, Vector3.UP, -tang)
			xforms.append(Transform3D(basis, pos))
			tops.append({"idx": idx, "pos": pos, "right": right})
			obstacles.append({"pos": Vector3(pos.x, pos.y, pos.z), "r": 0.30})
		idx += step_idx
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _pole_mesh()
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Poles"
	mmi.multimesh = mm
	root.add_child(mmi)
	# sagging wires between consecutive poles
	var s := MeshKit.new_surf()
	for i in tops.size() - 1:
		var a: Dictionary = tops[i]
		var b: Dictionary = tops[i + 1]
		if int(b["idx"]) - int(a["idx"]) != step_idx:
			continue
		for off_wire in [-0.92, 0.0, 0.92]:
			var pa: Vector3 = a["pos"] + (a["right"] as Vector3) * off_wire + Vector3(0, 6.62 if absf(off_wire) > 0.01 else 7.28, 0)
			var pb: Vector3 = b["pos"] + (b["right"] as Vector3) * off_wire + Vector3(0, 6.62 if absf(off_wire) > 0.01 else 7.28, 0)
			var path: Array = []
			for k in 11:
				var t := float(k) / 10.0
				var pp := pa.lerp(pb, t)
				pp.y -= sin(PI * t) * 1.15
				path.append(pp)
			MeshKit.add_tube(s, path, 0.022, 0.022, 5)
	root.add_child(MeshKit.instance(MeshKit.build_mesh([s], [mats["wire"]]), null, "Wires"))
	return root


# ---------------------------------------------------------------------- farms
func _build_farm(pos: Vector3, face_dir: Vector3, seed_value: int) -> Node3D:
	var g := Node3D.new()
	g.transform = Transform3D(Basis.looking_at(face_dir, Vector3.UP), pos)
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	# barn: house-profile extrusion + sloped roof panels + big doors
	var s_barn := MeshKit.new_surf()
	var barn_profile: Array = [Vector2(-6, 0), Vector2(6, 0), Vector2(6, 3.0), Vector2(0, 5.2), Vector2(-6, 3.0)]
	MeshKit.add_extrude_zy(s_barn, barn_profile, -3.0, 3.0)
	g.add_child(MeshKit.instance(MeshKit.build_mesh([s_barn], [mats["barn_red"]]), null, "Barn"))
	var s_roof := MeshKit.new_surf()
	for sz in [-1.0, 1.0]:
		MeshKit.add_quad(s_roof, Vector3(-3.25, 5.32, 0), Vector3(3.25, 5.32, 0),
				Vector3(3.25, 2.95, sz * 6.35), Vector3(-3.25, 2.95, sz * 6.35))
	g.add_child(MeshKit.instance(MeshKit.build_mesh([s_roof], [mats["roof"]]), null, "BarnRoof"))
	var s_door := MeshKit.new_surf()
	MeshKit.add_quad(s_door, Vector3(-1.6, 0.05, -6.04), Vector3(1.6, 0.05, -6.04),
			Vector3(1.6, 3.0, -6.04), Vector3(-1.6, 3.0, -6.04))
	MeshKit.add_box(s_door, Transform3D(Basis(Vector3.BACK, deg_to_rad(42.0)), Vector3(0, 1.5, -6.08)), Vector3(0.22, 4.1, 0.05))
	MeshKit.add_box(s_door, Transform3D(Basis(Vector3.BACK, deg_to_rad(-42.0)), Vector3(0, 1.5, -6.08)), Vector3(0.22, 4.1, 0.05))
	g.add_child(MeshKit.instance(MeshKit.build_mesh([s_door], [mats["house_white"]]), null, "BarnDoor"))
	# occlusion-culling volume for the barn (depth pre-pass culling)
	var barn_occ := OccluderInstance3D.new()
	var barn_box := BoxOccluder3D.new()
	barn_box.size = Vector3(6.6, 5.4, 12.6)
	barn_occ.occluder = barn_box
	barn_occ.position = Vector3(0, 2.6, 0)
	g.add_child(barn_occ)
	# silo with banded profile and dome
	var s_silo := MeshKit.new_surf()
	var silo_profile: Array = []
	for i in 22:
		var y := float(i) / 21.0 * 6.2
		silo_profile.append(Vector2(1.15 + 0.035 * sin(y * 2.4), y))
	silo_profile.append(Vector2(1.02, 6.75))
	silo_profile.append(Vector2(0.62, 7.25))
	silo_profile.append(Vector2(0.01, 7.5))
	MeshKit.add_lathe(s_silo, silo_profile, 20, Transform3D(Basis.IDENTITY, Vector3(5.2, 0, 1.5)))
	g.add_child(MeshKit.instance(MeshKit.build_mesh([s_silo], [mats["silo"]]), null, "Silo"))
	# farmhouse: white walls, dark roof, porch, lit windows, chimney
	var house := Node3D.new()
	house.position = Vector3(-11, 0, 3)
	house.rotation.y = 0.4
	g.add_child(house)
	var s_house := MeshKit.new_surf()
	var house_profile: Array = [Vector2(-4.5, 0), Vector2(4.5, 0), Vector2(4.5, 2.9), Vector2(0, 4.8), Vector2(-4.5, 2.9)]
	MeshKit.add_extrude_zy(s_house, house_profile, -2.6, 2.6)
	house.add_child(MeshKit.instance(MeshKit.build_mesh([s_house], [mats["house_white"]]), null, "House"))
	var s_hroof := MeshKit.new_surf()
	for sz2 in [-1.0, 1.0]:
		MeshKit.add_quad(s_hroof, Vector3(-2.85, 4.92, 0), Vector3(2.85, 4.92, 0),
				Vector3(2.85, 2.82, sz2 * 4.85), Vector3(-2.85, 2.82, sz2 * 4.85))
	MeshKit.add_box(s_hroof, Transform3D(Basis.IDENTITY, Vector3(1.4, 4.9, 0.6)), Vector3(0.55, 1.5, 0.55))
	house.add_child(MeshKit.instance(MeshKit.build_mesh([s_hroof], [mats["roof"]]), null, "HouseRoof"))
	var s_porch := MeshKit.new_surf()
	for px in [-2.2, -0.75, 0.75, 2.2]:
		MeshKit.add_tube(s_porch, [Vector3(px, 0, -3.6), Vector3(px, 2.5, -3.6)], 0.05, 0.05, 7)
	MeshKit.add_box(s_porch, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(14.0)), Vector3(0, 2.65, -3.35)),
			Vector3(5.2, 0.09, 1.9))
	house.add_child(MeshKit.instance(MeshKit.build_mesh([s_porch], [mats["wood"]]), null, "Porch"))
	var s_win := MeshKit.new_surf()
	for wx in [-1.7, 1.7]:
		MeshKit.add_quad(s_win, Vector3(wx - 0.45, 1.35, -2.64), Vector3(wx + 0.45, 1.35, -2.64),
				Vector3(wx + 0.45, 2.25, -2.64), Vector3(wx - 0.45, 2.25, -2.64))
	house.add_child(MeshKit.instance(MeshKit.build_mesh([s_win], [mats["window"]]), null, "Windows"))
	var house_occ := OccluderInstance3D.new()
	var house_box := BoxOccluder3D.new()
	house_box.size = Vector3(5.8, 5.0, 9.6)
	house_occ.occluder = house_box
	house_occ.position = Vector3(0, 2.4, 0)
	house.add_child(house_occ)
	return g


func _build_farms() -> Node3D:
	var root := Node3D.new()
	root.name = "Farms"
	var placements: Array = [
		[60, 150.0, 11], [150, -165.0, 23], [520, -175.0, 37],
	]
	for pl in placements:
		var idx: int = pl[0]
		var pt: Vector3 = track.points[idx]
		var right: Vector3 = track.rights[idx]
		var tang: Vector3 = track.tangents[idx]
		var pos := pt + right * float(pl[1]) + tang * 25.0
		pos.y = track.ground_height(pos.x, pos.z)
		var to_track := (pt - pos)
		to_track.y = 0.0
		root.add_child(_build_farm(pos, to_track.normalized(), int(pl[2])))
	return root


func _build_fences() -> Node3D:
	var root := Node3D.new()
	root.name = "Fences"
	var ranges: Array = [[8, 170, 46.0], [500, 610, -42.0], [90, 190, -52.0]]
	var post_pts: Array = []
	for rg in ranges:
		var line_pts: Array = []
		var idx: int = rg[0]
		while idx <= int(rg[1]):
			var pt: Vector3 = track.points[idx]
			var pos := pt + (track.rights[idx] as Vector3) * float(rg[2])
			pos.y = track.ground_height(pos.x, pos.z)
			line_pts.append(pos)
			post_pts.append(Transform3D(Basis(Vector3.UP, rngnext_yaw(idx)), pos))
			idx += 8
		var s := MeshKit.new_surf()
		for hgt in [0.55, 0.98]:
			for i in line_pts.size() - 1:
				var a: Vector3 = line_pts[i] + Vector3(0, hgt, 0)
				var b: Vector3 = line_pts[i + 1] + Vector3(0, hgt, 0)
				MeshKit.add_tube(s, [a, b], 0.032, 0.032, 6)
		root.add_child(MeshKit.instance(MeshKit.build_mesh([s], [mats["wood"]]), null, "FenceRails"))
	# posts: lathed, pointed-top fence posts instanced
	var s_post := MeshKit.new_surf()
	var post_profile: Array = [Vector2(0.055, 0), Vector2(0.06, 0.9), Vector2(0.045, 1.08), Vector2(0.01, 1.22)]
	MeshKit.add_lathe(s_post, post_profile, 8, Transform3D.IDENTITY)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = MeshKit.build_mesh([s_post], [mats["wood"]])
	mm.instance_count = post_pts.size()
	for i in post_pts.size():
		mm.set_instance_transform(i, post_pts[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "FencePosts"
	mmi.multimesh = mm
	root.add_child(mmi)
	return root


func rngnext_yaw(i: int) -> float:
	return float((i * 37) % 628) / 100.0


func _build_hay() -> Node3D:
	var root := Node3D.new()
	root.name = "HayBales"
	var s := MeshKit.new_surf()
	var prof: Array = [Vector2(0.02, -0.55), Vector2(0.52, -0.52), Vector2(0.71, -0.30),
		Vector2(0.76, 0.0), Vector2(0.71, 0.30), Vector2(0.52, 0.52), Vector2(0.02, 0.55)]
	MeshKit.add_lathe(s, prof, 18, Transform3D(Basis(Vector3.BACK, -PI / 2.0), Vector3.ZERO))
	# twine bands
	for bx in [-0.32, 0.0, 0.32]:
		MeshKit.add_torus_x(s, Transform3D(Basis.IDENTITY, Vector3(bx, 0, 0)), 0.765, 0.018, 0.018, 20, 6)
	var mesh := MeshKit.build_mesh([s], [mats["hay"]])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	var wheat_idx: Array = []
	for i in track.idx_count():
		if float(track.zone_f[i]) > 0.55:
			wheat_idx.append(i)
	var xfs: Array = []
	var tries := 0
	while xfs.size() < 38 and tries < 6000:
		tries += 1
		var idx: int = wheat_idx[rng.randi_range(0, wheat_idx.size() - 1)]
		var pt: Vector3 = track.points[idx]
		var off := (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(16.0, 210.0)
		var pos := pt + (track.rights[idx] as Vector3) * off + (track.tangents[idx] as Vector3) * rng.randf_range(-20, 20)
		if absf(pos.x) > 700 or absf(pos.z) > 700:
			continue
		pos.y = track.ground_height(pos.x, pos.z) + 0.72
		var sc := rng.randf_range(0.8, 1.3)
		xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0, TAU)) * Basis.from_scale(Vector3.ONE * sc), pos))
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "HayBales"
	mmi.multimesh = mm
	root.add_child(mmi)
	return root


# ------------------------------------------------------------------ mountains
func _build_mountains() -> MeshInstance3D:
	var s := MeshKit.new_surf()
	var segs := 140
	var bands: Array = [
		[950.0, -25.0, Color(0.22, 0.32, 0.32)],
		[1040.0, 55.0, Color(0.27, 0.37, 0.45)],
		[1120.0, 120.0, Color(0.38, 0.46, 0.55)],
		[1280.0, -15.0, Color(0.34, 0.42, 0.49)],
	]
	var peaks: Array = []
	var nz := FastNoiseLite.new()
	nz.seed = 2024
	nz.frequency = 0.9
	for i in segs + 1:
		var a := TAU * float(i % segs) / float(segs)
		var dir := Vector3(cos(a), 0, sin(a))
		var pk := 0.55 + 0.45 * (nz.get_noise_2d(cos(a) * 3.0 + 10.0, sin(a) * 3.0) * 0.5 + 0.5)
		peaks.append(pk)
	for b in bands.size() - 1:
		for i in segs:
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var r0: float = bands[b][0]
			var r1: float = bands[b + 1][0]
			var y0a: float = bands[b][1] * (peaks[i] if b > 0 else 1.0)
			var y0b: float = bands[b][1] * (peaks[i + 1] if b > 0 else 1.0)
			var y1a: float = bands[b + 1][1] * (peaks[i] if b + 1 < bands.size() - 0 else 1.0)
			if b + 1 == bands.size() - 1:
				y1a = bands[b + 1][1]
				var y1b: float = bands[b + 1][1]
				MeshKit.add_quad(s, d0 * r0 + Vector3(0, y0a, 0), d1 * r0 + Vector3(0, y0b, 0),
						d1 * r1 + Vector3(0, y1b, 0), d0 * r1 + Vector3(0, y1a, 0), Rect2(0, 0, 1, 1), bands[b][2])
			else:
				var y1b: float = bands[b + 1][1] * peaks[i + 1]
				MeshKit.add_quad(s, d0 * r0 + Vector3(0, y0a, 0), d1 * r0 + Vector3(0, y0b, 0),
						d1 * r1 + Vector3(0, y1b, 0), d0 * r1 + Vector3(0, y1a, 0), Rect2(0, 0, 1, 1), bands[b][2])
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := MeshKit.instance(MeshKit.build_mesh([s], [m]), null, "Mountains")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
