extends Node
## Generates World 1 "Willow Lake" (docs/architecture.md §5) deterministically into
## res://data/worlds/w1/. Run: tools/godot.sh --headless -- --scene=res://tools/gen_w1.gd
## Optional user arg --overview=PATH writes a 1000x1000 review map there.
## The layout is hand-designed (control points below); noise only roughens edges
## and drives scatter density.

const N := 500
const OUT := "res://data/worlds/w1/"
const SEED := 0x77111A

const R_WS := 1
const R_HW := 2
const R_PR := 3
const R_SC := 4
const R_OO := 5
const R_MC := 6
const R_RM := 7
const R_LI := 8
const REGIONS := {1: "Willow Shore", 2: "Hollow Wood", 3: "Pine Rise", 4: "Stone Circle",
	5: "Old Orchard", 6: "Mist Cove", 7: "Reed Marsh", 8: "Lantern Isle", 9: "Emberhold"}
const R_EH := 9
## Emberhold, the village (docs/town-quests.md). T = plaza centre.
const TOWN := Vector2(246, 452)
const TOWN_R := 40.0
const PLAZA_R := 9.0
## [style, offset from T to the front-wall centre (door side), npc_id at the door or ""]
const HOUSES := [
	["elder", Vector2(0, -17), ""], ["smithy", Vector2(-21, -5), "smith_brann"],
	["herbalist", Vector2(21, -5), "herbalist_ivy"], ["mapmaker", Vector2(-18, 15), "mapmaker_wren"],
	["cottage", Vector2(18, 15), ""], ["cottage", Vector2(-33, 5), ""], ["cottage", Vector2(33, 7), ""],
]

## Half of the min spacing between solids: two solids a, b need dist >= SOLID_R[a] + SOLID_R[b].
const SOLID_R := {"tree_willow": 2.5, "tree_oak": 2.5, "tree_pine": 2.5, "boulder": 2.5,
	"shrine": 2.5, "chest": 1.5, "rock": 1.0, "bush": 1.0, "stump": 1.0, "sign": 1.0}
## Radius (m) a solid blocks walking, used by the reachability test.
const BLOCK_R := {"tree_willow": 1.0, "tree_oak": 1.0, "tree_pine": 1.0, "boulder": 1.5,
	"shrine": 1.2, "chest": 0.6, "rock": 0.6, "bush": 0.6, "stump": 0.6, "sign": 0.4}
## Min distance from a path edge.
const PATH_CLEAR := {"tree_willow": 3.0, "tree_oak": 3.0, "tree_pine": 3.0, "boulder": 2.0,
	"rock": 1.0, "bush": 1.2, "stump": 1.2}

const OUTCROPS := [Vector2(440, 40), Vector2(398, 150), Vector2(472, 200), Vector2(430, 478),
	Vector2(30, 60), Vector2(360, 30), Vector2(378, 420)]
const LAKE_C := Vector2(250, 265)
## [center, radius]: main basin, north river bay, NE bay, west bay, SW marsh mouth,
## south bay (Willow Shore beach), SE arm running down into Mist Cove, east creek mouth.
const LAKE_LOBES := [[Vector2(250, 265), 64.0], [Vector2(242, 204), 28.0], [Vector2(302, 220), 33.0],
	[Vector2(188, 254), 31.0], [Vector2(194, 312), 24.0], [Vector2(256, 318), 34.0],
	[Vector2(310, 304), 28.0], [Vector2(328, 324), 22.0], [Vector2(342, 342), 19.0], [Vector2(356, 358), 12.0],
	[Vector2(318, 262), 20.0]]
const RIVER := [Vector2(210, -12), Vector2(220, 25), Vector2(207, 60), Vector2(212, 98),
	Vector2(232, 128), Vector2(240, 158), Vector2(250, 190)]
const POOL := Vector2(207, 60)
const FORD := Vector2(212, 98)
const POND_C := Vector2(424, 212)
const CREEK := [Vector2(406, 222), Vector2(386, 233), Vector2(368, 246), Vector2(350, 254), Vector2(332, 262)]
const MARSH_C := Vector2(108, 388)
const MARSH := [Vector2(182, 334), Vector2(132, 372), Vector2(92, 404), Vector2(58, 452)]
const SC_C := Vector2(318, 74)
## [center, radius, shallow band]
const ISLANDS := [[Vector2(254, 270), 21.0, 5.0], [Vector2(190, 252), 7.0, 4.0],
	[Vector2(302, 220), 6.0, 4.0], [Vector2(207, 60), 3.5, 2.5]]

var noise := FastNoiseLite.new()
var noise2 := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()

var water := PackedFloat32Array()
var path := PackedFloat32Array()
var sand := PackedFloat32Array()
var pclear := PackedFloat32Array()   # distance to nearest path edge (m)
var wdist := PackedFloat32Array()    # distance to water (depth > 0.05)
var region := PackedByteArray()

var objects: Array = []
var solids: Array = []    # [type, Vector2]
var sgrid := {}
var soft: Array = []      # non-solid positions
var fgrid := {}
var clear_zones: Array = []  # [Vector2, radius]
var spawn := Vector2.ZERO


func _ready() -> void:
	noise.seed = SEED
	noise.frequency = 0.02
	noise2.seed = SEED + 7
	noise2.frequency = 0.03
	rng.seed = SEED
	water.resize(N * N)
	path.resize(N * N)
	sand.resize(N * N)
	pclear.resize(N * N)
	pclear.fill(999.0)
	region.resize(N * N)
	_build_water()
	_build_paths()
	_stamp_town()
	_build_sand()
	_build_regions()
	wdist = _distance_field(func(i: int) -> bool: return water[i] > 0.05)
	_place_specials()
	_scatter()
	_write()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--overview="):
			_overview(a.trim_prefix("--overview="))
	get_tree().quit()


# ---------------------------------------------------------------- shapes

static func _bump(th: float, c: float, a: float, w: float) -> float:
	var d := angle_difference(th, c)
	return a * exp(-(d / w) * (d / w))


## Signed distance to the lake shore (negative = water): smooth union of hand-placed lobes.
func lake_sdf(p: Vector2) -> float:
	var acc := 0.0
	for l in LAKE_LOBES:
		acc += exp(-(p.distance_to(l[0]) - l[1]) / 9.0)
	return -9.0 * log(acc)


## Distance from LAKE_C along angle th to where the shore is `off` m behind (outermost crossing).
func shore_r(th: float, off: float) -> float:
	var last := 30.0
	for r in range(30, 230):
		if lake_sdf(LAKE_C + Vector2.from_angle(th) * r) < off:
			last = r
	return last


## Depth from how far inside a water body a point is (m). Shallows for `band` m, then deep.
static func _inside_depth(d: float, band: float) -> float:
	if d <= 0.0:
		return 0.0
	if d < band:
		return 0.04 + 0.28 * d / band
	return 0.32 + 0.56 * clampf((d - band) / 5.0, 0.0, 1.0) + 0.06 * clampf((d - band - 5.0) / 20.0, 0.0, 1.0)


func _warp(p: Vector2) -> Vector2:
	return p + Vector2(noise.get_noise_2d(p.x, p.y), noise.get_noise_2d(p.x + 913.0, p.y - 371.0)) * 5.0


func _island_r(k: int, th: float) -> float:
	var r: float = ISLANDS[k][1]
	return r * (1.0 + 0.12 * sin(2.0 * th + 1.0 + k) + 0.08 * sin(5.0 * th + k))


func _build_water() -> void:
	var river_in := _stamp_inside(_spline(RIVER, 0.5), func(q: Vector2) -> float:
		return 6.5 + 1.2 * noise.get_noise_2d(q.x * 3.0, q.y * 3.0) + 8.5 * exp(-q.distance_squared_to(POOL) / 120.0))
	var creek_in := _stamp_inside(_spline(CREEK, 0.5), func(_q: Vector2) -> float: return 2.4)
	for y in N:
		for x in N:
			var i := y * N + x
			var p := Vector2(x + 0.5, y + 0.5)
			var wp := _warp(p)
			var dep := _inside_depth(-lake_sdf(wp), 8.0)
			var rv := _inside_depth(river_in[i], 3.0)
			var fw := 1.0 - smoothstep(4.5, 7.5, p.distance_to(FORD))
			rv = lerpf(rv, minf(rv, 0.2), fw)
			dep = maxf(dep, rv)
			dep = maxf(dep, minf(0.22, _inside_depth(creek_in[i], 1.2)))
			var pv := wp - POND_C
			var pth := pv.angle()
			dep = maxf(dep, _inside_depth(17.0 + 3.0 * sin(3.0 * pth) + 2.0 * sin(5.0 * pth + 1.0) - pv.length(), 4.0))
			# Reed Marsh: wide sheet of shallows with dry islets and a few deep pools.
			var m := 1.0 - smoothstep(22.0, 44.0, _seg_dist(wp, MARSH))
			if m > 0.0:
				var n := noise2.get_noise_2d(p.x, p.y)
				var md := m * smoothstep(-0.12, 0.12, n) * 0.29
				if n > 0.42 and m > 0.8:
					md = maxf(md, 0.6 * smoothstep(0.42, 0.5, n))
				dep = maxf(dep, md)
			for k in ISLANDS.size():
				var c: Vector2 = ISLANDS[k][0]
				var iv := wp - c
				if iv.length() < 60.0:
					dep = minf(dep, _inside_depth(iv.length() - _island_r(k, iv.angle()), ISLANDS[k][2]))
			water[i] = dep


static func _seg_dist(p: Vector2, pts: Array) -> float:
	var best := 1e9
	for k in pts.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[k], pts[k + 1])))
	return best


## For each pixel, max over spline samples q of (halfwidth(q) - distance) -> how far inside.
func _stamp_inside(pts: PackedVector2Array, hw: Callable) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(N * N)
	out.fill(-99.0)
	for q in pts:
		var w: float = hw.call(q)
		var r := int(ceil(w + 2.0))
		for y in range(maxi(0, int(q.y) - r), mini(N, int(q.y) + r + 1)):
			for x in range(maxi(0, int(q.x) - r), mini(N, int(q.x) + r + 1)):
				var d := w - Vector2(x + 0.5, y + 0.5).distance_to(q)
				var i := y * N + x
				if d > out[i]:
					out[i] = d
	return out


static func _spline(pts: Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in pts.size() - 1:
		var p0: Vector2 = pts[maxi(i - 1, 0)]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[i + 1]
		var p3: Vector2 = pts[mini(i + 2, pts.size() - 1)]
		var n := maxi(2, int(p1.distance_to(p2) / step))
		for s in n:
			var t := float(s) / n
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(pts[pts.size() - 1])
	return out


# ---------------------------------------------------------------- paths

func _loop_points() -> Array:
	# Lake loop: hugs the shore ~15 m out from the NE round the south to the NW,
	# then swings north over the Ford and back through the Stone Circle.
	var pts := []
	var th := -0.95
	while th <= 4.06:
		var r := 0.0
		for k in 7:
			r = maxf(r, shore_r(th - 0.15 + 0.05 * k, 13.0))
		pts.append(LAKE_C + Vector2.from_angle(th) * r)
		th += 0.18
	pts.append_array([Vector2(178, 140), Vector2(190, 108), FORD, Vector2(240, 94), Vector2(272, 92),
		Vector2(296, 84), SC_C, Vector2(336, 94), Vector2(334, 128), Vector2(318, 160), pts[0]])
	return pts


func _paths() -> Array:
	# [points, width m, taper start, taper end]
	return [
		[_loop_points(), 3.4, false, false],
		# spawn lane
		[[Vector2(250, 360), Vector2(249, 382), Vector2(246, 404), Vector2(236, 428)], 2.6, false, true],
		# Hollow Wood
		[[Vector2(148, 268), Vector2(118, 252), Vector2(92, 238), Vector2(70, 212), Vector2(58, 196)], 2.8, false, true],
		[[Vector2(92, 238), Vector2(86, 200), Vector2(72, 150), Vector2(48, 112)], 2.2, false, true],
		# Pine Rise
		[[Vector2(336, 94), Vector2(368, 74), Vector2(402, 74), Vector2(430, 96), Vector2(446, 124),
			Vector2(468, 152), Vector2(478, 182)], 2.8, false, true],
		[[Vector2(402, 74), Vector2(426, 48), Vector2(458, 30)], 2.0, false, true],
		# Old Orchard
		[[Vector2(334, 262), Vector2(366, 262), Vector2(398, 256), Vector2(424, 250), Vector2(450, 266),
			Vector2(468, 298), Vector2(472, 330)], 2.8, false, true],
		# Mist Cove
		[[Vector2(352, 368), Vector2(380, 392), Vector2(410, 412), Vector2(440, 436), Vector2(462, 462)], 2.6, false, true],
		# Reed Marsh
		[[Vector2(150, 352), Vector2(128, 382), Vector2(100, 402), Vector2(76, 426), Vector2(54, 452)], 2.4, false, true],
		# beach spur near spawn
		[[Vector2(226, 360), Vector2(214, 352)], 2.0, false, true],
		# Emberhold: lane from the spawn lane into the plaza, and on out the south-east
		[[Vector2(236, 428), Vector2(240, 438), Vector2(244, 446)], 3.0, false, false],
		[[TOWN + Vector2(6, 6), TOWN + Vector2(20, 24), TOWN + Vector2(30, 40)], 2.4, false, true],
		# Lantern Isle footpath (winter-only island)
		[[Vector2(262, 252), Vector2(264, 268), Vector2(272, 278)], 2.0, true, true],
	]


func _build_paths() -> void:
	var k := 0
	for spec in _paths():
		k += 1
		var pts := _spline(spec[0], 0.5)
		var total := 0.0
		var arc := PackedFloat32Array([0.0])
		for j in range(1, pts.size()):
			total += pts[j].distance_to(pts[j - 1])
			arc.append(total)
		for j in pts.size():
			var q := pts[j]
			var s := arc[j]
			var taper := (smoothstep(0.0, 14.0, s) if spec[2] else 1.0) * (smoothstep(0.0, 14.0, total - s) if spec[3] else 1.0)
			var hw: float = spec[1] * 0.5 * (0.85 + 0.3 * noise.get_noise_2d(s * 4.0, k * 50.0)) * lerpf(0.4, 1.0, taper)
			var strength := lerpf(0.3, 0.95, taper)
			var r := int(ceil(hw + 6.0))
			for y in range(maxi(0, int(q.y) - r), mini(N, int(q.y) + r + 1)):
				for x in range(maxi(0, int(q.x) - r), mini(N, int(q.x) + r + 1)):
					var d := Vector2(x + 0.5, y + 0.5).distance_to(q)
					var i := y * N + x
					path[i] = maxf(path[i], strength * (1.0 - smoothstep(hw - 0.8, hw + 1.0, d)))
					pclear[i] = minf(pclear[i], d - hw)


func _stamp_town() -> void:
	# cobbled plaza: a full-strength disc with a soft edge
	var r := int(PLAZA_R + 3.0)
	for y in range(int(TOWN.y) - r, int(TOWN.y) + r + 1):
		for x in range(int(TOWN.x) - r, int(TOWN.x) + r + 1):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(TOWN)
			var i := y * N + x
			path[i] = maxf(path[i], 1.0 - smoothstep(PLAZA_R - 1.0, PLAZA_R + 1.5, d))
			pclear[i] = minf(pclear[i], d - PLAZA_R)
	# short lanes from the plaza edge to every door
	for h in HOUSES:
		var door: Vector2 = TOWN + h[1] + Vector2(0, 1.0)
		var from := TOWN + (door - TOWN).normalized() * (PLAZA_R - 1.0)
		var n := int(from.distance_to(door)) + 1
		for j in n + 1:
			var q := from.lerp(door, float(j) / n)
			for y in range(int(q.y) - 3, int(q.y) + 4):
				for x in range(int(q.x) - 3, int(q.x) + 4):
					var d := Vector2(x + 0.5, y + 0.5).distance_to(q)
					var i := y * N + x
					path[i] = maxf(path[i], 0.85 * (1.0 - smoothstep(0.8, 2.0, d)))
					pclear[i] = minf(pclear[i], d - 1.2)


func _build_sand() -> void:
	for y in N:
		for x in N:
			var i := y * N + x
			var p := Vector2(x + 0.5, y + 0.5)
			var wp := _warp(p)
			var v := wp - LAKE_C
			var th := v.angle()
			var out := lake_sdf(wp)   # >0 on land
			var beach := maxf(_bump(th, 1.55, 1.0, 0.42), _bump(th, 0.8, 1.0, 0.4))
			beach = maxf(beach, _bump(th, -0.25, 0.8, 0.14))
			var bw := 7.0 + 4.0 * noise.get_noise_2d(p.x * 2.0, p.y * 2.0)
			var s := beach * (1.0 - smoothstep(bw * 0.5, bw, out)) * (1.0 - smoothstep(-3.0, 6.0, -out))
			for k in 3:  # lake islands: sandy rims
				var c: Vector2 = ISLANDS[k][0]
				var iv := wp - c
				if iv.length() < 40.0:
					var e := _island_r(k, iv.angle()) - iv.length()
					s = maxf(s, 1.0 - smoothstep(2.0, 4.5, absf(e)))
			s = maxf(s, 0.7 * (1.0 - smoothstep(5.0, 9.0, p.distance_to(FORD))))
			var pv := wp - POND_C
			s = maxf(s, _bump(pv.angle(), 2.2, 0.8, 0.5) * (1.0 - smoothstep(0.0, 5.0, absf(pv.length() - 19.0))))
			sand[i] = clampf(s, 0.0, 1.0)


# ---------------------------------------------------------------- regions

func _build_regions() -> void:
	var seeds := [  # [pos, id, weight]
		[Vector2(250, 400), R_WS, 1.0], [Vector2(195, 440), R_WS, 1.0], [Vector2(290, 455), R_WS, 1.0],
		[Vector2(250, 330), R_WS, 1.0],
		[Vector2(80, 120), R_HW, 1.0], [Vector2(70, 230), R_HW, 1.0], [Vector2(150, 190), R_HW, 1.0],
		[Vector2(150, 70), R_HW, 1.0], [Vector2(30, 300), R_HW, 1.0], [Vector2(195, 260), R_HW, 1.0],
		[Vector2(420, 60), R_PR, 1.0], [Vector2(470, 150), R_PR, 1.0], [Vector2(380, 150), R_PR, 1.0],
		[Vector2(470, 25), R_PR, 1.0], [Vector2(280, 20), R_PR, 1.0], [Vector2(300, 190), R_PR, 1.0],
		[SC_C, R_SC, 2.0],
		[Vector2(430, 260), R_OO, 1.0], [Vector2(460, 330), R_OO, 1.0], [Vector2(380, 285), R_OO, 1.0],
		[Vector2(430, 205), R_OO, 1.0],
		[Vector2(360, 380), R_MC, 1.0], [Vector2(420, 430), R_MC, 1.0], [Vector2(470, 475), R_MC, 1.0],
		[Vector2(318, 332), R_MC, 1.0], [Vector2(350, 470), R_MC, 1.0],
		[MARSH_C, R_RM, 1.0], [Vector2(55, 445), R_RM, 1.0], [Vector2(150, 450), R_RM, 1.0],
		[Vector2(55, 345), R_RM, 1.0], [Vector2(170, 340), R_RM, 1.0],
	]
	for y in N:
		for x in N:
			var p := Vector2(x + 0.5, y + 0.5)
			var wp := p + Vector2(noise.get_noise_2d(p.x + 2000.0, p.y), noise.get_noise_2d(p.x, p.y + 2000.0)) * 14.0
			var best := 1e9
			var id := 0
			for s in seeds:
				var d: float = wp.distance_to(s[0]) * s[2]
				if d < best:
					best = d
					id = s[1]
			var c: Vector2 = ISLANDS[0][0]
			var iv := p - c
			if iv.length() - _island_r(0, iv.angle()) < 9.0:
				id = R_LI
			if p.distance_to(TOWN) < TOWN_R:
				id = R_EH
			region[y * N + x] = id


# ---------------------------------------------------------------- helpers

func _idx(p: Vector2) -> int:
	return clampi(int(p.y), 0, N - 1) * N + clampi(int(p.x), 0, N - 1)


func _wet_near(p: Vector2) -> float:
	var m := 0.0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			m = maxf(m, water[_idx(p + Vector2(dx, dy))])
	return m


func _distance_field(src: Callable) -> PackedFloat32Array:
	var d := PackedFloat32Array()
	d.resize(N * N)
	for i in N * N:
		d[i] = 0.0 if src.call(i) else 1e6
	for y in N:
		for x in N:
			var i := y * N + x
			if x > 0: d[i] = minf(d[i], d[i - 1] + 1.0)
			if y > 0: d[i] = minf(d[i], d[i - N] + 1.0)
			if x > 0 and y > 0: d[i] = minf(d[i], d[i - N - 1] + 1.414)
			if x < N - 1 and y > 0: d[i] = minf(d[i], d[i - N + 1] + 1.414)
	for y in range(N - 1, -1, -1):
		for x in range(N - 1, -1, -1):
			var i := y * N + x
			if x < N - 1: d[i] = minf(d[i], d[i + 1] + 1.0)
			if y < N - 1: d[i] = minf(d[i], d[i + N] + 1.0)
			if x < N - 1 and y < N - 1: d[i] = minf(d[i], d[i + N + 1] + 1.414)
			if x > 0 and y < N - 1: d[i] = minf(d[i], d[i + N - 1] + 1.414)
	return d


func _solid_ok(t: String, p: Vector2) -> bool:
	var r: float = SOLID_R[t]
	var c := Vector2i(floori(p.x / 5.0), floori(p.y / 5.0))
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			for j in sgrid.get(c + Vector2i(dx, dy), []):
				if p.distance_to(solids[j][1]) < r + SOLID_R[solids[j][0]]:
					return false
	return true


func _soft_ok(p: Vector2, spacing: float) -> bool:
	var c := Vector2i(floori(p.x / 2.0), floori(p.y / 2.0))
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			for q in fgrid.get(c + Vector2i(dx, dy), []):
				if p.distance_to(q) < spacing:
					return false
	# not on a trunk / rock
	var sc := Vector2i(floori(p.x / 5.0), floori(p.y / 5.0))
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			for j in sgrid.get(sc + Vector2i(dx, dy), []):
				if p.distance_to(solids[j][1]) < BLOCK_R[solids[j][0]] + 0.6:
					return false
	return true


func _in_clear_zone(p: Vector2) -> bool:
	for z in clear_zones:
		if p.distance_to(z[0]) < z[1]:
			return true
	return false


func _add(t: String, p: Vector2, id := "", props := {}) -> void:
	var d := {"type": t, "x": snappedf(p.x, 0.01), "y": snappedf(p.y, 0.01), "seed": rng.randi_range(0, 99999)}
	if id != "":
		d["id"] = id
	if not props.is_empty():
		d["props"] = props
	objects.append(d)
	if SOLID_R.has(t):
		solids.append([t, p])
		var c := Vector2i(floori(p.x / 5.0), floori(p.y / 5.0))
		if not sgrid.has(c):
			sgrid[c] = []
		sgrid[c].append(solids.size() - 1)
	else:
		soft.append(p)
		var c := Vector2i(floori(p.x / 2.0), floori(p.y / 2.0))
		if not fgrid.has(c):
			fgrid[c] = []
		fgrid[c].append(p)


## Nearest dry spot to p, at least `clear` m off any path edge, free for a `t` solid.
func _spot(p: Vector2, clear: float, t: String) -> Vector2:
	var best := p
	var bd := 1e9
	for dy in range(-40, 41):
		for dx in range(-40, 41):
			var q := p + Vector2(dx, dy) * 0.5
			var d := q.distance_squared_to(p)
			if d >= bd or _wet_near(q) > 0.02 or pclear[_idx(q)] < clear:
				continue
			if SOLID_R.has(t) and not _solid_ok(t, q):
				continue
			best = q
			bd = d
	if bd > 1e8:
		push_warning("gen_w1: no spot near %s for %s" % [p, t])
	return best


# ---------------------------------------------------------------- hand-placed

## Emberhold: buildings, props and villagers. Wilderness scatter stays out (clear zone),
## except a few trees placed here on purpose around the edge.
func _place_town() -> void:
	clear_zones.append([TOWN, TOWN_R - 4.0])
	_add("great_lantern", TOWN, "great_lantern")
	for h in HOUSES:
		var front: Vector2 = TOWN + h[1]
		_add("house", front, "house_%s_%d" % [h[0], roundi(front.x)], {"style": h[0], "facing": "s"})
		if h[2] != "":
			_add("npc", front + Vector2(1.5, 2.5), "npc_" + h[2], {"npc_id": h[2], "wander": 1.5})
	_add("npc", TOWN + Vector2(3, 4), "npc_elder_maren", {"npc_id": "elder_maren", "wander": 0.0})
	_add("npc", TOWN + Vector2(-3, 5), "npc_child_pip", {"npc_id": "child_pip", "wander": 7.0})
	_add("npc", Vector2(222, 357), "npc_fisher_otto", {"npc_id": "fisher_otto", "wander": 0.0})
	clear_zones.append([Vector2(222, 357), 3.0])
	_add("well", TOWN + Vector2(10, 5), "well")
	_add("stall", TOWN + Vector2(-9, 6), "stall")
	_add("bench", TOWN + Vector2(-5, -8.5))
	_add("bench", TOWN + Vector2(5, -8.5))
	for p in [Vector2(238, 432), Vector2(241, 441), TOWN + Vector2(-8, -7), TOWN + Vector2(8, -7), TOWN + Vector2(-7, 8.5), TOWN + Vector2(7, 8.5)]:
		_add("lamp_post", p)
	for p in [TOWN + Vector2(-26, -2), TOWN + Vector2(-27.2, -0.6), TOWN + Vector2(-25.8, 0.4)]:
		_add("crate", p)
	for p in [TOWN + Vector2(-16, -1.5), TOWN + Vector2(15.5, -1.5), TOWN + Vector2(-12, 7.5)]:
		_add("barrel", p)
	# garden fences behind the cottages, berry bushes by the herbalist
	_add("fence", TOWN + Vector2(12, 21), "", {"len": 12.0, "dir": "h"})
	_add("fence", TOWN + Vector2(-38, 11), "", {"len": 10.0, "dir": "h"})
	_add("fence", TOWN + Vector2(28, 13), "", {"len": 10.0, "dir": "h"})
	for k in 4:
		_add("bush", TOWN + Vector2(27 + (k % 2) * 3.0, -3 + k * 2.2), "berry_town_%d" % k, {"berries": true})
	for k in 6:
		_add("flowers", TOWN + Vector2.from_angle(k * TAU / 6.0 + 0.3) * 11.5)
	# a ring of trees framing the village
	for k in 14:
		var a := TAU * k / 14.0 + 0.1
		var p := TOWN + Vector2(cos(a) * (TOWN_R + 1.0), sin(a) * (TOWN_R - 6.0))
		if p.y < N - 4 and water[_idx(p)] < 0.05 and pclear[_idx(p)] > 3.0 and _solid_ok("tree_oak", p):
			_add("tree_oak" if k % 3 else "tree_willow", p)


func _place_specials() -> void:
	spawn = TOWN + Vector2(0, PLAZA_R + 2.0)
	clear_zones.append([spawn, 6.0])
	_place_town()
	var winter := {"needs": "winter"}
	var isle: Vector2 = ISLANDS[0][0]
	var heron: Vector2 = ISLANDS[1][0]
	var gull: Vector2 = ISLANDS[2][0]
	var otter: Vector2 = ISLANDS[3][0]

	var shrines := [
		["shrine_willow_shore", Vector2(258, 386), {}],
		["shrine_hollow_wood", Vector2(56, 188), {}],
		["shrine_pine_rise", Vector2(452, 118), {}],
		["shrine_old_orchard", Vector2(428, 242), {}],
		["shrine_mist_cove", Vector2(384, 384), {}],
		["shrine_reed_marsh", Vector2(106, 410), {}],
		["shrine_lantern_isle", isle + Vector2(2, 8), winter],
	]
	for s in shrines:
		var p := _spot(s[1], 1.2, "shrine")
		_add("shrine", p, s[0], s[2])
		clear_zones.append([p, 7.0])

	var shards := [
		[Vector2(212, 350), {}],                 # 01 beach spur below spawn (easy)
		[Vector2(30, 296), {}],                  # 02 Hollow Wood, deep in the trees
		[Vector2(150, 150), {}],                 # 03 Hollow Wood, between river and the north road
		[Vector2(440, 40), {}],                  # 04 Pine Rise outcrop
		[SC_C + Vector2(0, -4), {}],             # 05 Stone Circle heart
		[Vector2(432, 188), {}],                 # 06 Old Orchard, far side of the pond
		[Vector2(338, 392), {}],                 # 07 Mist Cove beach rocks
		[Vector2(80, 366), {}],                  # 08 Reed Marsh, in the reeds
		[isle + Vector2(-6, -2), winter],        # 09 Lantern Isle
		[heron, winter],                         # 10 Heron Islet
		[gull, winter],                          # 11 Gull Rock
		[otter, winter],                         # 12 Otter Pool islet in the river
	]
	for k in shards.size():
		var p := _spot(shards[k][0], 0.0, "shard")
		_add("shard", p, "shard_%02d" % (k + 1), shards[k][1])
		clear_zones.append([p, 2.5])

	var chests := [
		["chest_hollow_wood", Vector2(46, 106), {"items": {"willow_leaf": 3, "sunberry": 1}}],
		["chest_pine_rise", Vector2(480, 188), {"items": {"ember_seed": 1, "sunberry": 1}}],
		["chest_old_orchard", Vector2(476, 336), {"items": {"sunberry": 3}}],
		["chest_mist_cove", Vector2(466, 468), {"items": {"willow_leaf": 2, "ember_seed": 1}}],
		["chest_reed_marsh", Vector2(50, 458), {"items": {"sunberry": 2}}],
		["chest_lantern_isle", isle + Vector2(10, 12), {"items": {"frost_key": 1}, "needs": "winter"}],
	]
	for c in chests:
		var p := _spot(c[1], 0.5, "chest")
		_add("chest", p, c[0], c[2])
		clear_zones.append([p, 3.0])

	var signs := [
		[Vector2(253, 397), "Willow Shore. The last lake that still holds its colour. Keep it, Keeper."],
		[Vector2(204, 108), "The Ford. Cross where the river runs thin and sings over stones."],
		[Vector2(302, 90), "Nine stones stood here before the Fade. Count them, and mind the missing."],
		[Vector2(140, 360), "Reed Marsh. The Fade drank here first. Step soft; the water still remembers."],
		[Vector2(268, 360), "Lantern Isle sleeps across the deep. When the lake turns to glass, walk to it."],
	]
	for k in signs.size():
		var p := _spot(signs[k][0], 0.6, "sign")
		_add("sign", p, "sign_ford" if k == 1 else "sign_%02d" % (k + 1), {"text": signs[k][1]})
		clear_zones.append([p, 2.5])

	# Stone Circle: nine boulders, gaps where the road passes through.
	for k in 11:
		var a := TAU * k / 11.0 + 0.2
		var p := SC_C + Vector2.from_angle(a) * 14.0
		if pclear[_idx(p)] > 1.5 and _solid_ok("boulder", p):
			_add("boulder", p)
	clear_zones.append([SC_C, 11.0])

	# Old Orchard: planted rows of fruit trees with berry bushes between.
	var o0 := Vector2(392, 282)
	var ax := Vector2.from_angle(-0.12)
	var ay := Vector2(-ax.y, ax.x)
	for j in 6:
		for i in 7:
			var p := o0 + ax * (i * 11.0) + ay * (j * 12.0) + Vector2(rng.randf_range(-0.8, 0.8), rng.randf_range(-0.8, 0.8))
			if region[_idx(p)] == R_OO and _wet_near(p) < 0.02 and pclear[_idx(p)] > 3.0 and _solid_ok("tree_oak", p) and rng.randf() < 0.9:
				_add("tree_oak", p)
			var b := p + ax * 5.5
			if region[_idx(b)] == R_OO and _wet_near(b) < 0.02 and pclear[_idx(b)] > 1.2 and _solid_ok("bush", b) and rng.randf() < 0.6:
				_add("bush", b)


# ---------------------------------------------------------------- scatter

func _forest(p: Vector2) -> float:
	# Low noise -> clearings.
	return smoothstep(-0.18, 0.02, noise.get_noise_2d(p.x * 1.3 + 400.0, p.y * 1.3))


func _edge(p: Vector2) -> float:
	var e := minf(minf(p.x, p.y), minf(N - p.x, N - p.y))
	return 1.0 - smoothstep(4.0, 16.0, e)


func _density(t: String, p: Vector2, reg: int, wd: float) -> float:
	var near_water := smoothstep(1.5, 4.0, wd) * (1.0 - smoothstep(9.0, 26.0, wd))
	var f := _forest(p)
	var patch := smoothstep(0.0, 0.35, noise2.get_noise_2d(p.x * 1.7 + 50.0, p.y * 1.7))
	match t:
		"tree_oak":
			return {R_HW: 3.2 * f, R_WS: 0.25 * patch, R_RM: 0.1, R_SC: 0.15, R_PR: 0.12, R_MC: 0.05}.get(reg, 0.0) + 1.0 * _edge(p)
		"tree_pine":
			return {R_PR: 1.5 * f, R_SC: 0.35, R_MC: 0.35, R_HW: 0.3 * f}.get(reg, 0.0) + 0.6 * _edge(p)
		"tree_willow":
			return {R_WS: 2.6, R_RM: 1.4, R_HW: 0.8, R_MC: 0.4, R_LI: 2.4, R_OO: 1.0, R_PR: 0.25, R_SC: 0.25}.get(reg, 0.0) * near_water
		"bush":
			return {R_HW: 0.45 * f + 0.1, R_WS: 0.12 * patch, R_RM: 0.3, R_PR: 0.08, R_MC: 0.1, R_LI: 0.3, R_OO: 0.05}.get(reg, 0.0)
		"rock":
			var shore := 1.0 - smoothstep(3.0, 12.0, wd)
			var out := {R_PR: 0.12, R_MC: 0.9 * shore + 0.05, R_SC: 0.2}.get(reg, 0.015) as float
			for c in OUTCROPS:
				out += 0.6 * exp(-p.distance_squared_to(c) / 500.0)
			return out
		"boulder":
			var out := {R_PR: 0.04, R_MC: 0.05, R_HW: 0.01}.get(reg, 0.0) as float
			for c in OUTCROPS:
				out += 1.8 * exp(-p.distance_squared_to(c) / 220.0)
			return out
		"stump":
			return {R_OO: 0.2, R_HW: 0.15, R_RM: 0.12, R_WS: 0.03}.get(reg, 0.0)
		"flowers":
			return {R_WS: 1.4 * patch, R_OO: 1.6 * patch + 0.2, R_SC: 0.9, R_LI: 2.0, R_HW: 1.2 * (1.0 - f) * patch,
				R_PR: 0.15, R_MC: 0.3 * patch, R_RM: 0.3 * patch}.get(reg, 0.0)
		"grass_tuft":
			return {R_WS: 0.45, R_OO: 0.3, R_SC: 0.4, R_RM: 0.3, R_MC: 0.2, R_PR: 0.1, R_HW: 0.15 * (1.0 - f), R_LI: 0.3}.get(reg, 0.1)
	return 0.0


func _scatter() -> void:
	var area := float(N * N) / 100.0
	# Solids first, largest first so spacing favours landmarks.
	for t in ["boulder", "tree_willow", "tree_pine", "tree_oak", "bush", "rock", "stump"]:
		var maxd := 3.2
		var tries := int(area * maxd * (2.0 if t == "tree_oak" else 1.3))
		for _k in tries:
			var p := Vector2(rng.randf_range(1.0, N - 1.0), rng.randf_range(1.0, N - 1.0))
			var i := _idx(p)
			var dens := _density(t, p, region[i], wdist[i])
			if rng.randf() * maxd >= dens:
				continue
			if _wet_near(p) > 0.02 or pclear[i] < PATH_CLEAR[t] or _in_clear_zone(p) or not _solid_ok(t, p):
				continue
			_add(t, p)
	# Reeds in shallows, thickest in the marsh.
	for _k in int(area * 8.0):
		var p := Vector2(rng.randf_range(1.0, N - 1.0), rng.randf_range(1.0, N - 1.0))
		var i := _idx(p)
		var w := water[i]
		if w < 0.06 or w > 0.31 or path[i] > 0.2:
			continue
		var dens: float = {R_RM: 5.0, R_WS: 2.0, R_HW: 1.4, R_MC: 1.0}.get(region[i], 1.0)
		if rng.randf() * 8.0 >= dens or not _soft_ok(p, 1.3):
			continue
		_add("reeds", p)
	for t in ["flowers", "grass_tuft"]:
		for _k in int(area * 2.0 * 1.4):
			var p := Vector2(rng.randf_range(1.0, N - 1.0), rng.randf_range(1.0, N - 1.0))
			var i := _idx(p)
			if rng.randf() * 2.0 >= _density(t, p, region[i], wdist[i]):
				continue
			if water[i] > 0.01 or pclear[i] < 0.3 or p.distance_to(spawn) < 2.0 or not _soft_ok(p, 1.5):
				continue
			_add(t, p)


# ---------------------------------------------------------------- output

func _write() -> void:
	var dir := ProjectSettings.globalize_path(OUT)
	DirAccess.make_dir_recursive_absolute(dir)
	var t := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var r := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var i := y * N + x
			t.set_pixel(x, y, Color(water[i], path[i], sand[i], 1.0))
			r.set_pixel(x, y, Color8(region[i], 0, 0, 255))
	t.save_png(dir + "terrain.png")
	r.save_png(dir + "regions.png")
	var regs := {}
	for k in REGIONS:
		regs[str(k)] = REGIONS[k]
	var meta := {"name": "Willow Lake", "size_m": [N, N], "spawn_m": [spawn.x, spawn.y], "regions": regs}
	FileAccess.open(dir + "world.json", FileAccess.WRITE).store_string(JSON.stringify(meta, "  "))
	FileAccess.open(dir + "objects.json", FileAccess.WRITE).store_string(JSON.stringify(objects, "", false))
	var counts := {}
	for o in objects:
		counts[o.type] = counts.get(o.type, 0) + 1
	print("gen_w1: %d objects %s" % [objects.size(), counts])


func _overview(file: String) -> void:
	const S := 2
	var tint := {0: Color(0.5, 0.5, 0.5), R_WS: Color(0.7, 0.8, 0.55), R_HW: Color(0.6, 0.7, 0.5),
		R_PR: Color(0.62, 0.68, 0.62), R_SC: Color(0.75, 0.72, 0.62), R_OO: Color(0.78, 0.78, 0.5),
		R_MC: Color(0.66, 0.7, 0.72), R_RM: Color(0.66, 0.7, 0.5), R_LI: Color(0.78, 0.85, 0.65), R_EH: Color(0.86, 0.74, 0.56)}
	var img := Image.create(N * S, N * S, false, Image.FORMAT_RGB8)
	for y in N:
		for x in N:
			var i := y * N + x
			var col: Color = tint[region[i]]
			if (x > 0 and region[i - 1] != region[i]) or (y > 0 and region[i - N] != region[i]):
				col = col.darkened(0.35)
			col = col.lerp(Color(0.62, 0.48, 0.3), path[i])
			col = col.lerp(Color(0.88, 0.8, 0.55), sand[i])
			var w := water[i]
			if w > 0.0:
				col = col.lerp(Color(0.3, 0.6, 0.65), smoothstep(0.0, 0.08, w))
				if w > 0.35:
					col = Color(0.06, 0.2, 0.38).lerp(Color(0.03, 0.1, 0.25), smoothstep(0.35, 0.9, w))
			img.fill_rect(Rect2i(x * S, y * S, S, S), col)
	var style := {"tree_willow": [Color(0.4, 0.7, 0.2), 3], "tree_oak": [Color(0.1, 0.35, 0.08), 3],
		"tree_pine": [Color(0.02, 0.22, 0.22), 3], "bush": [Color(0.3, 0.55, 0.3), 2],
		"rock": [Color(0.4, 0.4, 0.42), 2], "boulder": [Color(0.3, 0.3, 0.33), 4],
		"reeds": [Color(0.7, 0.72, 0.35), 1], "flowers": [Color(1.0, 0.55, 0.8), 1],
		"grass_tuft": [Color(0.55, 0.75, 0.35), 1], "stump": [Color(0.45, 0.3, 0.15), 2]}
	var big := []
	for o in objects:
		var p := Vector2(o.x, o.y) * S
		if style.has(o.type):
			_disc(img, p, style[o.type][1], style[o.type][0])
		else:
			big.append(o)
	for o in big:
		var p := Vector2(o.x, o.y) * S
		var winter: bool = o.get("props", {}).get("needs", "") == "winter"
		match o.type:
			"shrine":
				_disc(img, p, 9, Color.WHITE)
				_disc(img, p, 6, Color(0.2, 0.9, 1.0))
			"shard":
				_disc(img, p, 8, Color(0.6, 0.85, 1.0) if winter else Color.BLACK)
				_disc(img, p, 5, Color(1.0, 0.95, 0.3))
			"chest":
				img.fill_rect(Rect2i(int(p.x) - 6, int(p.y) - 5, 12, 10), Color(0.6, 0.85, 1.0) if winter else Color.BLACK)
				img.fill_rect(Rect2i(int(p.x) - 4, int(p.y) - 3, 8, 6), Color(1.0, 0.55, 0.1))
			"sign":
				img.fill_rect(Rect2i(int(p.x) - 4, int(p.y) - 4, 8, 8), Color(0.35, 0.2, 0.08))
				img.fill_rect(Rect2i(int(p.x) - 2, int(p.y) - 2, 4, 4), Color(0.95, 0.85, 0.6))
	_disc(img, spawn * S, 7, Color(1, 0, 1))
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	img.save_png(file)
	print("gen_w1: overview -> ", file)


static func _disc(img: Image, c: Vector2, r: int, col: Color) -> void:
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			if x * x + y * y <= r * r:
				var px := int(c.x) + x
				var py := int(c.y) + y
				if px >= 0 and py >= 0 and px < img.get_width() and py < img.get_height():
					img.set_pixel(px, py, col)
