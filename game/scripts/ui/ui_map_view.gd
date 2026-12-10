extends Control
## World map: terrain colour map drawn as dots, fog of war from GameState.discovered,
## shrine/shard/chest/npc markers, region names, player arrow.
## minimap = true: circular, follows the player (HUD). Otherwise pan/zoom (full map, inventory tab).
## Sizes come from the world (size_dots) and the images (map, fog, regions): any world size works.
## Full map: click an awakened shrine -> marker_clicked (fast travel, ui_map_screen.gd).

signal marker_clicked(m: Dictionary)

const UITheme := preload("res://scripts/ui/ui_theme.gd")
const UIIcons := preload("res://scripts/ui/ui_icons.gd")
const MAP_SHADER := preload("res://shaders/ui/map.gdshader")
const REFRESH := 0.5
const PAN_SPEED := 600.0  # px / s
const DEEPEST_VIEW_M := 400.0  # max zoom: the short side of the view shows this many metres
const MIN_MAX_ZOOM := 4.0
const NPC_LABEL_PPM := 2.0  # px per metre before townsfolk names fit

var minimap := false
var view_m := 160.0  # minimap: diameter shown, metres
var zoom := 1.0  # full map: multiplier over "fit"
var center_m := Vector2.ZERO  # set from the player / world centre on first refresh
var interactive := true

var _mat: ShaderMaterial
var _overlay: Control
var _t := 0.0
var _markers: Array[Dictionary] = []
var _centered := false
var selected := ""  # shrine id highlighted for fast travel
var _press_at := Vector2.INF

# Shared across all map views; rebuilt when the world node changes (build_map_image is slow).
static var _cache_world := 0
static var _map_tex: ImageTexture
static var _world_m := Vector2.ONE  # placeholder until a world loads (from world.size_dots)
static var _labels: Array = []  # [[name, pos_m], ...]
static var _fog_img: Image
static var _fog_tex: ImageTexture


class Overlay extends Control:
	var view: Control

	func _draw() -> void:
		view._draw_overlay(self)


func _ready() -> void:
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_mat = ShaderMaterial.new()
	_mat.shader = MAP_SHADER
	material = _mat
	_overlay = Overlay.new()
	_overlay.view = self
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)
	mouse_filter = Control.MOUSE_FILTER_IGNORE if minimap else Control.MOUSE_FILTER_STOP
	_refresh()


static func get_world(tree: SceneTree) -> Node:
	var w := tree.get_first_node_in_group("world")
	return w if is_instance_valid(w) and w.get("terrain") != null else null


func _refresh() -> void:
	var w := get_world(get_tree())
	if w == null:
		_markers.clear()
		return
	if w.get_instance_id() != _cache_world:
		_cache_world = w.get_instance_id()
		_map_tex = ImageTexture.create_from_image(w.terrain.build_map_image())
		_world_m = w.size_dots / GameState.DOTS_PER_M
		_labels = _region_labels(w)
	if _fog_img != GameState.discovered:
		_fog_img = GameState.discovered
		_fog_tex = ImageTexture.create_from_image(_fog_img)
	else:
		_fog_tex.update(_fog_img)
	_markers = w.get_markers()
	_mat.set_shader_parameter("map_tex", _map_tex)
	_mat.set_shader_parameter("fog_tex", _fog_tex)
	if not _centered:
		_centered = true
		center_m = _player_m(w) if _player_m(w) != null else _world_m * 0.5


## Region name at the centroid of its pixels (sampled every 5 m). None if regions are missing.
static func _region_labels(w: Node) -> Array:
	var img: Image = w.terrain.regions_img
	if img == null:
		return []
	var sums := {}
	for y in range(2, img.get_height(), 5):
		for x in range(2, img.get_width(), 5):
			var id := roundi(img.get_pixel(x, y).r * 255.0)
			if id > 0:
				var s: Array = sums.get(id, [Vector2.ZERO, 0])
				sums[id] = [s[0] + Vector2(x, y), s[1] + 1]
	var out := []
	for id in sums:
		var n: String = w.region_name(id)
		if n != "":
			out.append([n, sums[id][0] / sums[id][1] * (w.size_dots.x / GameState.DOTS_PER_M) / img.get_width()])
	return out


func _player_m(w: Node):
	var p = w.get("player")
	return p.position / GameState.DOTS_PER_M if is_instance_valid(p) else null


func _ppm() -> float:
	if minimap:
		return size.x / view_m
	return _fit_ppm() * zoom


func _fit_ppm() -> float:
	return minf(size.x / _world_m.x, size.y / _world_m.y) * 0.94


## Deep enough to read a town (DEEPEST_VIEW_M across), out to the whole world at 1.
func max_zoom() -> float:
	return maxf(MIN_MAX_ZOOM, minf(size.x, size.y) / DEEPEST_VIEW_M / maxf(_fit_ppm(), 0.0001))


## Awakened shrines on the map (fast-travel destinations).
func travel_targets() -> Array:
	return _markers.filter(func(m): return m.get("kind", "") == "checkpoint" and String(m.get("id", "")) in GameState.activated_checkpoints)


## Display name for a shrine marker: its label, else the region it stands in.
static func shrine_name(w: Node, m: Dictionary) -> String:
	if String(m.get("label", "")) != "":
		return m.label
	if w and w.terrain:
		var n: String = w.region_name(w.terrain.region_at(m.get("pos", Vector2.ZERO)))
		if n != "":
			return n + " Shrine"
	return "the Shrine"


func focus_on(pos_m: Vector2) -> void:
	center_m = pos_m.clamp(Vector2.ZERO, _world_m)


func to_local_px(pos_m: Vector2) -> Vector2:
	return size * 0.5 + (pos_m - center_m) * _ppm()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var real := delta / maxf(Engine.time_scale, 0.01)
	_t -= real
	if _t <= 0.0:
		_t = REFRESH
		_refresh()
	var w := get_world(get_tree())
	if minimap and w and _player_m(w) != null:
		center_m = _player_m(w)
	elif not minimap and interactive:
		var v := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		var rs := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
		if rs.length() > 0.25:
			v += rs
		center_m += v * PAN_SPEED * real / _ppm()
		var z := 0.0
		if Input.is_key_pressed(KEY_EQUAL) or Input.is_key_pressed(KEY_KP_ADD):
			z += 1.0
		if Input.is_key_pressed(KEY_MINUS) or Input.is_key_pressed(KEY_KP_SUBTRACT):
			z -= 1.0
		z += Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
		if absf(z) > 0.1:
			zoom = clampf(zoom * exp(z * 2.4 * real), 1.0, max_zoom())
		center_m = center_m.clamp(Vector2.ZERO, _world_m)
	queue_redraw()
	_overlay.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if minimap or not interactive:
		return
	if event is InputEventMouseButton and event.pressed:
		var f := 0.0
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			f = 1.2
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			f = 1.0 / 1.2
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_press_at = event.position
		if f != 0.0:
			var before: Vector2 = center_m + (event.position - size * 0.5) / _ppm()
			zoom = clampf(zoom * f, 1.0, max_zoom())
			center_m = before - (event.position - size * 0.5) / _ppm()
			accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.position.distance_to(_press_at) < 8.0:  # a click, not a drag
			var best := {}
			var bd := 24.0
			for m in travel_targets():
				var d: float = to_local_px(m.pos / GameState.DOTS_PER_M).distance_to(event.position)
				if d < bd:
					bd = d
					best = m
			if not best.is_empty():
				marker_clicked.emit(best)
				accept_event()
		_press_at = Vector2.INF
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		center_m -= event.relative / _ppm()
		center_m = center_m.clamp(Vector2.ZERO, _world_m)
		accept_event()


func _draw() -> void:
	if _map_tex == null or _fog_tex == null:
		return
	var ppm := _ppm()
	var r := Rect2(to_local_px(Vector2.ZERO), _world_m * ppm)
	_mat.set_shader_parameter("rect_pos", r.position)
	_mat.set_shader_parameter("rect_size", r.size)
	_mat.set_shader_parameter("pitch", 5.0 if minimap else 6.0)
	_mat.set_shader_parameter("mask", Vector3(size.x * 0.5, size.y * 0.5, size.x * 0.5 if minimap else 0.0))
	draw_texture_rect(_map_tex, r, false)


func _draw_overlay(o: Control) -> void:
	var w := get_world(get_tree())
	var rad := size.x * 0.5
	var mid := size * 0.5
	if w == null:
		var f := UITheme.font(4)
		var t := "UNCHARTED"
		var ts := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
		o.draw_string(f, mid - Vector2(ts.x * 0.5, -6), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UITheme.DIM)
		return
	if not minimap:
		var f := UITheme.font(5, 0.3)
		var fs := 20 if zoom < 2.0 else 24
		for l in _labels:
			if not GameState.is_discovered(l[1] * GameState.DOTS_PER_M):
				continue
			var p := to_local_px(l[1])
			var s: String = String(l[0]).to_upper()
			var ts := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			o.draw_string_outline(f, p - Vector2(ts.x * 0.5, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0, 0.02, 0.03, 0.8))
			o.draw_string(f, p - Vector2(ts.x * 0.5, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UITheme.TEXT, 0.92))
	var ms := 1.0 if minimap else clampf(0.8 + zoom * 0.2, 1.0, 1.8)
	for m in _markers:
		var pos: Vector2 = m.get("pos", Vector2.ZERO)
		if not GameState.is_discovered(pos):
			continue
		var p := to_local_px(pos / GameState.DOTS_PER_M)
		if minimap and p.distance_to(mid) > rad - 8:
			continue
		draw_marker(o, String(m.get("kind", "")), p, bool(m.get("active", false)), ms)
		if selected != "" and m.get("id", "") == selected:
			var k := 15.0 * ms + 2.0 * sin(Time.get_ticks_msec() * 0.006)
			o.draw_arc(p, k, 0, TAU, 48, UITheme.GOLD, 2.0, true)
			o.draw_arc(p, k + 5, 0, TAU, 48, Color(UITheme.GOLD, 0.3), 1.0, true)
		if m.get("kind", "") == "town" and not minimap:
			var f := UITheme.font(5, 0.4)
			var s: String = String(m.get("label", "")).to_upper()
			var fs := 22 if zoom < 3.0 else 26
			var ts := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var lp := p + Vector2(-ts.x * 0.5, -14 * ms - 6)
			o.draw_string_outline(f, lp, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 7, Color(0, 0.02, 0.03, 0.85))
			o.draw_string(f, lp, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITheme.GOLD)
		if m.get("kind", "") == "npc" and m.get("active", false) and not minimap and _ppm() >= NPC_LABEL_PPM:
			# townsfolk stand metres apart: names only once zoomed in enough to separate them
			var f := UITheme.font(3, 0.3)
			var s: String = String(m.get("label", ""))
			var ts := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 17)
			var lp := p + Vector2(-ts.x * 0.5, -12 * ms - 6)
			o.draw_string_outline(f, lp, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 6, Color(0, 0.02, 0.03, 0.85))
			o.draw_string(f, lp, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UITheme.GOLD)
	var pm = _player_m(w)
	if pm != null:
		var p := to_local_px(pm)
		var f = w.player.get("facing")
		var dir: Vector2 = f.normalized() if f is Vector2 and f != Vector2.ZERO else Vector2.DOWN
		var k := 9.0 * (1.0 if minimap else 1.3)
		UIIcons.glow(o, p, k, UITheme.TEAL, 0.35)
		o.draw_colored_polygon(PackedVector2Array([p + dir * k * 1.3, p + dir.rotated(2.5) * k, p - dir * k * 0.35, p + dir.rotated(-2.5) * k]), Color.WHITE)
	if minimap:
		o.draw_arc(mid, rad - 1.5, 0, TAU, 96, Color(UITheme.TEAL, 0.55), 2.5, true)
		o.draw_arc(mid, rad - 6, 0, TAU, 96, Color(UITheme.TEAL, 0.12), 1.0, true)
		o.draw_colored_polygon(PackedVector2Array([mid + Vector2(0, -rad + 2), mid + Vector2(6, -rad + 13), mid + Vector2(-6, -rad + 13)]), UITheme.GOLD)


static func draw_marker(o: CanvasItem, kind: String, p: Vector2, active: bool, s := 1.0) -> void:
	match kind:
		"checkpoint":
			var col := UITheme.GOLD if active else Color(UITheme.GOLD, 0.55)
			if active:
				UIIcons.glow(o, p, 6 * s, UITheme.GOLD, 0.35)
			var pts := PackedVector2Array([p + Vector2(0, -9) * s, p + Vector2(5, 0) * s, p + Vector2(0, 9) * s, p + Vector2(-5, 0) * s])
			if active:
				o.draw_colored_polygon(pts, col)
			else:
				pts.append(pts[0])
				o.draw_polyline(pts, col, 2.0, true)
		"shard":
			UIIcons.glow(o, p, 4 * s, Color(1, 0.95, 0.7), 0.4)
			o.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -6) * s, p + Vector2(4, 0) * s, p + Vector2(0, 6) * s, p + Vector2(-4, 0) * s]), Color(1, 0.97, 0.8))
		"chest":
			o.draw_rect(Rect2(p - Vector2(5, 4) * s, Vector2(10, 8) * s), Color(0.85, 0.6, 0.3), true)
			o.draw_rect(Rect2(p - Vector2(5, 4) * s, Vector2(10, 8) * s), Color(1, 0.85, 0.5), false, 1.5)
		"town":  # roof + walls
			UIIcons.glow(o, p, 7 * s, UITheme.GOLD, 0.3)
			o.draw_rect(Rect2(p + Vector2(-5, -1) * s, Vector2(10, 7) * s), UITheme.GOLD, true)
			o.draw_colored_polygon(PackedVector2Array([p + Vector2(-7, -1) * s, p + Vector2(0, -8) * s, p + Vector2(7, -1) * s]), UITheme.GOLD)
		"npc":  # active = has something to say about a quest
			if active:
				UIIcons.glow(o, p, 6 * s, UITheme.GOLD, 0.4)
				o.draw_circle(p, 4.5 * s, UITheme.GOLD, true, -1.0, true)
				o.draw_circle(p, 4.5 * s, Color(1, 0.97, 0.85), false, 1.2, true)
			else:
				o.draw_circle(p, 2.5 * s, Color(UITheme.TEXT, 0.5), true, -1.0, true)
		_:
			o.draw_circle(p, 3 * s, UITheme.TEXT, true, -1.0, true)
