extends Node
## Generates data/worlds/dev_terrain/ (terrain test world): lake with island, beach,
## river with a shallow ford, a shallow pond, dirt paths. Values are written per pixel
## with fairly hard edges on purpose, to prove the ground shader hides the 1 m grid.
## Run: tools/godot.sh --headless -- --scene=res://scenes/dev/terrain_gen.gd

const N := 500
const OUT := "res://data/worlds/dev_terrain"

var _noise := FastNoiseLite.new()


func _ready() -> void:
	_noise.seed = 7
	_noise.frequency = 0.05
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var reg := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var river := [Vector2(186, 124), Vector2(215, 140), Vector2(240, 150), Vector2(270, 145), Vector2(300, 165), Vector2(330, 200)]
	var paths := [
		[Vector2(60, 70), Vector2(110, 82), Vector2(160, 80), Vector2(205, 92), Vector2(240, 128), Vector2(242, 175), Vector2(260, 230)],
		[Vector2(110, 82), Vector2(100, 130), Vector2(122, 158), Vector2(150, 162)],
	]
	for y in N:
		for x in N:
			var p := Vector2(x + 0.5, y + 0.5)
			var wob := _noise.get_noise_2d(p.x, p.y) * 4.0
			# lake: signed distance (m, + inside) of a noisy ellipse
			var e := (p - Vector2(150, 120)) / Vector2(40, 28)
			var sd_lake := (1.0 - e.length()) * 30.0 + wob
			var depth := clampf(sd_lake / 12.0, 0.0, 1.0)
			# island
			var di := p.distance_to(Vector2(160, 116)) - 7.0 + wob * 0.5
			if di < 4.0:
				depth = minf(depth, clampf(di / 6.0, 0.0, 1.0))
			# river with a ford at x~240
			var dr := _dist_poly(p, river) + wob * 0.4
			var rd := clampf((6.0 - dr) / 4.0, 0.0, 1.0) * 0.75
			if absf(p.x - 241.0) < 5.0:
				rd = minf(rd, 0.22)
			depth = maxf(depth, rd)
			# shallow pond
			var dp := p.distance_to(Vector2(85, 185)) - 9.0 + wob * 0.6
			depth = maxf(depth, clampf(-dp / 6.0, 0.0, 0.3))
			# hard steps: quantise so neighbouring pixels jump (worst case for the shader)
			depth = snappedf(depth, 0.1)
			var sand := 0.0
			if sd_lake > -9.0 and sd_lake < 3.0 and p.y > 112.0 + wob * 3.0 - (p.x - 150.0) * 0.15:
				sand = 1.0
			if di < 3.0 and di > -2.0:
				sand = 1.0
			if dr < 8.5 and dr > 4.0 and p.x > 230.0:
				sand = maxf(sand, 0.6)
			var path := 0.0
			for poly in paths:
				path = maxf(path, 1.0 if _dist_poly(p, poly) < 1.6 else 0.0)
			if depth > 0.05:
				path = 0.0
			img.set_pixel(x, y, Color(depth, path, sand, 1.0))
			reg.set_pixel(x, y, Color8(1 if p.x < 200 else 2, 0, 0))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	img.save_png(OUT + "/terrain.png")
	reg.save_png(OUT + "/regions.png")
	var meta := {"name": "Terrain Lab", "size_m": [N, N], "spawn_m": [130, 150],
		"regions": {"1": "Lab Lake", "2": "Lab River"}}
	var f := FileAccess.open(OUT + "/world.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(meta, "  "))
	f.close()
	print("dev_terrain written")
	get_tree().quit()


func _dist_poly(p: Vector2, poly: Array) -> float:
	var best := INF
	for i in poly.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[i], poly[i + 1])))
	return best
