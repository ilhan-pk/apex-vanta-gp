class_name TrackData
extends RefCounted
## Closed-circuit spline, terrain height field and nearest-track queries.
##
## The loop blends the two reference environments: the southern/western
## straights cross golden wheat plains (Ref 1), the northern/eastern curves
## climb through lush forest hills (Ref 2).  `zone_f` is 1.0 on the plains,
## 0.0 in the forest, smoothed across the transitions.

const SUBDIV := 48
const CELL := 30.0

var points: Array = []       # Vector3 samples around the loop
var tangents: Array = []     # Vector3, normalised, XZ plane
var rights: Array = []       # Vector3, right-hand side of travel
var zone_f: Array = []       # float 0..1 wheat-plain weight per sample
var arc_len: Array = []      # cumulative metres at each sample
var total_length := 0.0

var _noise_roll: FastNoiseLite
var _noise_detail: FastNoiseLite
var _noise_wheat: FastNoiseLite
var _hash: Dictionary = {}

# (x, z, y) control points: start/finish straight runs east along the south.
const CONTROL: Array = [
	[-280.0, 300.0, 0.0],
	[-80.0, 332.0, 0.5],
	[120.0, 322.0, 1.0],
	[305.0, 258.0, 2.0],
	[425.0, 138.0, 4.0],
	[432.0, -45.0, 7.0],
	[330.0, -215.0, 10.0],
	[150.0, -302.0, 13.5],
	[-60.0, -322.0, 9.5],
	[-242.0, -252.0, 6.0],
	[-362.0, -122.0, 3.0],
	[-382.0, 62.0, 1.5],
	[-332.0, 202.0, 0.5],
]
# segment i runs from CONTROL[i] to CONTROL[i+1]; wheat plains here:
const WHEAT_SEGS: Array = [0, 1, 2, 3, 10, 11, 12]


func _init() -> void:
	_noise_roll = FastNoiseLite.new()
	_noise_roll.seed = 1234
	_noise_roll.frequency = 0.0022
	_noise_roll.fractal_octaves = 4
	_noise_detail = FastNoiseLite.new()
	_noise_detail.seed = 777
	_noise_detail.frequency = 0.021
	_noise_detail.fractal_octaves = 3
	_noise_wheat = FastNoiseLite.new()
	_noise_wheat.seed = 42
	_noise_wheat.frequency = 0.004

	var cp: Array = []
	for c in CONTROL:
		cp.append(Vector3(c[0], c[2], c[1]))
	var n := cp.size()
	var raw_zone: Array = []
	for i in n:
		var p0: Vector3 = cp[(i - 1 + n) % n]
		var p1: Vector3 = cp[i]
		var p2: Vector3 = cp[(i + 1) % n]
		var p3: Vector3 = cp[(i + 2) % n]
		for s in SUBDIV:
			var t := float(s) / float(SUBDIV)
			var t2 := t * t
			var t3 := t2 * t
			var p := 0.5 * ((2.0 * p1) + (-p0 + p2) * t +
					(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
					(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
			points.append(p)
			raw_zone.append(1.0 if i in WHEAT_SEGS else 0.0)
	var count := points.size()
	# smooth the wheat/forest weight circularly (~130 m transitions)
	zone_f = raw_zone.duplicate()
	for pass_i in 2:
		var src: Array = zone_f.duplicate()
		for w in 13:
			var acc := 0.0
			for k in range(-6, 7):
				acc += float(src[(w + k + count) % count])
			zone_f[w] = acc / 13.0
	# tangents, rights, arc length
	arc_len.resize(count)
	var acc_len := 0.0
	for i in count:
		var prev: Vector3 = points[(i - 1 + count) % count]
		var next: Vector3 = points[(i + 1) % count]
		var tg := next - prev
		tg.y = 0.0
		tg = tg.normalized() if tg.length() > 0.001 else Vector3.FORWARD
		tangents.append(tg)
		rights.append(Vector3(-tg.z, 0, tg.x))
		if i > 0:
			acc_len += (points[i] as Vector3).distance_to(points[i - 1])
		arc_len[i] = acc_len
	total_length = acc_len + (points[0] as Vector3).distance_to(points[count - 1])
	# spatial hash for fast nearest-sample queries
	for i in count:
		var p: Vector3 = points[i]
		var key := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
		if not _hash.has(key):
			_hash[key] = []
		(_hash[key] as Array).append(i)


func idx_count() -> int:
	return points.size()


static func wrapi_idx(i: int, count: int) -> int:
	return (i % count + count) % count


func sample_at(u: float) -> Dictionary:
	var count := points.size()
	var idx := wrapi_idx(int(round(u * float(count))), count)
	return {"idx": idx, "point": points[idx], "tangent": tangents[idx],
		"right": rights[idx], "zone_f": zone_f[idx], "arc": arc_len[idx]}


func _search_range(p: Vector3, centre: int, half: int) -> Dictionary:
	var best := -1
	var best_d := 1e18
	var count := points.size()
	for k in range(centre - half, centre + half + 1):
		var i := wrapi_idx(k, count)
		var q: Vector3 = points[i]
		var dx := p.x - q.x
		var dz := p.z - q.z
		var d := dx * dx + dz * dz
		if d < best_d:
			best_d = d
			best = i
	return _result(p, best, sqrt(best_d))


func _result(p: Vector3, idx: int, dist: float) -> Dictionary:
	var pt: Vector3 = points[idx]
	var off := p - pt
	off.y = 0.0
	return {"idx": idx, "point": pt, "dist": dist,
		"side": off.dot(rights[idx] as Vector3), "zone_f": zone_f[idx],
		"tangent": tangents[idx], "right": rights[idx], "arc": arc_len[idx]}


func nearest_global(p: Vector3, coarse_stride: int = 16) -> Dictionary:
	var count := points.size()
	var cell := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	var best := -1
	var best_d := 1e18
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var key := Vector2i(cell.x + dx, cell.y + dz)
			if not _hash.has(key):
				continue
			for i in (_hash[key] as Array):
				var q: Vector3 = points[i]
				var ddx := p.x - q.x
				var ddz := p.z - q.z
				var d := ddx * ddx + ddz * ddz
				if d < best_d:
					best_d = d
					best = i
	if best >= 0 and best_d < 2025.0:  # within 45 m: conclusive
		return _result(p, best, sqrt(best_d))
	# far from the circuit: coarse scan then local refinement
	var coarse := 0
	var coarse_d := 1e18
	var i := 0
	while i < count:
		var q2: Vector3 = points[i]
		var d2 := (p.x - q2.x) ** 2 + (p.z - q2.z) ** 2
		if d2 < coarse_d:
			coarse_d = d2
			coarse = i
		i += coarse_stride
	return _search_range(p, coarse, coarse_stride + 4)


func nearest_window(p: Vector3, last_idx: int, half: int = 90) -> Dictionary:
	return _search_range(p, last_idx, half)


func natural_height(x: float, z: float, wheat: float) -> float:
	var roll := _noise_roll.get_noise_2d(x, z)
	var detail := _noise_detail.get_noise_2d(x, z)
	var amp := lerpf(11.0, 2.2, wheat)
	var h := roll * amp + detail * lerpf(1.1, 0.35, wheat)
	# gentle plains rise to the south-west like distant farmland hills
	h += _noise_wheat.get_noise_2d(x * 0.4, z * 0.4) * lerpf(3.0, 5.0, wheat)
	# far mountain ring so the horizon is never empty
	var dc := Vector2(x, z).length()
	var mfac := smoothstep(620.0, 1150.0, dc)
	if mfac > 0.001:
		var ang := atan2(z, x)
		var ridge := _noise_roll.get_noise_2d(cos(ang) * 420.0 + 900.0, sin(ang) * 420.0)
		h += mfac * (26.0 + 30.0 * (0.5 + 0.5 * ridge))
	return h


func height_with_track(x: float, z: float, near: Dictionary) -> float:
	var pt: Vector3 = near["point"]
	var d: float = near["dist"]
	var wheat: float = near["zone_f"]
	var natural := natural_height(x, z, wheat)
	var blend := smoothstep(10.0, 58.0, d)
	return lerpf(pt.y - 0.06, natural, blend)


func ground_height(x: float, z: float) -> float:
	var near := nearest_global(Vector3(x, 0, z))
	return height_with_track(x, z, near)


## Bike ground height incl. the raised road ribbon.
func surface_height(pos: Vector3) -> float:
	return surface_height_with_near(pos, nearest_global(pos))


## Same, reusing a caller-supplied nearest-track result (hot path: the
## driving physics queries heights three times per tick).
func surface_height_with_near(pos: Vector3, near: Dictionary) -> float:
	var h := height_with_track(pos.x, pos.z, near)
	var side := absf(float(near["side"]))
	h += 0.12 * (1.0 - smoothstep(5.8, 6.9, side))
	return h
