extends RefCounted
## DOTFALL UI look, built in code (no assets): colours, Theme, and small widget helpers.
## Use via `const UITheme := preload("res://scripts/ui/ui_theme.gd")` (no class_name on purpose).

const TEAL := Color(0.42, 0.93, 0.87)
const GOLD := Color(1.0, 0.8, 0.46)
const TEXT := Color(0.9, 0.95, 0.94)
const DIM := Color(0.52, 0.62, 0.63)
const PANEL_BG := Color(0.03, 0.05, 0.065, 0.9)
const ROSE := Color(1.0, 0.38, 0.45)
const FADE := 0.2

const DOT_PANEL := preload("res://shaders/ui/dot_panel.gdshader")

static var _theme: Theme
static var _fonts := {}
static var _panel_mat: ShaderMaterial


## Default font with letter spacing (cached per spacing/embolden).
static func font(spacing := 1, bold := 0.0) -> FontVariation:
	var key := "%d_%.2f" % [spacing, bold]
	if not _fonts.has(key):
		var f := FontVariation.new()
		f.base_font = ThemeDB.fallback_font
		f.spacing_glyph = spacing
		f.variation_embolden = bold
		_fonts[key] = f
	return _fonts[key]


static func box(bg: Color, border: Color, width := 1, radius := 12, shadow := Color(0, 0, 0, 0),
		shadow_size := 0, margin := 14.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.shadow_color = shadow
	s.shadow_size = shadow_size
	s.set_content_margin_all(margin)
	s.corner_detail = 10
	return s


static func build() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font(1)
	t.default_font_size = 24

	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.55))
	t.set_constant("shadow_offset_x", "Label", 0)
	t.set_constant("shadow_offset_y", "Label", 2)
	t.set_constant("shadow_outline_size", "Label", 4)

	t.set_stylebox("panel", "PanelContainer", box(PANEL_BG, Color(TEAL, 0.38), 2, 20,
		Color(TEAL, 0.08), 18, 28.0))
	t.set_stylebox("panel", "Panel", box(PANEL_BG, Color(TEAL, 0.38), 2, 20, Color(TEAL, 0.08), 18))

	# Buttons: quiet at rest, warm gold glow when focused/hovered (hover grabs focus, see button()).
	var normal := box(Color(1, 1, 1, 0.025), Color(TEAL, 0.16), 1, 12, Color(0, 0, 0, 0), 0, 12.0)
	var lit := box(Color(GOLD, 0.11), Color(GOLD, 0.85), 2, 12, Color(GOLD, 0.22), 12, 12.0)
	var pressed := box(Color(GOLD, 0.2), Color(GOLD, 1.0), 2, 12, Color(GOLD, 0.3), 14, 12.0)
	var focus := box(Color(0, 0, 0, 0), Color(GOLD, 0.85), 2, 12, Color(GOLD, 0.22), 12, 12.0)
	focus.draw_center = false
	var disabled := box(Color(1, 1, 1, 0.01), Color(TEAL, 0.06), 1, 12, Color(0, 0, 0, 0), 0, 12.0)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", lit)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("focus", "Button", focus)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color(1, 0.96, 0.86))
	t.set_color("font_focus_color", "Button", Color(1, 0.96, 0.86))
	t.set_color("font_pressed_color", "Button", Color(1, 0.96, 0.86))
	t.set_color("font_hover_pressed_color", "Button", Color(1, 0.96, 0.86))
	t.set_color("font_disabled_color", "Button", Color(DIM, 0.45))
	t.set_font("font", "Button", font(3))
	t.set_font_size("font_size", "Button", 24)

	# Slider
	var track := box(Color(TEAL, 0.14), Color(0, 0, 0, 0), 0, 4, Color(0, 0, 0, 0), 0, 0.0)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := box(Color(TEAL, 0.75), Color(0, 0, 0, 0), 0, 4, Color(TEAL, 0.3), 6, 0.0)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	var fill_hi := fill.duplicate()
	fill_hi.bg_color = GOLD
	fill_hi.shadow_color = Color(GOLD, 0.35)
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill_hi)
	var sfocus := focus.duplicate()
	sfocus.set_expand_margin_all(10)
	t.set_stylebox("focus", "HSlider", sfocus)
	t.set_icon("grabber", "HSlider", _disc(26, TEXT))
	t.set_icon("grabber_highlight", "HSlider", _disc(26, GOLD))
	t.set_icon("grabber_disabled", "HSlider", _disc(26, DIM))

	var sep := StyleBoxLine.new()
	sep.color = Color(TEAL, 0.18)
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	t.set_constant("separation", "HSeparator", 18)
	_theme = t
	return t


## Antialiased filled disc texture (for slider grabbers).
static func _disc(d: int, c: Color) -> ImageTexture:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var r := d * 0.5
	for y in d:
		for x in d:
			var dist := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var a := clampf(r - 2.0 - dist, 0.0, 1.0)
			var glow := clampf(1.0 - (dist - (r - 2.0)) / 2.0, 0.0, 1.0) * 0.35
			img.set_pixel(x, y, Color(c, maxf(a, glow)))
	return ImageTexture.create_from_image(img)


static func panel_material() -> ShaderMaterial:
	if _panel_mat == null:
		_panel_mat = ShaderMaterial.new()
		_panel_mat.shader = DOT_PANEL
	return _panel_mat


## Dark translucent panel with glowing edge and dot-grid backdrop.
static func panel(min_size := Vector2.ZERO) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = min_size
	p.material = panel_material()
	return p


static func label(text: String, size := 24, color := TEXT, spacing := 1, bold := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if spacing != 1 or bold != 0.0:
		l.add_theme_font_override("font", font(spacing, bold))
	return l


## Gold small-caps style heading with wide letter spacing.
static func heading(text: String, size := 30) -> Label:
	var l := label(text.to_upper(), size, GOLD, 7, 0.4)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_shadow_color", Color(GOLD, 0.25))
	l.add_theme_constant_override("shadow_outline_size", 10)
	l.add_theme_constant_override("shadow_offset_y", 0)
	return l


## Menu button: mouse hover moves focus, so there is only ever one highlight.
static func button(text: String, min_w := 340.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 56)
	b.mouse_entered.connect(func(): if not b.disabled: b.grab_focus())
	return b


## Fade + slide in. Ignores time scale (the ability wheel slows the game).
static func animate_in(c: CanvasItem, slide := Vector2(0, 24), delay := 0.0) -> void:
	c.modulate.a = 0.0
	if c.get_parent() is Container or slide == Vector2.ZERO:
		# containers own their children's position: tweening it fights the layout
		var tf := c.create_tween().set_ignore_time_scale(true)
		tf.tween_interval(delay)
		tf.tween_property(c, "modulate:a", 1.0, FADE * 1.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		return
	var target: Vector2 = c.position
	c.position = target + slide
	var tw := c.create_tween().set_ignore_time_scale(true).set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "modulate:a", 1.0, FADE)
	tw.tween_property(c, "position", target, FADE)


static func animate_out_and_free(c: CanvasItem, slide := Vector2(0, 16)) -> void:
	var tw := c.create_tween().set_ignore_time_scale(true).set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(c, "modulate:a", 0.0, FADE * 0.8)
	if not c.get_parent() is Container:
		tw.tween_property(c, "position", c.position + slide, FADE * 0.8)
	tw.chain().tween_callback(c.queue_free)


## Full-screen dim layer behind menus.
static func backdrop(alpha := 0.6) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(0.0, 0.012, 0.02, alpha)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	return r


## Standard modal: backdrop + centred glowing panel with a heading. Returns [root, content VBox].
static func modal(title: String, min_size := Vector2(480, 0)) -> Array:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop())
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var p := panel(min_size)
	center.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	if title != "":
		var h := heading(title)
		v.add_child(h)
		v.add_child(HSeparator.new())
	return [root, v]
