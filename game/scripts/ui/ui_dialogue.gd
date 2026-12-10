extends Control
## Dialogue box (docs/town-quests.md), driven by Events.dialogue_started(npc_id, lines, choices).
## Bottom-centre panel: speaker plate, portrait, typewriter text, bouncing "next" mark, then
## choices (if any), then Dialogue.finish(choice). UIRoot owns it (created in show_hud) and routes
## all input here first while open (handle_input): nothing else reacts until it closes.

const UITheme := preload("res://scripts/ui/ui_theme.gd")
const NPC_ART := "res://scripts/npc/npc_art.gd"  # written by the npc workstream; may not exist
const CPS := 45.0
const WIDTH := 0.7  # of the screen
const HEIGHT := 220.0
const BOTTOM := 40.0
const PORTRAIT := 156.0
const SLIDE := 36.0

var open := false
var npc_id := ""
var lines: Array = []
var choices: Array = []
var index := 0

var _box: Control  # anchored panel root (plain Control, so offsets can be tweened)
var _plate: PanelContainer
var _name: Label
var _text: Label
var _frame: PanelContainer
var _next: Control
var _choice_box: HBoxContainer
var _chars := 0.0
var _time := 0.0
var _tw: Tween


class Badge extends Control:
	## Fallback portrait: initial letter in a gold ring of dots.
	var letter := "?"

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.42
		draw_circle(c, r, Color(UITheme.GOLD, 0.07), true, -1.0, true)
		for i in 36:
			var a := i * TAU / 36.0
			draw_circle(c + Vector2.from_angle(a) * r, 2.2 if i % 3 == 0 else 1.4, Color(UITheme.GOLD, 0.85 if i % 3 == 0 else 0.4), true, -1.0, true)
		var f := UITheme.font(0, 0.6)
		var fs := int(r * 1.05)
		var ts := f.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var p := c + Vector2(-ts.x * 0.5, f.get_ascent(fs) * 0.5 - f.get_descent(fs) * 0.5)
		draw_string_outline(f, p, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, Color(UITheme.GOLD, 0.12))
		draw_string(f, p, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITheme.GOLD)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	_box = Control.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.anchor_left = (1.0 - WIDTH) * 0.5
	_box.anchor_right = 1.0 - (1.0 - WIDTH) * 0.5
	_box.anchor_top = 1.0
	_box.anchor_bottom = 1.0
	add_child(_box)
	_place(0.0)

	var panel := Panel.new()
	panel.material = UITheme.panel_material()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_box.add_child(panel)

	# portrait, left, in a quiet frame
	_frame = PanelContainer.new()
	_frame.add_theme_stylebox_override("panel", UITheme.box(Color(0, 0, 0, 0.35), Color(UITheme.TEAL, 0.25), 1, 14,
		Color(0, 0, 0, 0), 0, 4.0))
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.position = Vector2(30, HEIGHT - 30 - PORTRAIT)
	_frame.size = Vector2(PORTRAIT, PORTRAIT)
	_frame.clip_contents = true
	_box.add_child(_frame)

	# text column: line + choices
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 30 + PORTRAIT + 34
	col.offset_top = 40
	col.offset_right = -58
	col.offset_bottom = -28
	col.add_theme_constant_override("separation", 12)
	_box.add_child(col)
	_text = UITheme.label("", 27, UITheme.TEXT, 1)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING  # words never hop lines
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.add_theme_constant_override("line_spacing", 6)
	col.add_child(_text)
	_choice_box = HBoxContainer.new()
	_choice_box.alignment = BoxContainer.ALIGNMENT_END
	_choice_box.add_theme_constant_override("separation", 14)
	_choice_box.visible = false
	col.add_child(_choice_box)

	# speaker plate straddling the top edge, top-left
	_plate = PanelContainer.new()
	var sb := UITheme.box(Color(0.05, 0.06, 0.06, 0.97), Color(UITheme.GOLD, 0.75), 1, 12, Color(UITheme.GOLD, 0.16), 10, 6.0)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	_plate.add_theme_stylebox_override("panel", sb)
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.position = Vector2(30, -22)
	_box.add_child(_plate)
	_name = UITheme.label("", 21, UITheme.GOLD, 5, 0.35)
	_plate.add_child(_name)

	# "next" mark, bottom-right
	_next = Control.new()
	_next.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_next.offset_left = -50
	_next.offset_top = -46
	_next.offset_right = -26
	_next.offset_bottom = -22
	_next.draw.connect(_draw_next)
	_box.add_child(_next)

	Events.dialogue_started.connect(show_dialogue)


func _exit_tree() -> void:
	if open and Dialogue.active:
		Dialogue.finish()  # never leave the player locked by a freed box


## Box offsets: s = 0 shown, 1 slid down out of place.
func _place(s: float) -> void:
	_box.offset_bottom = -BOTTOM + SLIDE * s
	_box.offset_top = _box.offset_bottom - HEIGHT


func show_dialogue(id: String, ls: Array, cs: Array) -> void:
	npc_id = id
	lines = ls
	choices = cs
	index = 0
	open = true
	visible = true
	for ch in _frame.get_children():
		ch.queue_free()
	_frame.add_child(_portrait(id))
	for ch in _choice_box.get_children():
		ch.free()
	_choice_box.visible = false
	if is_inside_tree():
		get_viewport().gui_release_focus()
	_show_line()
	if _tw:
		_tw.kill()
	modulate.a = 0.0
	_place(1.0)
	_tw = create_tween().set_ignore_time_scale(true).set_parallel(true)
	_tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw.tween_property(self, "modulate:a", 1.0, UITheme.FADE)
	_tw.tween_method(_place, 1.0, 0.0, UITheme.FADE * 1.3)


func _show_line() -> void:
	var l: Dictionary = lines[index] if index < lines.size() else {"who": "", "text": ""}
	_name.text = String(l.get("who", "")).to_upper()
	_plate.visible = _name.text != ""
	_plate.reset_size()
	_text.text = l.get("text", "")
	_chars = 0.0
	_text.visible_characters = 0
	# the npc's portrait dims while someone else (the player) speaks
	_frame.modulate = Color.WHITE if l.get("who", "") == Dialogue.npc_name(npc_id) else Color(1, 1, 1, 0.45)


func line_done() -> bool:
	return _chars >= _text.text.length()


## Complete the current line, else go to the next line / the choices / close.
func advance() -> void:
	if not open or _choice_box.visible:
		return
	if not line_done():
		_chars = _text.text.length()
		_text.visible_characters = -1
	elif index < lines.size() - 1:
		index += 1
		_show_line()
	elif not choices.is_empty():
		_show_choices()
	else:
		close(-1)


func _show_choices() -> void:
	for i in choices.size():
		var b := UITheme.button(String(choices[i].get("text", "")), 200)
		b.pressed.connect(close.bind(i))
		_choice_box.add_child(b)
	_choice_box.visible = true
	_choice_box.modulate.a = 0.0
	_choice_box.create_tween().set_ignore_time_scale(true).tween_property(_choice_box, "modulate:a", 1.0, 0.15)
	(_choice_box.get_child(0) as Control).grab_focus.call_deferred()


## Finish now (game state updates immediately), then fade the box out.
func close(choice := -1) -> void:
	if not open:
		return
	open = false
	if Dialogue.active:
		Dialogue.finish(choice)
	if is_inside_tree():
		get_viewport().gui_release_focus()
	if _tw:
		_tw.kill()
	_tw = create_tween().set_ignore_time_scale(true).set_parallel(true)
	_tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tw.tween_property(self, "modulate:a", 0.0, UITheme.FADE * 0.8)
	_tw.tween_method(_place, 0.0, 1.0, UITheme.FADE * 0.8)
	_tw.chain().tween_callback(func(): visible = false)


## UIRoot forwards every unhandled event while open; all of it is consumed.
func handle_input(e: InputEvent) -> bool:
	if not open:
		return false
	if e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel"):
		close(-1)
		return true
	var click: bool = e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT
	if not (click or e.is_action_pressed("interact") or e.is_action_pressed("use_ability") or e.is_action_pressed("ui_accept")):
		return true
	if not _choice_box.visible:
		advance()
	elif not click:
		var f := get_viewport().gui_get_focus_owner()
		if f is Button and f.get_parent() == _choice_box:
			f.pressed.emit()
		else:
			(_choice_box.get_child(0) as Control).grab_focus()
	return true


func _process(delta: float) -> void:
	if not open:
		return
	var real := delta / maxf(Engine.time_scale, 0.01)
	_time += real
	if not line_done():
		_chars = minf(_chars + CPS * real, _text.text.length())
		_text.visible_characters = -1 if line_done() else int(_chars)
	_next.visible = line_done() and not _choice_box.visible
	_next.queue_redraw()


func _draw_next() -> void:
	var c := _next.size * 0.5 + Vector2(0, -3.0 * absf(sin(_time * 4.0)))
	var pts := PackedVector2Array([c + Vector2(-9, -5), c + Vector2(9, -5), c + Vector2(0, 7)])
	_next.draw_colored_polygon(pts, Color(UITheme.GOLD, 0.25))
	_next.draw_colored_polygon(PackedVector2Array([pts[0] * 0.8 + c * 0.2, pts[1] * 0.8 + c * 0.2, pts[2] * 0.8 + c * 0.2]), UITheme.GOLD)


## Portrait from the npc workstream's npc_art.gd if present, else an initial-letter badge.
func _portrait(id: String) -> Control:
	if ResourceLoader.exists(NPC_ART):
		var s = load(NPC_ART)
		if s is Script and s.get_script_method_list().any(func(m): return m.name == "portrait"):
			var p = s.portrait(id)
			if p is Texture2D:
				var tr := TextureRect.new()
				tr.texture = p
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
				return tr
			if p is Control:
				p.mouse_filter = Control.MOUSE_FILTER_IGNORE
				return p
	var b := Badge.new()
	b.letter = Dialogue.npc_name(id).trim_prefix("Elder ").left(1).to_upper()
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b
