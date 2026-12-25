class_name TreeFactory
extends RefCounted
## Procedural-but-proper trees: recursively branched tapered limbs swept as
## tubes, carrying textured leaf-card clusters.  Three species variants
## (oak, pine, poplar) plus shrubs and rocks.  No primitive meshes are used;
## limbs are curve-swept geometry and canopies are alpha-tested leaf cards.

static func make_materials() -> Dictionary:
	var bark := StandardMaterial3D.new()
	bark.albedo_texture = load("res://textures/bark.png")
	bark.texture_repeat = 1
	bark.uv1_scale = Vector3(2, 1, 1)
	bark.roughness = 0.95
	bark.cull_mode = BaseMaterial3D.CULL_DISABLED

	var leaf := StandardMaterial3D.new()
	leaf.albedo_texture = load("res://textures/leaves_cluster.png")
	leaf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	leaf.alpha_scissor_threshold = 0.45
	leaf.alpha_antialiasing_edge = 0.25
	leaf.roughness = 0.9
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED

	var leaf_pine := leaf.duplicate() as StandardMaterial3D
	leaf_pine.albedo_color = Color(0.55, 0.78, 0.55)

	var rock := StandardMaterial3D.new()
	rock.albedo_texture = load("res://textures/ground_detail.png")
	rock.albedo_color = Color(0.52, 0.50, 0.47)
	rock.roughness = 1.0
	rock.cull_mode = BaseMaterial3D.CULL_DISABLED
	return {"bark": bark, "leaf": leaf, "leaf_pine": leaf_pine, "rock": rock}


static func _leaf_card(s: MeshKit.Surf, centre: Vector3, size: float, rng: RandomNumberGenerator) -> void:
	var yaw := rng.randf_range(0.0, TAU)
	var tilt := rng.randf_range(-0.55, 0.55)
	var u := Vector3(cos(yaw), 0, sin(yaw))
	var v := Vector3.UP.rotated(u, tilt)
	var c := centre + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.25, 0.25), rng.randf_range(-0.3, 0.3))
	var hw := size * 0.5
	var hh := size * 0.42
	MeshKit.add_quad(s, c - u * hw - v * hh, c + u * hw - v * hh, c + u * hw + v * hh, c - u * hw + v * hh)


static func _grow(s_bark: MeshKit.Surf, start: Vector3, dir: Vector3, length: float, radius: float,
		depth: int, max_depth: int, rng: RandomNumberGenerator, centres: Array) -> void:
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.05:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	var mid := start + dir * length * 0.52 + side * rng.randf_range(-0.08, 0.08) * length * 0.2
	var end := mid + dir * length * 0.52 + side * rng.randf_range(-0.1, 0.1) * length * 0.2
	var sides := 8 if depth < 2 else 6
	MeshKit.add_tube(s_bark, [start, mid, end], radius, radius * 0.68, sides, 0.7)
	if depth >= max_depth - 1:
		centres.append(end)
		centres.append(mid.lerp(end, 0.5))
		return
	if depth >= 2:
		centres.append(end)
	var kids := 3 if depth == 0 else 2
	for k in kids:
		var axis := side.rotated(dir, rng.randf_range(0.0, TAU))
		var nd := dir.rotated(axis, rng.randf_range(0.38, 0.78)).normalized()
		nd = nd.lerp(Vector3.UP, 0.22).normalized()
		_grow(s_bark, end, nd, length * rng.randf_range(0.62, 0.8), radius * 0.58,
				depth + 1, max_depth, rng, centres)


static func build_tree(variant: int, seed_value: int, mats: Dictionary) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var s_bark := MeshKit.new_surf()
	var s_leaf := MeshKit.new_surf()
	var centres: Array = []
	if variant == 1:
		# pine: straight tapered trunk, drooping tiered branches
		var base := Vector3(0, -0.1, 0)
		var top := Vector3(rng.randf_range(-0.2, 0.2), 8.2, rng.randf_range(-0.2, 0.2))
		MeshKit.add_tube(s_bark, [base, base.lerp(top, 0.5), top], 0.20, 0.05, 8, 0.7)
		for lvl in 9:
			var t := float(lvl) / 9.0
			var attach := base.lerp(top, 0.22 + 0.74 * t)
			var reach := lerpf(2.3, 0.7, t)
			var nob := 4
			for b in nob:
				var a := TAU * float(b) / float(nob) + rng.randf_range(-0.3, 0.3) + lvl * 0.4
				var out_dir := Vector3(cos(a), 0, sin(a))
				var end := attach + out_dir * reach + Vector3(0, -reach * 0.28, 0)
				MeshKit.add_tube(s_bark, [attach, attach.lerp(end, 0.55), end], 0.055, 0.02, 5, 0.7)
				centres.append(end + Vector3(0, 0.18, 0))
	else:
		var trunk_len := rng.randf_range(2.4, 3.1) if variant == 0 else rng.randf_range(3.2, 4.0)
		var up_bias := 0.14 if variant == 0 else 0.42
		var first_dir := Vector3(rng.randf_range(-0.08, 0.08), 1, rng.randf_range(-0.08, 0.08)).normalized()
		var start := Vector3(0, -0.15, 0)
		var mid := start + first_dir * trunk_len * 0.55
		var end := mid + first_dir.lerp(Vector3.UP, up_bias).normalized() * trunk_len * 0.5
		MeshKit.add_tube(s_bark, [start, mid, end], 0.24 if variant == 0 else 0.19,
				0.13 if variant == 0 else 0.10, 9, 0.7)
		var kids := 3 if variant == 0 else 4
		for k in kids:
			var axis := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.2, 0.4), rng.randf_range(-1, 1)).cross(first_dir)
			if axis.length() < 0.05:
				axis = Vector3.RIGHT
			var nd := first_dir.rotated(axis.normalized(), rng.randf_range(0.45, 0.85)).normalized()
			nd = nd.lerp(Vector3.UP, up_bias).normalized()
			_grow(s_bark, end, nd, trunk_len * 0.62, 0.12, 1, 4, rng, centres)
	# canopy cards
	var card_size := 2.3 if variant == 0 else (1.8 if variant == 1 else 1.6)
	for c in centres:
		var ctr: Vector3 = c
		var cards := 3 if variant == 2 else 4
		for i in cards:
			_leaf_card(s_leaf, ctr, card_size * rng.randf_range(0.8, 1.25), rng)
	var leaf_mat: Material = mats["leaf_pine"] if variant == 1 else mats["leaf"]
	return MeshKit.build_mesh([s_bark, s_leaf], [mats["bark"], leaf_mat])


static func build_bush(seed_value: int, mats: Dictionary) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var s_bark := MeshKit.new_surf()
	var s_leaf := MeshKit.new_surf()
	for i in 7:
		var a := TAU * float(i) / 7.0 + rng.randf_range(-0.3, 0.3)
		var end := Vector3(cos(a) * rng.randf_range(0.4, 0.9), rng.randf_range(0.5, 1.0), sin(a) * rng.randf_range(0.4, 0.9))
		MeshKit.add_tube(s_bark, [Vector3(0, 0.02, 0), end * 0.55, end], 0.05, 0.02, 5, 0.7)
	for i in 30:
		var a2 := rng.randf_range(0, TAU)
		var rr := rng.randf_range(0.25, 1.05)
		var c := Vector3(cos(a2) * rr, rng.randf_range(0.45, 1.25), sin(a2) * rr)
		_leaf_card(s_leaf, c, rng.randf_range(1.1, 1.9), rng)
	return MeshKit.build_mesh([s_bark, s_leaf], [mats["bark"], mats["leaf"]])


## Faceted displaced-ellipsoid rock (flat-shaded parametric sphere).
static func build_rock(seed_value: int, mats: Dictionary) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var s := MeshKit.new_surf()
	var lat := 6
	var lon := 10
	var pts: Array = []
	for i in lat + 1:
		var row: Array = []
		var phi := PI * float(i) / float(lat)
		for j in lon:
			var th := TAU * float(j) / float(lon)
			var jitter := 1.0 + rng.randf_range(-0.22, 0.22)
			var p := Vector3(sin(phi) * cos(th), cos(phi) * 0.72, sin(phi) * sin(th)) * jitter
			p.y = p.y * 0.62 + 0.42
			row.append(p)
		pts.append(row)
	for i in lat:
		for j in lon:
			var j2 := (j + 1) % lon
			MeshKit.add_quad(s, pts[i][j], pts[i][j2], pts[i + 1][j2], pts[i + 1][j],
					Rect2(float(j) / lon, float(i) / lat, 1.0 / lon, 1.0 / lat))
	return MeshKit.build_mesh([s], [mats["rock"]])
