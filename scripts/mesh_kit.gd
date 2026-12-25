class_name MeshKit
extends RefCounted
## Procedural mesh construction helpers.
##
## Every visible model in Apex Vanta GP (bike, trees, terrain, poles, ...) is
## built from these custom meshes: swept tubes along curves, lathed surfaces,
## revolved tank/helmet profiles, extruded side profiles and parametric
## terrain.  No PrimitiveMesh cubes/cylinders/spheres are used for the world.

class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()

	func vtx(p: Vector3, normal: Vector3, uv2: Vector2 = Vector2.ZERO, col: Color = Color.WHITE) -> int:
		v.append(p)
		n.append(normal)
		uv.append(uv2)
		c.append(col)
		return v.size() - 1

	func tri(a: int, b: int, cc: int) -> void:
		idx.append(a)
		idx.append(b)
		idx.append(cc)

	func quad(a: int, b: int, cc: int, d: int) -> void:
		tri(a, b, cc)
		tri(a, cc, d)


static func new_surf() -> Surf:
	return Surf.new()


static func build_mesh(surfs: Array, mats: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for i in surfs.size():
		var s: Surf = surfs[i]
		if s.v.is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = s.v
		arrays[Mesh.ARRAY_NORMAL] = s.n
		arrays[Mesh.ARRAY_TEX_UV] = s.uv
		if s.c.size() == s.v.size():
			arrays[Mesh.ARRAY_COLOR] = s.c
		arrays[Mesh.ARRAY_INDEX] = s.idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if i < mats.size() and mats[i] != null:
			mesh.surface_set_material(mesh.get_surface_count() - 1, mats[i])
	return mesh


static func instance(mesh: Mesh, mat: Material, nm: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if mat != null:
		mi.material_override = mat
	if nm != "":
		mi.name = nm
	return mi


# ------------------------------------------------------------------ flat bits
static func add_tri(s: Surf, a: Vector3, b: Vector3, c: Vector3,
		uvs: Array = [Vector2.ZERO, Vector2.ONE, Vector2(1, 0)], col: Color = Color.WHITE) -> void:
	var nrm := (b - a).cross(c - a)
	nrm = nrm.normalized() if nrm.length() > 0.00001 else Vector3.UP
	var ia := s.vtx(a, nrm, uvs[0], col)
	var ib := s.vtx(b, nrm, uvs[1], col)
	var ic := s.vtx(c, nrm, uvs[2], col)
	s.tri(ia, ib, ic)


static func add_quad(s: Surf, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		uv_rect: Rect2 = Rect2(0, 0, 1, 1), col: Color = Color.WHITE) -> void:
	var nrm := (b - a).cross(d - a)
	nrm = nrm.normalized() if nrm.length() > 0.00001 else Vector3.UP
	var ia := s.vtx(a, nrm, Vector2(uv_rect.position.x, uv_rect.position.y), col)
	var ib := s.vtx(b, nrm, Vector2(uv_rect.position.x + uv_rect.size.x, uv_rect.position.y), col)
	var ic := s.vtx(c, nrm, uv_rect.position + uv_rect.size, col)
	var id := s.vtx(d, nrm, Vector2(uv_rect.position.x, uv_rect.position.y + uv_rect.size.y), col)
	s.quad(ia, ib, ic, id)


# ----------------------------------------------------------------------- tube
## Sweep a circular (optionally elliptical) section along a path.
static func add_tube(s: Surf, path: Array, r0: float, r1: float, sides: int,
		uv_scale: float = 1.0, col: Color = Color.WHITE, ellipse: Vector2 = Vector2.ONE) -> void:
	if path.size() < 2:
		return
	var rings: Array = []
	var dist := 0.0
	var frames_n1 := Vector3.RIGHT
	for i in path.size():
		var p: Vector3 = path[i]
		var p_prev: Vector3 = path[maxi(i - 1, 0)]
		var p_next: Vector3 = path[mini(i + 1, path.size() - 1)]
		var tang := (p_next - p_prev)
		tang = tang.normalized() if tang.length() > 0.0001 else Vector3.UP
		if i == 0:
			var ref := Vector3.UP if absf(tang.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
			frames_n1 = (ref - tang * ref.dot(tang)).normalized()
		else:
			frames_n1 = frames_n1 - tang * frames_n1.dot(tang)
			if frames_n1.length() < 0.001:
				var ref2 := Vector3.UP if absf(tang.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
				frames_n1 = ref2 - tang * ref2.dot(tang)
			frames_n1 = frames_n1.normalized()
		var n2 := tang.cross(frames_n1).normalized()
		if i > 0:
			dist += (p - (path[i - 1] as Vector3)).length()
		var t := float(i) / float(maxi(path.size() - 1, 1))
		var radius := lerpf(r0, r1, t)
		var ring: Array = []
		for j in sides:
			var a := TAU * float(j) / float(sides)
			var dir: Vector3 = frames_n1 * cos(a) + n2 * sin(a)
			var off: Vector3 = frames_n1 * (cos(a) * radius * ellipse.x) + n2 * (sin(a) * radius * ellipse.y)
			var nrm: Vector3 = (frames_n1 * (cos(a) / maxf(ellipse.x, 0.01)) + n2 * (sin(a) / maxf(ellipse.y, 0.01))).normalized()
			ring.append(s.vtx(p + off, nrm, Vector2(float(j) / float(sides) * uv_scale, dist * uv_scale), col))
		rings.append(ring)
	for i in rings.size() - 1:
		for j in sides:
			var j2 := (j + 1) % sides
			s.quad(rings[i][j], rings[i][j2], rings[i + 1][j2], rings[i + 1][j])


# ---------------------------------------------------------------------- lathe
## Lathe a profile (radius, y) around the local Y axis, then apply transform.
static func add_lathe(s: Surf, profile: Array, segments: int, xf: Transform3D,
		v_scale: float = 1.0, col: Color = Color.WHITE) -> void:
	if profile.size() < 2:
		return
	var rings: Array = []
	var dist := 0.0
	for i in profile.size():
		var pr: Vector2 = profile[i]
		var pp: Vector2 = profile[maxi(i - 1, 0)]
		var pn: Vector2 = profile[mini(i + 1, profile.size() - 1)]
		var tang2 := (pn - pp)
		tang2 = tang2.normalized() if tang2.length() > 0.0001 else Vector2.UP
		var nrm2 := Vector2(tang2.y, -tang2.x)
		if i > 0:
			dist += (pr - (profile[i - 1] as Vector2)).length()
		var ring: Array = []
		for j in segments:
			var a := TAU * float(j) / float(segments)
			var lp := Vector3(cos(a) * pr.x, pr.y, sin(a) * pr.x)
			var ln := Vector3(nrm2.x * cos(a), nrm2.y, nrm2.x * sin(a))
			ring.append(s.vtx(xf * lp, (xf.basis * ln).normalized(),
					Vector2(float(j) / float(segments), dist * v_scale), col))
		rings.append(ring)
	for i in rings.size() - 1:
		for j in segments:
			var j2 := (j + 1) % segments
			s.quad(rings[i][j], rings[i][j2], rings[i + 1][j2], rings[i + 1][j])


## Elliptical lathe: profile Vector2s are (radius, y); squash in local X/Z.
static func add_lathe_elliptical(s: Surf, profile: Array, segments: int, xf: Transform3D,
		squash_x: float, squash_z: float, col: Color = Color.WHITE) -> void:
	var scaled: Array = []
	for i in profile.size():
		var pr: Vector2 = profile[i]
		scaled.append(pr)
	# implemented via add_lathe on a pre-scaled transform basis
	var xf2 := xf
	xf2.basis = xf.basis * Basis(Vector3.RIGHT * squash_x, Vector3.UP, Vector3.BACK * squash_z)
	add_lathe(s, scaled, segments, xf2, 1.0, col)


# --------------------------------------------------------------------- torus X
## Torus whose axis is X (a wheel tyre).  w_half = half width along X,
## h_half = half height (radial).  Normal points away from tube centre.
static func add_torus_x(s: Surf, xf: Transform3D, radius: float, w_half: float, h_half: float,
		main_seg: int, tube_seg: int, col: Color = Color.WHITE) -> void:
	var rings: Array = []
	for i in main_seg:
		var a := TAU * float(i) / float(main_seg)
		var radial := Vector3(0, cos(a), sin(a))
		var centre := radial * radius
		var ring: Array = []
		for j in tube_seg:
			var b := TAU * float(j) / float(tube_seg)
			var lp: Vector3 = centre + Vector3(sin(b) * w_half, 0, 0) + radial * (cos(b) * h_half)
			var ln: Vector3 = (Vector3.RIGHT * sin(b) + radial * cos(b) / maxf(h_half, 0.001) * h_half).normalized()
			ring.append(s.vtx(xf * lp, (xf.basis * ln).normalized(),
					Vector2(float(i) / float(main_seg) * 8.0, float(j) / float(tube_seg)), col))
		rings.append(ring)
	for i in main_seg:
		var i2 := (i + 1) % main_seg
		for j in tube_seg:
			var j2 := (j + 1) % tube_seg
			s.quad(rings[i][j], rings[i][j2], rings[i2][j2], rings[i2][j])


# ------------------------------------------------------------------------ box
## Sharp-cornered box (used only for small engineered parts: engine cases,
## tread knobs, panniers).  World geometry is never built from these.
static func add_box(s: Surf, xf: Transform3D, size: Vector3, col: Color = Color.WHITE,
		uv_scale: float = 1.0) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var faces: Array = [
		[Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(hx, -hy, hz)],
		[Vector3(-hx, -hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, hy, -hz), Vector3(-hx, -hy, -hz)],
		[Vector3(-hx, hy, -hz), Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, hy, -hz)],
		[Vector3(-hx, -hy, hz), Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz)],
		[Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz)],
		[Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz)],
	]
	for f in faces:
		var pts: Array = []
		for p in f:
			pts.append(xf * (p as Vector3))
		add_quad(s, pts[0], pts[1], pts[2], pts[3], Rect2(0, 0, uv_scale, uv_scale), col)


# -------------------------------------------------------- extruded ZY profile
## Extrude a (z, y) side profile across X from x0..x1 (convex-ish profiles).
static func add_extrude_zy(s: Surf, profile: Array, x0: float, x1: float,
		col: Color = Color.WHITE, uv_scale: float = 1.0) -> void:
	if profile.size() < 3:
		return
	var cap_a: Array = []
	var cap_b: Array = []
	for p in profile:
		var pv: Vector2 = p
		cap_a.append(s.vtx(Vector3(x0, pv.y, pv.x), Vector3(-1, 0, 0), Vector2(pv.x, pv.y) * uv_scale, col))
		cap_b.append(s.vtx(Vector3(x1, pv.y, pv.x), Vector3(1, 0, 0), Vector2(pv.x, pv.y) * uv_scale, col))
	for i in range(1, profile.size() - 1):
		s.tri(cap_b[0], cap_b[i], cap_b[i + 1])
		s.tri(cap_a[0], cap_a[i + 1], cap_a[i])
	for i in profile.size():
		var j := (i + 1) % profile.size()
		var pa: Vector2 = profile[i]
		var pb: Vector2 = profile[j]
		add_quad(s, Vector3(x0, pa.y, pa.x), Vector3(x1, pa.y, pa.x),
				Vector3(x1, pb.y, pb.x), Vector3(x0, pb.y, pb.x),
				Rect2(0, 0, uv_scale, uv_scale), col)


# ------------------------------------------------------------------ arc panel
## Curved fender panel over a wheel: axis X, centre, radius, angles (radians).
static func add_arc_panel(s: Surf, centre: Vector3, radius: float, half_width: float,
		a0: float, a1: float, segs: int, col: Color = Color.WHITE) -> void:
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	for i in segs + 1:
		var a := lerpf(a0, a1, float(i) / float(segs))
		var dir := Vector3(0, cos(a), sin(a))
		var pl := centre + dir * radius + Vector3(-half_width, 0, 0)
		var pr := centre + dir * radius + Vector3(half_width, 0, 0)
		if i > 0:
			var uv := Rect2(0, float(i) / float(segs), 1, 1.0 / float(segs))
			add_quad(s, prev_l, prev_r, pr, pl, uv, col)
		prev_l = pl
		prev_r = pr
