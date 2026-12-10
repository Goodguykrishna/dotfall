extends Node
## Prototype test scene "Willow Shore": side-view, layered, scrolling, shown as glowing dots.
## A/D or arrows move, W/Up/Space jump, Q = Season Shift.
## Winter freezes the inlet so you can walk across it to the rock and the light shard.

const RES := Vector2i(256, 144)
# keep these in sync with shaders/common.gdshaderinc
const WORLD_W := 768.0
const GAP := Vector2(330, 450)
const WATER_Y := 128.0
const ROCK := Vector3(560, 610, 98)  # x0, x1, top

const SEASONS := ["SUMMER", "AUTUMN", "WINTER", "SPRING"]
const SPEED := 55.0
const GRAVITY := 420.0
const JUMP := 150.0
const SEASON_SECONDS := 2.0
const SHARD := Vector2(585, 84)

var vp: SubViewport
var mats: Array[ShaderMaterial] = []
var player: Node2D
var shard: Node2D
var label: Label
var season := 0.0
var season_target := 0
var pos := Vector2(40, 0)
var vel := Vector2.ZERO
var on_floor := false
var last_safe := Vector2(40, 0)
var cam_x := 0.0
var shards := 0


func _ready() -> void:
	for a in [["left", KEY_A, KEY_LEFT], ["right", KEY_D, KEY_RIGHT],
			["jump", KEY_W, KEY_UP, KEY_SPACE], ["shift_season", KEY_Q]]:
		InputMap.add_action(a[0])
		for k in a.slice(1):
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(a[0], ev)

	# debug: `godot --path . -- --season=2 --x=300`
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--season="):
			season_target = int(arg.get_slice("=", 1))
			season = season_target
		elif arg.begins_with("--x="):
			pos.x = float(arg.get_slice("=", 1))
	pos.y = base_ground(pos.x)
	last_safe = pos
	cam_x = _cam_target()

	vp = SubViewport.new()
	vp.size = RES
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.snap_2d_transforms_to_pixel = true
	add_child(vp)

	_layer("res://shaders/world.gdshader")
	shard = preload("res://shard.gd").new()
	vp.add_child(shard)
	player = preload("res://player.gd").new()
	vp.add_child(player)
	_layer("res://shaders/front.gdshader")
	_layer("res://shaders/rays.gdshader")

	var ui := CanvasLayer.new()
	add_child(ui)
	var screen := TextureRect.new()
	screen.texture = vp.get_texture()
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.stretch_mode = TextureRect.STRETCH_SCALE
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dots := ShaderMaterial.new()
	dots.shader = load("res://shaders/dots.gdshader")
	dots.set_shader_parameter("grid", Vector2(RES))
	screen.material = dots
	ui.add_child(screen)

	label = Label.new()
	label.position = Vector2(16, 690)
	label.add_theme_color_override("font_color", Color(0.75, 0.9, 0.85, 0.8))
	ui.add_child(label)


func _layer(shader_path: String) -> void:
	var r := ColorRect.new()
	r.size = Vector2(RES)
	var m := ShaderMaterial.new()
	m.shader = load(shader_path)
	r.material = m
	vp.add_child(r)
	mats.append(m)


func base_ground(x: float) -> float:
	return 118.0 + 3.0 * sin(x * 0.021) + 2.0 * sin(x * 0.053 + 1.0)


func _in_gap(x: float) -> bool:
	return x > GAP.x and x < GAP.y


func _on_rock(x: float) -> bool:
	return x > ROCK.x and x < ROCK.y


func _frozen() -> bool:
	var s := fposmod(season, 4.0)
	return s > 1.6 and s < 2.4


## floor height under x (INF = no floor)
func surface(x: float) -> float:
	if _on_rock(x):
		return ROCK.z
	if _in_gap(x):
		return WATER_Y if _frozen() else INF
	return base_ground(x)


func _cam_target() -> float:
	return clampf(pos.x - 110.0, 0.0, WORLD_W - RES.x)


func _process(delta: float) -> void:
	delta = minf(delta, 1.0 / 30.0)
	if Input.is_action_just_pressed("shift_season"):
		season_target += 1
	season = move_toward(season, season_target, delta / SEASON_SECONDS)

	var dir := Input.get_axis("left", "right")
	vel.x = dir * SPEED
	if on_floor and Input.is_action_just_pressed("jump"):
		vel.y = -JUMP
		on_floor = false
	vel.y += GRAVITY * delta

	var old := pos
	var nx := clampf(pos.x + vel.x * delta, 4.0, WORLD_W - 4.0)
	# rock sides are walls unless you're above the top
	if _on_rock(nx) and not _on_rock(old.x) and old.y > ROCK.z + 0.5:
		nx = old.x
	pos.x = nx
	pos.y += vel.y * delta

	var surf := surface(pos.x)
	on_floor = false
	if vel.y >= 0.0 and pos.y >= surf - 0.01 and old.y <= surf + 3.0:
		pos.y = surf
		vel.y = 0.0
		on_floor = true

	if on_floor and not _in_gap(pos.x):
		last_safe = pos
	if pos.y > WATER_Y + 8.0:  # fell in the water
		pos = last_safe
		vel = Vector2.ZERO
		player.splash()

	if shards == 0 and pos.distance_to(SHARD + Vector2(0, 6)) < 9.0:
		shards = 1
		shard.collect()

	cam_x = lerpf(cam_x, _cam_target(), 1.0 - exp(-6.0 * delta))
	player.position = Vector2(pos.x - cam_x, pos.y)
	player.walking = on_floor and dir != 0.0
	player.airborne = not on_floor
	if dir != 0.0:
		player.facing = signf(dir)
	shard.position = SHARD - Vector2(cam_x, 0)

	for m in mats:
		m.set_shader_parameter("season", season)
		m.set_shader_parameter("cam_x", cam_x)
		m.set_shader_parameter("player_pos", player.position + Vector2(0, -5))
	label.text = "%s   ·   A/D move   ·   W jump   ·   Q shift season   ·   shards %d/1%s" % [
		SEASONS[season_target % 4], shards, "   ·   inlet frozen" if _frozen() else ""]
