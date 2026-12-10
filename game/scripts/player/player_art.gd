extends RefCounted
## The Keeper sprite, baked once at load into one atlas (docs/architecture.md §10).
##
## Parts (hood/head, body, ball) are authored as material-letter grids. Each frame is
## composed from parts + procedural legs/hands, then auto-shaded per material with a
## light from the top-left, given a 1-dot tinted outline and blitted into the atlas.
## Left = right composed, mirrored, then shaded (so the light stays top-left).
## A white-silhouette copy of the atlas is used for the hurt flash and dash afterimages.
##
## Frame: 16x20 dots, feet bottom on row 18, body centre on column 7.

const FW := 16
const FH := 20
const DIRS: Array[String] = ["down", "up", "right", "left"]
const ANIM_ORDER: Array[String] = ["idle", "walk", "roll", "hurt", "cast"]
const ANIM_LEN := {"idle": 4, "walk": 6, "roll": 6, "hurt": 2, "cast": 3}
const COLS := 6
const NONE := Vector2i(-1, -1)

enum { SPHERE, CYL, HCYL }

const LIGHT := Vector3(-0.55, -0.75, 0.6)

# 4 tones each, light -> dark (darkest kept well above black so dots stay visible).
const CLOAK := [Color("#a9cbff"), Color("#6a93e6"), Color("#4462b8"), Color("#2e3d82")]
const SKIN := [Color("#ffe6cc"), Color("#f7c09c"), Color("#d68f6e"), Color("#9a5a4c")]
const HAIR := [Color("#fff6dc"), Color("#eed8a8"), Color("#c4a47a"), Color("#8c7058")]
const SCARF := [Color("#ffd27a"), Color("#ff8f45"), Color("#e2502f"), Color("#a3302a")]
const TUNIC := [Color("#fbf0d6"), Color("#e4cfa2"), Color("#bea078"), Color("#8a6e52")]
const BOOT := [Color("#b08458"), Color("#8a6040"), Color("#664532"), Color("#4a3127")]

const MATS := {
	"H": {"pal": CLOAK, "shape": SPHERE},
	"C": {"pal": CLOAK, "shape": CYL},
	"c": {"pal": CLOAK, "tone": 3},
	"b": {"pal": CLOAK, "tone": 2},
	"S": {"pal": SKIN, "shape": SPHERE},
	"w": {"pal": HAIR, "shape": SPHERE},
	"R": {"pal": SCARF, "shape": HCYL},
	"r": {"pal": SCARF, "tone": 3},
	"T": {"pal": TUNIC, "shape": CYL},
	"K": {"pal": BOOT, "shape": SPHERE},
	"k": {"pal": BOOT, "tone": 3},
	"h": {"col": Color("#2a2456")},
	"e": {"col": Color("#1d1638")},
	"p": {"col": Color("#ff9f9a")},
}

# --- parts (full-frame coordinates, '.' = empty) ---------------------------------

const HEAD := {
	"down": [
		"................",
		".........HH.....",
		".....HHHHH......",
		"....HHHHHHH.....",
		"...HHHHHHHHH....",
		"..HHHHhhhHHHH...",
		"..HHhwwwwwhHH...",
		"..HHhSeSeShHH...",
		"..HHhpSSSphHH...",
		"...HH.....HH....",
	],
	"up": [
		"................",
		"....HH..........",
		".....HHHHH......",
		"....HHHHHHH.....",
		"...HHHHHHHHH....",
		"..HHHHHHHHHHH...",
		"..HHHHHHHHHHH...",
		"..HHHHHHHHHHH...",
		"..HHHHHbHHHHH...",
		"...HHHHbHHHH....",
	],
	"right": [
		"................",
		"...HH...........",
		"....HHHHH.......",
		"...HHHHHHHH.....",
		"..HHHHHHHHHH....",
		"..HHHHHHHHHHH...",
		"..HHHHHHHhwwH...",
		"..HHHHHHHhSeS...",
		"..HHHHHHHhpSS...",
		"...HHHHHH.......",
	],
}

const BODY := {
	"down": [
		"................", "................", "................", "................",
		"................", "................", "................", "................",
		"................",
		"....RRRRRRR.....",
		"..CCRRRRRR@CC...",
		"...CCCCTCCCC....",
		"..CCCCCTCCCCC...",
		"..CCCCTTTCCCC...",
		".CCCCCTTTCCCCC..",
		".CCCCCTTTCCCCC..",
		".ccccc...ccccc..",
	],
	"up": [
		"................", "................", "................", "................",
		"................", "................", "................", "................",
		"................",
		"....RRRRRRR.....",
		"..CCR@RRRRRCC...",
		"...CCCCCCCCC....",
		"..CCCCCCCCCCC...",
		"..CCCCCbCCCCC...",
		".CCCCCCbCCCCCC..",
		".CCCbCCbCCbCCC..",
		".ccccccccccccc..",
	],
	"right": [
		"................", "................", "................", "................",
		"................", "................", "................", "................",
		"................",
		"....RRRRRR......",
		"...C@RRRRRC.....",
		"...CCCCCCCC.....",
		"..CCCCCCCCC.....",
		"..CCCCCCCCCC....",
		".CCCCCCCCCCC....",
		".CCbCCCCCCCC....",
		".ccccccccccc....",
	],
}

# Curled-up keeper for the roll (11x11, rotated in 90 degree steps). '@' = scarf root.
const BALL := [
	"...HHHHH...",
	".HHHHHHHHH.",
	".HHHHHHHHH.",
	"HHHHHHHHHHH",
	"RRRRRRRRRR@",
	"CCCCCCCCCCC",
	"CCCCCCCCCCC",
	"CCCCCCCCCCC",
	".CCCCCCCCK.",
	".CCCCCCCKK.",
	"...CCCCC...",
]

static var _atlas: ImageTexture
static var _flash: ImageTexture
static var _image: Image
static var _frames := {}


static func ensure() -> void:
	if _atlas == null:
		_bake()


static func atlas() -> ImageTexture:
	ensure()
	return _atlas


static func flash_atlas() -> ImageTexture:
	ensure()
	return _flash


static func image() -> Image:
	ensure()
	return _image


## {rect: Rect2, scarf: Vector2i, hand: Vector2i} (anchors in frame coords, NONE = hidden).
static func frame(anim: String, dir: String, i: int) -> Dictionary:
	ensure()
	var arr: Array = _frames[anim + "_" + dir]
	return arr[posmod(i, arr.size())]


# --- bake ----------------------------------------------------------------------

static func _bake() -> void:
	_image = Image.create(COLS * FW, ANIM_ORDER.size() * DIRS.size() * FH, false, Image.FORMAT_RGBA8)
	var row := 0
	for anim in ANIM_ORDER:
		for dir in DIRS:
			var list: Array = []
			for i in ANIM_LEN[anim]:
				var f := _compose(anim, dir, i)
				var img := _render(f.g)
				var at := Vector2i(i * FW, row * FH)
				_image.blit_rect(img, Rect2i(0, 0, FW, FH), at)
				list.append({"rect": Rect2(at, Vector2(FW, FH)), "scarf": f.scarf, "hand": f.hand})
			_frames[anim + "_" + dir] = list
			row += 1
	var white := _image.duplicate()
	for y in white.get_height():
		for x in white.get_width():
			if white.get_pixel(x, y).a > 0.0:
				white.set_pixel(x, y, Color.WHITE)
	_atlas = ImageTexture.create_from_image(_image)
	_flash = ImageTexture.create_from_image(white)


# --- compose -------------------------------------------------------------------

static func _compose(anim: String, dir: String, i: int) -> Dictionary:
	var base := "right" if dir == "left" else dir
	var f: Dictionary
	match anim:
		"idle":
			f = _pose(base, {"head_dy": [0, 0, 1, 1][i]})
		"walk":
			f = _pose(base, _walk_params(base, i))
		"roll":
			if i == 0 or i == 5:
				f = _pose(base, {"bob": 2, "legs": [], "hands_dy": 2})
			else:
				var k := i - 1 if base != "up" else (4 - i) % 4
				f = _ball(k)
		"hurt":
			f = _pose(base, {"head_dy": -1 if i == 0 else 0, "hurt": true, "hands_dy": -1, "bob": 1 if i == 1 else 0})
		"cast":
			f = _pose(base, _cast_params(base, i))
	if dir == "left":
		f = _mirror(f)
	return f


static func _blank() -> Array:
	var g := []
	g.resize(FW * FH)
	g.fill(".")
	return g


static func _put(g: Array, x: int, y: int, ch: String) -> void:
	if x >= 0 and y >= 0 and x < FW and y < FH:
		g[y * FW + x] = ch


static func _cell(g: Array, x: int, y: int) -> String:
	if x < 0 or y < 0 or x >= FW or y >= FH:
		return "."
	return g[y * FW + x]


static func _stamp(g: Array, rows: Array, dx: int, dy: int) -> void:
	for y in rows.size():
		var s: String = rows[y]
		for x in s.length():
			if s[x] != ".":
				_put(g, x + dx, y + dy, s[x])


static func _take_anchor(g: Array, mark: String, as_ch: String) -> Vector2i:
	for i in g.size():
		if g[i] == mark:
			g[i] = as_ch
			return Vector2i(i % FW, i / FW)
	return NONE


## p: bob, head_dy, legs [[x,y,ch]...], hands [[x,y]...] (first = lantern hand),
##    sway (hem dx), hurt (squint), arm (shoulder->hand sleeve for cast).
static func _pose(base: String, p: Dictionary) -> Dictionary:
	var g := _blank()
	var bob: int = p.get("bob", 0)
	var legs: Array = p.get("legs", _idle_legs(base))
	for l in legs:
		_put(g, l[0], l[1], l[2])
	# body on its own layer so the hem can sway without dragging the legs
	var body := _blank()
	_stamp(body, BODY[base], 0, bob)
	var sway: int = p.get("sway", 0)
	if sway != 0:
		for y in [15 + bob, 16 + bob]:
			_shift_row(body, y, sway)
	for i in body.size():
		if body[i] != ".":
			g[i] = body[i]
	_stamp(g, HEAD[base], 0, bob + p.get("head_dy", 0))
	if p.get("hurt", false):
		_squint(g, base, bob + p.get("head_dy", 0))
	var hands: Array = p.get("hands", _idle_hands(base))
	var hdy: int = p.get("hands_dy", 0)
	var arm = p.get("arm", null)
	if arm != null:
		for q in _line(arm[0], arm[1]):
			_put(g, q.x, q.y + bob, "C")
	for h in hands:
		var hy: int = h[1] + bob + hdy
		if arm == null and base == "right":
			_put(g, h[0], hy - 1, "c")
		_put(g, h[0], hy, "S")
	var scarf := _take_anchor(g, "@", "R")
	var hand := NONE
	if not hands.is_empty():
		hand = Vector2i(hands[0][0], hands[0][1] + bob + hdy)
	return {"g": g, "scarf": scarf, "hand": hand}


static func _shift_row(g: Array, y: int, dx: int) -> void:
	if y < 0 or y >= FH:
		return
	var row := []
	for x in FW:
		row.append(_cell(g, x - dx, y))
	for x in FW:
		g[y * FW + x] = row[x]


static func _squint(g: Array, base: String, dy: int) -> void:
	match base:
		"down":
			for x in [5, 6, 8, 9]:
				_put(g, x, 7 + dy, "e")
		"right":
			_put(g, 10, 7 + dy, "e")
			_put(g, 11, 7 + dy, "e")


static func _line(a: Vector2i, b: Vector2i) -> Array:
	var out := []
	var n: int = maxi(absi(b.x - a.x), absi(b.y - a.y))
	for i in n:
		out.append(Vector2i(Vector2(a).lerp(Vector2(b), float(i) / n).round()))
	return out


static func _idle_legs(base: String) -> Array:
	if base == "right":
		return [[5, 17, "k"], [5, 18, "k"], [6, 17, "K"], [7, 17, "K"], [6, 18, "K"], [7, 18, "K"], [8, 18, "K"]]
	return _leg(5, 17, 18, "K") + _leg(8, 17, 18, "K")


static func _idle_hands(base: String) -> Array:
	match base:
		"down":
			return [[13, 13], [1, 13]]
		"up":
			return [[1, 13], [13, 13]]
	return [[7, 14]]


static func _leg(x: int, top: int, foot: int, ch: String) -> Array:
	var out := []
	for y in range(top, foot + 1):
		out.append([x, y, ch])
		out.append([x + 1, y, ch])
	return out


static func _walk_params(base: String, i: int) -> Dictionary:
	var bob: int = [0, 1, 0, 0, 1, 0][i]
	var legs: Array
	var hands: Array
	var sway: int
	if base == "right":
		var front := [[8, 17], [9, 17], [9, 18], [10, 18]]
		var back := [[4, 17], [5, 17], [3, 18], [4, 18]]
		var down_f := [[8, 18], [9, 18]]
		var down_b := [[4, 18], [5, 18]]
		var plant := [[6, 17], [7, 17], [6, 18], [7, 18], [8, 18]]
		var lift := [[8, 17], [9, 17]]
		var near: Array = [front, down_f, plant, back, down_b, lift][i]
		var far: Array = [back, down_b, lift, front, down_f, plant][i]
		legs = _tag(far, "k") + _tag(near, "K")
		if i == 5:  # far leg planted, near leg swinging past in front
			legs = _tag(plant, "k") + _tag(lift, "K")
		hands = [[[5, 14], [6, 14], [8, 14], [10, 14], [9, 14], [7, 14]][i]]
		sway = [-1, -1, 0, -1, -1, 0][i]
	else:
		var l: Array = [_leg(4, 17, 18, "K"), _leg(5, 18, 18, "K"), _leg(5, 17, 18, "K"),
				_leg(4, 17, 17, "k"), _leg(5, 18, 18, "k"), []][i]
		var r: Array = [_leg(9, 17, 17, "k"), _leg(8, 18, 18, "k"), [],
				_leg(9, 17, 18, "K"), _leg(8, 18, 18, "K"), _leg(8, 17, 18, "K")][i]
		legs = l + r
		var swing: int = [1, 0, -1, -1, 0, 1][i]
		if base == "down":
			hands = [[13, 13 + swing], [1, 13 - swing]]
		else:
			hands = [[1, 13 - swing], [13, 13 + swing]]
		sway = [1, 1, 0, -1, -1, 0][i]
	return {"bob": bob, "legs": legs, "hands": hands, "sway": sway}


static func _tag(pts: Array, ch: String) -> Array:
	var out := []
	for q in pts:
		out.append([q[0], q[1], ch])
	return out


static func _cast_params(base: String, i: int) -> Dictionary:
	var bob: int = [1, 0, -1][i]
	match base:
		"down":
			var h: Array = [[11, 12], [13, 8], [13, 6]][i]
			return {"bob": bob, "hands": [h, [1, 13]], "arm": [Vector2i(11, 11), Vector2i(h[0], h[1])]}
		"up":
			var h: Array = [[3, 12], [1, 8], [1, 6]][i]
			return {"bob": bob, "hands": [h, [13, 13]], "arm": [Vector2i(3, 11), Vector2i(h[0], h[1])]}
	var h: Array = [[9, 12], [11, 8], [12, 6]][i]
	return {"bob": bob, "hands": [h], "arm": [Vector2i(8, 11), Vector2i(h[0], h[1])]}


static func _ball(k: int) -> Dictionary:
	var g := _blank()
	var n := BALL.size()
	for y in n:
		var s: String = BALL[y]
		for x in n:
			if s[x] == ".":
				continue
			var q := Vector2i(x, y)
			for _r in k:  # rotate 90 degrees clockwise about the centre
				q = Vector2i(n - 1 - q.y, q.x)
			_put(g, q.x + 2, q.y + 8, s[x])
	return {"g": g, "scarf": _take_anchor(g, "@", "R"), "hand": NONE}


static func _mirror(f: Dictionary) -> Dictionary:
	var g := _blank()
	for y in FH:
		for x in FW:
			_put(g, 14 - x, y, _cell(f.g, x, y))
	var m := func(v: Vector2i) -> Vector2i: return v if v == NONE else Vector2i(14 - v.x, v.y)
	return {"g": g, "scarf": m.call(f.scarf), "hand": m.call(f.hand)}


# --- shade + outline -----------------------------------------------------------

static func _render(g: Array) -> Image:
	var img := Image.create(FW, FH, false, Image.FORMAT_RGBA8)
	var boxes := {}
	for y in FH:
		for x in FW:
			var ch: String = g[y * FW + x]
			if ch == "." or not MATS[ch].has("shape"):
				continue
			var r: Rect2i = boxes.get(ch, Rect2i(x, y, 1, 1))
			boxes[ch] = r.expand(Vector2i(x, y)).expand(Vector2i(x + 1, y + 1))
	var light := LIGHT.normalized()
	for y in FH:
		for x in FW:
			var ch: String = g[y * FW + x]
			if ch == ".":
				continue
			var m: Dictionary = MATS[ch]
			if m.has("col"):
				img.set_pixel(x, y, m.col)
			elif m.has("tone"):
				img.set_pixel(x, y, m.pal[m.tone])
			else:
				img.set_pixel(x, y, m.pal[_tone(g, x, y, boxes[ch], m.shape, light)])
	# 1-dot outline, tinted by the material it wraps
	var out := img.duplicate()
	for y in FH:
		for x in FW:
			if g[y * FW + x] != ".":
				continue
			for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
				var n := _cell(g, x + d.x, y + d.y)
				if n != ".":
					var m: Dictionary = MATS[n]
					var base: Color = m.col if m.has("col") else m.pal[3]
					out.set_pixel(x, y, base.lerp(Color("#0b0818"), 0.72))
					break
	return out


static func _tone(g: Array, x: int, y: int, box: Rect2i, shape: int, light: Vector3) -> int:
	var c := Vector2(box.position) + Vector2(box.size) * 0.5
	var hs := Vector2(box.size) * 0.5
	var u := (x + 0.5 - c.x) / maxf(hs.x, 1.0)
	var v := (y + 0.5 - c.y) / maxf(hs.y, 1.0)
	var n: Vector3
	match shape:
		SPHERE:
			n = Vector3(u, v, sqrt(maxf(0.08, 1.0 - u * u - v * v)))
		CYL:
			n = Vector3(u, v * 0.35, sqrt(maxf(0.08, 1.0 - u * u)))
		_:
			n = Vector3(u * 0.35, v, sqrt(maxf(0.08, 1.0 - v * v)))
	var d := n.normalized().dot(light)
	if _cell(g, x + 1, y) == "." or _cell(g, x, y + 1) == ".":
		d -= 0.2
	if _cell(g, x - 1, y) == "." or _cell(g, x, y - 1) == ".":
		d += 0.12
	if d > 0.8:
		return 0
	if d > 0.5:
		return 1
	if d > 0.15:
		return 2
	return 3
