extends Node
## Generates "The Lantern Vale", the 8 km x 8 km world (docs/world-lumen.md), into
## res://data/worlds/lumen/: world.json, terrain.png + biome.png (4000², 2 m/px),
## regions.png (1000², 8 m/px), sites.json. Deterministic.
## Run: tools/godot.sh --headless -- --scene=res://tools/gen_lumen.gd [--overview=PATH]
##
## Layout follows the hand-drawn world map (docs/world-lumen.md "Regions"): macro shapes
## (regions, lake, rivers, roads, cliffs, towns, quest sites) are authored here as control
## points in metres; detail (trees, rocks, grass) is scattered per chunk at runtime from
## biome.png (scripts/world/scatter.gd). Emberhold's town is lifted from W1
## (data/worlds/w1) so its buildings, NPCs and quest ids carry over.
##
## To add content: put a site in _sites() (object types: docs/architecture.md §5/§8),
## a road in ROADS, a landmark in LANDMARKS; re-run; commit the data.

const SIZE := 8000.0          # m
const MPP := 2.0              # terrain/biome metres per pixel
const N := 4000               # terrain/biome px
const C := 1000               # coarse grid (regions, biome ids): 8 m per cell
const CM := SIZE / C          # 8 m
const OUT := "res://data/worlds/lumen/"
const W1 := "res://data/worlds/w1/"
const SEED := 0x1A47E5
const DEEP := 0.35

# region ids (regions.png R channel)
const R_EH := 1
const R_WL := 2
const R_WW := 3
const R_GV := 4
const R_OK := 5
const R_AR := 6
const R_SM := 7
const R_SW := 8
const REGIONS := {1: "Emberhold", 2: "Willow Lake", 3: "Whispering Woods", 4: "Greenvale",
	5: "Old Kingdom", 6: "Ashen Ridge", 7: "Sunken Marsh", 8: "Southern Wilds"}
## Recommended level band per region (progression; not enforced by the engine yet).
const LEVELS := {1: [1, 10], 4: [10, 20], 3: [20, 30], 2: [30, 40], 5: [40, 50], 6: [50, 60],
	7: [60, 70], 8: [70, 80]}
## Voronoi seeds (m) per region; Emberhold and the lake also have shape overrides.
const SEEDS := [
	[R_AR, Vector2(600, 700)], [R_AR, Vector2(1700, 600)], [R_AR, Vector2(2900, 500)],
	[R_AR, Vector2(3900, 450)], [R_AR, Vector2(400, 1500)], [R_AR, Vector2(4600, 300)],
	[R_SM, Vector2(7200, 1300)], [R_SM, Vector2(7300, 2500)], [R_SM, Vector2(6900, 600)],
	[R_GV, Vector2(6900, 4100)], [R_GV, Vector2(7500, 3500)], [R_GV, Vector2(6300, 4700)],
	[R_OK, Vector2(1200, 3000)], [R_OK, Vector2(2500, 3300)], [R_OK, Vector2(700, 4300)], [R_OK, Vector2(2200, 2300)],
	[R_WW, Vector2(1300, 6200)], [R_WW, Vector2(2400, 5600)], [R_WW, Vector2(800, 7400)], [R_WW, Vector2(2500, 7300)],
	[R_SW, Vector2(4500, 6800)], [R_SW, Vector2(6000, 6600)], [R_SW, Vector2(7300, 7400)],
	[R_SW, Vector2(3800, 7600)], [R_SW, Vector2(5200, 5900)], [R_SW, Vector2(7400, 6000)],
	[R_WL, Vector2(4700, 2900)], [R_EH, Vector2(4200, 4250)], [R_EH, Vector2(3500, 3800)],
]

## Emberhold: the W1 town (centre W1_TOWN, 1 m/px) is copied to TOWN.
const TOWN := Vector2(4200, 4250)
const EH_R := 564.0           # 1 km² region
const W1_TOWN := Vector2(246, 452)
const W1_RECT := Rect2(166, 388, 160, 112)  # part of W1 copied (m, W1 coords)
const TOWN_CORE := 48.0       # no scatter inside this radius

## Willow Lake: [centre, radius] lobes; islands [centre, radius].
const LAKE := [[Vector2(5350, 1900), 520.0], [Vector2(4820, 1760), 300.0], [Vector2(4600, 1560), 170.0],
	[Vector2(5900, 1640), 330.0], [Vector2(6180, 1900), 190.0], [Vector2(5650, 2270), 300.0],
	[Vector2(5960, 2420), 150.0], [Vector2(4980, 2200), 260.0], [Vector2(4790, 2380), 120.0],
	[Vector2(5250, 1380), 250.0], [Vector2(5230, 1120), 110.0], [Vector2(5620, 1430), 200.0]]
const ISLES := [[Vector2(5350, 1950), 115.0], [Vector2(4800, 1600), 26.0], [Vector2(5980, 1520), 28.0],
	[Vector2(5700, 2300), 22.0]]
## Waterfall pool on the north river with an islet.
const POOL := [Vector2(5230, 520), 46.0]
const POOL_ISLE := [Vector2(5230, 520), 6.0]

## Rivers: control points (m), half width (m).
const RIVERS := [
	[[Vector2(5180, 0), Vector2(5250, 260), Vector2(5230, 520), Vector2(5180, 800), Vector2(5240, 1150)], 9.0],
	[[Vector2(6050, 2150), Vector2(6550, 2650), Vector2(7050, 2900), Vector2(7600, 2800), Vector2(8000, 3000)], 10.0],
	[[Vector2(5850, 2400), Vector2(5880, 3200), Vector2(5350, 3600), Vector2(5220, 4050), Vector2(5300, 4500),
		Vector2(5250, 4950), Vector2(5420, 5420), Vector2(5600, 5750), Vector2(6150, 6050), Vector2(6700, 6500),
		Vector2(7000, 7200), Vector2(7450, 8000)], 10.0],
]
## Roads: control points (m), half width (m), ford (shallow crossing instead of a bridge).
const ROADS := [
	# Emberhold hub
	[[Vector2(4200, 4180), Vector2(4350, 3650), Vector2(4650, 3100), Vector2(4900, 2780)], 3.5, false],
	[[Vector2(4140, 4245), Vector2(3600, 4120), Vector2(3000, 4000), Vector2(2250, 3650), Vector2(1450, 3150)], 3.5, false],
	[[Vector2(4270, 4245), Vector2(4800, 4180), Vector2(5300, 4100), Vector2(6100, 4000), Vector2(6950, 3950), Vector2(7800, 4050)], 3.5, true],
	[[Vector2(4210, 4300), Vector2(4280, 4800), Vector2(4350, 5450), Vector2(4500, 6200), Vector2(4600, 6850)], 3.5, false],
	# north: Old Kingdom -> Ashen Ridge -> Frostpeak Pass, mine spur
	[[Vector2(1450, 3150), Vector2(1800, 2300), Vector2(2550, 1700), Vector2(3000, 1050), Vector2(3100, 400), Vector2(3150, 40)], 2.8, false],
	[[Vector2(2100, 2000), Vector2(1650, 1750), Vector2(1300, 1600)], 2.2, false],
	# lake shore -> Sunken Marsh; Greenvale -> marsh
	[[Vector2(4900, 2780), Vector2(5500, 2800), Vector2(6050, 2850), Vector2(6600, 2650), Vector2(7100, 2050)], 2.8, false],
	[[Vector2(6950, 3950), Vector2(7150, 3300), Vector2(7100, 2050), Vector2(7350, 1100)], 2.8, false],
	# Whispering Woods, Ancient Citadel
	[[Vector2(3000, 4000), Vector2(2650, 4800), Vector2(2050, 5600), Vector2(1350, 6250), Vector2(1050, 7150)], 2.8, false],
	[[Vector2(2250, 3650), Vector2(1650, 4150), Vector2(1100, 4550)], 2.2, false],
	# Southern Wilds east
	[[Vector2(4500, 6200), Vector2(5300, 6050), Vector2(6300, 6400), Vector2(7250, 7350)], 2.8, false],
]
## Southern cliff line (impassable), crossed by roads and rivers (waterfalls).
const CLIFFS := [
	[[Vector2(2300, 5080), Vector2(3000, 5180), Vector2(3700, 5020), Vector2(4400, 5260), Vector2(5000, 5330),
		Vector2(5650, 5420), Vector2(6300, 5330)], 5.0],
]
const BORDER_M := 24.0        # cliff band round the map edge

const TOWNS := [
	{"name": "Emberhold", "x": 4200, "y": 4250},
	{"name": "Lake Town", "x": 4930, "y": 2800},
	{"name": "Greenvale", "x": 6950, "y": 3950},
	{"name": "Mirewatch", "x": 7100, "y": 2150},
]
const LANDMARKS := [
	{"name": "Lantern Isle", "x": 5350, "y": 1950}, {"name": "Frostpeak Pass", "x": 3150, "y": 300},
	{"name": "Obsidian Mine", "x": 1300, "y": 1600}, {"name": "Old Kingdom Castle", "x": 1000, "y": 2800},
	{"name": "Stone Circle", "x": 2050, "y": 2650}, {"name": "Ancient Citadel", "x": 1100, "y": 4600},
	{"name": "Elder Grove", "x": 4600, "y": 7000}, {"name": "Hollow Barrow", "x": 7300, "y": 7400},
	{"name": "Misty Falls", "x": 5480, "y": 5560},
]

var noise := FastNoiseLite.new()
var noise2 := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()
var T := PackedByteArray()    # terrain RGBA, N²
var B := PackedByteArray()    # biome RGBA, N²
var reg := PackedByteArray()  # coarse region ids, C²
var bridges: Array = []       # bridge site dicts
var road_pts: Array = []      # smoothed road polylines (PackedVector2Array, m)
var ford_at := Vector2.INF
var _w := Vector2.ZERO        # last noise-warped point from region_of()


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	rng.seed = SEED
	noise.seed = SEED
	noise.frequency = 0.0016
	noise.fractal_octaves = 4
	noise2.seed = SEED + 7
	noise2.frequency = 0.006
	var t0 := Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_coarse()
	print("coarse %d ms" % (Time.get_ticks_msec() - t0))
	_water()
	print("water %d ms" % (Time.get_ticks_msec() - t0))
	_town_stamp()
	_roads()
	_cliff_lines()
	print("roads/cliffs %d ms" % (Time.get_ticks_msec() - t0))
	var sites := _sites()
	_clearings(sites)
	_reach_check(sites)
	_save(sites)
	print("lumen: %d sites, %d bridges, %d ms" % [sites.size(), bridges.size(), Time.get_ticks_msec() - t0])
	if args.has("overview"):
		var tr := Terrain.new()
		tr.load_from(OUT.trim_suffix("/"), Vector2(SIZE, SIZE), MPP)
		tr.build_map_image().save_png(args.overview)
	get_tree().quit()


# --- coarse: regions, biome ids, tree density, mountains -----------------------------

func region_of(p: Vector2) -> int:
	var w := p + Vector2(noise.get_noise_2d(p.x, p.y), noise.get_noise_2d(p.y + 9000.0, p.x)) * 260.0
	_w = w
	if w.distance_to(TOWN) < EH_R:
		return R_EH
	var e := (w - Vector2(5350, 1900)) / Vector2(1150, 980)
	if e.length_squared() < 1.0:
		return R_WL
	var best := 0
	var bd := INF
	for s in SEEDS:
		var d: float = w.distance_squared_to(s[1])
		if d < bd:
			bd = d
			best = s[0]
	return best


func _coarse() -> void:
	reg.resize(C * C)
	var id_img := Image.create(C, C, false, Image.FORMAT_RGB8)
	var sm_img := Image.create(C, C, false, Image.FORMAT_RGB8)  # G density, B cliff (smooth)
	for y in C:
		for x in C:
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) * CM
			var r := region_of(p)
			reg[y * C + x] = r
			var n := noise2.get_noise_2d(p.x, p.y) * 0.5 + 0.5
			var bid := 0
			var dens := 0.4
			var cliff := 0.0
			match r:
				R_EH:
					bid = 0
					dens = 0.3
				R_WL:
					bid = 1 if n > 0.55 else 0
					dens = 0.55
					if _w.distance_to(Vector2(4500, 2500)) < 520.0:
						bid = 3  # reedy SW shore
				R_WW:
					bid = 2 if n > 0.72 else 1
					dens = 0.62
				R_GV:
					bid = 0 if n > 0.62 else 10
					dens = 0.35 if bid == 0 else 0.08
				R_OK:
					bid = 8 if n > 0.6 else 5
					dens = 0.4 if bid == 8 else 0.58
				R_AR:
					bid = 6 if _w.y < 900 else 2
					dens = 0.3 if bid == 6 else 0.58
					if _w.distance_to(Vector2(250, 250)) < 850.0:
						bid = 9  # volcanic, obsidian
						dens = 0.0
					var ridge := 1.0 - absf(noise.get_noise_2d(p.x * 2.2, p.y * 2.2))
					# ridge lines only where a second noise agrees: breaks closed loops into open spurs
					if ridge > 0.93 and _w.y < 1600 and noise2.get_noise_2d(p.x * 0.35, p.y * 0.35) > 0.05:
						cliff = 1.0
				R_SM:
					bid = 3
					dens = 0.45
				R_SW:
					bid = 2 if n > 0.78 else 1
					dens = 0.7
			if p.distance_to(Vector2(4600, 7000)) < 140.0:
				bid = 0  # Elder Grove clearing
				dens = 0.0
			dens = clampf(dens * (0.55 + 0.7 * n), 0.0, 1.0)
			id_img.set_pixel(x, y, Color8(bid, 0, 0))
			sm_img.set_pixel(x, y, Color(0, dens, cliff))
	var reg_img := Image.create_from_data(C, C, false, Image.FORMAT_L8, reg)
	reg_img.convert(Image.FORMAT_RGB8)
	reg_img.save_png(OUT + "regions.png")
	id_img.resize(N, N, Image.INTERPOLATE_NEAREST)
	sm_img.resize(N, N, Image.INTERPOLATE_BILINEAR)
	var idd := id_img.get_data()
	var smd := sm_img.get_data()
	B.resize(N * N * 4)
	T.resize(N * N * 4)
	var bm := int(BORDER_M / MPP)
	for y in N:
		var edge_y := y < bm or y >= N - bm
		for x in N:
			var i := y * N + x
			B[i * 4] = idd[i * 3]
			B[i * 4 + 1] = smd[i * 3 + 1]
			B[i * 4 + 2] = 255 if (smd[i * 3 + 2] >= 128 or edge_y or x < bm or x >= N - bm) else 0
			B[i * 4 + 3] = 255
			T[i * 4 + 3] = 255


# --- water: lake, pool, rivers, marsh --------------------------------------------------

func _px(p_m: Vector2) -> Vector2i:
	return Vector2i(floori(p_m.x / MPP), floori(p_m.y / MPP))


func _m(x: int, y: int) -> Vector2:
	return (Vector2(x, y) + Vector2(0.5, 0.5)) * MPP


func _put_max(ch: PackedByteArray, x: int, y: int, c: int, v: float) -> void:
	if x < 0 or y < 0 or x >= N or y >= N:
		return
	var j := (y * N + x) * 4 + c
	var b := int(clampf(v, 0.0, 1.0) * 255.0)
	if b > ch[j]:
		ch[j] = b


func _rd(ch: PackedByteArray, p_m: Vector2, c: int) -> float:
	var q := _px(p_m).clamp(Vector2i.ZERO, Vector2i(N - 1, N - 1))
	return ch[(q.y * N + q.x) * 4 + c] / 255.0


## Metres inside a union of noise-warped circles minus islands (negative = outside).
func _inside(p: Vector2, lobes: Array, isles: Array) -> float:
	var d := -INF
	var wob := noise2.get_noise_2d(p.x * 0.8, p.y * 0.8)
	var low := noise.get_noise_2d(p.x * 2.5, p.y * 2.5)
	for l in lobes:
		d = maxf(d, l[1] * (1.0 + 0.1 * wob + 0.28 * low) - p.distance_to(l[0]))
	for s in isles:
		d = minf(d, p.distance_to(s[0]) - s[1] * (1.0 + 0.25 * wob))
	return d


func _water_body(lobes: Array, isles: Array, sandy: bool) -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for l in lobes:
		lo = lo.min(l[0] - Vector2.ONE * (l[1] * 1.15 + 30))
		hi = hi.max(l[0] + Vector2.ONE * (l[1] * 1.15 + 30))
	var a := _px(lo).clamp(Vector2i.ZERO, Vector2i(N - 1, N - 1))
	var b := _px(hi).clamp(Vector2i.ZERO, Vector2i(N - 1, N - 1))
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var p := _m(x, y)
			var d := _inside(p, lobes, isles)
			if d > -16.0:
				var depth := smoothstep(-2.0, 5.0, d) * 0.26 + smoothstep(9.0, 70.0, d) * 0.62
				_put_max(T, x, y, 0, depth)
				if sandy and d < 3.0:
					_put_max(T, x, y, 2, 1.0 - absf(d + 6.0) / 10.0)
				var j := (y * N + x) * 4 + 2
				if d > -4.0:
					B[j] = 0  # no cliff in or next to water


func _water() -> void:
	_water_body(LAKE, ISLES, true)
	_water_body([POOL], [POOL_ISLE], false)
	for rv in RIVERS:
		var pts := _curve(rv[0], 22.0)
		var hw: float = rv[1]
		_stamp(pts, hw + 6.0, func(x: int, y: int, d: float) -> void:
			_put_max(T, x, y, 0, 0.78 * smoothstep(hw, hw * 0.35, d) + 0.22 * smoothstep(hw + 5.0, hw, d))
			_put_max(T, x, y, 2, 0.5 * smoothstep(hw + 6.0, hw + 1.0, d) * (1.0 - smoothstep(hw - 1.0, hw - 3.0, d)))
			B[(y * N + x) * 4 + 2] = 0)
	# Sunken Marsh: noisy pools, mostly wadeable
	var mn := FastNoiseLite.new()
	mn.seed = SEED + 31
	mn.frequency = 0.012
	for y in range(0, int(4200 / MPP)):
		for x in range(int(5000 / MPP), N):
			if reg[(y * 2 / 8) * C + (x * 2 / 8)] != R_SM:
				continue
			var p := _m(x, y)
			var v := mn.get_noise_2d(p.x, p.y) * 0.5 + 0.5
			if v > 0.55:
				_put_max(T, x, y, 0, smoothstep(0.55, 0.66, v) * 0.28 + smoothstep(0.8, 0.9, v) * 0.3)


# --- polylines -----------------------------------------------------------------------

## Catmull-Rom through ctrl (m), 1 m steps, wiggled sideways by noise (ends pinned).
func _curve(ctrl: Array, wiggle: float) -> PackedVector2Array:
	var pts: Array = [ctrl[0]] + ctrl + [ctrl[-1]]
	var out := PackedVector2Array()
	for i in range(1, pts.size() - 2):
		var p0: Vector2 = pts[i - 1]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[i + 1]
		var p3: Vector2 = pts[i + 2]
		var n := maxi(1, int(p1.distance_to(p2)))
		for k in n:
			var t := float(k) / n
			out.append(0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
				+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
	out.append(ctrl[-1])
	if wiggle > 0.0:
		var s := 0.0
		var res := PackedVector2Array()
		for i in out.size():
			var tan := (out[mini(i + 1, out.size() - 1)] - out[maxi(i - 1, 0)]).normalized()
			if i > 0:
				s += out[i].distance_to(out[i - 1])
			var taper := minf(1.0, minf(float(i), float(out.size() - 1 - i)) / 150.0)
			res.append(out[i] + Vector2(-tan.y, tan.x) * noise.get_noise_1d(s * 3.0 + out[0].x) * wiggle * taper)
		out = res
	return out


## Calls f(x, y, dist_m) for every pixel within r (m) of the polyline (min over samples).
func _stamp(pts: PackedVector2Array, r: float, f: Callable) -> void:
	var best := {}
	var rp := ceili(r / MPP) + 1
	for i in range(0, pts.size(), 1):
		var c := _px(pts[i])
		for y in range(c.y - rp, c.y + rp + 1):
			for x in range(c.x - rp, c.x + rp + 1):
				if x < 0 or y < 0 or x >= N or y >= N:
					continue
				var d := _m(x, y).distance_to(pts[i])
				if d > r:
					continue
				var k := y * N + x
				if d < best.get(k, INF):
					best[k] = d
	for k in best:
		f.call(k % N, k / N, best[k])


# --- Emberhold: copy the W1 town --------------------------------------------------------

func _town_stamp() -> void:
	var w1 := Image.new()
	w1.load_png_from_buffer(FileAccess.get_file_as_bytes(W1 + "terrain.png"))
	w1.convert(Image.FORMAT_RGBA8)
	var off := TOWN - W1_TOWN
	var a := _px(W1_RECT.position + off)
	var b := _px(W1_RECT.end + off)
	for y in range(a.y, b.y):
		for x in range(a.x, b.x):
			var p := _m(x, y)
			var q := p - off  # W1 metres
			var e := minf(minf(q.x - W1_RECT.position.x, W1_RECT.end.x - q.x), minf(q.y - W1_RECT.position.y, W1_RECT.end.y - q.y))
			var wgt := smoothstep(0.0, 22.0, e)
			var src := w1.get_pixel(clampi(int(q.x), 0, w1.get_width() - 1), clampi(int(q.y), 0, w1.get_height() - 1))
			var j := (y * N + x) * 4
			for ch in 3:
				T[j + ch] = int(lerpf(T[j + ch], src[ch] * 255.0, wgt))
			B[j + 2] = 0
			if p.distance_to(TOWN) < TOWN_CORE:
				B[j] = 11
				B[j + 1] = 0


# --- roads, bridges, cliffs -------------------------------------------------------------

func _roads() -> void:
	for rd in ROADS:
		var pts := _curve(rd[0], 16.0)
		road_pts.append(pts)
		var hw: float = rd[1]
		var ford: bool = rd[2]
		# crossings of deep water -> bridge (or a shallow ford)
		var run_a := -1
		for i in pts.size():
			var deep := _rd(T, pts[i], 0) > DEEP
			if deep and run_a < 0:
				run_a = i
			elif not deep and run_a >= 0:
				_crossing(pts, run_a, i - 1, ford)
				run_a = -1
		_stamp(pts, hw + 3.0, func(x: int, y: int, d: float) -> void:
			var p := _m(x, y)
			var fade := smoothstep(TOWN_CORE - 6.0, TOWN_CORE + 14.0, p.distance_to(TOWN))  # W1 lanes inside town
			_put_max(T, x, y, 1, smoothstep(hw + 2.5, hw - 1.0, d) * fade)
			if d < hw + 2.0:
				B[(y * N + x) * 4 + 2] = 0)  # roads cut through cliffs: passes


func _crossing(pts: PackedVector2Array, i0: int, i1: int, ford: bool) -> void:
	var a := pts[maxi(0, i0 - 4)]
	var b := pts[mini(pts.size() - 1, i1 + 4)]
	var mid := (a + b) * 0.5
	if ford:
		ford_at = mid
		var r := a.distance_to(b) * 0.5 + 10.0
		var lo := _px(mid - Vector2.ONE * r)
		var hi := _px(mid + Vector2.ONE * r)
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				if _m(x, y).distance_to(mid) < r:
					var j := (y * N + x) * 4
					T[j] = mini(T[j], int(0.26 * 255))
		return
	var vert := absf(b.y - a.y) > absf(b.x - a.x)
	# decks are axis-aligned: walk out from the middle until both ends are on dry-ish ground
	var ax := Vector2(0, 1) if vert else Vector2(1, 0)
	var lo := 0.0
	var hi := 0.0
	while lo > -120.0 and _rd(T, mid + ax * lo, 0) > 0.2:
		lo -= 1.0
	while hi < 120.0 and _rd(T, mid + ax * hi, 0) > 0.2:
		hi += 1.0
	var length := ceilf(hi - lo) + 6.0
	var origin := mid + ax * (lo - 3.0)
	bridges.append({"type": "bridge", "x": snappedf(origin.x, 0.5), "y": snappedf(origin.y, 0.5),
		"seed": rng.randi_range(0, 99999), "id": "bridge_%d_%d" % [int(mid.x), int(mid.y)],
		"props": {"len": int(length), "dir": "v" if vert else "h"}})


func _cliff_lines() -> void:
	for cl in CLIFFS:
		var pts := _curve(cl[0], 30.0)
		var hw: float = cl[1]
		_stamp(pts, hw, func(x: int, y: int, _d: float) -> void:
			var j := (y * N + x) * 4
			if T[j] < 20 and T[j + 1] < 40:  # rivers make waterfalls, roads make passes
				B[j + 2] = 255)


# --- sites ---------------------------------------------------------------------------

## Nearest spot to p (m) that is dry, not a cliff and off the road centre.
func _dry(p: Vector2, allow_road := false) -> Vector2:
	for r in range(0, 90, 2):
		for k in maxi(1, r * 2):
			var q := p + Vector2.from_angle(TAU * k / maxi(1, r * 2)) * r
			if _rd(T, q, 0) < 0.04 and _rd(B, q, 2) < 0.5 and (allow_road or _rd(T, q, 1) < 0.25):
				return q.snapped(Vector2(0.5, 0.5))
	return p


func _o(type: String, p: Vector2, id := "", props := {}, snap := true) -> Dictionary:
	var q := _dry(p) if snap else p
	var d := {"type": type, "x": q.x, "y": q.y, "seed": rng.randi_range(0, 99999)}
	if id != "":
		d["id"] = id
	if not props.is_empty():
		d["props"] = props
	return d


## Shore point walking from p in direction dir until the water turns deep.
func _shore(p: Vector2, dir: Vector2) -> Vector2:
	var q := p
	for i in 1500:
		if _rd(T, q, 0) > 0.05:
			return q
		q += dir
	return p


func _sites() -> Array:
	var out: Array = []
	var w1: Array = JSON.parse_string(FileAccess.get_file_as_string(W1 + "objects.json"))
	var nature := ["tree_oak", "tree_pine", "tree_willow", "flowers", "reeds", "grass_tuft", "bush", "rock", "boulder", "stump"]
	var w1_by_id := {}
	for o in w1:
		if o.type in nature:
			continue
		var p := Vector2(o.x, o.y)
		if p.distance_to(W1_TOWN) < 62.0 and o.get("id", "") != "sign_01":  # town, as it was (sign_01 is the lake's)
			var d: Dictionary = o.duplicate(true)
			d.x = p.x + TOWN.x - W1_TOWN.x
			d.y = p.y + TOWN.y - W1_TOWN.y
			out.append(d)
		elif o.has("id"):
			w1_by_id[o.id] = o
	# W1 quest sites keep their ids; new places on the big map
	var isle: Vector2 = ISLES[0][0]
	var dock := _shore(Vector2(4930, 2800), Vector2(0, -1))  # Lake Town pier
	var move := {
		"shard_01": dock + Vector2(-40, 20), "shrine_lantern_isle": isle + Vector2(3, 12), "chest_lantern_isle": isle + Vector2(15, 18),
		"shard_09": isle + Vector2(-9, -3), "shard_10": ISLES[1][0], "shard_11": ISLES[2][0], "shard_12": POOL_ISLE[0],
		"shrine_willow_shore": dock + Vector2(30, 34), "sign_01": dock + Vector2(22, 30),
		"sign_05": dock + Vector2(-6, 8), "npc_fisher_otto": dock + Vector2(-5, 3),
		"shrine_hollow_wood": Vector2(1800, 5600), "chest_hollow_wood": Vector2(900, 6600),
		"shard_02": Vector2(600, 5600), "shard_03": Vector2(2200, 6900),
		"shrine_pine_rise": Vector2(2700, 1450), "chest_pine_rise": Vector2(1350, 1530), "shard_04": Vector2(3300, 700),
		"sign_03": Vector2(2050, 2668), "shard_05": Vector2(2050, 2650),
		"shrine_old_orchard": Vector2(6450, 3800), "chest_old_orchard": Vector2(7600, 4800), "shard_06": Vector2(7300, 3300),
		"shrine_mist_cove": Vector2(5520, 5800), "chest_mist_cove": Vector2(7200, 7250), "shard_07": Vector2(3900, 6400),
		"shrine_reed_marsh": Vector2(7130, 2080), "chest_reed_marsh": Vector2(7600, 900), "shard_08": Vector2(6700, 1300),
		"sign_04": Vector2(6620, 2500),
		"sign_ford": (ford_at if ford_at != Vector2.INF else Vector2(5300, 4100)) + Vector2(-14, 10),
	}
	for id in w1_by_id:
		if not move.has(id):
			push_warning("gen_lumen: W1 site %s has no place in the Vale" % id)
	for id in move:
		var o: Dictionary = w1_by_id.get(id, {})
		if o.is_empty():
			push_warning("gen_lumen: W1 site %s missing" % id)
			continue
		var d: Dictionary = o.duplicate(true)
		var q := _dry(move[id], id.begins_with("sign"))
		d.x = q.x
		d.y = q.y
		out.append(d)
	# Lake Town: pier into Willow Lake, cottages, inn
	out.append({"type": "dock", "x": dock.x, "y": dock.y - 18.0, "seed": 1, "id": "dock_lake_town", "props": {"len": 20, "dir": "v"}})
	for h in [[Vector2(-30, 40), "inn"], [Vector2(-52, 58), "cottage"], [Vector2(12, 58), "cottage"]]:
		out.append(_o("house", dock + h[0], "house_laketown_%s_%d" % [h[1], int(h[0].x)], {"style": h[1], "facing": "s"}))
	out.append(_o("lamp_post", dock + Vector2(4, 26)))
	# Greenvale: village round the junction, windmill, fields
	var gv := Vector2(6950, 3950)
	for h in [[Vector2(-30, -30), "cottage"], [Vector2(25, -32), "cottage"], [Vector2(-34, 30), "inn"], [Vector2(30, 28), "cottage"]]:
		out.append(_o("house", gv + h[0], "house_greenvale_%d_%d" % [int(h[0].x), int(h[0].y)], {"style": h[1], "facing": "s"}))
	out.append(_o("windmill", gv + Vector2(-140, -90), "windmill_greenvale"))
	out.append(_o("well", gv + Vector2(8, 6)))
	for fy in 3:
		for fx in 3:
			var fp := gv + Vector2(70 + fx * 30, 60 + fy * 22)
			out.append(_o("field", fp, "", {"w": 24, "h": 16, "crop": "cabbage" if (fx + fy) % 3 == 0 else "wheat"}))
	out.append(_o("fence", gv + Vector2(66, 54), "", {"len": 90, "dir": "h"}))
	# Mirewatch: stilt hamlet on the marsh road
	var mw := Vector2(7100, 2150)
	for h in [Vector2(-22, -26), Vector2(24, -20), Vector2(-18, 30)]:
		out.append(_o("house", mw + h, "house_mirewatch_%d" % int(h.x), {"style": "cottage", "facing": "s"}))
	# landmarks: stone rings and ruins from boulders
	_ring(out, Vector2(2050, 2650), 11.0, 9, 4)          # Stone Circle: nine stones, one missing
	_ring(out, Vector2(1000, 2800), 34.0, 22, -1)        # Old Kingdom castle walls
	_ring(out, Vector2(1000, 2800), 16.0, 10, -1)
	_ring(out, Vector2(1100, 4600), 26.0, 16, 12)        # Ancient Citadel
	_ring(out, Vector2(7300, 7400), 22.0, 14, 3)         # Hollow Barrow
	_ring(out, Vector2(1300, 1600), 9.0, 7, 0)           # mine mouth
	for k in 24:                                         # Elder Grove: flower ring
		var a := TAU * k / 24.0
		out.append(_o("flowers", Vector2(4600, 7000) + Vector2.from_angle(a) * 46.0))
	# new shrines (fast-travel net) and signposts at junctions
	var shrines := {"shrine_emberhold": TOWN + Vector2(16, -78), "shrine_old_kingdom": Vector2(1500, 3220),
		"shrine_citadel": Vector2(1180, 4480), "shrine_frostpeak": Vector2(3080, 420), "shrine_elder_grove": Vector2(4580, 6720),
		"shrine_wilds_east": Vector2(6350, 6460), "shrine_whispering_south": Vector2(1120, 7060),
		"shrine_greenvale": gv + Vector2(-10, 60), "shrine_lake_east": Vector2(6150, 2900)}
	for id in shrines:
		out.append(_o("shrine", shrines[id], id))
	var signs := [[Vector2(3000, 4000), "West: Old Kingdom. South-west: Whispering Woods. East: Emberhold."],
		[TOWN + Vector2(10, -90), "North: Willow Lake and Lake Town. Emberhold behind you."],
		[Vector2(4330, 5300), "South: the Southern Wilds. The cliffs fall away at Misty Falls."],
		[Vector2(1450, 3150), "North: Ashen Ridge and Frostpeak Pass. South: the Ancient Citadel."],
		[Vector2(6950, 3990), "Greenvale. North: Mirewatch and the Sunken Marsh."]]
	for s in signs:
		out.append(_o("signpost", s[0] + Vector2(8, 6), "", {"text": s[1]}))
	out.append_array(bridges)
	return out


func _ring(out: Array, c: Vector2, r: float, n: int, skip: int) -> void:
	for k in n:
		if k == skip:
			continue
		var p := c + Vector2.from_angle(TAU * k / n) * r
		if _rd(T, p, 0) < 0.04:
			out.append({"type": "boulder", "x": snappedf(p.x, 0.5), "y": snappedf(p.y, 0.5), "seed": rng.randi_range(0, 99999)})


# --- clearings: no scatter grows through authored things ------------------------------

const CLEAR_R := {"house": 14.0, "windmill": 14.0, "mill": 14.0, "shrine": 6.0, "well": 5.0, "chest": 3.0,
	"signpost": 3.0, "sign": 3.0, "npc": 4.0, "great_lantern": 10.0, "stall": 6.0}


func _clear_rect(r: Rect2) -> void:
	var a := _px(r.position).clamp(Vector2i.ZERO, Vector2i(N - 1, N - 1))
	var b := _px(r.end).clamp(Vector2i.ZERO, Vector2i(N - 1, N - 1))
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var j := (y * N + x) * 4
			B[j] = 11
			B[j + 1] = 0


func _clearings(sites: Array) -> void:
	for d in sites:
		var p := Vector2(d.x, d.y)
		var props: Dictionary = d.get("props", {})
		match d.type:
			"field":
				_clear_rect(Rect2(p, Vector2(props.w, props.h)).grow(3.0))
			"fence":
				_clear_rect(Rect2(p, Vector2(props.len, 0) if props.get("dir", "h") == "h" else Vector2(0, props.len)).grow(2.0))
			"dock", "bridge":
				var v: bool = props.get("dir", "h") == "v"
				var end_ := p + (Vector2(0, props.len) if v else Vector2(props.len, 0))
				_clear_rect(Rect2(p, Vector2.ZERO).grow(4.0))
				_clear_rect(Rect2(end_, Vector2.ZERO).grow(4.0))
			_:
				if CLEAR_R.has(d.type):
					var r: float = CLEAR_R[d.type]
					var c := p - Vector2(0, r * 0.3)  # buildings rise north of their origin
					var a := _px(c - Vector2.ONE * r)
					var b := _px(c + Vector2.ONE * r)
					for y in range(maxi(a.y, 0), mini(b.y, N - 1) + 1):
						for x in range(maxi(a.x, 0), mini(b.x, N - 1) + 1):
							if _m(x, y).distance_to(c) < r:
								var j := (y * N + x) * 4
								B[j] = 11
								B[j + 1] = 0


# --- reachability: every site with an id can be walked to from spawn --------------------

const RC := 4.0  # m per cell
const RN := 2000


func _fill(sites: Array, winter: bool) -> PackedByteArray:
	var open := PackedByteArray()
	open.resize(RN * RN)
	for cy in RN:
		for cx in RN:
			var j := ((cy * 2) * N + cx * 2) * 4
			if B[j + 2] < 128 and (winter or T[j] <= int(DEEP * 255)):
				open[cy * RN + cx] = 1
	for d in sites:  # decks are walkable
		if d.type in ["bridge", "dock"]:
			var v: bool = d.props.get("dir", "h") == "v"
			var p := Vector2(d.x, d.y)
			var r := Rect2(p - Vector2(1.5, 0), Vector2(3, d.props.len)) if v else Rect2(p - Vector2(0, 1.5), Vector2(d.props.len, 3))
			for cy in range(floori(r.position.y / RC), floori(r.end.y / RC) + 1):
				for cx in range(floori(r.position.x / RC), floori(r.end.x / RC) + 1):
					open[clampi(cy, 0, RN - 1) * RN + clampi(cx, 0, RN - 1)] = 1
	var seen := PackedByteArray()
	seen.resize(RN * RN)
	var q := PackedInt32Array()
	var s := Vector2i((TOWN + Vector2(0, 11)) / RC)
	q.append(s.y * RN + s.x)
	seen[s.y * RN + s.x] = 1
	var head := 0
	while head < q.size():
		var k := q[head]
		head += 1
		var x := k % RN
		var y := k / RN
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: int = x + o.x
			var ny: int = y + o.y
			if nx < 0 or ny < 0 or nx >= RN or ny >= RN:
				continue
			var nk := ny * RN + nx
			if seen[nk] == 0 and open[nk] == 1:
				seen[nk] = 1
				q.append(nk)
	return seen


func _reach_check(sites: Array) -> void:
	var summer := _fill(sites, false)
	var winter := _fill(sites, true)
	var bad := 0
	for d in sites:
		if not d.has("id") or d.type in ["bridge", "dock"]:
			continue
		var c := Vector2i(Vector2(d.x, d.y) / RC).clamp(Vector2i.ZERO, Vector2i(RN - 1, RN - 1))
		var near := false
		for oy in range(-2, 3):  # sites stand next to walkable ground (houses, shrines are solid)
			for ox in range(-2, 3):
				var k := clampi(c.y + oy, 0, RN - 1) * RN + clampi(c.x + ox, 0, RN - 1)
				var ok := winter[k] == 1 if d.get("props", {}).get("needs", "") == "winter" else summer[k] == 1
				near = near or ok
		if not near:
			bad += 1
			push_warning("gen_lumen: %s %s at (%d, %d) is unreachable" % [d.type, d.id, d.x, d.y])
	print("reach check: %d unreachable sites" % bad)


# --- save -----------------------------------------------------------------------------

func _save(sites: Array) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, T).save_png(OUT + "terrain.png")
	Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, B).save_png(OUT + "biome.png")
	var regions := {}
	for k in REGIONS:
		regions[str(k)] = REGIONS[k]
	var levels := {}
	for k in LEVELS:
		levels[str(k)] = LEVELS[k]
	var spawn := TOWN + Vector2(0, 11)
	var meta := {"name": "The Lantern Vale", "size_m": [SIZE, SIZE], "m_per_px": MPP, "seed": SEED,
		"spawn_m": [spawn.x, spawn.y], "regions": regions, "region_levels": levels,
		"towns": TOWNS, "landmarks": LANDMARKS}
	var f := FileAccess.open(OUT + "world.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(meta, "  "))
	f = FileAccess.open(OUT + "sites.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(sites, " "))
