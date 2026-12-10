extends Node2D
## Screen-space overlay inside the dot viewport, drawn above entities (z 100).
## World places it at the camera origin each frame; it sizes its rects to the viewport.
## Air layer: cloud shadows + seasonal particles (world-anchored). Light layer: additive
## sun rays, dust motes, fireflies. Both read the shader globals only.

var _air: ColorRect
var _light: ColorRect


func _ready() -> void:
	_air = _rect("res://shaders/overlay_air.gdshader")
	_light = _rect("res://shaders/overlay_light.gdshader")


func _rect(shader_path: String) -> ColorRect:
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load(shader_path)
	r.material = m
	add_child(r)
	return r


func _process(_delta: float) -> void:
	var size := get_viewport().get_visible_rect().size
	_air.size = size
	_light.size = size
