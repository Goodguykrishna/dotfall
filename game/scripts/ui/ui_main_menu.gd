extends Control
## Main menu: animated dot field, dot-matrix "DOTFALL" title, Continue / New Game / Settings / Quit.

const UITheme := preload("res://scripts/ui/ui_theme.gd")
const MENU_BG := preload("res://shaders/ui/menu_bg.gdshader")

var ui: Node
var first_focus: Control


class DotTitle extends Control:
	const GLYPHS := {
		"D": ["XXXX.", "X...X", "X...X", "X...X", "X...X", "X...X", "XXXX."],
		"O": [".XXX.", "X...X", "X...X", "X...X", "X...X", "X...X", ".XXX."],
		"T": ["XXXXX", "..X..", "..X..", "..X..", "..X..", "..X..", "..X.."],
		"F": ["XXXXX", "X....", "X....", "XXXX.", "X....", "X....", "X...."],
		"A": [".XXX.", "X...X", "X...X", "XXXXX", "X...X", "X...X", "X...X"],
		"L": ["X....", "X....", "X....", "X....", "X....", "X....", "XXXXX"],
	}
	const WORD := "DOTFALL"
	const PITCH := 18.0
	var t := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2((WORD.length() * 6 - 1) * PITCH, 7 * PITCH) + Vector2(40, 40)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var cols := WORD.length() * 6 - 1
		var origin := (size - Vector2(cols, 7) * PITCH) * 0.5
		for li in WORD.length():
			var g: Array = GLYPHS[WORD[li]]
			for y in 7:
				for x in 5:
					var gx := li * 6 + x
					var p := origin + Vector2(gx + 0.5, y + 0.5) * PITCH
					var h := fposmod(sin(gx * 12.9898 + y * 78.233) * 43758.5453, 1.0)
					if g[y][x] != "X":
						draw_circle(p, 2.0, Color(UITheme.TEAL, 0.07), true, -1.0, true)
						continue
					var appear := clampf((t - 0.15 - h * 0.9 - gx * 0.012) / 0.35, 0.0, 1.0)
					if appear <= 0.0:
						draw_circle(p, 2.0, Color(UITheme.TEAL, 0.07), true, -1.0, true)
						continue
					var wave := 0.5 + 0.5 * sin(gx * 0.32 - y * 0.15 - t * 2.2)
					var glint := pow(0.5 + 0.5 * sin(gx * 0.11 - t * 0.9), 24.0)
					var col := Color(0.75, 0.98, 0.95).lerp(UITheme.GOLD, float(gx) / cols)
					col = col.lerp(Color.WHITE, glint * 0.8)
					var r := PITCH * (0.3 + 0.06 * wave) * (0.4 + 0.6 * appear)
					draw_circle(p, r * 2.1, Color(col, 0.06 * appear), true, -1.0, true)
					draw_circle(p, r * 1.45, Color(col, (0.1 + 0.12 * wave) * appear), true, -1.0, true)
					draw_circle(p, r, Color(col, (0.75 + 0.25 * wave) * appear), true, -1.0, true)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = MENU_BG
	bg.material = mat
	bg.resized.connect(func(): mat.set_shader_parameter("size", bg.size))
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	center.add_child(v)
	var title := DotTitle.new()
	title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(title)
	var sub := UITheme.label("A WORLD PAINTED IN LIGHT", 20, Color(UITheme.TEXT, 0.55), 10)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 72)
	v.add_child(gap)

	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(buttons)
	var items := []
	if GameState.has_save():
		items.append(["Continue", func(): ui.continue_requested.emit()])
	items.append(["New Game", func(): ui.new_game_requested.emit()])
	items.append(["Settings", func(): ui.open_screen("settings")])
	items.append(["Quit", func(): ui.quit_requested.emit()])
	var made: Array[Button] = []
	for it in items:
		var b := UITheme.button(it[0], 360)
		b.pressed.connect(it[1])
		buttons.add_child(b)
		made.append(b)
	# wrap focus top <-> bottom
	made[0].focus_neighbor_top = made[0].get_path_to(made[-1])
	made[-1].focus_neighbor_bottom = made[-1].get_path_to(made[0])
	first_focus = made[0]
	# buttons appear one by one after the title has lit up
	for i in made.size():
		UITheme.animate_in(made[i], Vector2.ZERO, 1.2 + i * 0.12)
	UITheme.animate_in(sub, Vector2.ZERO, 1.0)
