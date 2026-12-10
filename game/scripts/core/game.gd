extends Node
## One play session: dot screen, world, player, camera, respawn.

const DotScreenScript := preload("res://scripts/core/dot_screen.gd")
const WorldScript := preload("res://scripts/world/world.gd")
const PlayerScript := preload("res://scripts/player/player.gd")

var start_pos_m = null  # Vector2 in meters, or null
var dot_screen: Node
var world: Node2D
var player: CharacterBody2D
var camera: Camera2D


func _ready() -> void:
	dot_screen = DotScreenScript.new()
	add_child(dot_screen)
	world = WorldScript.new()
	dot_screen.viewport.add_child(world)
	world.load_world(GameState.world_id)

	player = PlayerScript.new()
	player.position = _spawn_point()
	world.add_entity(player)
	world.player = player

	dot_screen.dots_changed.connect(world.set_screen_dots)
	world.set_screen_dots(dot_screen.dots)

	world.build_all_now()

	camera = Camera2D.new()
	camera.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	dot_screen.viewport.add_child(camera)
	_apply_camera()

	Events.respawn_requested.connect(_respawn)
	if not GameState.quests.has("main"):
		Quests.start("main")
	Events.health_changed.emit(GameState.health, GameState.max_health)


func _spawn_point() -> Vector2:
	if start_pos_m != null:
		return start_pos_m * GameState.DOTS_PER_M
	if not GameState.checkpoint.is_empty():
		# saves from before the 8 km map hold W1 coordinates: re-derive from the shrine id
		GameState.checkpoint.pos = world.checkpoint_pos(GameState.checkpoint)
		return GameState.checkpoint.pos
	return world.spawn_dots


func _process(_delta: float) -> void:
	_apply_camera()


## Camera locked on the player (no lag smoothing: lag + whole-dot rendering = judder).
## The render origin is whole dots; the player's own sub-dot remainder is applied as a
## screen shift, so the player AND the world glide together with no 1-dot jitter.
func _apply_camera() -> void:
	var d := Vector2(dot_screen.dots)
	var p := player.position
	var r := p.round()
	var shift := r - p
	var whole := r - (d * 0.5).floor()
	var clamped := whole.clamp(Vector2.ZERO, world.size_dots - d - Vector2.ONE)
	if clamped.x != whole.x:
		shift.x = 0.0  # at the world edge the view stops; don't slide it
	if clamped.y != whole.y:
		shift.y = 0.0
	var origin := clamped - Vector2(dot_screen.MARGIN, dot_screen.MARGIN)
	camera.position = origin
	world.set_camera_origin(origin)
	RenderingServer.global_shader_parameter_set("cam_origin", origin)
	dot_screen.set_subpixel(shift)


# The dot SubViewport is shown via a TextureRect, so it gets no input on its own:
# forward whatever the UI didn't consume (UI handles ability switching first).
func _unhandled_input(e: InputEvent) -> void:
	dot_screen.viewport.push_input(e, true)


func _respawn() -> void:
	var pos: Vector2 = world.spawn_dots if GameState.checkpoint.is_empty() else GameState.checkpoint.pos
	player.respawn_at(pos)
	_apply_camera()
	world.build_all_now()
	GameState.heal(GameState.max_health)
	Events.player_respawned.emit(pos)
