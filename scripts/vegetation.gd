class_name VegetationBuilder
extends RefCounted
## Wheat fields (Ref 1), meadow grass and forest trees (Ref 2) as instanced
## MultiMeshes: crossed alpha-tuft cards with a wind shader for fields, and
## branched procedural trees (TreeFactory) for the forest.  Also produces the
## obstacle list used for bike collisions.

var track: TrackData
var rng := RandomNumberGenerator.new()
var obstacles: Array = []


func _tuft_mesh(width: float, height: float, top_shrink: float, planes: int = 3) -> ArrayMesh:
	var s := MeshKit.new_surf()
	for k in planes:
		var a := PI * float(k) / float(planes)
		var dir := Vector3(cos(a), 0, sin(a))
		var bl := -dir * width * 0.5
		var br := dir * width * 0.5
		var tr := dir * width * 0.5 * top_shrink - dir * 0.06 + Vector3(0, height, 0)
		var tl := -dir * width * 0.5 * top_shrink - dir * 0.06 + Vector3(0, height, 0)
		MeshKit.add_quad(s, bl, br, tr, tl)
	return MeshKit.build_mesh([s], [null])


func _wind_mat(tex_path: String, tint: Color, strength: float) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = FileAccess.get_file_as_string("res://shaders/wind_tuft.gdshader")
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("albedo_tex", load(tex_path))
	m.set_shader_parameter("albedo", tint)
	m.set_shader_parameter("sway_strength", strength)
	m.set_shader_parameter("sway_speed", rng.randf_range(1.4, 2.0))
	return m


## Spatially chunked MultiMesh: instances are grouped into 120 m cells,
## one MultiMeshInstance3D per cell.  This is what makes frustum culling
## effective — a single world-spanning MultiMesh is never culled (its AABB
## always intersects the frustum, so every instance is vertex-processed
## every frame).  Per-cell nodes are culled by both the camera frustum and
## the shadow frustum, and get a generous distance-culling range beyond
## the fog.  Identical instances/geometry — no visual change.
func _multimesh(mesh: Mesh, transforms: Array, shadow: bool, nm: String) -> Node3D:
	var root := Node3D.new()
	root.name = nm
	if transforms.is_empty():
		root.visible = false
		return root
	var dist_end := 550.0
	if nm.begins_with("Wheat"):
		dist_end = 520.0
	elif nm.begins_with("Grass"):
		dist_end = 340.0
	elif nm.begins_with("Trees"):
		dist_end = 750.0
	elif nm.begins_with("Bushes"):
		dist_end = 600.0
	elif nm.begins_with("Rocks"):
		dist_end = 700.0
	var cells: Dictionary = {}
	for tr in transforms:
		var o: Vector3 = (tr as Transform3D).origin
		var key := Vector2i(floori(o.x / 120.0), floori(o.z / 120.0))
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(tr)
	for key in cells:
		var list: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d_%d" % [nm, key.x, key.y]
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = dist_end
		mmi.extra_cull_margin = 4.0
		root.add_child(mmi)
	return root


func _xform(pos: Vector3, yaw: float, sxz: float, sy: float = -1.0) -> Transform3D:
	var sc := Vector3(sxz, sxz if sy < 0.0 else sy, sxz)
	var b := Basis(Vector3.UP, yaw) * Basis.from_scale(sc)
	return Transform3D(b, pos)


func build(p_track: TrackData) -> Dictionary:
	track = p_track
	rng.seed = 20261225
	obstacles = []
	var root := Node3D.new()
	root.name = "Vegetation"
	var tree_mats := TreeFactory.make_materials()

	# sample index pools by zone
	var wheat_idx: Array = []
	var forest_idx: Array = []
	for i in track.idx_count():
		if float(track.zone_f[i]) > 0.55:
			wheat_idx.append(i)
		elif float(track.zone_f[i]) < 0.45:
			forest_idx.append(i)

	var wheat_mesh := _tuft_mesh(0.92, 0.95, 0.55, 4)
	var grass_mesh := _tuft_mesh(1.0, 0.52, 0.35, 3)
	var wheat_light: Array = []
	var wheat_dark: Array = []
	var grass_light: Array = []
	var grass_dark: Array = []

	# ---- wheat fields flanking the plains straights (Ref 1) ----
	var tries := 0
	while wheat_light.size() + wheat_dark.size() < 21000 and tries < 120000:
		tries += 1
		var idx: int = wheat_idx[rng.randi_range(0, wheat_idx.size() - 1)]
		var pt: Vector3 = track.points[idx]
		var side_sign := 1.0 if rng.randf() < 0.5 else -1.0
		var off_mag := rng.randf_range(7.5, 30.0) if rng.randf() < 0.80 else rng.randf_range(30.0, 130.0)
		var off := side_sign * off_mag
		var pos: Vector3 = pt + (track.rights[idx] as Vector3) * off + (track.tangents[idx] as Vector3) * rng.randf_range(-24, 24)
		if absf(pos.x) > 700 or absf(pos.z) > 700:
			continue
		var y := track.ground_height(pos.x, pos.z)
		var sc := rng.randf_range(0.65, 0.98)
		var tr := _xform(Vector3(pos.x, y - 0.03, pos.z), rng.randf_range(0, TAU), sc)
		(wheat_light if rng.randf() < 0.62 else wheat_dark).append(tr)

	# ---- meadow grass tufts, mostly on the forest half (Ref 2) ----
	tries = 0
	while grass_light.size() + grass_dark.size() < 8500 and tries < 50000:
		tries += 1
		var pool := forest_idx if rng.randf() < 0.78 else wheat_idx
		var idx2: int = pool[rng.randi_range(0, pool.size() - 1)]
		var pt2: Vector3 = track.points[idx2]
		var off2 := (1.0 if rng.randf() < 0.5 else -1.0) * (7.0 + pow(rng.randf(), 1.4) * 45.0)
		var pos2: Vector3 = pt2 + (track.rights[idx2] as Vector3) * off2 + (track.tangents[idx2] as Vector3) * rng.randf_range(-20, 20)
		if absf(pos2.x) > 700 or absf(pos2.z) > 700:
			continue
		var y2 := track.ground_height(pos2.x, pos2.z)
		var sc2 := rng.randf_range(0.7, 1.15)
		var tr2 := _xform(Vector3(pos2.x, y2 - 0.02, pos2.z), rng.randf_range(0, TAU), sc2)
		(grass_light if rng.randf() < 0.6 else grass_dark).append(tr2)

	# wheat/grass MultiMeshes (two tints each, wind shader, no shadow casting)
	var wl := wheat_mesh.duplicate() as Mesh
	wl.surface_set_material(0, _wind_mat("res://textures/wheat_tuft.png", Color(1.0, 0.94, 0.78), 0.085))
	var wd := wheat_mesh.duplicate() as Mesh
	wd.surface_set_material(0, _wind_mat("res://textures/wheat_tuft.png", Color(0.80, 0.70, 0.48), 0.075))
	var gl := grass_mesh.duplicate() as Mesh
	gl.surface_set_material(0, _wind_mat("res://textures/grass_tuft.png", Color(0.95, 1.05, 0.9), 0.05))
	var gd := grass_mesh.duplicate() as Mesh
	gd.surface_set_material(0, _wind_mat("res://textures/grass_tuft.png", Color(0.62, 0.82, 0.58), 0.045))
	root.add_child(_multimesh(wl, wheat_light, false, "WheatLight"))
	root.add_child(_multimesh(wd, wheat_dark, false, "WheatDark"))
	root.add_child(_multimesh(gl, grass_light, false, "GrassLight"))
	root.add_child(_multimesh(gd, grass_dark, false, "GrassDark"))

	# ---- trees ----
	var tree_xforms: Array = [[], [], []]
	var tree_positions: Array = []
	tries = 0
	var target_trees := 330
	while tree_positions.size() < target_trees and tries < 20000:
		tries += 1
		var forest := rng.randf() < 0.72
		var pool2 := forest_idx if forest else wheat_idx
		var idx3: int = pool2[rng.randi_range(0, pool2.size() - 1)]
		var pt3: Vector3 = track.points[idx3]
		var offmag := 12.0 + pow(rng.randf(), 2.2) * 175.0
		if not forest:
			offmag = 24.0 + pow(rng.randf(), 1.6) * 240.0
		var off3 := (1.0 if rng.randf() < 0.5 else -1.0) * offmag
		var pos3: Vector3 = pt3 + (track.rights[idx3] as Vector3) * off3 + (track.tangents[idx3] as Vector3) * rng.randf_range(-28, 28)
		if absf(pos3.x) > 720 or absf(pos3.z) > 720:
			continue
		var ok := true
		for q in tree_positions:
			if (q as Vector3).distance_squared_to(pos3) < 49.0:
				ok = false
				break
		if not ok:
			continue
		tree_positions.append(pos3)
		var variant := 0
		var rv := rng.randf()
		if forest:
			variant = 0 if rv < 0.52 else (1 if rv < 0.80 else 2)
		else:
			variant = 0 if rv < 0.6 else 2
		var y3 := track.ground_height(pos3.x, pos3.z)
		var sc3 := rng.randf_range(1.0, 1.7)
		var tr3 := _xform(Vector3(pos3.x, y3 - 0.12, pos3.z), rng.randf_range(0, TAU), sc3,
				sc3 * rng.randf_range(0.9, 1.2))
		(tree_xforms[variant] as Array).append(tr3)
		if offmag < 80.0:
			obstacles.append({"pos": Vector3(pos3.x, y3, pos3.z), "r": 0.62 * sc3})
	# dense roadside tree lines through the forest curves (Ref 2)
	var ridx := 150
	while ridx < track.idx_count() - 60:
		if float(track.zone_f[ridx]) < 0.45 and rng.randf() < 0.80:
			var rpt: Vector3 = track.points[ridx]
			var roff := (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(11.0, 24.0)
			var rpos: Vector3 = rpt + (track.rights[ridx] as Vector3) * roff + (track.tangents[ridx] as Vector3) * rng.randf_range(-10, 10)
			var rok := true
			for q2 in tree_positions:
				if (q2 as Vector3).distance_squared_to(rpos) < 36.0:
					rok = false
					break
			if rok and absf(rpos.x) < 720 and absf(rpos.z) < 720:
				tree_positions.append(rpos)
				var rv2 := rng.randf()
				var rvar := 0 if rv2 < 0.52 else (1 if rv2 < 0.8 else 2)
				var ry := track.ground_height(rpos.x, rpos.z)
				var rsc := rng.randf_range(1.05, 1.7)
				var rtr := _xform(Vector3(rpos.x, ry - 0.12, rpos.z), rng.randf_range(0, TAU), rsc,
						rsc * rng.randf_range(0.9, 1.2))
				(tree_xforms[rvar] as Array).append(rtr)
				obstacles.append({"pos": Vector3(rpos.x, ry, rpos.z), "r": 0.62 * rsc})
		ridx += rng.randi_range(3, 6)
	for variant in 3:
		var mesh := TreeFactory.build_tree(variant, 1000 + variant * 77, tree_mats)
		root.add_child(_multimesh(mesh, tree_xforms[variant], true, "Trees%d" % variant))

	# ---- bushes + rocks ----
	var bush_xf: Array = []
	tries = 0
	while bush_xf.size() < 190 and tries < 8000:
		tries += 1
		var idx4: int = forest_idx[rng.randi_range(0, forest_idx.size() - 1)] if rng.randf() < 0.8 else wheat_idx[rng.randi_range(0, wheat_idx.size() - 1)]
		var pt4: Vector3 = track.points[idx4]
		var off4 := (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(9.0, 95.0)
		var pos4: Vector3 = pt4 + (track.rights[idx4] as Vector3) * off4 + (track.tangents[idx4] as Vector3) * rng.randf_range(-24, 24)
		if absf(pos4.x) > 700 or absf(pos4.z) > 700:
			continue
		var y4 := track.ground_height(pos4.x, pos4.z)
		bush_xf.append(_xform(Vector3(pos4.x, y4 - 0.05, pos4.z), rng.randf_range(0, TAU),
				rng.randf_range(0.8, 1.9)))
	root.add_child(_multimesh(TreeFactory.build_bush(4242, tree_mats), bush_xf, true, "Bushes"))

	var rock_xf: Array = []
	tries = 0
	while rock_xf.size() < 120 and tries < 8000:
		tries += 1
		var idx5: int = forest_idx[rng.randi_range(0, forest_idx.size() - 1)]
		var pt5: Vector3 = track.points[idx5]
		var off5 := (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(11.0, 190.0)
		var pos5: Vector3 = pt5 + (track.rights[idx5] as Vector3) * off5 + (track.tangents[idx5] as Vector3) * rng.randf_range(-24, 24)
		if absf(pos5.x) > 700 or absf(pos5.z) > 700:
			continue
		var y5 := track.ground_height(pos5.x, pos5.z)
		var sc5 := rng.randf_range(0.5, 2.4)
		var tr5 := _xform(Vector3(pos5.x, y5 - 0.15 * sc5, pos5.z), rng.randf_range(0, TAU), sc5,
				sc5 * rng.randf_range(0.6, 1.0))
		rock_xf.append(tr5)
		if sc5 > 1.1 and absf(off5) < 60.0:
			obstacles.append({"pos": Vector3(pos5.x, y5, pos5.z), "r": 0.8 * sc5})
	root.add_child(_multimesh(TreeFactory.build_rock(99, tree_mats), rock_xf, true, "Rocks"))

	return {"root": root, "obstacles": obstacles}
