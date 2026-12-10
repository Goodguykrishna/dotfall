extends Control
## Ability wheel (hold Tab / Y): radial of unlocked abilities. Point with mouse, stick or
## arrows; releasing selects. UIRoot slows the game (Engine.time_scale) while it is open.

const UITheme := preload("res://scripts/ui/ui_theme.gd")
const UIIcons := preload("res://scripts/ui/ui_icons.gd")
const RADIUS := 190.0
const SLOT := 92.0

var ui: Node
var sticky := false  # dev hook: stay open without the key held
var hovered := ""
var _t := 0.0
var _anim := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hovered = GameState.ability_selected


func _ids() -> Array:
	return GameState.abilities_unlocked


func _slot_pos(i: int, n: int) -> Vector2:
	return size * 0.5 + Vector2.from_angle(-PI / 2 + TAU * i / n) * RADIUS


func _pick(dir: Vector2) -> void:
	var ids := _ids()
	if ids.is_empty() or dir.length() < 0.01:
		return
	var best := -2.0
	for i in ids.size():
		var d := Vector2.from_angle(-PI / 2 + TAU * i / ids.size()).dot(dir.normalized())
		if d > best:
			best = d
			hovered = ids[i]


func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var d: Vector2 = e.position - size * 0.5
		if d.length() > 50:
			_pick(d)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		ui.close_wheel()


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.01)
	_t += real
	_anim = minf(1.0, _anim + real / UITheme.FADE)
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if stick.length() < 0.5:
		stick = Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if stick.length() > 0.5:
		_pick(stick)
	var keys := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if keys.length() > 0.5:
		_pick(keys)
	if not sticky and not Input.is_action_pressed("ability_wheel"):
		ui.close_wheel()
		return
	queue_redraw()


func _draw() -> void:
	var a := 1.0 - pow(1.0 - _anim, 3.0)
	var c := size * 0.5
	for i in 8:
		draw_circle(c, 520 - i * 40, Color(0, 0.01, 0.02, 0.1 * a), true, -1.0, true)
	var ids := _ids()
	var n := ids.size()
	draw_arc(c, RADIUS, 0, TAU, 128, Color(UITheme.TEAL, 0.18 * a), 2.0, true)
	for k in 60:
		draw_circle(c + Vector2.from_angle(TAU * k / 60.0 + _t * 0.15) * (RADIUS + 70), 1.6, Color(UITheme.TEAL, 0.25 * a), true, -1.0, true)
	for i in n:
		var id: String = ids[i]
		var p := c + (_slot_pos(i, n) - c) * (0.6 + 0.4 * a)
		var on := id == hovered
		if on:
			draw_line(c + (p - c).normalized() * 72, p - (p - c).normalized() * (SLOT * 0.5 + 10), Color(UITheme.GOLD, 0.5 * a), 2.0, true)
		UIIcons.draw_ability(self, id, p, SLOT * (1.18 if on else 1.0), false, on)
		if on:
			draw_arc(p, SLOT * 0.59 + 6, 0, TAU, 64, Color(UITheme.GOLD, 0.9 * a), 2.5, true)
	draw_circle(c, 64, Color(0.02, 0.04, 0.05, 0.92 * a), true, -1.0, true)
	draw_arc(c, 64, 0, TAU, 64, Color(UITheme.TEAL, 0.4 * a), 1.5, true)
	if hovered != "":
		var ab: Dictionary = AbilityDB.get_ability(hovered)
		var f := UITheme.font(5, 0.4)
		var nm: String = ab.name.to_upper()
		var ts := f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 30)
		var ty := c.y + RADIUS + SLOT * 0.5 + 70
		draw_string_outline(f, Vector2(c.x - ts.x * 0.5, ty), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, 8, Color(0, 0, 0, 0.6 * a))
		draw_string(f, Vector2(c.x - ts.x * 0.5, ty), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(UITheme.GOLD, a))
		var f2 := UITheme.font(1)
		var ds: String = ab.desc
		var ds_size := f2.get_string_size(ds, HORIZONTAL_ALIGNMENT_LEFT, -1, 21)
		draw_string_outline(f2, Vector2(c.x - ds_size.x * 0.5, ty + 38), ds, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, 6, Color(0, 0, 0, 0.6 * a))
		draw_string(f2, Vector2(c.x - ds_size.x * 0.5, ty + 38), ds, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color(UITheme.TEXT, 0.85 * a))
		UIIcons.draw_glyph(self, hovered, c, 26, Color(ab.color.lerp(Color.WHITE, 0.4), a), 3.0)
