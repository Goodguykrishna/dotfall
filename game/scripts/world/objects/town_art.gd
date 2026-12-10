extends RefCounted
## Procedural pixel-art bakery for Emberhold's buildings and props (docs/town-quests.md),
## the town counterpart of art.gd. Each key is baked once, on first use, into textures:
##   main   RGBA  colour, lit from the top-left; alpha = solid
##   aux    RGBA  r = window glass (glows with lantern_level), g = snow order (roof/ledge
##                snows when g < winter amount), b = fire (forge, flame; flickers),
##                a = snow shade
##   shadow R     contact shadow (shaders/objects/shadow.gdshader)
## and animated by shaders/objects/town_building.gdshader.
## Projection (docs/architecture.md §2): a point at ground (x, y) and height z is drawn at
## (x, y - z). Roofs are height fields over the footprint drawn back to front, so eaves
## overhang the walls, ridges meet, and chimneys start on the roof surface.

const Art := preload("res://scripts/world/objects/art.gd")
const BuildingShader := preload("res://shaders/objects/town_building.gdshader")
const ShadowShader := preload("res://shaders/objects/shadow.gdshader")
const FieldShader := preload("res://shaders/objects/town_field.gdshader")

const LGT := Vector3(-0.45, -0.5, 0.74)  # towards the light: x right, y towards viewer, z up
const NO_AUX := Color(0, 0, 0, 1)
const K_WALL := 1
const K_EDGE := 2
const K_ROOF := 3
const K_OTHER := 4

const ROOF_COL := {
	"tile": Color(0.66, 0.30, 0.19), "slate": Color(0.40, 0.44, 0.52),
	"thatch": Color(0.78, 0.61, 0.32), "shingle": Color(0.55, 0.38, 0.25),
	"awning": Color(0.80, 0.22, 0.18),
}
const PLASTER := Color(0.84, 0.76, 0.60)
const TIMBER := Color(0.38, 0.25, 0.16)
const STONE := Color(0.56, 0.54, 0.50)
const IRON := Color(0.20, 0.19, 0.22)
const GLASS := Color(0.10, 0.10, 0.16)

static var _cache := {}


static func get_baked(key: String) -> Dictionary:
	if not _cache.has(key):
		_cache[key] = _bake(key)
	return _cache[key]


## Cache key for an objects.json entry.
static func key_for(kind: String, props: Dictionary, seed_: int) -> String:
	match kind:
		"house":
			var style: String = props.get("style", "cottage")
			var v := posmod(seed_, 2) if style == "cottage" else 0
			var f: String = props.get("facing", "s")
			return "house:%s:%d:%s" % [style, v, f if f in ["e", "w"] else "s"]
		"crate", "barrel":
			return "%s:%d" % [kind, posmod(seed_, 2)]
	return kind


static func _bake(key: String) -> Dictionary:
	var parts := key.split(":")
	match parts[0]:
		"house":
			return _house(parts[1], int(parts[2]), parts[3])
		"great_lantern":
			return _great_lantern()
		"well":
			return _well()
		"stall":
			return _stall()
		"bench":
			return _bench()
		"lamp_post":
			return _lamp_post()
		"fence_h":
			return _fence(false, false)
		"fence_h_end":
			return _fence(false, true)
		"fence_v":
			return _fence(true, false)
		"fence_v_end":
			return _fence(true, true)
		"crate":
			return _crate(int(parts[1]))
		"barrel":
			return _barrel(int(parts[1]))
		"anvil":
			return _anvil()
		"maps":
			return _maps()
		"mill":
			return _house("mill", 0, "s")
		"windmill":
			return _windmill()
		"signpost":
			return _signpost()
		"mooring":
			return _mooring()
		"boat":
			return _boat()
		"field":
			return _field(int(parts[1]), int(parts[2]), parts[3])
	if parts[0].begins_with("deck_"):
		return _deck(parts[0])
	return {}


# --- canvas ------------------------------------------------------------------

class TC:
	var w: int
	var h: int
	var bx: int  # node origin in canvas pixels
	var by: int
	var seed: int
	var col := PackedColorArray()
	var aux := PackedColorArray()
	var shad := PackedColorArray()
	var kind := PackedByteArray()

	func _init(w_: int, h_: int, bx_: int, by_: int, seed_: int) -> void:
		w = w_
		h = h_
		bx = bx_
		by = by_
		seed = seed_
		for arr in [col, aux, shad]:
			arr.resize(w * h)
			arr.fill(Color(0, 0, 0, 0))
		kind.resize(w * h)

	func i(x: int, y: int) -> int:
		var px := x + bx
		var py := y + by
		if px < 0 or py < 0 or px >= w or py >= h:
			return -1
		return py * w + px

	func put(x: int, y: int, c: Color, a := NO_AUX, k := K_OTHER) -> void:
		var j := i(x, y)
		if j >= 0:
			col[j] = Color(c.r, c.g, c.b, 1.0)
			aux[j] = a
			kind[j] = k

	func k_at(x: int, y: int) -> int:
		var j := i(x, y)
		return kind[j] if j >= 0 else 0

	func mul(x: int, y: int, s: float) -> void:
		var j := i(x, y)
		if j >= 0 and col[j].a > 0.0:
			col[j] = Color(col[j].r * s, col[j].g * s, col[j].b * s, 1.0)

	func n(x: int, y: int, k := 0) -> float:
		return Art.Canvas.h2(x, y, seed + k)

	## Soft contact shadow: ellipse (rx, ry) at c, or a rectangle when rect is set.
	func shadow(c: Vector2, rx: float, ry: float, strength: float) -> void:
		for y in range(int(c.y - ry - 1), int(c.y + ry + 2)):
			for x in range(int(c.x - rx - 1), int(c.x + rx + 2)):
				var dx := (x + 0.5 - c.x) / rx
				var dy := (y + 0.5 - c.y) / ry
				var q := dx * dx + dy * dy + 0.2 * (n(x, y, 9) - 0.5)
				if q < 1.0:
					_shad(x, y, strength * clampf((1.0 - q) / 0.45, 0.0, 1.0))

	func shadow_rect(x0: float, x1: float, y0: float, y1: float, soft_r: float, soft_b: float, strength: float) -> void:
		for y in range(int(y0) - 1, int(y1 + soft_b) + 2):
			for x in range(int(x0) - 2, int(x1 + soft_r) + 2):
				var px := x + 0.5
				var py := y + 0.5
				var a := 1.0
				a *= clampf((px - x0 + 1.5) / 2.0, 0.0, 1.0)
				a *= 1.0 - clampf((px - x1) / soft_r, 0.0, 1.0)
				a *= 1.0 - clampf((py - y1) / soft_b, 0.0, 1.0)
				a *= clampf((py - y0 + 1.0) / 2.0, 0.0, 1.0)
				a -= 0.12 * n(x, y, 9)
				if a > 0.0:
					_shad(x, y, strength * a)

	func _shad(x: int, y: int, a: float) -> void:
		var j := i(x, y)
		if j >= 0:
			shad[j] = Color(maxf(shad[j].r, a), 0, 0, 1)


static func _sh(c: Color, s: float) -> Color:
	return Color(c.r * s, c.g * s, c.b * s)


static func _snow(order: float, shade: float) -> Color:
	return Color(0, clampf(order, 0.01, 1.0), 0, clampf(shade, 0.2, 1.0))


## Crops, builds textures + the shared material. extra is merged into the result.
static func _finish(c: TC, extra := {}) -> Dictionary:
	var b := Art._bounds(c.col, c.w, c.h)
	var rect := Rect2i(Vector2i(maxi(0, b.position.x - 1), maxi(0, b.position.y - 2)), Vector2i.ZERO)
	rect.end = Vector2i(mini(c.w, b.end.x + 1), mini(c.h, b.end.y + 1))
	var mat := ShaderMaterial.new()
	mat.shader = BuildingShader
	mat.set_shader_parameter("aux_tex", Art._img(c.aux, c.w, rect))
	var out := {
		"main": Art._img(c.col, c.w, rect), "material": mat,
		"offset": Vector2(rect.position.x - c.bx, rect.position.y - c.by),
	}
	var sb := Art._bounds(c.shad, c.w, c.h)
	if sb.size.x > 0:
		var smat := ShaderMaterial.new()
		smat.shader = ShadowShader
		smat.set_shader_parameter("leaf_mode", 1.0)
		out["shadow"] = Art._img(c.shad, c.w, sb)
		out["shadow_offset"] = Vector2(sb.position.x - c.bx, sb.position.y - c.by)
		out["shadow_material"] = smat
	out.merge(extra, true)
	return out


# --- roofs -------------------------------------------------------------------
# part: {t: "side" (ridge along x) | "front" (ridge along y, gable to the viewer) |
#        "shed" (one slope down to the viewer), x0, x1, y0, y1 (walls), e (eave z),
#        r (rise), ovx, ovy (overhang), mat}

static func _part_z(p: Dictionary, x: float, yg: float) -> float:
	if x < p.x0 - p.ovx or x > p.x1 + p.ovx or yg < p.y0 - p.ovy or yg > p.y1 + p.ovy:
		return -INF
	match p.t:
		"side":
			var half: float = (p.y1 - p.y0) * 0.5
			return p.e + p.r * (1.0 - absf(yg - (p.y0 + p.y1) * 0.5) / half)
		"front":
			var halfw: float = (p.x1 - p.x0) * 0.5
			return p.e + p.r * (1.0 - absf(x - (p.x0 + p.x1) * 0.5) / halfw)
		_:
			return p.e + p.r * (p.y1 - yg) / (p.y1 - p.y0)


static func _roof_at(parts: Array, x: float, yg: float) -> Array:
	var best := -INF
	var bi := -1
	for k in parts.size():
		var z := _part_z(parts[k], x, yg)
		if z > best:
			best = z
			bi = k
	return [best, bi]


## Colour + aux of a roof point. Rows of shingles/tiles run parallel to the eave.
static func _roof_px(c: TC, p: Dictionary, x: float, yg: float, px: int) -> Array:
	var base: Color = ROOF_COL[p.mat]
	var nrm: Vector3
	var dist: float  # screen distance from the ridge (or top edge)
	var along: float
	var ridge := false
	match p.t:
		"side":
			var half: float = (p.y1 - p.y0) * 0.5
			var yc: float = (p.y0 + p.y1) * 0.5
			var s := 1.0 if yg >= yc else -1.0
			var slope: float = p.r / half
			nrm = Vector3(0, s * slope, 1).normalized()
			dist = absf(yg - yc) * (1.0 + s * slope)
			along = x
			ridge = dist < 1.6
		"front":
			var halfw: float = (p.x1 - p.x0) * 0.5
			var xc: float = (p.x0 + p.x1) * 0.5
			var s := 1.0 if x >= xc else -1.0
			nrm = Vector3(s * p.r / halfw, 0, 1).normalized()
			dist = absf(x - xc)
			along = yg - _part_z(p, x, yg)
			ridge = dist < 1.0
		_:
			nrm = Vector3(0, p.r / (p.y1 - p.y0), 1).normalized()
			dist = (yg - p.y0 + p.ovy) * (1.0 + p.r / (p.y1 - p.y0))
			along = x
	var lit := nrm.dot(LGT.normalized())
	var s := 0.5 + 0.62 * lit
	var ri := int(floor(dist / 3.0))
	var f := fposmod(dist, 3.0)
	var ai := int(floor(along))
	match p.mat:
		"tile":
			s *= [1.08, 0.97, 0.84][posmod(ai + ri, 3)]
			if f < 0.9:
				s *= 0.74
		"slate":
			ri = int(floor(dist / 2.5))
			if fposmod(dist, 2.5) < 0.8:
				s *= 0.74
			elif posmod(ai + ri * 2, 5) == 0:
				s *= 0.84
			s *= 0.94 + 0.12 * c.n(int(floor((along + ri * 2) / 5.0)), ri, 4)
		"shingle":
			if f < 0.9:
				s *= 0.76
			elif posmod(ai + ri * 3, 4) == 0:
				s *= 0.82
			s *= 0.9 + 0.2 * c.n(int(floor((along + ri * 3) / 4.0)), ri, 4)
		"thatch":
			s *= 0.86 + 0.26 * c.n(ai, int(floor(dist / 2.0)), 4)
			if fposmod(dist, 6.0) < 1.0:
				s *= 0.84
		"awning":
			if posmod(int(floor((along + 64.0) / 4.0)), 2) == 1:
				base = Color(0.95, 0.88, 0.74)
	if ridge and p.mat != "awning":
		base = base.darkened(0.15) if p.mat != "thatch" else base.darkened(0.25)
		s = maxf(s, 0.95)
	var order := 0.1 + 0.55 * c.n(int(floor(along / 3.0)), ri, 6) + 0.3 * clampf(dist / 30.0, 0.0, 1.0)
	return [_sh(base, s), _snow(order, 0.62 + 0.4 * lit)]


## Draws all roof parts as one height field: a dark eave edge two dots thick, then the
## surface, back to front.
static func _roofs(c: TC, parts: Array) -> void:
	var xa := INF
	var xb := -INF
	var ya := INF
	var yb := -INF
	for p in parts:
		xa = minf(xa, p.x0 - p.ovx)
		xb = maxf(xb, p.x1 + p.ovx)
		ya = minf(ya, p.y0 - p.ovy)
		yb = maxf(yb, p.y1 + p.ovy)
	for pass_ in 2:
		var yg := ya
		while yg <= yb:
			for xi in range(int(floor(xa)), int(ceil(xb))):
				var x := xi + 0.5
				var zb := _roof_at(parts, x, yg)
				if zb[1] < 0:
					continue
				var p: Dictionary = parts[zb[1]]
				var sy := int(floor(yg - zb[0]))
				if pass_ == 0:
					var ec := _sh(ROOF_COL[p.mat], 0.42)
					for k in [1, 2]:
						if c.k_at(xi, sy + k) != K_ROOF:
							c.put(xi, sy + k, ec, NO_AUX, K_EDGE)
				else:
					var r := _roof_px(c, p, x, yg, xi)
					c.put(xi, sy, r[0], r[1], K_ROOF)
			yg += 0.25
	# scalloped valance under an awning
	for p in parts:
		if p.mat != "awning":
			continue
		for xi in range(int(p.x0 - p.ovx), int(p.x1 + p.ovx)):
			for y in range(c.h - c.by, -c.by, -1):
				if c.k_at(xi, y) == K_EDGE and c.k_at(xi, y - 1) == K_EDGE:
					var stripe := posmod(int(floor((xi + 64.5) / 4.0)), 2) == 1
					var vc := Color(0.86, 0.80, 0.66) if stripe else Color(0.66, 0.17, 0.14)
					c.put(xi, y - 1, vc, NO_AUX, K_EDGE)
					if posmod(xi, 4) != 3:
						c.put(xi, y, _sh(vc, 0.85), NO_AUX, K_EDGE)
					break


## Wall shade under the eave: the first wall dots below the roof edge are darker.
static func _eave_shade(c: TC, x0: int, x1: int) -> void:
	for x in range(x0, x1):
		var below := 0
		for y in range(-c.by, c.h - c.by):
			var k := c.k_at(x, y)
			if k == K_EDGE or k == K_ROOF:
				below = 1
			elif k == K_WALL and below > 0:
				c.mul(x, y, [0.62, 0.74, 0.88][below - 1])
				below += 1
				if below > 3:
					below = 0
			elif below > 0 and k != K_WALL:
				below = 0


# --- walls & openings --------------------------------------------------------

static func _wall_top(parts: Array, x: float, hw: int) -> int:
	var top := float(hw)
	for p in parts:
		if p.t == "front" and x >= p.x0 and x <= p.x1 and p.y1 >= 0.0:
			top = maxf(top, _part_z(p, x, 0.0))
	return int(round(top))


static func _wall(c: TC, s: Dictionary, parts: Array) -> void:
	var x0: int = -s.w / 2
	var x1: int = s.w / 2
	var hw: int = s.hw
	var hf: int = s.hf
	var zb: int = s.get("split", hf)  # inn: stone ground floor below a jetty beam
	var mid := zb + (hw - zb) / 2
	for x in range(x0, x1):
		var top := _wall_top(parts, x + 0.5, hw)
		var u: float = float(x - x0) / s.w
		var light: float = 1.06 - 0.16 * u
		for z in range(hf, top):
			var col: Color
			var gable := z >= hw
			match s.wall:
				"stone":
					col = _stone_px(c, x, z, 4, 7)
				"logs":
					var row := z / 3
					var f := z % 3
					col = Color(0.56, 0.39, 0.24) * [0.74, 1.0, 1.08][f]
					col *= 0.92 + 0.14 * c.n(x / 5, row, 2)
					if c.n(x / 3, row, 3) < 0.06:
						col = col.darkened(0.25)
					if gable:
						col = _boards_px(c, x, z)
				_:
					col = PLASTER * (0.95 + 0.07 * c.n(x, z, 2))
					if c.n(x / 2, z / 2, 5) < 0.05:
						col = col.darkened(0.08)
					var post := x - x0 < 2 or x1 - x < 3 or absf(x - x0 - s.w * 0.25) < 1.0 or absf(x - x1 + s.w * 0.25) < 1.0
					var beam := z == mid or z == hw - 1 or z == zb
					var brace := false
					for cx in [x0 + 2, x1 - 3]:
						var dx := absf(x - cx)
						if z < mid and z > zb and absf(dx - (z - zb) * 0.9) < 0.6 and dx < s.w * 0.25 - 1:
							brace = true
					if post or beam or brace:
						col = TIMBER * (1.0 + (0.12 if post and (x - x0 < 1 or absf(x - x0 - s.w * 0.25) < 0.5) else 0.0))
					if gable:
						col = _boards_px(c, x, z)
					elif z < zb:
						col = _stone_px(c, x, z, 4, 7) if z < zb - 1 else TIMBER.lightened(0.12)
			c.put(x, -z - 1, _sh(col, light), NO_AUX, K_WALL)
	# stone foundation, one dot wider than the wall, lit ledge on top
	for x in range(x0 - 1, x1 + 1):
		var u: float = float(x - x0) / s.w
		for z in range(0, hf):
			var col := _stone_px(c, x, z, 2, 5).darkened(0.12)
			var a := NO_AUX
			if z == hf - 1:
				col = col.lightened(0.18)
				a = _snow(0.25 + 0.3 * c.n(x, 0, 8), 0.9)
			elif z == 0:
				col = col.darkened(0.25)
			c.put(x, -z - 1, _sh(col, 1.04 - 0.16 * u), a, K_WALL)


static func _stone_px(c: TC, x: int, z: int, rh: int, bw: int) -> Color:
	var row := z / rh
	var off := (row * 3) % bw
	var bi := (x + off + 64) / bw
	var fx := (x + off + 64) % bw
	var col := STONE * (0.84 + 0.26 * c.n(bi, row, 1))
	if z % rh == rh - 1 or fx == 0:
		col = STONE * 0.5
	elif z % rh == rh - 2 and fx == 1:
		col = col.lightened(0.1)
	return col


static func _boards_px(c: TC, x: int, z: int) -> Color:
	var col := Color(0.58, 0.40, 0.25) * (0.92 + 0.14 * c.n(x / 2, 0, 3))
	if posmod(x, 3) == 0:
		col = col.darkened(0.3)
	return col


static func _door(c: TC, xd: int, dw: int, dh: int, dcol: Color, arch: bool) -> void:
	var x0 := xd - dw / 2
	var x1 := x0 + dw
	var frame := Color(0.30, 0.20, 0.13)
	for x in range(x0 - 1, x1 + 1):
		for z in range(0, dh + 1):
			var u := (x + 0.5 - xd) / (dw * 0.5)
			if arch:
				var rz := dh - dw * 0.5
				if z > rz and Vector2(u, (z - rz) / (dw * 0.5 + 1.0)).length() > 1.08:
					continue
			var edge := x == x0 - 1 or x == x1 or z == dh
			if arch and not edge:
				var rz2 := dh - dw * 0.5
				edge = z > rz2 and Vector2((x + 0.5 - xd) / (dw * 0.5 - 0.5), (z + 1 - rz2) / (dw * 0.5)).length() > 1.0
			var col: Color
			if edge:
				col = frame.lightened(0.15) if x == x0 - 1 else frame
			else:
				col = dcol * (1.0 if posmod(x - x0, 3) != 2 else 0.72)
				col *= 1.05 - 0.15 * (u * 0.5 + 0.5)
				if x == x0 or z == dh - 1:
					col *= 0.7  # recess shadow, light from the top-left
				if z == 4 or z == dh - 5:
					col = IRON.lightened(0.1)
			c.put(x, -z - 1, col, NO_AUX, K_OTHER)
	var hx := x1 - 3 if dw < 14 else xd + 1
	c.put(hx, -dh / 2 - 1, Color(1.0, 0.82, 0.35))
	if dw >= 14:
		c.put(xd - 2, -dh / 2 - 1, Color(1.0, 0.82, 0.35))
		for z in range(0, dh - 2):
			c.put(xd, -z - 1, frame.darkened(0.2))
	# stone step: lit top face, darker front face
	for x in range(x0 - 2, x1 + 2):
		var u := float(x - x0 + 2) / (dw + 4)
		for y in range(-2, 3):
			var top := y <= 0
			var col := STONE.lightened(0.12) if top else STONE.darkened(0.2)
			col *= 1.05 - 0.15 * u + 0.06 * (c.n(x, y, 7) - 0.5)
			if y == 2:
				col = col.darkened(0.25)
			c.put(x, y, col, _snow(0.3, 0.95) if top else NO_AUX, K_OTHER)


## Window: frame, four glowing panes, lighter sill. shutters: Color or null.
static func _window(c: TC, xc: int, zb: int, ww: int, wh: int, shutters: Variant = null, box := false) -> void:
	var x0 := xc - ww / 2
	var x1 := x0 + ww
	var mx := x0 + ww / 2
	var mz := zb + wh / 2
	for x in range(x0, x1):
		for z in range(zb, zb + wh):
			var frame := x == x0 or x == x1 - 1 or z == zb or z == zb + wh - 1
			if frame or x == mx or z == mz:
				c.put(x, -z - 1, TIMBER.darkened(0.1) if not (frame and (x == x0 or z == zb + wh - 1)) else TIMBER.lightened(0.08))
			else:
				var cx := absf(x + 0.5 - (x0 + x1) * 0.5) / (ww * 0.5)
				var cz := absf(z + 0.5 - (zb + zb + wh) * 0.5) / (wh * 0.5)
				var g := 1.0 - 0.35 * maxf(cx, cz)
				c.put(x, -z - 1, GLASS, Color(g, 0, 0, 1))
	for x in range(x0 - 1, x1 + 1):
		c.put(x, -zb, Color(0.62, 0.46, 0.30), _snow(0.2, 0.95))
	if shutters != null:
		for side in [-1, 1]:
			for k in 2:
				var x := (x0 - 1 - k) if side < 0 else (x1 + k)
				for z in range(zb + 1, zb + wh):
					var sc: Color = shutters
					sc *= 1.0 if k == 0 else 0.82
					if z == zb + 2 or z == zb + wh - 3:
						sc = sc.darkened(0.3)
					c.put(x, -z - 1, sc)
	if box:
		var flowers := [Color(1.0, 0.45, 0.5), Color(1.0, 0.85, 0.3), Color(0.75, 0.5, 1.0)]
		for x in range(x0 - 1, x1 + 1):
			c.put(x, -zb + 1, Color(0.48, 0.32, 0.20))
			c.put(x, -zb + 2, Color(0.36, 0.24, 0.15))
			var leaf := Color(0.25, 0.55, 0.2) * (0.8 + 0.4 * c.n(x, 3, 1))
			c.put(x, -zb, leaf, _snow(0.4, 0.9))
			if posmod(x, 2) == 0:
				c.put(x, -zb - 1, flowers[posmod(x / 2, 3)] if c.n(x, 4, 2) < 0.6 else leaf)


static func _round_window(c: TC, xc: int, zc: int, r: float) -> void:
	for x in range(int(xc - r - 1), int(xc + r + 2)):
		for z in range(int(zc - r - 1), int(zc + r + 2)):
			var d := Vector2(x + 0.5 - xc, z + 0.5 - zc).length()
			if d > r + 0.5:
				continue
			if d > r - 0.7 or x == xc or z == zc:
				c.put(x, -z - 1, TIMBER.lightened(0.1 if x < xc else 0.0))
			else:
				c.put(x, -z - 1, GLASS, Color(1.0 - 0.3 * d / r, 0, 0, 1))


## Box chimney standing on the roof: front face from the roof surface up to ztop.
static func _chimney(c: TC, parts: Array, cx: int, cy: int, cw: int, ztop: int, brick := false) -> Vector2:
	var x0 := cx - cw / 2
	for x in range(x0, x0 + cw):
		var zr: float = _roof_at(parts, x + 0.5, cy + 0.5)[0]
		var u := float(x - x0) / cw
		for y in range(cy - ztop, int(floor(cy - zr)) + 2):
			var z := cy - y
			var col := _stone_px(c, x, z, 2 if brick else 3, 4)
			if brick:
				col = Color(0.62, 0.32, 0.22) * (0.85 + 0.25 * c.n(x / 3, z / 2, 2)) if col.r > STONE.r * 0.6 else Color(0.32, 0.22, 0.18)
			c.put(x, y, _sh(col, 1.1 - 0.35 * u), NO_AUX, K_OTHER)
		# top face with the dark flue
		for k in range(1, 4):
			var tc := STONE.lightened(0.15)
			if k == 2 and x > x0 and x < x0 + cw - 1:
				tc = Color(0.08, 0.06, 0.06)
			c.put(x, cy - ztop - k, _sh(tc, 1.05 - 0.2 * u), _snow(0.15, 0.95) if tc.r > 0.2 else NO_AUX, K_OTHER)
	for x in [x0 - 1, x0 + cw]:  # cap lip
		c.put(x, cy - ztop - 1, STONE.darkened(0.1 if x > cx else -0.1))
		c.put(x, cy - ztop - 2, STONE.lightened(0.1), _snow(0.15, 0.95))
	return Vector2(cx, cy - ztop - 3)


# --- houses ------------------------------------------------------------------

## Footprint (dots) per style: w x d, wall height hw. Doors at x = door[0] (facing s).
static func _style(style: String, v: int) -> Dictionary:
	match style:
		"elder":
			return {"w": 72, "d": 48, "hw": 30, "hf": 5, "wall": "plaster", "roof": "side", "r": 16, "mat": "tile",
				"door": [0, 16, 22, Color(0.46, 0.27, 0.16), true],
				"windows": [[-25, 8, 10, 12], [25, 8, 10, 12]], "cross": [15, 13],
				"chimneys": [[24, -32, 6]], "lamps": [-11, 11]}
		"smithy":
			return {"w": 56, "d": 40, "hw": 24, "hf": 4, "wall": "stone", "roof": "side", "r": 12, "mat": "slate",
				"door": [-8, 12, 18, Color(0.40, 0.27, 0.17), false],
				"windows": [[-22, 8, 8, 8]], "forge": [14, 12, 10],
				"chimneys": [[14, -12, 8]], "children": [["anvil", Vector2(22, 9)]]}
		"herbalist":
			return {"w": 52, "d": 40, "hw": 24, "hf": 4, "wall": "plaster", "roof": "side", "r": 13, "mat": "thatch",
				"door": [0, 11, 18, Color(0.24, 0.50, 0.30), true],
				"windows": [[-16, 8, 9, 9, null, true], [16, 8, 9, 9, null, true]],
				"chimneys": [[-15, -26, 5]], "planters": [[-24, -8], [8, 24]], "herbs": [-21, -18, -9, 9, 18, 21]}
		"mapmaker":
			return {"w": 48, "d": 40, "hw": 24, "hf": 4, "wall": "plaster", "roof": "front", "r": 16, "mat": "slate",
				"door": [0, 11, 18, Color(0.25, 0.36, 0.55), false],
				"windows": [[-15, 8, 8, 9, Color(0.28, 0.40, 0.55)], [15, 8, 8, 9, Color(0.28, 0.40, 0.55)]],
				"round": [0, 31, 4.0], "vane": [0, -34], "children": [["maps", Vector2(-9, 4)]]}
		"inn":
			return {"w": 64, "d": 44, "hw": 40, "hf": 4, "split": 18, "wall": "plaster", "roof": "side", "r": 16,
				"mat": "shingle", "door": [0, 16, 20, Color(0.50, 0.30, 0.17), true],
				"windows": [[-21, 6, 10, 10], [21, 6, 10, 10], [-21, 23, 9, 9, Color(0.55, 0.28, 0.20)],
					[0, 25, 8, 8], [21, 23, 9, 9, Color(0.55, 0.28, 0.20)]],
				"chimneys": [[-22, -30, 6], [20, -14, 5]], "lamps": [-11, 11], "inn_sign": [14, 20],
				"children": [["bench", Vector2(-21, 7)], ["bench", Vector2(21, 7)]]}
		"mill":
			return {"w": 48, "d": 40, "hw": 26, "hf": 5, "wall": "stone", "roof": "side", "r": 13, "mat": "shingle",
				"door": [-6, 11, 18, Color(0.45, 0.30, 0.18), false],
				"windows": [[12, 10, 8, 8]], "chimneys": [[-14, -26, 5]],
				"rotor": {"pos": Vector2(31, -1), "offset": Vector2(0, -15), "mode": 0.0, "radius": 14.0, "speed": 0.7},
				"rects": [Rect2(24, -10, 14, 10)]}
	if v == 1:
		return {"w": 46, "d": 36, "hw": 22, "hf": 3, "wall": "logs", "roof": "side", "r": 12, "mat": "tile",
			"door": [-9, 10, 16, Color(0.42, 0.28, 0.18), false],
			"windows": [[9, 7, 9, 8, Color(0.55, 0.30, 0.20)], [-19, 9, 5, 5]],
			"chimneys": [[13, -24, 5]]}
	return {"w": 44, "d": 36, "hw": 22, "hf": 3, "wall": "plaster", "roof": "front", "r": 14, "mat": "thatch",
		"door": [0, 10, 16, Color(0.52, 0.28, 0.18), true],
		"windows": [[-13, 7, 8, 8, Color(0.30, 0.44, 0.38)], [13, 7, 8, 8, Color(0.30, 0.44, 0.38)]],
		"chimneys": [[-12, -22, 5]]}


static func _house(style: String, v: int, facing: String) -> Dictionary:
	var s := _style(style, v)
	var W: int = s.w
	var D: int = s.d
	var hw: int = s.hw
	var x0 := -W / 2
	var x1 := W / 2
	var c := TC.new(W + 40, hw + D + 70, (W + 40) / 2, hw + D + 54, hash(style) % 1000 + v * 77)
	var parts := []
	if s.roof == "side":
		parts.append({"t": "side", "x0": x0, "x1": x1, "y0": -D, "y1": 0, "e": hw, "r": s.r,
			"ovx": 4, "ovy": 3 if style == "elder" else 2, "mat": s.mat})
	else:
		parts.append({"t": "front", "x0": x0, "x1": x1, "y0": -D, "y1": 0, "e": hw, "r": s.r,
			"ovx": 3, "ovy": 3, "mat": s.mat})
	if s.has("cross"):
		parts.append({"t": "front", "x0": -s.cross[0], "x1": s.cross[0], "y0": -D / 2, "y1": 0, "e": hw,
			"r": s.cross[1], "ovx": 2, "ovy": 3, "mat": s.mat})
	_wall(c, s, parts)
	var door: Array = s.door
	var dx: int = door[0]
	if facing == "e":
		dx = x1 - door[1] / 2 - 6
	elif facing == "w":
		dx = x0 + door[1] / 2 + 6
	for wdw in s.windows:
		var wx: int = wdw[0]
		if absf(wx - dx) < (wdw[2] + door[1]) * 0.5 + 3:
			wx = -wx  # keep clear of a moved door
		_window(c, wx, wdw[1], wdw[2], wdw[3], wdw[4] if wdw.size() > 4 else null, wdw.size() > 5)
	if s.has("round"):
		_round_window(c, s.round[0], s.round[1], s.round[2])
	if style == "elder":
		_window(c, 0, hw + 1, 6, 7)
	var lights := []
	if s.has("forge"):
		_forge(c, s.forge[0], s.forge[1], s.forge[2])
		lights.append([Vector2(s.forge[0], -6), Vector2(40, 26), Color(1.0, 0.5, 0.2, 0.5), "fire"])
	_door(c, dx, door[1], door[2], door[3], door[4])
	if s.has("lamps"):
		for lx in s.lamps:
			_wall_lamp(c, lx, 17)
			lights.append([Vector2(lx, -20), Vector2(18, 16), Color(1.0, 0.7, 0.35, 0.4), "window"])
	_roofs(c, parts)
	_eave_shade(c, x0 - 1, x1 + 1)
	var smoke := []
	for ch in s.get("chimneys", []):
		var top := int(_roof_at(parts, ch[0] + 0.5, ch[1] + 0.5)[0]) + 9
		smoke.append(_chimney(c, parts, ch[0], ch[1], ch[2], top, style == "smithy"))
	if s.has("vane"):
		_weathervane(c, parts, s.vane[0], s.vane[1])
	if s.has("herbs"):
		_hanging_herbs(c, s.herbs)
	if s.has("planters"):
		for pl in s.planters:
			_planter(c, pl[0], pl[1])
	if s.has("inn_sign"):
		_inn_sign(c, s.inn_sign[0], s.inn_sign[1])
	if s.has("rotor"):
		_wheel_mount(c, x1, s.rotor)
	c.shadow_rect(x0 - 1, x1 + 1, -D, 1, 12.0, 4.0, 0.8)
	var extra := {"rect": Rect2(x0, -D, W, D), "smoke": smoke, "lights": lights,
		"children": s.get("children", []), "door_x": dx, "lit": true}
	if s.has("rotor"):
		extra["rotor"] = s.rotor
		extra["rects"] = s.rects
	return _finish(c, extra)


static func _forge(c: TC, xc: int, fw: int, fh: int) -> void:
	var x0 := xc - fw / 2
	var brick := Color(0.60, 0.30, 0.20)
	for x in range(x0 - 2, x0 + fw + 2):
		for z in range(0, fh + 3):
			var u := (x + 0.5 - xc) / (fw * 0.5)
			var rz := fh - fw * 0.5
			var inner := x >= x0 and x < x0 + fw and (z < rz or Vector2(u, (z - rz) / (fw * 0.5)).length() < 1.0)
			var outer := Vector2((x + 0.5 - xc) / (fw * 0.5 + 2.0), maxf(0.0, z - rz) / (fw * 0.5 + 2.0)).length() < 1.0
			if inner:
				var heat := clampf(1.0 - z / float(fh) * 0.9 - absf(u) * 0.3, 0.05, 1.0)
				if z < 2:
					heat = 0.95 - 0.2 * c.n(x, z, 3)  # embers on the hearth
				c.put(x, -z - 1, Color(0.2, 0.05, 0.02), Color(0, 0, heat, 1))
			elif outer:
				var bc := brick * (0.85 + 0.25 * c.n(x / 2, z / 2, 2))
				if z % 2 == 1:
					bc = bc.darkened(0.2)
				c.put(x, -z - 1, _sh(bc, 1.05 - 0.15 * u), NO_AUX, K_WALL)


static func _wall_lamp(c: TC, x: int, z: int) -> void:
	c.put(x, -z - 5, IRON.lightened(0.15))
	c.put(x, -z - 4, IRON)
	for k in range(0, 3):
		c.put(x - 1, -z - k - 1, IRON)
		c.put(x + 1, -z - k - 1, IRON)
		c.put(x, -z - k - 1, GLASS, Color(1, 0, 0, 1))
	c.put(x, -z, IRON)
	for xx in [x - 1, x, x + 1]:
		c.put(xx, -z - 4, IRON.lightened(0.1), _snow(0.2, 0.9))


static func _weathervane(c: TC, parts: Array, x: int, yg: int) -> void:
	var zr: float = _roof_at(parts, x + 0.5, yg + 0.5)[0]
	var base := int(floor(yg - zr))
	for k in range(0, 11):
		c.put(x, base - k, IRON.lightened(0.2 if k % 4 == 0 else 0.0))
	for k in range(-4, 5):  # arrow
		c.put(x + k, base - 9, IRON.lightened(0.15))
	c.put(x + 4, base - 10, IRON)
	c.put(x + 4, base - 8, IRON)
	c.put(x - 4, base - 10, IRON.lightened(0.15))
	c.put(x - 5, base - 10, IRON.lightened(0.15))
	c.put(x - 4, base - 8, IRON)
	c.put(x - 5, base - 8, IRON)
	c.put(x, base - 11, Color(1.0, 0.8, 0.35))


static func _hanging_herbs(c: TC, xs: Array) -> void:
	for x in xs:
		var y := -c.by
		for yy in range(-c.by, c.h - c.by):
			if c.k_at(x, yy) == K_EDGE and c.k_at(x, yy + 1) != K_EDGE:
				y = yy + 1
				break
		c.put(x, y, Color(0.45, 0.35, 0.22))
		var hue: Color = [Color(0.36, 0.60, 0.25), Color(0.55, 0.62, 0.30), Color(0.62, 0.45, 0.70)][posmod(x, 3)]
		for k in range(1, 5):
			for dx in ([-1, 0, 1] if k < 3 else [0]):
				c.put(x + dx, y + k, _sh(hue, 1.1 - 0.12 * k - 0.15 * dx))


static func _planter(c: TC, xa: int, xb: int) -> void:
	var wood := Color(0.50, 0.33, 0.20)
	for x in range(xa, xb):
		var u := float(x - xa) / (xb - xa)
		for y in range(-2, 3):
			var col := wood * (1.05 - 0.2 * u)
			if y == -2:
				col = col.lightened(0.12)
			elif y == 2:
				col = col.darkened(0.3)
			elif posmod(x - xa, 6) == 0:
				col = col.darkened(0.2)
			c.put(x, y, col)
		# herbs: leafy tufts with a few flowers, rooted in the box
		var hh := 2 + int(3.0 * c.n(x, 1, 3))
		for k in range(1, hh + 1):
			var g := Color(0.22, 0.50, 0.18) * (0.75 + 0.18 * k + 0.2 * c.n(x, k, 4) - 0.25 * u)
			c.put(x, -2 - k, g, _snow(0.5, 0.9) if k == hh else NO_AUX)
		if c.n(x, 7, 5) < 0.22:
			c.put(x, -3 - hh, [Color(0.8, 0.55, 1.0), Color(1.0, 0.9, 0.4), Color(1.0, 1.0, 0.95)][posmod(x, 3)])


# --- props -------------------------------------------------------------------

## Upright cylinder at ground (0, yc): side band from z0 to z1, ellipse top at z1.
static func _cyl(c: TC, xc: float, yc: float, rx: float, ry: float, z0: float, z1: float, col: Color,
		top_col: Color, top_aux := NO_AUX, staves := 0) -> void:
	for x in range(int(floor(xc - rx)), int(ceil(xc + rx))):
		var u := (x + 0.5 - xc) / rx
		if absf(u) > 1.0:
			continue
		var e := ry * sqrt(1.0 - u * u)
		var shade := clampf(0.9 - 0.42 * u - 0.2 * u * u, 0.35, 1.1)
		var y_top := int(floor(yc + e - z1))
		var y_bot := int(floor(yc + e - z0))
		for y in range(y_top, y_bot + 1):
			var cc := col
			if staves > 0 and posmod(int(floor((u + 1.0) * staves)), 2) == 1:
				cc = cc.darkened(0.12)
			cc *= 0.94 + 0.1 * c.n(x, y, 3)
			if y == y_bot:
				cc = cc.darkened(0.2)
			c.put(x, y, _sh(cc, shade))
	for y in range(int(floor(yc - ry - z1)), int(ceil(yc + ry - z1)) + 1):
		for x in range(int(floor(xc - rx)), int(ceil(xc + rx))):
			var dx := (x + 0.5 - xc) / rx
			var dy := (y + 0.5 - (yc - z1)) / ry
			var q := dx * dx + dy * dy
			if q > 1.0:
				continue
			var tc := top_col * (1.08 - 0.12 * dx - 0.1 * dy + 0.06 * (c.n(x, y, 5) - 0.5))
			if q > 0.75:
				tc = tc.darkened(0.08) if dy > 0.0 else tc.lightened(0.06)
			c.put(x, y, tc, top_aux)


## Box: front face (x0..x1, height hgt from y_bot) under a top face (depth dep).
static func _box(c: TC, x0: int, x1: int, y_bot: int, hgt: int, dep: int, col: Color, planks := 0) -> void:
	for x in range(x0, x1):
		var u := float(x - x0) / maxf(1.0, x1 - x0 - 1)
		for y in range(y_bot - hgt - dep, y_bot):
			var top := y < y_bot - hgt
			var cc := col * (1.12 - 0.12 * u) if top else col * (1.0 - 0.3 * u)
			if planks > 0 and not top and posmod(y_bot - y, planks) == 0:
				cc = cc.darkened(0.25)
			if x == x0 or x == x1 - 1:
				cc = cc.darkened(0.15) if x > x0 else cc.lightened(0.05)
			if y == y_bot - 1:
				cc = cc.darkened(0.2)
			cc *= 0.95 + 0.08 * c.n(x, y, 4)
			c.put(x, y, cc, _snow(0.2 + 0.2 * c.n(x, y, 6), 0.95) if top else NO_AUX)


static func _vline(c: TC, x: int, y0: int, y1: int, col: Color, w := 2) -> void:
	for y in range(y0, y1):
		for k in w:
			c.put(x + k, y, col * (1.12 if k == 0 else 0.82))


static func _great_lantern() -> Dictionary:
	var c := TC.new(70, 110, 35, 92, 4242)
	var stone := Color(0.60, 0.58, 0.54)
	var tiers := [[24.0, 0.0], [18.5, 3.0], [13.0, 6.0]]
	for t in tiers:
		var rx: float = t[0]
		_cyl(c, 0.0, 0.0, rx, rx * 0.5, t[1], t[1] + 3.0, stone.darkened(0.1), stone.lightened(0.05),
			_snow(0.3, 0.95), 0)
	# flagstone joints on the tier tops
	for y in range(-20, 14):
		for x in range(-24, 24):
			if c.n(x / 4, y / 3, 12) < 0.25 and c.k_at(x, y) == K_OTHER and posmod(x + y * 2, 5) == 0:
				c.mul(x, y, 0.88)
	var z0 := 9
	# pedestal
	_box(c, -4, 4, -z0 + 1, 5, 2, IRON.lightened(0.05))
	# post with a twist highlight and collars
	var ztop := 50
	for z in range(z0 + 5, ztop):
		var y := -z
		c.put(-1, y, IRON.lightened(0.28 if posmod(z, 4) < 2 else 0.16))
		c.put(0, y, IRON.lightened(0.05))
		c.put(1, y, IRON.darkened(0.3))
	for zc in [z0 + 6, 30, ztop - 1]:
		for x in range(-2, 3):
			c.put(x, -zc, IRON.lightened(0.25 if x < 0 else 0.0))
	# scroll brackets under the cage
	for side in [-1, 1]:
		for k in 6:
			var a := k / 5.0 * PI * 1.1
			c.put(side * (1 + int(round(sin(a) * 4.0))), -(ztop - 5 + int(round(cos(a) * -3.0)) + 2), IRON.lightened(0.12))
	# lantern cage: glass panes around the flame, iron frame, pointed cap
	var cz0 := ztop
	var cz1 := ztop + 14
	for z in range(cz0, cz1):
		var hwz := 5 if z < cz1 - 2 else 4
		for x in range(-hwz - 1, hwz + 2):
			var frame := absf(x) >= hwz or x == 0 and false or z == cz0 or absf(absf(x) - 2.5) < 0.6
			var y := -z
			if frame:
				c.put(x, y, IRON.lightened(0.18 if x < 0 else 0.0))
			else:
				c.put(x, y, GLASS, Color(0.9, 0, 0, 1))
	# flame inside: teardrop of fire dots
	for z in range(cz0 + 2, cz1 - 2):
		var f := float(z - cz0 - 2) / (cz1 - cz0 - 4)
		var hwf := 1.6 * sin(clampf(f * 1.15, 0.0, 1.0) * PI) + 0.2
		for x in range(-2, 3):
			if absf(x + 0.5 - 0.5) <= hwf:
				c.put(x, -z, Color(1, 0.6, 0.2), Color(0, 0, clampf(1.0 - f * 0.6 - absf(x) * 0.15, 0.2, 1.0), 1))
	for k in 6:  # cap
		var hwc := 7 - k
		for x in range(-hwc, hwc + 1):
			c.put(x, -(cz1 + k), IRON.lightened(0.3 - 0.06 * k if x < 0 else 0.05), _snow(0.2, 0.9) if k < 5 else NO_AUX)
	c.put(0, -(cz1 + 6), IRON.lightened(0.2))
	c.put(0, -(cz1 + 7), Color(1.0, 0.8, 0.35))
	for x in range(-6, 7):  # base rim of the cage
		c.put(x, -(cz0 - 1), IRON.lightened(0.15 if x < 0 else 0.0))
	c.shadow(Vector2(2, 1), 27.0, 13.0, 0.75)
	return _finish(c, {"ellipse": Vector2(23, 11), "lit": true, "fire": true,
		"lights": [[Vector2(0, -(cz0 + 7)), Vector2(80, 70), Color(1.0, 0.62, 0.28, 0.55), "lantern"],
			[Vector2(0, 2), Vector2(150, 64), Color(1.0, 0.6, 0.28, 0.35), "pool"]]})


static func _well() -> Dictionary:
	var c := TC.new(40, 56, 20, 46, 515)
	var stone := Color(0.58, 0.56, 0.52)
	_cyl(c, 0.0, 0.0, 10.0, 5.5, 0.0, 7.0, stone, stone.lightened(0.08), _snow(0.25, 0.95))
	# stone courses on the ring
	for x in range(-10, 10):
		for y in range(-8, 6):
			if c.k_at(x, y) != 0 and posmod(y, 3) == 0 and y > -7 + int(5.5 * sqrt(maxf(0.0, 1.0 - pow((x + 0.5) / 10.0, 2)))):
				c.mul(x, y, 0.72)
	# dark water in the mouth
	for y in range(-12, -1):
		for x in range(-8, 8):
			var dx := (x + 0.5) / 7.2
			var dy := (y + 0.5 + 7.0) / 3.8
			if dx * dx + dy * dy < 1.0:
				var wc := Color(0.08, 0.16, 0.22) if dy < 0.2 else Color(0.12, 0.26, 0.32)
				if dy < -0.5:
					wc = Color(0.05, 0.06, 0.07)
				c.put(x, y, wc)
	var wood := Color(0.50, 0.34, 0.21)
	for px in [-10, 8]:
		_vline(c, px, -32, -6, wood)  # posts reach the roof's underside
	# winch log with rope and bucket
	for x in range(-8, 8):
		c.put(x, -19, wood.lightened(0.15))
		c.put(x, -18, wood.darkened(0.15))
	c.put(9, -18, IRON)
	c.put(10, -17, IRON)
	for y in range(-17, -12):
		c.put(0, y, Color(0.70, 0.60, 0.42))
	_box(c, -2, 3, -8, 4, 1, Color(0.55, 0.38, 0.22), 2)
	var parts := [{"t": "side", "x0": -11, "x1": 11, "y0": -5, "y1": 5, "e": 27, "r": 6, "ovx": 2, "ovy": 2, "mat": "shingle"}]
	_roofs(c, parts)
	c.shadow(Vector2(2, 1), 12.0, 6.0, 0.75)
	return _finish(c, {"solid": 9.0})


static func _stall() -> Dictionary:
	var c := TC.new(50, 50, 25, 40, 616)
	var wood := Color(0.55, 0.37, 0.22)
	# back posts, counter, produce, front posts, awning
	for px in [-16, 14]:
		_vline(c, px, -32, -8, wood.darkened(0.1))
	_box(c, -16, 16, 0, 8, 6, wood, 3)
	var fruit := [[Color(0.85, 0.18, 0.12), -13], [Color(1.0, 0.55, 0.12), -6], [Color(0.45, 0.70, 0.22), 1], [Color(0.95, 0.80, 0.25), 8]]
	for f in fruit:
		var fc: Color = f[0]
		var fx: int = f[1]
		_box(c, fx, fx + 6, -8, 2, 2, Color(0.62, 0.45, 0.28))
		for k in 5:
			var x := fx + (k % 3) * 2 + (1 if k >= 3 else 0)
			var y := -12 - (1 if k >= 3 else 0)
			c.put(x, y, fc.lightened(0.25), _snow(0.5, 0.9))
			c.put(x + 1, y, fc)
			c.put(x, y + 1, fc.darkened(0.1))
			c.put(x + 1, y + 1, fc.darkened(0.35))
	for px in [-16, 14]:
		_vline(c, px, -20, 0, wood)
	var parts := [{"t": "shed", "x0": -16, "x1": 16, "y0": -10, "y1": 0, "e": 19, "r": 6, "ovx": 2, "ovy": 2, "mat": "awning"}]
	_roofs(c, parts)
	c.shadow_rect(-16, 16, -8, 1, 4.0, 3.0, 0.7)
	return _finish(c, {"rect": Rect2(-16, -8, 32, 8)})


static func _bench() -> Dictionary:
	var c := TC.new(32, 24, 16, 18, 717)
	var wood := Color(0.58, 0.40, 0.24)
	for px in [-10, 8]:  # back posts
		_vline(c, px, -13, -6, wood.darkened(0.15))
	for y in [-12, -10]:
		for x in range(-10, 10):
			c.put(x, y, wood.lightened(0.1) if y == -12 else wood, _snow(0.3, 0.95) if y == -12 else NO_AUX)
	_box(c, -11, 11, -3, 1, 3, wood)
	for px in [-9, 7]:
		_vline(c, px, -3, 0, wood.darkened(0.25))
	c.shadow(Vector2(1, 0), 12.0, 2.5, 0.65)
	return _finish(c, {"rect": Rect2(-11, -5, 22, 5)})


static func _lamp_post() -> Dictionary:
	var c := TC.new(20, 40, 10, 34, 818)
	_box(c, -2, 2, 0, 2, 1, IRON.lightened(0.1))
	for z in range(3, 20):
		c.put(-1, -z, IRON.lightened(0.25))
		c.put(0, -z, IRON.darkened(0.2))
	for z in range(20, 26):
		for x in range(-3, 3):
			var frame := x == -3 or x == 2 or z == 20 or z == 25
			if frame:
				c.put(x, -z, IRON.lightened(0.2 if x < 0 else 0.0))
			else:
				c.put(x, -z, GLASS, Color(1.0 - 0.2 * absf(x + 0.5), 0, 0, 1))
	for k in 3:
		for x in range(-4 + k, 4 - k):
			c.put(x, -26 - k, IRON.lightened(0.15 if x < 0 else 0.0), _snow(0.2, 0.9))
	c.shadow(Vector2(1, 0), 4.0, 1.8, 0.6)
	return _finish(c, {"solid": 1.5, "lit": true,
		"lights": [[Vector2(0, -23), Vector2(34, 30), Color(1.0, 0.65, 0.3, 0.45), "window"],
			[Vector2(0, 1), Vector2(40, 16), Color(1.0, 0.6, 0.3, 0.2), "pool"]]})


## One fence segment: post at the origin and rails running 8 dots to the next post
## (right for h, up the screen for v). end = lone post.
static func _fence(vert: bool, end_: bool) -> Dictionary:
	var c := TC.new(16, 28, 4, 20, 919)
	var wood := Color(0.56, 0.40, 0.25)
	if not end_:
		if vert:
			for y in range(-15, -2):
				c.put(0, y, wood.lightened(0.1))
				c.put(1, y, wood.darkened(0.2))
		else:
			for x in range(1, 8):
				for z in [3, 6]:
					c.put(x, -z - 1, wood.lightened(0.12), _snow(0.3, 0.95))
					c.put(x, -z, wood.darkened(0.2))
	for z in range(0, 9):
		c.put(-1, -z - 1, wood.lightened(0.12))
		c.put(0, -z - 1, wood.darkened(0.15))
	c.put(-1, -10, wood.lightened(0.25), _snow(0.2, 0.95))
	c.put(0, -10, wood.lightened(0.05), _snow(0.2, 0.95))
	c.shadow(Vector2(1, 0), 2.5, 1.2, 0.55)
	return _finish(c)


static func _crate(v: int) -> Dictionary:
	var c := TC.new(24, 26, 12, 20, 1010 + v)
	var wood := Color(0.60, 0.43, 0.25) if v == 0 else Color(0.52, 0.38, 0.24)
	var hw := 5 if v == 0 else 4
	var hgt := 9 if v == 0 else 7
	_box(c, -hw, hw, 0, hgt, 4, wood, 3)
	for k in range(0, hgt):  # cross brace
		var t := float(k) / (hgt - 1)
		c.put(-hw + 1 + int(round(t * (hw * 2 - 3))), -k - 1, wood.darkened(0.3))
	c.shadow(Vector2(1.5, 0), hw + 2.0, 2.5, 0.7)
	return _finish(c, {"solid": hw - 0.5})


static func _barrel(v: int) -> Dictionary:
	var c := TC.new(20, 26, 10, 20, 1110 + v)
	var wood := Color(0.56, 0.36, 0.21) if v == 0 else Color(0.48, 0.34, 0.24)
	_cyl(c, 0.0, 0.0, 5.0, 2.5, 0.0, 11.0, wood, wood.lightened(0.12), _snow(0.25, 0.95), 4)
	for zh in [2, 8]:
		for x in range(-5, 5):
			var u := (x + 0.5) / 5.0
			var y := int(floor(2.5 * sqrt(maxf(0.0, 1.0 - u * u)) - zh))
			c.put(x, y, _sh(IRON.lightened(0.2), clampf(1.0 - 0.4 * u, 0.5, 1.1)))
	if v == 1:  # apples heaped on top
		for p in [Vector2i(-2, -14), Vector2i(0, -14), Vector2i(2, -14), Vector2i(-1, -15), Vector2i(1, -15)]:
			c.put(p.x, p.y, Color(0.9, 0.22, 0.15), _snow(0.4, 0.9))
			c.put(p.x + 1, p.y, Color(0.6, 0.1, 0.08))
	c.shadow(Vector2(1.5, 0.5), 6.5, 2.5, 0.7)
	return _finish(c, {"solid": 4.5})


static func _anvil() -> Dictionary:
	var c := TC.new(24, 24, 12, 18, 1212)
	_cyl(c, 0.0, 0.0, 4.0, 2.0, 0.0, 5.0, Color(0.46, 0.32, 0.20), Color(0.70, 0.55, 0.36))
	var steel := Color(0.32, 0.33, 0.38)
	for x in range(-2, 2):
		for y in range(-9, -6):
			c.put(x, y, steel.darkened(0.2))
	for x in range(-5, 5):
		c.put(x, -10, steel.lightened(0.35), _snow(0.3, 0.95))
		c.put(x, -9, steel)
	for x in range(-7, -5):  # horn
		c.put(x, -10, steel.lightened(0.2))
	c.put(-8, -10, steel)
	c.put(5, -9, steel.darkened(0.2))
	c.shadow(Vector2(1, 0.5), 5.5, 2.2, 0.7)
	return _finish(c, {"solid": 4.0})


static func _maps() -> Dictionary:
	var c := TC.new(20, 28, 10, 20, 1313)
	var paper := Color(0.92, 0.86, 0.68)
	var rolls := [[-3, 9, 0], [-1, 12, 1], [1, 10, 0], [3, 8, 1]]
	for r in rolls:
		var x: int = r[0]
		for z in range(3, r[1]):
			c.put(x, -z - 1, paper)
			c.put(x + 1, -z - 1, paper.darkened(0.2))
		c.put(x, -r[1] - 1, paper.darkened(0.35))
		c.put(x + 1, -r[1] - 1, paper.darkened(0.45))
		if r[2] == 1:
			c.put(x, -7, Color(0.8, 0.2, 0.2))
			c.put(x + 1, -7, Color(0.6, 0.15, 0.15))
	_cyl(c, 0.0, 0.0, 4.5, 2.0, 0.0, 5.0, Color(0.66, 0.50, 0.28), Color(0.20, 0.14, 0.09), NO_AUX, 3)
	for x in range(-4, 5):  # rolls in front of the dark mouth
		for r in rolls:
			if x == r[0] or x == r[0] + 1:
				for y in range(-7, -4):
					if c.k_at(x, y) != 0 and c.col[c.i(x, y)].r < 0.3:
						c.put(x, y, paper.darkened(0.1 if x == r[0] else 0.3))
	c.shadow(Vector2(1, 0.5), 5.5, 2.2, 0.65)
	return _finish(c, {"solid": 3.5})


# --- scope 2: inn sign, mill, windmill, signpost, docks, bridges, fields ------------

## Iron bracket out of the wall with a hanging board (a mug on it).
static func _inn_sign(c: TC, x: int, z: int) -> void:
	for k in range(0, 10):
		c.put(x + k, -z - 1, IRON.lightened(0.2 if k % 3 == 0 else 0.05), _snow(0.2, 0.9))
	c.put(x + 1, -z, IRON)
	c.put(x + 2, -z + 1, IRON)
	var board := Color(0.52, 0.34, 0.20)
	for bx in range(x + 2, x + 10):
		c.put(bx, -z, IRON.darkened(0.1) if bx == x + 3 or bx == x + 8 else Color(0, 0, 0, 0))
		for k in range(1, 8):
			var cc := board * (1.08 - 0.03 * (bx - x))
			if k == 7:
				cc = cc.darkened(0.3)
			elif bx == x + 2 or bx == x + 9 or k == 1:
				cc = cc.darkened(0.15)
			c.put(bx, -z + k, cc)
	# mug: cream foam on amber
	for p in [Vector2i(4, 3), Vector2i(5, 3), Vector2i(6, 3)]:
		c.put(x + p.x, -z + p.y, Color(0.98, 0.95, 0.85))
	for yy in range(4, 7):
		for xx in range(4, 7):
			c.put(x + xx, -z + yy, Color(0.95, 0.65, 0.18).darkened(0.1 * (xx - 4)))
	c.put(x + 7, -z + 4, Color(0.95, 0.65, 0.18))
	c.put(x + 7, -z + 5, Color(0.80, 0.52, 0.14))
	# clear the transparent gap left between the chains
	for bx in range(x + 2, x + 10):
		var j := c.i(bx, -z)
		if j >= 0 and c.col[j].a > 0.0 and c.col[j].r < 0.01 and c.col[j].g < 0.01:
			c.col[j] = Color(0, 0, 0, 0)
			c.kind[j] = 0


## Wooden axle block on the mill's side wall; the wheel itself is a rotor sprite.
static func _wheel_mount(c: TC, x1: int, r: Dictionary) -> void:
	var cy := int(r.pos.y + r.offset.y)
	for x in range(x1, x1 + 3):
		for y in range(cy - 2, cy + 2):
			c.put(x, y, Color(0.42, 0.29, 0.18).darkened(0.1 * (x - x1)))
	# tail race: water in a stone channel under the wheel
	var cx := int(r.pos.x)
	for x in range(cx - 18, cx + 18):
		for y in range(-3, 3):
			var edge := y == -3 or y == 2
			var wc := STONE.darkened(0.15) if edge else Color(0.16, 0.36, 0.44).lightened(0.15 * c.n(x / 3, y, 4))
			c.put(x, y, wc, _snow(0.3, 0.9) if edge else NO_AUX)


static func _windmill() -> Dictionary:
	var c := TC.new(80, 120, 40, 100, 2020)
	var hgt := 54
	var wood := Color(0.62, 0.48, 0.32)
	for z in range(0, hgt):
		var hwz := lerpf(14.0, 9.0, float(z) / hgt)
		for x in range(int(-hwz), int(ceil(hwz))):
			var u := (x + 0.5) / hwz
			var shade := clampf(1.0 - 0.38 * u - 0.12 * u * u, 0.4, 1.1)
			var col: Color
			if z < 6:
				col = _stone_px(c, x, z, 3, 5).darkened(0.1)
				if z == 5:
					col = col.lightened(0.15)
			else:
				col = wood * (0.92 + 0.12 * c.n(x, z / 4, 2))  # shingled boards
				if z % 4 == 0:
					col = col.darkened(0.2)
				if absf(absf(u) - 0.55) < 0.06:
					col = col.darkened(0.25)  # octagon edges
			c.put(x, -z - 1, _sh(col, shade), _snow(0.3, 0.9) if z == 5 and x < 0 else NO_AUX, K_WALL)
	_door(c, 0, 8, 13, Color(0.40, 0.26, 0.16), true)
	_window(c, -3, 28, 6, 7)
	# conical cap
	for k in range(0, 18):
		var hwz := lerpf(11.5, 0.5, float(k) / 17.0)
		for x in range(int(floor(-hwz)), int(ceil(hwz))):
			var u := (x + 0.5) / maxf(hwz, 0.6)
			var shade := clampf(1.0 - 0.4 * u, 0.5, 1.15)
			var col := ROOF_COL.shingle * (0.88 + 0.2 * c.n(x / 2, k / 2, 4))
			if k % 3 == 0:
				col = col.darkened(0.18)
			if k == 0:
				col = col.darkened(0.35)
			c.put(x, -hgt - 1 - k, _sh(col, shade), _snow(0.1 + 0.5 * float(k) / 17.0 + 0.2 * c.n(x, k, 6), 0.55 + 0.4 * (1.0 - u)), K_ROOF)
	c.put(0, -hgt - 19, IRON.lightened(0.2))
	# hub
	for x in range(-2, 3):
		for y in range(-hgt + 1, -hgt + 5):
			c.put(x, y, Color(0.32, 0.22, 0.14))
	c.shadow_rect(-14, 14, -16, 1, 10.0, 4.0, 0.75)
	return _finish(c, {"rect": Rect2(-14, -16, 28, 16), "door_x": 0,
		"rotor": {"pos": Vector2(0, 1), "offset": Vector2(0, -hgt + 2 - 1), "mode": 1.0, "radius": 30.0, "speed": 0.35}})


static func _signpost() -> Dictionary:
	var c := TC.new(34, 34, 17, 28, 2121)
	var wood := Color(0.55, 0.38, 0.22)
	_vline(c, -1, -20, 0, wood.darkened(0.1))
	c.put(-1, -20, wood.lightened(0.2))
	c.put(0, -20, wood)
	for b in [[-17, -10, -1], [-11, 9, 1]]:  # [y top, x end, dir]
		var yt: int = b[0]
		var dir: int = b[2]
		var xa := -9 if dir < 0 else -1
		var xb := 1 if dir < 0 else 9
		for x in range(xa, xb):
			for y in range(yt, yt + 4):
				var cc := wood * (1.05 - 0.02 * absf(x))
				if y == yt + 3:
					cc = cc.darkened(0.3)
				elif y == yt + 1 and posmod(x, 3) != 0 and absf(x) > 1:
					cc = cc.darkened(0.45)  # lettering
				c.put(x, y, cc, _snow(0.3, 0.95) if y == yt else NO_AUX)
		var tip := xa - 1 if dir < 0 else xb
		c.put(tip, yt + 1, wood.darkened(0.1))
		c.put(tip, yt + 2, wood.darkened(0.25))
	c.shadow(Vector2(1.5, 0.5), 5.0, 1.6, 0.6)
	return _finish(c, {"solid": 1.5})


static func _mooring() -> Dictionary:
	var c := TC.new(14, 22, 7, 16, 2222)
	var wood := Color(0.42, 0.30, 0.20)
	_cyl(c, 0.0, 0.0, 2.0, 1.0, 0.0, 9.0, wood, wood.lightened(0.15), _snow(0.2, 0.95))
	for x in range(-2, 2):  # rope coil
		c.put(x, -4, Color(0.80, 0.70, 0.48))
		c.put(x, -3, Color(0.62, 0.52, 0.34))
	return _finish(c, {"solid": 2.0})


static func _boat() -> Dictionary:
	var c := TC.new(36, 20, 18, 12, 2323)
	var hull := Color(0.50, 0.33, 0.20)
	for x in range(-14, 14):
		var u := (x + 0.5) / 14.0
		var hw := 5.0 * sqrt(maxf(0.0, 1.0 - u * u * u * u))
		for y in range(int(-hw) - 3, int(hw) - 1):
			var inside := absf(y + 1.5) < hw - 2.0
			var cc := hull.darkened(0.35) if inside else hull * (1.1 - 0.2 * u)
			if inside and posmod(x, 5) == 0:
				cc = hull.lightened(0.05)  # thwart
			c.put(x, y, cc, _snow(0.4, 0.9) if inside else NO_AUX)
		c.put(x, int(hw) - 1, hull.darkened(0.3))
	for x in range(-12, 12):  # waterline
		c.put(x, int(5.0 * sqrt(maxf(0.0, 1.0 - pow((x + 0.5) / 14.0, 4)))), Color(0.75, 0.88, 0.92))
	return _finish(c)


## Deck segment 8 dots long, DECK width 24, planks across, deck top 3 dots up.
## Dock: posts standing in the water under the front edge; bridge: beams.
static func _deck(key: String) -> Dictionary:
	var vert := key.begins_with("deck_v")
	var end_ := key.ends_with("_end")
	var c := TC.new(40, 48, 16, 24, 2424)
	var wood := Color(0.60, 0.44, 0.28)
	var L := 8
	var hw := 12
	var dz := 3
	# deck top
	for a in range(0, L):
		for b in range(-hw, hw):
			var x := a if not vert else b
			var y := (b if not vert else a) - dz
			var plank := a  # planks run across the deck
			var cc := wood * (0.9 + 0.18 * c.n(plank / 2, 0, 3)) * (1.04 - 0.08 * float(b + hw) / (2 * hw))
			if posmod(plank, 2) == 1:
				cc = cc.darkened(0.06)
			if posmod(plank, 4) == 3:
				cc = cc.darkened(0.22)  # gaps
			if absf(b - 0.5) > hw - 1.5:
				cc = cc.darkened(0.1)
			c.put(x, y, cc, _snow(0.2 + 0.6 * c.n(x, y, 6), 0.95))
	# front edge (thickness) and what holds it up
	if not vert:
		for x in range(0, L):
			for k in range(0, dz):
				c.put(x, hw - dz + k, wood.darkened(0.35 + 0.1 * k))
		for px in ([0, 4] if not end_ else [0, 4, 7]):
			if px == 4 and key.contains("bridge"):
				continue
			for y in range(hw, hw + 4):
				c.put(px, y, wood.darkened(0.45))
				c.put(px + 1 if px < 7 else px, y, wood.darkened(0.6))
	elif end_:
		for x in range(-hw, hw):
			for k in range(0, dz):
				c.put(x, L - dz + k, wood.darkened(0.35 + 0.1 * k))
		for px in [-hw, -1, hw - 2]:
			for y in range(L, L + 4):
				c.put(px, y, wood.darkened(0.45))
				c.put(px + 1, y, wood.darkened(0.6))
	if not vert:
		c.shadow_rect(0, L, -hw, hw, 1.0, 4.0, 0.6)
	else:
		c.shadow_rect(-hw, hw, 0, L, 4.0, 1.0 if not end_ else 4.0, 0.6)
	return _finish(c)


## Tilled soil rows across a w x h m field (origin top-left), crops on the ridges.
static func _field(wm: int, hm: int, crop: String) -> Dictionary:
	var W := wm * 8
	var H := hm * 8
	var c := TC.new(W + 4, H + 12, 2, 10, 2525 + wm * 31 + hm)
	var cropa := PackedColorArray()
	cropa.resize(c.w * c.h)
	cropa.fill(Color(0, 0, 0, 0))
	var cab := crop == "cabbage"
	for y in range(0, H):
		for x in range(0, W):
			var f := posmod(y, 4)
			var s: float = [1.08, 0.95, 0.78, 0.86][f]
			var soil: Color = Color(0.46, 0.32, 0.19) * s * (0.93 + 0.12 * c.n(x / 2, y, 2))
			if x == 0 or x == W - 1 or y == 0 or y == H - 1:
				soil = soil.darkened(0.12)
			c.put(x, y, soil)
	# crops planted on each ridge row, front rows drawn last
	var put_crop := func(x: int, y: int, lt: float, g: float) -> void:
		var j := c.i(x, y)
		if j >= 0:
			cropa[j] = Color(clampf(lt, 0.0, 1.0), clampf(g, 0.0, 0.99), 1.0 if cab else 0.0, 1.0)
	for row in range(1, H / 4):
		var gy := row * 4
		if cab:
			for x in range(3, W - 3, 6):
				var xo := x + (2 if row % 2 == 0 else 0)
				for dy in range(-4, 1):
					for dx in range(-2, 3):
						var q := Vector2(dx / 2.6, (dy + 2.0) / 2.6).length()
						if q <= 1.0:
							var lt := 0.75 - 0.25 * dx / 2.0 - 0.2 * (dy + 2.0) / 2.0 + 0.1 * c.n(xo + dx, gy + dy, 7)
							put_crop.call(xo + dx, gy + dy, lt, (1.0 - q) * 0.45 + float(-dy) * 0.05 + 0.02)
		else:
			for x in range(1, W - 1):
				if c.n(x, row, 8) < 0.25:
					continue
				var hh := 4 + int(2.0 * c.n(x, row, 9))
				for k in range(0, hh):
					var lt := 0.35 + 0.55 * float(k) / hh + (0.15 if k >= hh - 2 else 0.0) - 0.1 * float(x % 2)
					put_crop.call(x, gy - k, lt, float(k) / hh * 0.9 + 0.02)
	var out := _finish(c)
	# the field shader needs soil + crop textures cropped alike: rebuild both on the canvas
	var rect := Rect2i(0, 0, c.w, c.h)
	var mat := ShaderMaterial.new()
	mat.shader = FieldShader
	mat.set_shader_parameter("crop_tex", Art._img(cropa, c.w, rect))
	out["main"] = Art._img(c.col, c.w, rect)
	out["material"] = mat
	out["offset"] = Vector2(-c.bx, -c.by)
	return out
