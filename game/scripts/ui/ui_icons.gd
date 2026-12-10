extends RefCounted
## Procedural icons drawn with CanvasItem draw calls (no image assets, crisp at any res).
## Item icons from ItemDB color+shape; ability icons from AbilityDB color + a drawn glyph
## (the DB glyph characters are not in the default font, so each id has a vector glyph).

const UITheme := preload("res://scripts/ui/ui_theme.gd")

const HEART := [".XX.XX.", "XXXXXXX", "XXXXXXX", ".XXXXX.", "..XXX..", "...X..."]


static func glow(ci: CanvasItem, c: Vector2, r: float, col: Color, strength := 0.18) -> void:
	for i in 4:
		ci.draw_circle(c, r * (1.0 + i * 0.28), Color(col, strength / (i + 1.5)), true, -1.0, true)


static func draw_item(ci: CanvasItem, id: String, c: Vector2, s: float, alpha := 1.0) -> void:
	var it: Dictionary = ItemDB.get_item(id)
	var col: Color = it.color
	col.a = alpha
	var lite := col.lerp(Color(1, 1, 1, alpha), 0.55)
	var dark := Color(col.darkened(0.45), alpha)
	glow(ci, c, s * 0.32, col, 0.16 * alpha)
	match it.shape:
		"diamond":
			var t := c + Vector2(0, -s * 0.42)
			var b := c + Vector2(0, s * 0.42)
			var l := c + Vector2(-s * 0.27, -s * 0.05)
			var r := c + Vector2(s * 0.27, -s * 0.05)
			ci.draw_colored_polygon(PackedVector2Array([t, r, b, l]), col)
			ci.draw_colored_polygon(PackedVector2Array([t, c + Vector2(0, -s * 0.05), l]), lite)
			ci.draw_colored_polygon(PackedVector2Array([b, r, c + Vector2(0, -s * 0.05)]), dark)
			ci.draw_polyline(PackedVector2Array([t, r, b, l, t]), Color(1, 1, 1, 0.6 * alpha), 1.5, true)
		"circle":
			ci.draw_circle(c + Vector2(0, s * 0.06), s * 0.3, col, true, -1.0, true)
			ci.draw_circle(c + Vector2(-s * 0.1, -s * 0.04), s * 0.09, Color(1, 1, 1, 0.55 * alpha), true, -1.0, true)
			ci.draw_line(c + Vector2(0, -s * 0.22), c + Vector2(s * 0.08, -s * 0.38), Color(0.5, 0.8, 0.35, alpha), 3.0, true)
			_leaf(ci, c + Vector2(s * 0.08, -s * 0.33), Vector2(s * 0.2, -s * 0.06), Color(0.5, 0.85, 0.35, alpha))
		"key":
			var ring := c + Vector2(-s * 0.18, -s * 0.16)
			ci.draw_arc(ring, s * 0.15, 0, TAU, 28, col, s * 0.07, true)
			var a := ring + Vector2(s * 0.1, s * 0.1)
			var e := c + Vector2(s * 0.3, s * 0.3)
			ci.draw_line(a, e, col, s * 0.08, true)
			var n := (e - a).normalized().orthogonal()
			for k in [0.55, 0.8]:
				var p: Vector2 = a.lerp(e, k)
				ci.draw_line(p, p - n * s * 0.13, col, s * 0.07, true)
		"leaf":
			_leaf(ci, c + Vector2(-s * 0.26, s * 0.26), Vector2(s * 0.52, -s * 0.52), col)
			ci.draw_line(c + Vector2(-s * 0.32, s * 0.32), c + Vector2(s * 0.18, -s * 0.18), dark, 2.0, true)
		"seed":
			var pts := PackedVector2Array()
			for i in 24:
				var a := TAU * i / 24.0
				var r := s * (0.2 + 0.1 * (0.5 - 0.5 * cos(a)))
				pts.append(c + Vector2(sin(a) * r * 0.8, -cos(a) * r * 1.35) + Vector2(0, s * 0.04))
			ci.draw_colored_polygon(pts, col)
			ci.draw_circle(c + Vector2(-s * 0.05, -s * 0.06), s * 0.06, Color(1, 1, 0.8, 0.7 * alpha), true, -1.0, true)
			for i in 3:
				ci.draw_circle(c + Vector2(s * (0.24 + i * 0.05), -s * (0.3 - i * 0.12)), 1.8, Color(lite, 0.8 * alpha), true, -1.0, true)
		_:
			ci.draw_circle(c, s * 0.3, col, true, -1.0, true)


static func _leaf(ci: CanvasItem, base: Vector2, span: Vector2, col: Color) -> void:
	var n := span.orthogonal().normalized() * span.length() * 0.32
	var pts := PackedVector2Array()
	for i in 13:
		var t := i / 12.0
		pts.append(base + span * t + n * sin(t * PI))
	for i in range(11, 0, -1):
		var t := i / 12.0
		pts.append(base + span * t - n * sin(t * PI))
	ci.draw_colored_polygon(pts, col)


## Ability glyph inside a soft disc. s = diameter.
static func draw_ability(ci: CanvasItem, id: String, c: Vector2, s: float, locked := false, lit := true) -> void:
	var ab: Dictionary = AbilityDB.get_ability(id)
	var col: Color = ab.color
	if locked:
		col = Color(0.35, 0.42, 0.44)
	var r := s * 0.5
	if lit and not locked:
		glow(ci, c, r * 0.8, col, 0.22)
	ci.draw_circle(c, r, Color(0.02, 0.04, 0.05, 0.92), true, -1.0, true)
	ci.draw_circle(c, r, Color(col, 0.16 if not locked else 0.06), true, -1.0, true)
	ci.draw_arc(c, r - 1.0, 0, TAU, 48, Color(col, 0.9 if lit else 0.45), 2.0, true)
	var g := Color(col.lerp(Color.WHITE, 0.35), 1.0 if not locked else 0.6)
	if locked:
		_text_center(ci, "?", c, int(s * 0.42), g)
		return
	draw_glyph(ci, id, c, r * 0.55, g, maxf(2.0, s * 0.055))


static func draw_glyph(ci: CanvasItem, id: String, c: Vector2, r: float, g: Color, w: float) -> void:
	match id:
		"dash":
			for dx in [-0.45, 0.25]:
				var o := c + Vector2(dx * r, 0)
				ci.draw_polyline(PackedVector2Array([o + Vector2(-0.3, -0.6) * r, o + Vector2(0.3, 0) * r, o + Vector2(-0.3, 0.6) * r]), g, w, true)
		"season":
			for i in 3:
				var d := Vector2.from_angle(PI / 2 + i * PI / 3) * r
				ci.draw_line(c - d, c + d, g, w, true)
				for sgn in [-1.0, 1.0]:
					var p: Vector2 = c + d * 0.62 * sgn
					var dn: Vector2 = d.normalized() * sgn
					ci.draw_line(p, p + (dn.rotated(0.7)) * r * 0.32, g, w * 0.8, true)
					ci.draw_line(p, p + (dn.rotated(-0.7)) * r * 0.32, g, w * 0.8, true)
		"vine":
			var pts := PackedVector2Array()
			for i in 17:
				var t := i / 16.0
				pts.append(c + Vector2(-r + 2.0 * r * t, sin(t * TAU * 1.25) * r * 0.35 + r * 0.2))
			ci.draw_polyline(pts, g, w, true)
			ci.draw_arc(c + Vector2(r * 0.8, -r * 0.35), r * 0.3, PI * 0.5, PI * 2.0, 16, g, w, true)
			_leaf(ci, c + Vector2(-r * 0.3, r * 0.1), Vector2(r * 0.2, -r * 0.5), g)
		"glide":
			ci.draw_arc(c + Vector2(0, r * 0.35), r * 0.95, PI * 1.12, PI * 1.88, 24, g, w, true)
			for dx in [-0.6, 0.0, 0.6]:
				ci.draw_line(c + Vector2(dx * r, -r * 0.2 - (0.12 if dx == 0.0 else 0.0) * r), c + Vector2(0, r * 0.75), Color(g, 0.7), w * 0.6, true)
			ci.draw_circle(c + Vector2(0, r * 0.75), w * 1.2, g, true, -1.0, true)
		"lantern":
			var pts := PackedVector2Array()
			for i in 9:
				var a := -PI / 2 + i * TAU / 8.0
				pts.append(c + Vector2.from_angle(a) * (r if i % 2 == 0 else r * 0.3))
			ci.draw_colored_polygon(pts, g)
			glow(ci, c, r * 0.3, g, 0.3)
		"burrow":
			ci.draw_line(c + Vector2(-r, -r * 0.35), c + Vector2(r, -r * 0.35), Color(g, 0.6), w, true)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.5, -r * 0.05), c + Vector2(r * 0.5, -r * 0.05), c + Vector2(0, r * 0.85)]), g)
			for dx in [-0.75, 0.75]:
				ci.draw_circle(c + Vector2(dx * r, r * 0.3), w * 0.8, Color(g, 0.6), true, -1.0, true)
		"dive":
			for k in 3:
				var pts := PackedVector2Array()
				for i in 13:
					var t := i / 12.0
					pts.append(c + Vector2(-r + 2.0 * r * t, (k - 1) * r * 0.55 + sin(t * TAU) * r * 0.16))
				ci.draw_polyline(pts, Color(g, 1.0 - k * 0.2), w, true)
		"echo":
			for i in 12:
				var a := TAU * i / 12.0
				ci.draw_circle(c + Vector2.from_angle(a) * r, w * 0.75, Color(g, 0.8), true, -1.0, true)
			ci.draw_circle(c, r * 0.4, g, true, -1.0, true)
		_:
			_text_center(ci, "?", c, int(r * 1.4), g)


static func _text_center(ci: CanvasItem, t: String, c: Vector2, size: int, col: Color) -> void:
	var f := UITheme.font(0, 0.5)
	var sz := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	ci.draw_string(f, c + Vector2(-sz.x * 0.5, f.get_ascent(size) * 0.5 - f.get_descent(size) * 0.3), t,
		HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


## Key/button glyph: rounded key cap (keyboard) or round pad button.
static func draw_key(ci: CanvasItem, c: Vector2, text: String, pad := false, size := 34.0) -> void:
	if pad:
		var pc := {"A": Color(0.45, 0.9, 0.5), "B": Color(1, 0.45, 0.45), "X": Color(0.45, 0.7, 1), "Y": Color(1, 0.85, 0.4)}
		var col: Color = pc.get(text, UITheme.TEXT)
		ci.draw_circle(c, size * 0.5, Color(0.04, 0.06, 0.07, 0.95), true, -1.0, true)
		ci.draw_arc(c, size * 0.5 - 1, 0, TAU, 32, col, 2.0, true)
		_text_center(ci, text, c, int(size * 0.5), col)
		return
	var f := UITheme.font(0, 0.5)
	var fs := int(size * 0.5)
	var w := maxf(size, f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 16)
	var r := Rect2(c - Vector2(w, size) * 0.5, Vector2(w, size))
	var sb := UITheme.box(Color(0.04, 0.06, 0.07, 0.95), Color(UITheme.TEXT, 0.7), 2, 7)
	sb.border_width_bottom = 4
	sb.draw(ci.get_canvas_item(), r)
	_text_center(ci, text, c + Vector2(0, -1), fs, UITheme.TEXT)


static func draw_heart(ci: CanvasItem, origin: Vector2, pitch: float, fill: float, col: Color) -> void:
	## fill 0..1: rows lit from the bottom up (partial = draining).
	var rows := HEART.size()
	for y in rows:
		for x in HEART[y].length():
			if HEART[y][x] != "X":
				continue
			var p := origin + Vector2(x + 0.5, y + 0.5) * pitch
			var lit := (rows - y) / float(rows) <= fill + 0.001
			if lit:
				ci.draw_circle(p, pitch * 0.62, Color(col, 0.16), true, -1.0, true)
				ci.draw_circle(p, pitch * 0.4, col.lerp(Color.WHITE, 0.15 if y < 2 else 0.0), true, -1.0, true)
			else:
				ci.draw_circle(p, pitch * 0.3, Color(col, 0.2), true, -1.0, true)
