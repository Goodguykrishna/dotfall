extends Control
## Death screen: darkness eats the screen dot by dot, "The light fades…", then asks the game
## to respawn (Events.respawn_requested) and fades back in. Emits `finished` at the end.

signal finished

const UITheme := preload("res://scripts/ui/ui_theme.gd")
const DEATH := preload("res://shaders/ui/death.gdshader")
const FADE_OUT := 1.4
const HOLD := 0.8
const FADE_IN := 1.2

var _mat: ShaderMaterial


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mat = ShaderMaterial.new()
	_mat.shader = DEATH
	r.material = _mat
	add_child(r)
	var l := UITheme.label("The light fades…", 46, Color(1, 0.86, 0.66), 6, 0.2)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_shadow_color", Color(1, 0.7, 0.4, 0.35))
	l.add_theme_constant_override("shadow_outline_size", 16)
	l.add_theme_constant_override("shadow_offset_y", 0)
	l.modulate.a = 0.0
	add_child(l)

	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_method(_set_progress, 0.0, 1.0, FADE_OUT).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(l, "modulate:a", 1.0, 1.0).set_delay(0.6)
	tw.tween_interval(HOLD)
	tw.tween_callback(Events.respawn_requested.emit)
	tw.tween_property(l, "modulate:a", 0.0, 0.5)
	tw.tween_method(_set_progress, 1.0, 0.0, FADE_IN).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		finished.emit()
		queue_free())


func _set_progress(p: float) -> void:
	_mat.set_shader_parameter("progress", p)
