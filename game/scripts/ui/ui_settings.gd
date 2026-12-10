extends Control
## Settings screen + persistence (user://settings.cfg). UIRoot calls load_and_apply() at startup.
## Other systems can read UISettings.data.shake (screen shake toggle).

const UITheme := preload("res://scripts/ui/ui_theme.gd")
const PATH := "user://settings.cfg"

static var data := {"fullscreen": true, "volume": 0.8, "vsync": true, "shake": true}

var ui: Node
var first_focus: Control


static func load_and_apply(skip_window_mode := false) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for k in data:
			data[k] = cfg.get_value("settings", k, data[k])
	apply(skip_window_mode)


static func save() -> void:
	var cfg := ConfigFile.new()
	for k in data:
		cfg.set_value("settings", k, data[k])
	cfg.save(PATH)


## skip_window_mode: dev renders pass --windowed; don't force fullscreen over it.
static func apply(skip_window_mode := false) -> void:
	if not skip_window_mode and DisplayServer.get_name() != "headless":
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if data.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want:
			DisplayServer.window_set_mode(want)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if data.vsync else DisplayServer.VSYNC_DISABLED)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(data.volume), 0.0001)))
	AudioServer.set_bus_mute(0, float(data.volume) <= 0.001)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m: Array = UITheme.modal("Settings", Vector2(640, 0))
	add_child(m[0])
	var v: VBoxContainer = m[1]
	v.add_theme_constant_override("separation", 14)
	var fs := _toggle(v, "Display", "fullscreen", "Fullscreen", "Windowed")
	_toggle(v, "VSync", "vsync", "On", "Off")
	_toggle(v, "Screen shake", "shake", "On", "Off")
	var row := _row(v, "Master volume")
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.custom_minimum_size = Vector2(280, 56)
	row.add_child(hb)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = 5
	s.value = float(data.volume) * 100.0
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.mouse_entered.connect(s.grab_focus)
	hb.add_child(s)
	var pct := UITheme.label("%d%%" % s.value, 22, UITheme.DIM, 1)
	pct.custom_minimum_size = Vector2(64, 0)
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hb.add_child(pct)
	s.value_changed.connect(func(val):
		data.volume = val / 100.0
		pct.text = "%d%%" % val
		apply(true)
		save())
	v.add_child(HSeparator.new())
	var back := UITheme.button("Back", 300)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): ui.close_screen())
	v.add_child(back)
	first_focus = fs


func _row(v: VBoxContainer, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	var l := UITheme.label(text, 24, UITheme.TEXT, 2)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_FILL
	row.add_child(l)
	v.add_child(row)
	return row


## A two-state option: accept / click / left / right flips it.
func _toggle(v: VBoxContainer, text: String, key: String, on_text: String, off_text: String) -> Button:
	var b := UITheme.button("", 280)
	var refresh := func(): b.text = "‹   %s   ›" % (on_text if data[key] else off_text)
	refresh.call()
	var flip := func():
		data[key] = not data[key]
		refresh.call()
		apply(key != "fullscreen")
		save()
	b.pressed.connect(flip)
	b.gui_input.connect(func(e: InputEvent):
		if e.is_action_pressed("ui_left") or e.is_action_pressed("ui_right"):
			flip.call()
			b.accept_event())
	_row(v, text).add_child(b)
	return b
