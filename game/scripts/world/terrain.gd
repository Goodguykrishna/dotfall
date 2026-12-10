class_name Terrain
extends RefCounted
## Terrain data for one world (docs/architecture.md §5, docs/world-lumen.md).
## terrain.png: R water depth, G path, B sand; m_per_px metres per pixel; bilinear.
## biome.png (optional): R biome id, G tree density, B cliff (>=0.5 impassable); nearest.
## regions.png: R = region id; nearest, any resolution. Missing files -> flat grass.

const DOTS_PER_M := 8.0
const DEEP := 0.35
const BIOME_MAP_COL := {
	1: Color(0.45, 0.6, 0.38), 2: Color(0.36, 0.52, 0.42), 3: Color(0.55, 0.6, 0.42), 4: Color(0.88, 0.82, 0.62),
	5: Color(0.72, 0.55, 0.32), 6: Color(0.9, 0.92, 0.94), 7: Color(0.7, 0.7, 0.68), 8: Color(0.62, 0.6, 0.5),
	9: Color(0.32, 0.26, 0.36), 10: Color(0.78, 0.72, 0.48), 11: Color(0.82, 0.74, 0.58),
}

var terrain_img: Image
var biome_img: Image
var regions_img: Image
var m_per_px := 1.0
var size_m := Vector2(500, 500)
var decks: Array = []  # nodes in group "walkable_deck" (docks, bridges) currently loaded
var _tex: ImageTexture
var _biome_tex: ImageTexture


func load_from(dir: String, world_size_m := Vector2(500, 500), mpp := 1.0) -> void:
	size_m = world_size_m
	m_per_px = mpp
	terrain_img = _load_png(dir + "/terrain.png")
	if terrain_img == null:
		terrain_img = Image.create(int(size_m.x / m_per_px), int(size_m.y / m_per_px), false, Image.FORMAT_RGBA8)
		terrain_img.fill(Color(0, 0, 0, 1))
	terrain_img.convert(Image.FORMAT_RGBA8)
	biome_img = _load_png(dir + "/biome.png")
	if biome_img:
		biome_img.convert(Image.FORMAT_RGBA8)
	regions_img = _load_png(dir + "/regions.png")


func _load_png(path: String) -> Image:
	if not FileAccess.file_exists(path):
		return null
	var img := Image.new()
	return img if img.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK else null


func _sample(pos_dots: Vector2) -> Color:
	var p := pos_dots / DOTS_PER_M / m_per_px - Vector2(0.5, 0.5)
	var w := terrain_img.get_width()
	var h := terrain_img.get_height()
	var x0 := clampi(int(floor(p.x)), 0, w - 1)
	var y0 := clampi(int(floor(p.y)), 0, h - 1)
	var x1 := mini(x0 + 1, w - 1)
	var y1 := mini(y0 + 1, h - 1)
	var f := Vector2(clampf(p.x - floor(p.x), 0, 1), clampf(p.y - floor(p.y), 0, 1))
	var top := terrain_img.get_pixel(x0, y0).lerp(terrain_img.get_pixel(x1, y0), f.x)
	var bot := terrain_img.get_pixel(x0, y1).lerp(terrain_img.get_pixel(x1, y1), f.x)
	return top.lerp(bot, f.y)


## Biome texel at a point: r = id/255, g = trees, b = cliff. Zero if no biome map.
func biome(pos_dots: Vector2) -> Color:
	if biome_img == null:
		return Color(0, 0, 0, 1)
	var p := Vector2i(pos_dots / DOTS_PER_M / m_per_px)
	p = p.clamp(Vector2i.ZERO, Vector2i(biome_img.get_width() - 1, biome_img.get_height() - 1))
	return biome_img.get_pixel(p.x, p.y)


func biome_id(pos_dots: Vector2) -> int:
	return roundi(biome(pos_dots).r * 255.0)


func water_depth(pos_dots: Vector2) -> float:
	return _sample(pos_dots).r


func path_amount(pos_dots: Vector2) -> float:
	return _sample(pos_dots).g


func on_deck(pos_dots: Vector2) -> bool:
	for d in decks:
		if is_instance_valid(d) and d.covers(pos_dots):
			return true
	return false


func is_blocked(pos_dots: Vector2) -> bool:
	if biome_img and biome(pos_dots).b >= 0.5:
		return true  # cliff
	return water_depth(pos_dots) > DEEP and not GameState.is_frozen() and not on_deck(pos_dots)


func region_at(pos_dots: Vector2) -> int:
	if regions_img == null:
		return 0
	var m := pos_dots / DOTS_PER_M
	var p := Vector2i(m / size_m * Vector2(regions_img.get_width(), regions_img.get_height()))
	if p.x < 0 or p.y < 0 or p.x >= regions_img.get_width() or p.y >= regions_img.get_height():
		return 0
	return roundi(regions_img.get_pixel(p.x, p.y).r * 255.0)


func biome_texture() -> ImageTexture:
	if _biome_tex == null and biome_img:
		_biome_tex = ImageTexture.create_from_image(biome_img)
	return _biome_tex


func terrain_texture() -> ImageTexture:
	if _tex == null:
		_tex = ImageTexture.create_from_image(terrain_img)
	return _tex


func build_map_image() -> Image:
	# Paper-map style: parchment land with grain, sand, inked paths, inked shoreline,
	# water in depth tones with a contour where it turns deep. Works on raw bytes (fast).
	var t_img := terrain_img
	if t_img.get_width() > 1000:  # map image is at most 1000 px across
		t_img = terrain_img.duplicate()
		t_img.resize(1000, int(1000.0 * terrain_img.get_height() / terrain_img.get_width()), Image.INTERPOLATE_BILINEAR)
	var w := t_img.get_width()
	var h := t_img.get_height()
	var src := t_img.get_data()
	var bio: PackedByteArray = PackedByteArray()
	if biome_img:
		var b_img := biome_img.duplicate()
		b_img.resize(w, h, Image.INTERPOLATE_NEAREST)
		bio = b_img.get_data()
	var grain := FastNoiseLite.new()
	grain.frequency = 0.04
	var grain_img := grain.get_image(w, h)
	var g := grain_img.get_data()
	var gstep := g.size() / (w * h)
	var out := PackedByteArray()
	out.resize(w * h * 3)
	var ink := Color(0.22, 0.2, 0.17)
	for y in h:
		for x in w:
			var i := y * w + x
			var r := src[i * 4] / 255.0
			var pg := src[i * 4 + 1] / 255.0
			var sb := src[i * 4 + 2] / 255.0
			var n := g[i * gstep] / 255.0
			var col := Color(0.66, 0.72, 0.5).lerp(Color(0.8, 0.8, 0.6), n)
			if not bio.is_empty():
				var bid: int = bio[i * 4]
				col = col.lerp(BIOME_MAP_COL.get(bid, col), 0.6)
				col = col.lerp(col * 0.78, bio[i * 4 + 1] / 255.0 * 0.6)  # forest density
				if bio[i * 4 + 2] >= 128:
					col = Color(0.5, 0.47, 0.42).lerp(Color(0.62, 0.6, 0.55), n)  # cliffs
			col = col.lerp(Color(0.92, 0.85, 0.64), sb * 0.85)
			col = col.lerp(Color(0.62, 0.48, 0.32), smoothstep(0.35, 0.6, pg))
			if r > 0.06:
				var wc := Color(0.56, 0.76, 0.78).lerp(Color(0.3, 0.52, 0.66), smoothstep(0.25, 0.45, r))
				wc = wc.lerp(Color(0.17, 0.34, 0.5), smoothstep(0.5, 1.0, r))
				col = wc.lerp(wc * 1.08, n)
			# isolines by neighbour compare: shoreline (ink) and deep edge (dark blue)
			var rr := src[(y * w + mini(x + 1, w - 1)) * 4] / 255.0
			var rd := src[(mini(y + 1, h - 1) * w + x) * 4] / 255.0
			if (r > 0.06) != (rr > 0.06) or (r > 0.06) != (rd > 0.06):
				col = col.lerp(ink, 0.8)
			elif (r > 0.35) != (rr > 0.35) or (r > 0.35) != (rd > 0.35):
				col = col.lerp(Color(0.12, 0.25, 0.4), 0.6)
			elif r > 0.06 and r < 0.3 and (x + y * 2) % 7 == 0 and n > 0.5:
				col = col.lerp(Color(0.85, 0.95, 0.95), 0.5)  # light ripple marks in shallows
			# vignette: aged paper edges
			var e := minf(minf(x, w - 1 - x), minf(y, h - 1 - y)) / 30.0
			col = col.lerp(Color(0.45, 0.38, 0.26), (1.0 - clampf(e, 0.0, 1.0)) * 0.45)
			out[i * 3] = int(clampf(col.r, 0.0, 1.0) * 255.0)
			out[i * 3 + 1] = int(clampf(col.g, 0.0, 1.0) * 255.0)
			out[i * 3 + 2] = int(clampf(col.b, 0.0, 1.0) * 255.0)
	return Image.create_from_data(w, h, false, Image.FORMAT_RGB8, out)
