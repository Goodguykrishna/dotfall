extends RefCounted
## Procedural pixel-art bakery for world objects (docs/architecture.md §8).
## Each (type, variant) is baked once, on first use, into textures:
##   main   RGBA  wood / stone colour, lit from the top-left; alpha = solid
##   leaf   RGBA  r = light 0..1, g = season thinning threshold, b = kind, a = mask
##                kind 0 crown leaf, 1/3 special (berry, flower, cattail),
##                2/3 ground grass, 1 hanging strand (willow)
##   shadow RG    r = contact shadow, g = canopy shadow (thins with the leaves)
## and animated by shaders/objects/nature.gdshader from the wind/season globals.
## Trees are grown as a structure: roots -> trunk -> branches -> twigs, and leaf
## clusters sit on the branch ends, so every leaf mass is attached to wood.

const NatureShader := preload("res://shaders/objects/nature.gdshader")
const ShadowShader := preload("res://shaders/objects/shadow.gdshader")

const KIND_LEAF := 0.0
const KIND_SPECIAL := 1.0 / 3.0
const KIND_GRASS := 2.0 / 3.0
const KIND_STRAND := 1.0
const LV := Vector3(-0.55, -0.62, 0.56)  # light from top-left, towards the viewer

const VARIANTS := {
	"tree_willow": 6, "tree_oak": 8, "tree_pine": 8, "bush": 8, "bush_berry": 4,
	"rock": 8, "boulder": 6, "reeds": 6, "flowers": 8, "grass_tuft": 8, "stump": 4,
	"shrine": 1, "shard": 1, "chest": 1, "sign": 2,
}

static var _cache := {}


static func variants(kind: String) -> int:
	return VARIANTS.get(kind, 1)


static func get_baked(kind: String, variant: int) -> Dictionary:
	var key := "%s:%d" % [kind, variant]
	if not _cache.has(key):
		_cache[key] = _bake(kind, variant)
	return _cache[key]


# --- canvas ------------------------------------------------------------------

class Canvas:
	var w: int
	var h: int
	var bx: int  # ground-contact point (node origin) in canvas pixels
	var by: int
	var seed: int
	var wood := PackedColorArray()
	var depth := PackedFloat32Array()
	var leaf := PackedColorArray()
	var shad := PackedColorArray()

	func _init(w_: int, h_: int, bx_: int, by_: int, seed_: int) -> void:
		w = w_
		h = h_
		bx = bx_
		by = by_
		seed = seed_
		for arr in [wood, leaf, shad]:
			arr.resize(w * h)
			arr.fill(Color(0, 0, 0, 0))
		depth.resize(w * h)

	static func h2(x: int, y: int, s: int) -> float:
		var n: int = x * 374761393 + y * 668265263 + s * 1442695041
		n = (n ^ (n >> 13)) * 1274126177
		n = n ^ (n >> 16)
		return float(n & 0xffff) / 65535.0

	func idx(x: int, y: int) -> int:
		if x < 0 or y < 0 or x >= w or y >= h:
			return -1
		return y * w + x

	func local(x: int, y: int) -> Vector2:
		return Vector2(x + 0.5 - bx, y + 0.5 - by)

	func has_leaf(x: int, y: int) -> bool:
		var i := idx(x, y)
		return i >= 0 and leaf[i].a > 0.0

	## Tapered round limb from a to b (local coords), cylinder-shaded, bark streaks.
	## A pixel nearer a limb's axis wins, so branches grow out of the trunk's side.
	func seg(a: Vector2, b: Vector2, r0: float, r1: float, col: Color, bark := 0.3) -> void:
		var rm := maxf(r0, r1) + 1.0
		var ab := b - a
		var ll := maxf(ab.length_squared(), 0.0001)
		var dirn := ab.normalized() if ab.length() > 0.01 else Vector2.UP
		var perp := Vector2(-dirn.y, dirn.x)
		for y in range(maxi(0, int(floor(minf(a.y, b.y) - rm)) + by), mini(h, int(ceil(maxf(a.y, b.y) + rm)) + by + 1)):
			for x in range(maxi(0, int(floor(minf(a.x, b.x) - rm)) + bx), mini(w, int(ceil(maxf(a.x, b.x) + rm)) + bx + 1)):
				var p := local(x, y)
				var t := clampf((p - a).dot(ab) / ll, 0.0, 1.0)
				var c := a + ab * t
				var r := lerpf(r0, r1, t)
				var rr := maxf(r, 0.72)
				var d := p.distance_to(c)
				if d > rr:
					continue
				var n := (p - c) / rr
				var nz := sqrt(maxf(0.0, 1.0 - n.length_squared()))
				var i := y * w + x
				if wood[i].a > 0.0 and nz < depth[i]:
					continue
				depth[i] = nz
				var lit := n.x * LV.x + n.y * LV.y + nz * LV.z
				var s := clampf(0.42 + 0.72 * lit, 0.2, 1.2)
				if r > 1.3:
					var across := (p - c).dot(perp)
					var along := (p - a).dot(dirn)
					if h2(int(floor(across + r)), int(floor(along / 3.0)), seed) < bark:
						s *= 0.74
				wood[i] = Color(col.r * s, col.g * s, col.b * s, 1.0)

	func put_wood(x: int, y: int, col: Color) -> void:
		var i := idx(x, y)
		if i >= 0:
			wood[i] = Color(col.r, col.g, col.b, 1.0)
			depth[i] = 2.0

	func put_leaf_l(p: Vector2, light: float, thresh: float, kind: float) -> void:
		var i := idx(int(floor(p.x + bx)), int(floor(p.y + by)))
		if i >= 0:
			leaf[i] = Color(clampf(light, 0.0, 1.0), clampf(thresh, 0.0, 1.0), kind, 1.0)

	## Leaf cluster: ragged ellipse, sphere-shaded (bright top-left, dark bottom-right).
	func blob(c: Vector2, rx: float, ry: float, crand: float, kind := KIND_LEAF, rag := 0.3) -> void:
		for y in range(maxi(0, int(floor(c.y - ry - 1)) + by), mini(h, int(ceil(c.y + ry + 1)) + by + 1)):
			for x in range(maxi(0, int(floor(c.x - rx - 1)) + bx), mini(w, int(ceil(c.x + rx + 1)) + bx + 1)):
				var p := local(x, y)
				var dx := (p.x - c.x) / rx
				var dy := (p.y - c.y) / ry
				var q := dx * dx + dy * dy
				if q > 1.0 - rag * h2(x, y, seed + 7):
					continue
				var nz := sqrt(maxf(0.0, 1.0 - q))
				var lit := dx * LV.x + dy * LV.y + nz * LV.z
				var dapple := -0.18 if h2(x, y, seed + 11) < 0.1 else 0.0
				leaf[y * w + x] = Color(clampf(0.5 + 0.55 * lit + dapple, 0.0, 1.0),
					clampf(crand * 0.78 + h2(x, y, seed + 3) * 0.2, 0.0, 0.99), kind, 1.0)

	func carve(c: Vector2, r: float) -> void:
		for y in range(int(c.y - r - 1) + by, int(c.y + r + 2) + by):
			for x in range(int(c.x - r - 1) + bx, int(c.x + r + 2) + bx):
				var i := idx(x, y)
				if i >= 0 and local(x, y).distance_to(c) < r - 0.6 * h2(x, y, seed + 5):
					leaf[i] = Color(0, 0, 0, 0)

	## Remove lone leaf pixels and fill pinholes so masses read as one piece.
	func clean_leaves() -> void:
		for _pass in 2:
			var out := leaf.duplicate()
			for y in h:
				for x in w:
					var i := y * w + x
					if leaf[i].a > 0.0 and leaf[i].b > 0.9:
						continue
					var nb := 0
					var src := -1
					for o in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]:
						var j := idx(x + o.x, y + o.y)
						if j >= 0 and leaf[j].a > 0.0 and leaf[j].b < 0.9:
							nb += 1
							src = j
					if leaf[i].a > 0.0 and nb <= 1:
						out[i] = Color(0, 0, 0, 0)
					elif leaf[i].a == 0.0 and nb >= 3:
						out[i] = leaf[src]
			leaf = out

	## Whole-crown light: lit rim on the top-left silhouette, darker interior and
	## underside, on top of each cluster's own shading.
	func shade_leaves(top: float, bot: float, rim := 0.22, ao := 0.22) -> void:
		var out := leaf.duplicate()
		for y in h:
			for x in w:
				var i := y * w + x
				var lf := leaf[i]
				if lf.a == 0.0 or lf.b > 0.5:
					continue
				var inner := 5
				for o in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]:
					for k in range(1, 6):
						if not has_leaf(x + o.x * k, y + o.y * k):
							inner = mini(inner, k)
							break
				var gy := clampf((local(x, y).y - top) / maxf(1.0, bot - top), 0.0, 1.0)
				var l := lf.r * 0.62 + (1.0 - gy) * 0.38
				if not has_leaf(x, y - 1) or not has_leaf(x - 1, y):
					l += rim
				elif not has_leaf(x - 1, y - 2) or not has_leaf(x - 2, y - 1):
					l += rim * 0.4
				if not has_leaf(x, y + 1) or not has_leaf(x + 1, y):
					l -= 0.1
				l -= ao * clampf((inner - 2) / 3.0, 0.0, 1.0)
				out[i] = Color(clampf(l, 0.0, 1.0), lf.g, lf.b, lf.a)
		leaf = out

	## Wood that sits in the grass is shaded darker.
	func ground_dark() -> void:
		for y in range(maxi(0, by - 2), h):
			for x in w:
				var i := y * w + x
				if wood[i].a > 0.0:
					var k := 0.78 if y < by else 0.62
					wood[i] = Color(wood[i].r * k, wood[i].g * k, wood[i].b * k, 1.0)

	func shadow(c: Vector2, rx: float, ry: float, ch: int, strength: float, rag := 0.25) -> void:
		for y in range(maxi(0, int(c.y - ry - 1) + by), mini(h, int(c.y + ry + 2) + by)):
			for x in range(maxi(0, int(c.x - rx - 1) + bx), mini(w, int(c.x + rx + 2) + bx)):
				var p := local(x, y)
				var dx := (p.x - c.x) / rx
				var dy := (p.y - c.y) / ry
				var q := dx * dx + dy * dy + rag * (h2(x, y, seed + 9) - 0.5)
				if q >= 1.0:
					continue
				var a := strength * clampf((1.0 - q) / 0.45, 0.0, 1.0)
				var i := y * w + x
				var s := shad[i]
				if ch == 0:
					s.r = maxf(s.r, a)
				else:
					s.g = maxf(s.g, a)
				s.a = 1.0
				shad[i] = s


# --- bake dispatch -----------------------------------------------------------

static func _bake(kind: String, v: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind) * 31 + v * 7919 + 17
	var sd := rng.randi() % 100000
	match kind:
		"tree_oak":
			return _oak(rng, sd, v)
		"tree_willow":
			return _willow(rng, sd, v)
		"tree_pine":
			return _pine(rng, sd, v)
		"bush", "bush_berry":
			return _bush(rng, sd, kind == "bush_berry")
		"rock":
			return _rock(rng, sd, false)
		"boulder":
			return _rock(rng, sd, true)
		"reeds":
			return _reeds(rng, sd)
		"flowers":
			return _flowers(rng, sd, v)
		"grass_tuft":
			return _tuft(rng, sd)
		"stump":
			return _stump(rng, sd)
		"shrine":
			return _shrine(rng, sd)
		"shard":
			return _shard(sd)
		"chest":
			return _chest(sd)
		"sign":
			return _sign(rng, sd, v)
	return {}


static func _img(arr: PackedColorArray, w: int, rect: Rect2i) -> ImageTexture:
	var img := Image.create(rect.size.x, rect.size.y, false, Image.FORMAT_RGBA8)
	for y in rect.size.y:
		for x in rect.size.x:
			img.set_pixel(x, y, arr[(y + rect.position.y) * w + x + rect.position.x])
	return ImageTexture.create_from_image(img)


static func _bounds(arr: PackedColorArray, w: int, h: int) -> Rect2i:
	var x0 := w
	var y0 := h
	var x1 := -1
	var y1 := -1
	for y in h:
		for x in w:
			if arr[y * w + x].a > 0.0:
				x0 = mini(x0, x)
				x1 = maxi(x1, x)
				y0 = mini(y0, y)
				y1 = maxi(y1, y)
	if x1 < 0:
		return Rect2i()
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)


## Crops the canvas, builds textures and the shared materials for one variant.
## p: sway_amp, sway_h, strand_top (canvas row), leaf_mode, leaf_tint, whip,
##    special_a/b, special_vis, blossom, snow_depth, solid, margin, nocrop.
static func _finish(c: Canvas, p: Dictionary) -> Dictionary:
	var rect := Rect2i(0, 0, c.w, c.h)
	if not p.get("nocrop", false):
		var both := c.wood.duplicate()
		for i in both.size():
			if c.leaf[i].a > 0.0:
				both[i] = c.leaf[i]
		var b := _bounds(both, c.w, c.h)
		var m: int = p.get("margin", 2)
		rect = Rect2i(Vector2i(maxi(0, b.position.x - m), maxi(0, b.position.y - 3)), Vector2i.ZERO)
		rect.end = Vector2i(mini(c.w, b.end.x + m), mini(c.h, b.end.y + 1))
	var has_leaf := false
	for col in c.leaf:
		if col.a > 0.0:
			has_leaf = true
			break
	var base_px := Vector2(c.bx - rect.position.x, c.by - rect.position.y)
	var mat := ShaderMaterial.new()
	mat.shader = NatureShader
	var leaf_tex: Texture2D
	if has_leaf:
		leaf_tex = _img(c.leaf, c.w, rect)
	else:
		leaf_tex = ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	mat.set_shader_parameter("leaf_tex", leaf_tex)
	mat.set_shader_parameter("base_px", base_px)
	mat.set_shader_parameter("sway_amp", p.get("sway_amp", 0.0))
	mat.set_shader_parameter("sway_h", p.get("sway_h", 64.0))
	mat.set_shader_parameter("strand_top", p.get("strand_top", -1.0) - rect.position.y if p.has("strand_top") else -1.0)
	mat.set_shader_parameter("leaf_mode", p.get("leaf_mode", 0.0))
	mat.set_shader_parameter("leaf_tint", p.get("leaf_tint", Vector3.ONE))
	mat.set_shader_parameter("whip_color", p.get("whip", Vector3(0.55, 0.5, 0.25)))
	mat.set_shader_parameter("special_a", p.get("special_a", Vector3(0.6, 0.05, 0.08)))
	mat.set_shader_parameter("special_b", p.get("special_b", Vector3(1.0, 0.3, 0.25)))
	mat.set_shader_parameter("special_vis", p.get("special_vis", Vector4(1, 1, 0, 0)))
	mat.set_shader_parameter("blossom", p.get("blossom", 0.0))
	mat.set_shader_parameter("snow_depth", p.get("snow_depth", 2.0))
	var main_tex := _img(c.wood, c.w, rect)
	# shader samples wood via a uniform too (can't mix TEXTURE and uniforms in one helper)
	mat.set_shader_parameter("wood_tex", main_tex)
	var out := {
		"main": main_tex, "leaf": leaf_tex, "material": mat,
		"offset": -base_px, "solid": p.get("solid", 0.0), "rect": rect, "canvas": c,
	}
	var sb := _bounds(c.shad, c.w, c.h)
	if sb.size.x > 0:
		var smat := ShaderMaterial.new()
		smat.shader = ShadowShader
		smat.set_shader_parameter("leaf_mode", p.get("leaf_mode", 0.0))
		out["shadow"] = _img(c.shad, c.w, sb)
		out["shadow_offset"] = Vector2(sb.position.x - c.bx, sb.position.y - c.by)
		out["shadow_material"] = smat
	return out


# --- shared tree parts ---------------------------------------------------------

static func _roots(c: Canvas, rng: RandomNumberGenerator, r0: float, col: Color, n: int) -> void:
	for i in n:
		var side := -1.0 if i % 2 == 0 else 1.0
		var reach := (r0 + 2.5 + i * 0.9) * rng.randf_range(0.85, 1.15)
		var a := Vector2(side * r0 * 0.3, -r0 * 0.9)
		var e := Vector2(side * reach, rng.randf_range(0.2, 1.8))
		var m := a.lerp(e, 0.5) + Vector2(0, -0.6)
		c.seg(a, m, r0 * 0.6, r0 * 0.38, col)
		c.seg(m, e, r0 * 0.38, 0.55, col)
	# one root running towards the viewer
	c.seg(Vector2(0, -r0 * 0.6), Vector2(rng.randf_range(-1.5, 1.5), 1.6), r0 * 0.55, 0.9, col)


static func _grass(c: Canvas, rng: RandomNumberGenerator, x0: float, x1: float, n: int, hmin := 2, hmax := 4) -> void:
	for i in n:
		var x := rng.randf_range(x0, x1)
		var hh := rng.randi_range(hmin, hmax)
		var lean := rng.randf_range(-0.35, 0.35)
		var gy := rng.randf_range(0.2, 1.8)
		for k in hh:
			c.put_leaf_l(Vector2(x + lean * k, gy - k - 0.5), 0.3 + 0.6 * k / float(hh), 0.5, KIND_GRASS)


static func _twigs(c: Canvas, rng: RandomNumberGenerator, p: Vector2, ang: float, n: int, col: Color, lmin := 3.0, lmax := 6.0) -> void:
	for k in n:
		var a := ang + rng.randf_range(-0.9, 0.9)
		var l := rng.randf_range(lmin, lmax)
		var m := p + Vector2(sin(a), -cos(a)) * l * 0.55
		var a2 := a + rng.randf_range(-0.4, 0.4)
		c.seg(p, m, 0.6, 0.5, col, 0.0)
		c.seg(m, m + Vector2(sin(a2), -cos(a2)) * l * 0.45, 0.5, 0.4, col, 0.0)


## Grows a limb and its sub-branches; collects [end, angle, depth] anchors.
static func _branch(c: Canvas, rng: RandomNumberGenerator, p: Vector2, ang: float, length: float, r: float,
		depth: int, col: Color, anchors: Array, spread: float, droop := 0.0) -> void:
	var dir := Vector2(sin(ang), -cos(ang))
	var ang2 := clampf(ang + rng.randf_range(-0.25, 0.25) + droop * signf(ang), -2.2, 2.2)
	var m := p + dir * length * 0.5
	var e := m + Vector2(sin(ang2), -cos(ang2)) * length * 0.5
	c.seg(p, m, r, r * 0.82, col)
	c.seg(m, e, r * 0.82, r * 0.64, col)
	anchors.append([e, ang2, depth])
	if depth == 0:
		return
	anchors.append([m, ang, depth + 10])  # mid-branch fill point
	for k in 2:
		var side := 1.0 if k == 0 else -1.0
		var na := clampf(ang2 + side * spread * rng.randf_range(0.6, 1.25), -1.5 - droop, 1.5 + droop)
		var start := m.lerp(e, rng.randf_range(0.45, 0.85)) if k == 0 else e
		_branch(c, rng, start, na, length * rng.randf_range(0.62, 0.74), r * 0.64, depth - 1, col, anchors, spread, droop)


static func _anchor_box(anchors: Array) -> Rect2:
	var r := Rect2(anchors[0][0], Vector2.ZERO)
	for a in anchors:
		r = r.expand(a[0])
	return r


# --- trees -------------------------------------------------------------------

static func _oak(rng: RandomNumberGenerator, sd: int, v: int) -> Dictionary:
	var c := Canvas.new(120, 104, 60, 94, sd)
	var H := rng.randf_range(60.0, 76.0)
	var r0 := rng.randf_range(3.0, 3.7)
	var bark := Color(0.40, 0.29, 0.20)
	var trunk_h := H * rng.randf_range(0.34, 0.42)
	var lean := rng.randf_range(-3.0, 3.0)
	var top := Vector2(lean, -trunk_h)
	var mid := Vector2(lean * 0.35 + rng.randf_range(-1.0, 1.0), -trunk_h * 0.5)
	_roots(c, rng, r0, bark, 4)
	c.seg(Vector2(0, 0), Vector2(0, -3), r0 * 1.3, r0, bark)
	c.seg(Vector2(0, -2), mid, r0, r0 * 0.86, bark)
	c.seg(mid, top, r0 * 0.86, r0 * 0.72, bark)
	var anchors := []
	var n := rng.randi_range(3, 4)
	var limb := bark.lightened(0.06)
	for i in n:
		var a := lerpf(-1.0, 1.0, float(i) / (n - 1)) + rng.randf_range(-0.15, 0.15)
		var start := mid.lerp(top, rng.randf_range(0.55, 0.9)) if absf(a) > 0.6 else top
		_branch(c, rng, start, a, H * 0.2 * rng.randf_range(0.85, 1.1), r0 * 0.6, 2, limb, anchors, 0.5)
	for a in anchors:
		if a[2] == 0:
			_twigs(c, rng, a[0], a[1], 3, limb.lightened(0.1))
	c.ground_dark()
	var box := _anchor_box(anchors)
	var cc := box.get_center()
	# back mass, then clusters top-to-bottom so lower ones overlap the ones above
	c.blob(cc + Vector2(0, 1), box.size.x * 0.5 + 2.0, box.size.y * 0.5 + 2.0, rng.randf_range(0.1, 0.4))
	anchors.sort_custom(func(p, q): return p[0].y < q[0].y)
	for a in anchors:
		var big: bool = a[2] == 0
		c.blob(a[0] + Vector2(rng.randf_range(-1, 1), -1.5), rng.randf_range(6.0, 8.5) if big else 6.0,
			rng.randf_range(5.0, 6.5) if big else 5.0, rng.randf())
	# gaps where the main limbs show through
	for a in anchors:
		if a[2] == 11 and rng.randf() < 0.5:
			c.carve(a[0] + Vector2(0, 1), 2.4)
	c.clean_leaves()
	c.shade_leaves(box.position.y - 8.0, box.end.y + 6.0)
	_grass(c, rng, -r0 - 6, r0 + 6, 7)
	var crown_w := box.size.x + 16.0
	c.shadow(Vector2(1.5, 0.5), r0 * 2.6, r0 * 1.1, 0, 0.85)
	c.shadow(Vector2(crown_w * 0.18 + 2, 3.0), crown_w * 0.58, crown_w * 0.3, 1, 0.8, 0.35)
	return _finish(c, {"sway_amp": 2.0, "sway_h": H, "leaf_mode": 0.0, "margin": 6,
		"blossom": 0.3 if v >= 6 else 0.04, "solid": r0 + 0.5})


static func _willow(rng: RandomNumberGenerator, sd: int, _v: int) -> Dictionary:
	var c := Canvas.new(140, 104, 70, 94, sd)
	var H := rng.randf_range(62.0, 80.0)
	var r0 := rng.randf_range(3.4, 4.2)
	var bark := Color(0.38, 0.33, 0.26)
	var trunk_h := H * rng.randf_range(0.30, 0.36)
	var lean := rng.randf_range(-4.0, 4.0)
	var top := Vector2(lean, -trunk_h)
	var mid := Vector2(lean * 0.3 + rng.randf_range(-1.5, 1.5), -trunk_h * 0.5)
	_roots(c, rng, r0, bark, 5)
	c.seg(Vector2(0, 0), Vector2(0, -3), r0 * 1.35, r0, bark)
	c.seg(Vector2(0, -2), mid, r0, r0 * 0.9, bark)
	c.seg(mid, top, r0 * 0.9, r0 * 0.75, bark)
	var anchors := []
	var n := rng.randi_range(4, 5)
	var limb := bark.lightened(0.05)
	for i in n:
		var a := lerpf(-1.25, 1.25, float(i) / (n - 1)) + rng.randf_range(-0.12, 0.12)
		_branch(c, rng, top.lerp(mid, rng.randf_range(0.0, 0.3)), a, H * 0.24 * rng.randf_range(0.9, 1.1),
			r0 * 0.58, 2, limb, anchors, 0.45, 0.25)
	for a in anchors:
		if a[2] == 0:
			_twigs(c, rng, a[0], a[1] * 1.2, 2, limb.lightened(0.1), 2.0, 4.0)
	c.ground_dark()
	var box := _anchor_box(anchors)
	var cc := box.get_center()
	c.blob(cc + Vector2(0, 0), box.size.x * 0.5 + 1.0, box.size.y * 0.5 + 2.0, rng.randf_range(0.1, 0.4))
	anchors.sort_custom(func(p, q): return p[0].y < q[0].y)
	for a in anchors:
		c.blob(a[0] + Vector2(0, -0.5), rng.randf_range(6.5, 8.5), rng.randf_range(4.0, 5.5), rng.randf())
	c.clean_leaves()
	c.shade_leaves(box.position.y - 6.0, box.end.y + 4.0)
	# hanging curtain: strands start inside the crown's underside and hang down
	var half := box.size.x * 0.5 + 8.0
	var strand_top := c.h
	for x in c.w:
		var low := -1
		for y in range(c.by - 4, -1, -1):
			if c.leaf[y * c.w + x].a > 0.0:
				low = y
				break
		if low < 0:
			continue
		var lx := x + 0.5 - c.bx
		var dx := absf(lx - cc.x)
		var prob := 0.3 if absf(lx) < r0 + 2.0 else 0.85
		if rng.randf() > prob:
			continue
		var start := low - rng.randi_range(1, 3)
		var room := float(c.by - 4 - start)
		var length := int(room * rng.randf_range(0.5, 0.85) * (0.65 + 0.35 * clampf(dx / half, 0.0, 1.0)))
		var crand := rng.randf()
		var sgn := signf(lx - cc.x)
		strand_top = mini(strand_top, start)
		for k in length:
			var f := float(k) / maxf(1.0, length)
			var px := lx + sgn * f * f * 1.5
			var bead := Canvas.h2(x, k, sd + 21) > 0.28
			var lt := 0.78 - f * 0.4 + 0.2 * Canvas.h2(x, 0, sd) - (0.12 if lx > cc.x else 0.0)
			c.put_leaf_l(Vector2(px, start + k + 0.5 - c.by), lt, crand * 0.8 + 0.19 * Canvas.h2(x, k, sd) if bead else 1.0, KIND_STRAND)
	_grass(c, rng, -r0 - 7, r0 + 7, 8)
	var crown_w := box.size.x + 18.0
	c.shadow(Vector2(1.5, 0.5), r0 * 2.6, r0 * 1.1, 0, 0.85)
	c.shadow(Vector2(crown_w * 0.16 + 2, 3.0), crown_w * 0.6, crown_w * 0.28, 1, 0.8, 0.35)
	return _finish(c, {"sway_amp": 2.0, "sway_h": H, "strand_top": float(strand_top), "leaf_mode": 0.0,
		"leaf_tint": Vector3(1.08, 1.06, 0.8), "whip": Vector3(0.62, 0.56, 0.26), "margin": 9,
		"blossom": 0.0, "solid": r0 + 0.5})


static func _pine(rng: RandomNumberGenerator, sd: int, _v: int) -> Dictionary:
	var c := Canvas.new(80, 108, 40, 100, sd)
	var H := rng.randf_range(66.0, 90.0)
	var r0 := rng.randf_range(2.6, 3.2)
	var bark := Color(0.40, 0.25, 0.17)
	_roots(c, rng, r0, bark, 4)
	c.seg(Vector2(0, 0), Vector2(0, -3), r0 * 1.3, r0, bark)
	c.seg(Vector2(0, -2), Vector2(0, -H * 0.6), r0, r0 * 0.55, bark)
	c.seg(Vector2(0, -H * 0.6), Vector2(0, -H + 2), r0 * 0.55, 0.5, bark)
	var tiers := rng.randi_range(6, 8)
	var lowest := H * rng.randf_range(0.2, 0.26)
	var wmax := H * rng.randf_range(0.25, 0.3)
	# boughs bottom-up: each tier's upper part overlaps the skirt of the one below
	for i in tiers:
		var f := float(i) / (tiers - 1)
		var ty := -lerpf(lowest, H - 6.0, f)
		var wd := lerpf(wmax, 4.0, pow(f, 0.85)) * rng.randf_range(0.9, 1.1)
		var cr := rng.randf()
		# visible bough wood under the skirt
		for s in [-1.0, 1.0]:
			c.seg(Vector2(0, ty), Vector2(s * wd * 0.8, ty + wd * 0.42), maxf(0.6, 1.4 - f), 0.5, bark.lightened(0.05), 0.0)
		for y in range(int(ty - 6) + c.by, int(ty + wd * 0.55 + 5) + c.by):
			for x in range(int(-wd - 1) + c.bx, int(wd + 2) + c.bx):
				var i2 := c.idx(x, y)
				if i2 < 0:
					continue
				var p := c.local(x, y)
				var u := absf(p.x) / wd
				if u > 1.0:
					continue
				var yc := ty + u * wd * 0.42
				var th := lerpf(4.2, 1.6, u) + 0.9 * (Canvas.h2(x, 0, sd + i) - 0.5)
				var scal := 0.9 * absf(sin(p.x * 1.1 + i))
				if p.y < yc - th * 0.75 - (1.0 - u) * 1.5 or p.y > yc + th + scal:
					continue
				var v := clampf((p.y - (yc - th)) / (2.0 * th), 0.0, 1.0)
				var lt := 1.0 - v * 0.85 - p.x / wd * 0.18 + 0.12 * (Canvas.h2(x, y >> 1, sd) - 0.5)
				c.leaf[i2] = Color(clampf(lt, 0.0, 1.0), cr * 0.8 + 0.1, KIND_LEAF, 1.0)
	c.clean_leaves()
	_grass(c, rng, -r0 - 5, r0 + 5, 6)
	c.ground_dark()
	c.shadow(Vector2(1.5, 0.5), r0 * 2.6, r0 * 1.1, 0, 0.85)
	c.shadow(Vector2(wmax * 0.3 + 2, 3.0), wmax * 1.0, wmax * 0.5, 1, 0.75, 0.35)
	return _finish(c, {"sway_amp": 1.4, "sway_h": H, "leaf_mode": 1.0, "margin": 5,
		"leaf_tint": Vector3(0.75, 0.9, 0.92), "solid": r0 + 0.5})


# --- small plants --------------------------------------------------------------

static func _bush(rng: RandomNumberGenerator, sd: int, berries: bool) -> Dictionary:
	var c := Canvas.new(44, 32, 22, 26, sd)
	var bw := rng.randf_range(8.0, 11.0)
	var bh := rng.randf_range(12.0, 16.0)
	var wood := Color(0.36, 0.26, 0.18)
	var anchors := []
	for i in 5:
		var a := lerpf(-1.0, 1.0, i / 4.0) + rng.randf_range(-0.15, 0.15)
		var base := Vector2(rng.randf_range(-1.5, 1.5), 0)
		var e := base + Vector2(sin(a) * bw * 0.75, -bh * rng.randf_range(0.45, 0.7) * (1.0 - absf(a) * 0.3))
		c.seg(base, e, 1.1, 0.55, wood, 0.0)
		anchors.append([e, a, 0])
		_twigs(c, rng, e, a, 2, wood.lightened(0.12), 2.0, 4.0)
	c.ground_dark()
	c.blob(Vector2(0, -bh * 0.45), bw, bh * 0.45, rng.randf_range(0.1, 0.4))
	anchors.sort_custom(func(p, q): return p[0].y < q[0].y)
	for a in anchors:
		c.blob(a[0] + Vector2(0, -1), rng.randf_range(4.0, 5.5), rng.randf_range(3.5, 4.5), rng.randf())
	c.clean_leaves()
	c.shade_leaves(-bh - 2, 0.0)
	if berries:
		var placed := 0
		for _t in 200:
			var x := rng.randi_range(0, c.w - 2)
			var y := rng.randi_range(0, c.by - 3)
			if c.has_leaf(x, y) and c.has_leaf(x + 1, y + 1) and c.has_leaf(x, y - 1):
				c.leaf[y * c.w + x] = Color(0.9, 0.5, KIND_SPECIAL, 1.0)
				c.leaf[(y + 1) * c.w + x] = Color(0.3, 0.5, KIND_SPECIAL, 1.0)
				placed += 1
				if placed >= 9:
					break
	_grass(c, rng, -bw - 2, bw + 2, 6)
	c.shadow(Vector2(1.5, 0.5), bw * 0.9, 2.6, 0, 0.7)
	return _finish(c, {"sway_amp": 0.9, "sway_h": bh, "leaf_mode": 0.0, "margin": 3, "blossom": 0.12,
		"special_vis": Vector4(1, 1, 0, 0), "solid": 0.0})


static func _rock(rng: RandomNumberGenerator, sd: int, big: bool) -> Dictionary:
	var c := Canvas.new(48, 38, 24, 30, sd) if big else Canvas.new(30, 24, 15, 18, sd)
	var rx := rng.randf_range(11.0, 14.0) if big else rng.randf_range(5.0, 7.0)
	var ry := rx * rng.randf_range(0.75, 0.95)
	var stone := Color(0.50, 0.50, 0.50).lerp(Color(0.55, 0.50, 0.42), rng.randf())
	var facets := []
	for i in (9 if big else 6):
		var a := rng.randf_range(0, TAU)
		var z := rng.randf_range(0.3, 1.0)
		facets.append(Vector3(cos(a) * sqrt(1 - z * z), sin(a) * sqrt(1 - z * z), z))
	facets.append(Vector3(-0.3, -0.6, 0.74))  # lit top-left face
	var bumps := []
	for i in 6:
		bumps.append(rng.randf_range(-0.12, 0.12))
	var cy := -ry * 0.62
	for y in c.h:
		for x in c.w:
			var p := c.local(x, y)
			if p.y > 1.0:
				continue
			var dx := (p.x) / rx
			var dy := (p.y - cy) / ry
			var ang := atan2(dy, dx)
			var rr := 1.0
			for k in 6:
				rr += bumps[k] * cos(ang * (k + 1) + k)
			var q := dx * dx + dy * dy
			if q > rr * rr:
				continue
			var nz := sqrt(maxf(0.0, 1.0 - q / (rr * rr)))
			var n := Vector3(dx / rr, dy / rr, nz)
			var best: Vector3 = facets[0]
			for f in facets:
				if n.dot(f) > n.dot(best):
					best = f
			var nn: Vector3 = (n * 0.35 + best * 0.65).normalized()
			var lit := nn.dot(LV)
			var s := clampf(0.38 + 0.75 * lit, 0.18, 1.15) + 0.08 * (Canvas.h2(x, y, sd) - 0.5)
			if p.y > -1.5:
				s *= 0.7
			c.put_wood(x, y, Color(stone.r * s, stone.g * s, stone.b * s))
	# cracks
	for k in (2 if big else 1):
		var p := Vector2(rng.randf_range(-rx * 0.5, rx * 0.5), cy + rng.randf_range(-ry * 0.4, ry * 0.2))
		var a := rng.randf_range(-0.6, 0.6) + PI * 0.5
		for t in int(rx * 0.5):
			var i := c.idx(int(floor(p.x + c.bx)), int(floor(p.y + c.by)))
			if i >= 0 and c.wood[i].a > 0.0:
				c.wood[i] = c.wood[i].darkened(0.4)
			a += rng.randf_range(-0.5, 0.5)
			p += Vector2(cos(a), sin(a) * 0.6)
	# moss on top
	var mx := rng.randf_range(-rx * 0.4, rx * 0.2)
	c.blob(Vector2(mx, cy - ry * 0.75), rx * 0.45, ry * 0.25, 0.4, KIND_LEAF, 0.5)
	for i in c.leaf.size():
		if c.leaf[i].a > 0.0 and c.wood[i].a == 0.0:
			c.leaf[i] = Color(0, 0, 0, 0)
	c.clean_leaves()
	_grass(c, rng, -rx - 1, rx + 1, 6 if big else 4)
	c.shadow(Vector2(rx * 0.25, 0.8), rx * 1.15, ry * 0.32 + 1.0, 0, 0.8)
	return _finish(c, {"leaf_mode": 1.0, "leaf_tint": Vector3(0.85, 0.95, 0.75), "snow_depth": 3.0,
		"margin": 2, "solid": rx * 0.8})


static func _reeds(rng: RandomNumberGenerator, sd: int) -> Dictionary:
	var c := Canvas.new(32, 30, 16, 25, sd)
	var n := rng.randi_range(8, 12)
	for i in n:
		var x0 := rng.randf_range(-6.0, 6.0)
		var gy := rng.randf_range(-0.5, 1.5)
		var hh := rng.randi_range(10, 19)
		var lean := rng.randf_range(-0.12, 0.12) + x0 * 0.02
		var bend := rng.randf_range(-3.0, 3.0) if rng.randf() < 0.35 else 0.0
		var cat := rng.randf() < 0.35
		var cr := rng.randf()
		for k in hh:
			var f := float(k) / hh
			var p := Vector2(x0 + lean * k + bend * f * f, gy - k - 0.5)
			c.put_leaf_l(p, 0.35 + 0.45 * f + (0.15 if i % 2 == 0 else 0.0), cr * 0.9, KIND_LEAF)
			if cat and k >= hh - 6 and k < hh - 2:
				c.put_leaf_l(p + Vector2(1, 0), 0.25 + 0.15 * f, 0.5, KIND_SPECIAL)
				c.put_leaf_l(p, 0.6, 0.5, KIND_SPECIAL)
	c.shadow(Vector2(1.0, 0.8), 7.0, 2.0, 0, 0.5)
	return _finish(c, {"sway_amp": 2.4, "sway_h": 18.0, "leaf_mode": 2.0, "margin": 4,
		"leaf_tint": Vector3(0.95, 1.05, 0.9), "special_a": Vector3(0.22, 0.12, 0.06),
		"special_b": Vector3(0.55, 0.32, 0.15), "special_vis": Vector4(1, 1, 1, 0)})


const FLOWER_COLORS := [
	[Vector3(1.0, 0.55, 0.7), Vector3(1.0, 0.92, 0.95)],
	[Vector3(1.0, 0.85, 0.2), Vector3(1.0, 1.0, 0.75)],
	[Vector3(0.55, 0.6, 1.0), Vector3(0.9, 0.85, 1.0)],
	[Vector3(1.0, 0.35, 0.25), Vector3(1.0, 0.8, 0.3)],
]


static func _flowers(rng: RandomNumberGenerator, sd: int, v: int) -> Dictionary:
	var c := Canvas.new(32, 20, 16, 12, sd)
	var rx := rng.randf_range(6.0, 9.0)
	var ry := rng.randf_range(2.5, 3.5)
	for i in int(rx * 2.5):
		var a := rng.randf_range(0, TAU)
		var d := sqrt(rng.randf())
		var g := Vector2(cos(a) * rx * d, sin(a) * ry * d)
		var hh := rng.randi_range(2, 4)
		var lean := rng.randf_range(-0.5, 0.5)
		for k in hh:
			c.put_leaf_l(g + Vector2(lean * k, -k - 0.5), 0.3 + 0.5 * k / float(hh), rng.randf() * 0.9, KIND_LEAF)
	for i in int(rx * 0.9):
		var a := rng.randf_range(0, TAU)
		var d := sqrt(rng.randf()) * 0.9
		var g := Vector2(cos(a) * rx * d, sin(a) * ry * d)
		var hh := rng.randi_range(3, 5)
		for k in hh:
			c.put_leaf_l(g + Vector2(0, -k - 0.5), 0.45, 0.3, KIND_LEAF)
		var head := g + Vector2(0, -hh - 0.5)
		var col := rng.randf()
		for o in [Vector2(0, 0), Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
			c.put_leaf_l(head + o, col, 0.5, KIND_SPECIAL)
		c.put_leaf_l(head, 1.0, 0.5, KIND_SPECIAL)
	_grass(c, rng, -rx, rx, 4, 1, 3)
	var fc: Array = FLOWER_COLORS[v % FLOWER_COLORS.size()]
	return _finish(c, {"sway_amp": 0.8, "sway_h": 6.0, "leaf_mode": 0.0, "margin": 2,
		"special_a": fc[0], "special_b": fc[1], "special_vis": Vector4(1, 0.0, 0, 1)})


static func _tuft(rng: RandomNumberGenerator, sd: int) -> Dictionary:
	var c := Canvas.new(22, 16, 11, 12, sd)
	var n := rng.randi_range(8, 13)
	for i in n:
		var f0 := (i / float(n - 1)) * 2.0 - 1.0
		var x0 := f0 * 2.5 + rng.randf_range(-0.5, 0.5)
		var hh := rng.randi_range(4, 8) - int(absf(f0) * 2.0)
		var out := f0 * rng.randf_range(2.0, 4.5)
		var gy := rng.randf_range(-0.3, 1.0)
		var cr := rng.randf()
		for k in hh:
			var f := float(k) / hh
			c.put_leaf_l(Vector2(x0 + out * f * f, gy - k - 0.5), 0.3 + 0.6 * f, cr * 0.95, KIND_LEAF)
	c.shadow(Vector2(0.8, 0.6), 4.5, 1.6, 0, 0.45)
	return _finish(c, {"sway_amp": 1.4, "sway_h": 8.0, "leaf_mode": 2.0, "margin": 3})


static func _stump(rng: RandomNumberGenerator, sd: int) -> Dictionary:
	var c := Canvas.new(32, 28, 16, 20, sd)
	var r := rng.randf_range(4.5, 6.0)
	var hh := rng.randf_range(5.0, 8.0)
	var bark := Color(0.40, 0.29, 0.2)
	_roots(c, rng, r * 0.8, bark, 4)
	c.seg(Vector2(0, 0), Vector2(0, -hh), r * 1.1, r, bark, 0.4)
	# cut top: ellipse with growth rings
	var ty := -hh
	for y in c.h:
		for x in c.w:
			var p := c.local(x, y)
			var dx := p.x / r
			var dy := (p.y - ty) / (r * 0.5)
			var q := dx * dx + dy * dy
			if q > 1.0:
				continue
			var ring := int(sqrt(q) * 4.0 + Canvas.h2(x, y, sd) * 0.6) % 2 == 1
			var base := Color(0.78, 0.62, 0.42) if q < 0.75 else Color(0.5, 0.36, 0.24)
			var s := 1.0 - 0.15 * dy - (0.15 if ring else 0.0)
			c.put_wood(x, y, Color(base.r * s, base.g * s, base.b * s))
	c.ground_dark()
	c.blob(Vector2(-r * 0.5, -hh * 0.4), 2.5, 2.0, 0.3, KIND_LEAF, 0.5)
	for i in c.leaf.size():
		if c.leaf[i].a > 0.0 and c.wood[i].a == 0.0:
			c.leaf[i] = Color(0, 0, 0, 0)
	c.clean_leaves()
	_grass(c, rng, -r - 4, r + 4, 6)
	c.shadow(Vector2(1.5, 0.8), r * 1.5, r * 0.5 + 0.5, 0, 0.8)
	return _finish(c, {"leaf_mode": 1.0, "leaf_tint": Vector3(0.85, 0.95, 0.75), "snow_depth": 3.0,
		"margin": 2, "solid": r * 0.9})


# --- built things ------------------------------------------------------------

## Stone block in 3/4 view: front face (lit left -> dark right) under a lighter top face.
static func _block(c: Canvas, cx: float, hw: float, y_bot: float, hgt: float, top: float, col: Color, round_ := false) -> void:
	for y in range(int(floor(y_bot - hgt - top)), int(ceil(y_bot))):
		for x in range(int(floor(cx - hw)), int(ceil(cx + hw))):
			var px := x + c.bx
			var py := y + c.by
			var u := (x + 0.5 - cx) / hw
			var s: float
			if y + 0.5 < y_bot - hgt:
				s = 1.12 - 0.12 * u
			else:
				s = (0.95 - 0.35 * (u * 0.5 + 0.5)) if not round_ else clampf(0.75 - 0.45 * u - 0.25 * u * u, 0.3, 1.0)
				if y + 0.5 > y_bot - 1.0:
					s *= 0.8
			if absf(u) > 0.92:
				s *= 0.82
			s += 0.06 * (Canvas.h2(px, py, c.seed) - 0.5)
			c.put_wood(px, py, Color(col.r * s, col.g * s, col.b * s))


static func _shrine(rng: RandomNumberGenerator, sd: int) -> Dictionary:
	var c := Canvas.new(36, 42, 18, 36, sd)
	var stone := Color(0.56, 0.56, 0.53)
	_block(c, 0, 8.5, 2.0, 2.0, 3.0, stone.darkened(0.1))  # ground slab
	_block(c, 0, 5.0, -3.0, 3.0, 2.0, stone)  # base
	_block(c, 0, 2.5, -8.0, 7.0, 1.0, stone, true)  # pillar
	_block(c, 0, 5.5, -15.0, 2.0, 2.0, stone)  # platform
	_block(c, 0, 4.0, -19.0, 6.0, 0.0, stone)  # firebox
	var glow := []
	for y in range(-24, -20):
		for x in range(-2, 2):
			c.put_wood(x + c.bx, y + c.by, Color(0.09, 0.07, 0.06))
			glow.append(Vector2i(x + c.bx, y + c.by))
	# roof: tapering rows with upturned eaves, then the finial
	for k in 6:
		var y := -26 - k
		var hw := lerpf(8.0, 2.0, k / 5.0)
		for x in range(int(-hw), int(hw)):
			var u := (x + 0.5) / hw
			var s := 1.05 - 0.35 * (u * 0.5 + 0.5) + (0.1 if k > 2 else -0.05)
			if k == 0:
				s *= 0.7
			c.put_wood(x + c.bx, y + c.by, Color(stone.r * s, stone.g * s, stone.b * s))
	for s in [-1, 1]:
		c.put_wood((9 if s > 0 else -10) + c.bx, -27 + c.by, stone.darkened(0.15 if s > 0 else -0.1))
		c.put_wood((8 if s > 0 else -9) + c.bx, -27 + c.by, stone.darkened(0.1 if s > 0 else 0.0))
	c.seg(Vector2(0, -33.5), Vector2(0, -34), 1.6, 1.4, stone)
	# moss on the roof and slab
	c.blob(Vector2(-3, -28), 3.5, 1.5, 0.3, KIND_LEAF, 0.5)
	c.blob(Vector2(-5, -1), 3.0, 1.5, 0.5, KIND_LEAF, 0.5)
	for i in c.leaf.size():
		if c.leaf[i].a > 0.0 and c.wood[i].a == 0.0:
			c.leaf[i] = Color(0, 0, 0, 0)
	c.clean_leaves()
	_grass(c, rng, -10, 10, 6)
	c.shadow(Vector2(2.0, 1.5), 10.0, 3.0, 0, 0.75)
	var out := _finish(c, {"leaf_mode": 1.0, "leaf_tint": Vector3(0.85, 0.95, 0.75), "snow_depth": 3.0,
		"nocrop": true, "solid": 5.0})
	# lit overlay: warm window + light spilling on the stone around it
	var lit := PackedColorArray()
	lit.resize(c.w * c.h)
	lit.fill(Color(0, 0, 0, 0))
	for p in glow:
		var fy := float(p.y - (c.by - 24)) / 4.0
		lit[p.y * c.w + p.x] = Color(1.0, 0.85 - fy * 0.2, 0.45 - fy * 0.15, 1.0)
	for y in range(c.by - 26, c.by - 18):
		for x in range(c.bx - 5, c.bx + 5):
			var i := y * c.w + x
			if lit[i].a == 0.0 and c.wood[i].a > 0.0:
				var w := c.wood[i]
				lit[i] = Color(minf(1.0, w.r * 1.5 + 0.12), w.g * 1.25 + 0.05, w.b * 0.9, 1.0)
	out["lit"] = _img(lit, c.w, out.rect)
	out["glow_y"] = -22.0
	return out


static func _shard(sd: int) -> Dictionary:
	var c := Canvas.new(12, 26, 6, 22, sd)
	var cy := -12.0
	for y in c.h:
		for x in c.w:
			var p := c.local(x, y)
			var dy := p.y - cy
			var hw := 3.2 - maxf(0.0, absf(dy) - 1.5) * (0.62 if dy < 0 else 0.75)
			if absf(p.x) > hw or dy < -7 or dy > 6:
				continue
			var col: Color
			if p.x < -1.0:
				col = Color(1.0, 0.92, 0.62)
			elif p.x < 1.0:
				col = Color(1.0, 1.0, 0.9)
			else:
				col = Color(0.85, 0.62, 0.32)
			if dy < -3.0 and p.x < 1.0:
				col = col.lightened(0.3)
			if absf(p.x) > hw - 0.9:
				col = col.darkened(0.25)
			c.put_wood(x, y, col)
	c.shadow(Vector2(0, 0.5), 3.5, 1.2, 0, 0.6)
	return _finish(c, {"nocrop": true})


static func _chest_canvas(sd: int, open: bool) -> Canvas:
	var c := Canvas.new(26, 24, 13, 19, sd)
	var wood := Color(0.55, 0.36, 0.2)
	var iron := Color(0.35, 0.36, 0.4)
	var gold := Color(1.0, 0.8, 0.3)
	_block(c, 0, 6.5, 0.0, 5.0, 0.0, wood)  # body front
	if open:
		_block(c, 0, 6.5, -5.0, 0.0, 3.0, Color(0.12, 0.08, 0.05))  # dark inside
		c.put_wood(c.bx - 2, c.by - 7, gold)
		c.put_wood(c.bx + 1, c.by - 6, gold.darkened(0.2))
		_block(c, 0, 6.5, -8.0, 5.0, 0.0, wood.darkened(0.35))  # lid standing up, seen from inside
	else:
		_block(c, 0, 6.5, -5.0, 3.0, 2.0, wood.lightened(0.08))  # lid
	for y in c.h:
		for x in c.w:
			var i := y * c.w + x
			if c.wood[i].a == 0.0:
				continue
			var p := c.local(x, y)
			if absf(absf(p.x) - 3.5) < 0.5 and c.wood[i].b < 0.4:
				var s := c.wood[i].get_luminance() / 0.4
				c.wood[i] = Color(iron.r * s, iron.g * s, iron.b * s)
			elif int(p.y) % 2 == 0 and p.y > -5 and c.wood[i].b < 0.3:
				c.wood[i] = c.wood[i].darkened(0.12)
	if not open:
		c.put_wood(c.bx - 1, c.by - 5, gold)
		c.put_wood(c.bx, c.by - 5, gold.darkened(0.25))
		c.put_wood(c.bx - 1, c.by - 4, gold.darkened(0.35))
		c.put_wood(c.bx, c.by - 4, gold.darkened(0.45))
	c.shadow(Vector2(1.5, 0.8), 8.0, 2.2, 0, 0.75)
	return c


static func _chest(sd: int) -> Dictionary:
	var out := _finish(_chest_canvas(sd, false), {"snow_depth": 2.0, "nocrop": true, "solid": 5.0})
	var oc := _chest_canvas(sd, true)
	out["open"] = _img(oc.wood, oc.w, out.rect)
	return out


static func _sign(rng: RandomNumberGenerator, sd: int, v: int) -> Dictionary:
	var c := Canvas.new(26, 26, 13, 21, sd)
	var wood := Color(0.55, 0.38, 0.22)
	c.seg(Vector2(0, 0.5), Vector2(0, -10), 1.2, 1.0, wood.darkened(0.15), 0.0)
	var hw := 7.0
	_block(c, 0, hw, -9.0, 6.0, 0.0, wood)
	if v == 1:  # arrow tip pointing right
		for k in 3:
			for y in range(-15 + k, -9 - k):
				c.put_wood(c.bx + 7 + k, c.by + y, wood.darkened(0.1 + 0.1 * k))
	for y in [-13, -11]:
		var x := -5
		while x < 5:
			var ln := rng.randi_range(1, 3)
			for k in ln:
				if x + k < 5:
					c.put_wood(c.bx + x + k, c.by + y, wood.darkened(0.55))
			x += ln + 1
	c.ground_dark()
	_grass(c, rng, -3, 3, 4)
	c.shadow(Vector2(2.0, 0.6), 5.0, 1.6, 0, 0.6)
	return _finish(c, {"snow_depth": 2.0, "margin": 1, "solid": 1.5})
