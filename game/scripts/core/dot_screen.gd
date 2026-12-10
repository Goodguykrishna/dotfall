extends Node
## Renders the world into a low-res SubViewport and shows it full screen as glowing dots.
## Dot pitch is fixed (DOT_PX logical px); the dot count follows the screen's aspect,
## so any screen is filled edge to edge. 16:9 -> 384x216 visible dots.
## Smooth scrolling: the viewport renders 1 extra dot on every side and the picture is
## shifted by the camera's sub-dot fraction, so the world glides instead of stepping.

signal dots_changed(render_dots: Vector2i)

const DOT_PX := 5.0
const MARGIN := 1

var dots := Vector2i(384, 216)          # visible
var render_dots := Vector2i(386, 218)   # rendered (visible + margin)
var viewport: SubViewport
var _screen: TextureRect
var _mat: ShaderMaterial
var _pitch := Vector2(DOT_PX, DOT_PX)


func _ready() -> void:
	viewport = SubViewport.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.snap_2d_transforms_to_pixel = true
	viewport.snap_2d_vertices_to_pixel = true
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(viewport)

	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	_screen = TextureRect.new()
	_screen.texture = viewport.get_texture()
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.stretch_mode = TextureRect.STRETCH_SCALE
	_screen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # dots shader's glow tap
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/dots.gdshader")
	if not "--no-dots" in OS.get_cmdline_user_args():  # dev: perf A/B
		_screen.material = _mat
	layer.add_child(_screen)

	get_viewport().size_changed.connect(_resize)
	_resize()


func _resize() -> void:
	var logical := get_viewport().get_visible_rect().size
	dots = Vector2i(ceili(logical.x / DOT_PX), ceili(logical.y / DOT_PX))
	_pitch = logical / Vector2(dots)
	render_dots = dots + Vector2i(MARGIN, MARGIN) * 2
	viewport.size = render_dots
	_screen.size = Vector2(render_dots) * _pitch
	_mat.set_shader_parameter("grid", Vector2(render_dots))
	RenderingServer.global_shader_parameter_set("screen_dots", Vector2(render_dots))
	set_subpixel(Vector2.ZERO)
	dots_changed.emit(render_dots)


## frac = camera position minus its whole-dot part (0..1 on each axis)
func set_subpixel(frac: Vector2) -> void:
	_screen.position = -(Vector2(MARGIN, MARGIN) + frac) * _pitch
