extends Control
## Full map (M): pan with move keys / stick / drag, zoom with wheel / +- / triggers.
## Fast travel: click an awakened shrine, or cycle them with Q/R (LB/RB) and press E / accept;
## a confirm box asks "Travel to <name>?" and UIRoot.fast_travel(id) does the rest.

const UITheme := preload("res://scripts/ui/ui_theme.gd")
const UIIcons := preload("res://scripts/ui/ui_icons.gd")
const MapView := preload("res://scripts/ui/ui_map_view.gd")

var ui: Node
var first_focus: Control
var map: Control
var _confirm: Control
var _travel_btn: Button
var _cycle := -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UITheme.backdrop(0.7))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var vp := get_viewport_rect().size
	var panel := UITheme.panel(Vector2(minf(1560, vp.x - 120), vp.y - 110))
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var w := MapView.get_world(get_tree())
	v.add_child(UITheme.heading(w.world_name if w and w.world_name != "" else "Map", 30))
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UITheme.box(Color(0.01, 0.02, 0.03, 1), Color(UITheme.TEAL, 0.2), 1, 12,
		Color(0, 0, 0, 0), 0, 2.0))
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.clip_contents = true
	v.add_child(frame)
	map = MapView.new()
	map.marker_clicked.connect(func(m): _select(m); ask_travel())
	frame.add_child(map)

	var legend := HBoxContainer.new()
	legend.alignment = BoxContainer.ALIGNMENT_CENTER
	legend.add_theme_constant_override("separation", 36)
	v.add_child(legend)
	for e in [["you", "You"], ["town", "Town"], ["checkpoint", "Shrine (select to travel)"], ["npc", "Quest"], ["shard", "Light Shard"]]:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		var ic := Control.new()
		ic.custom_minimum_size = Vector2(26, 30)
		var kind: String = e[0]
		ic.draw.connect(func():
			var c := ic.size * 0.5
			if kind == "you":
				UIIcons.glow(ic, c, 9, UITheme.TEAL, 0.35)
				ic.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -11), c + Vector2(8, 8), c + Vector2(0, 3), c + Vector2(-8, 8)]), Color.WHITE)
			else:
				MapView.draw_marker(ic, kind, c, true, 1.2))
		hb.add_child(ic)
		var l := UITheme.label(e[1], 19, UITheme.DIM, 3)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size_flags_vertical = Control.SIZE_FILL
		hb.add_child(l)
		legend.add_child(hb)


func handle_input(e: InputEvent) -> bool:
	if is_instance_valid(_confirm):
		if e.is_action_pressed("ui_cancel") or e.is_action_pressed("pause"):
			_close_confirm()
			return true
		if e.is_action_pressed("interact") or e.is_action_pressed("use_ability"):
			var f := get_viewport().gui_get_focus_owner()
			if f is Button and not f.disabled:
				f.pressed.emit()
			return true
		return e is InputEventKey or e is InputEventJoypadButton
	if e.is_action_pressed("map"):
		ui.close_screen()
		return true
	if e.is_action_pressed("ability_next") or e.is_action_pressed("ability_prev"):
		var t: Array = map.travel_targets()
		if not t.is_empty():
			_cycle = posmod(_cycle + (1 if e.is_action_pressed("ability_next") else -1), t.size())
			_select(t[_cycle])
			map.focus_on(t[_cycle].pos / GameState.DOTS_PER_M)
		return true
	if (e.is_action_pressed("interact") or e.is_action_pressed("ui_accept")) and map.selected != "":
		ask_travel()
		return true
	return false


var _selected_marker := {}

func _select(m: Dictionary) -> void:
	_selected_marker = m
	map.selected = String(m.get("id", ""))


## Confirm box for the selected shrine.
func ask_travel() -> void:
	if _selected_marker.is_empty() or is_instance_valid(_confirm):
		return
	var nm := MapView.shrine_name(MapView.get_world(get_tree()), _selected_marker)
	var why: String = ui.travel_block_reason() if ui else "The shrines are silent."
	var mm := UITheme.modal("Fast travel", Vector2(560, 0))
	_confirm = mm[0]
	var v: VBoxContainer = mm[1]
	var q := UITheme.label("Travel to %s?" % nm, 28, UITheme.TEXT, 1)
	q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(q)
	if why != "":
		var r := UITheme.label(why, 20, UITheme.ROSE, 1)
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(r)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 16)
	v.add_child(hb)
	_travel_btn = UITheme.button("Travel", 220)
	_travel_btn.disabled = why != ""
	var id: String = map.selected
	_travel_btn.pressed.connect(func(): _close_confirm(); ui.fast_travel(id))
	hb.add_child(_travel_btn)
	var cancel := UITheme.button("Cancel", 220)
	cancel.pressed.connect(_close_confirm)
	hb.add_child(cancel)
	add_child(_confirm)
	UITheme.animate_in(_confirm, Vector2(0, 16))
	(cancel if _travel_btn.disabled else _travel_btn).grab_focus.call_deferred()


func _close_confirm() -> void:
	if is_instance_valid(_confirm):
		_confirm.queue_free()
	_confirm = null
	get_viewport().gui_release_focus()
