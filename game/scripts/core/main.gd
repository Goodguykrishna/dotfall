extends Node
## App flow: main menu <-> game. Handles dev command-line args:
##   --windowed  --skip-menu  --season=N  --pos=x,y (meters)  --scene=res://path(.tscn|.gd)

const GameScript := preload("res://scripts/core/game.gd")
const UIRootScript := preload("res://scripts/ui/ui_root.gd")

var args := {}
var ui: CanvasLayer
var game: Node


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else true
	if args.has("windowed"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1920, 1080))
	if args.has("scene"):
		var path: String = args.scene
		add_child(load(path).new() if path.ends_with(".gd") else load(path).instantiate())
		return

	if args.has("shot"):  # dev: true framebuffer screenshot; timer runs while paused (menus)
		get_tree().create_timer(2.5, true, false, true).timeout.connect(_shot)
	ui = UIRootScript.new()
	add_child(ui)
	ui.new_game_requested.connect(start_game.bind(false))
	ui.continue_requested.connect(start_game.bind(true))
	ui.main_menu_requested.connect(back_to_menu)
	ui.quit_requested.connect(get_tree().quit)
	if args.has("skip-menu"):
		start_game(false)
	else:
		ui.show_main_menu()


func start_game(continue_save: bool) -> void:
	if game:
		game.queue_free()
	if not (continue_save and GameState.load_game()):
		GameState.new_game()
	if args.has("world"):
		GameState.world_id = args.world
	if args.has("season"):
		GameState.season_target = int(args.season)
		GameState.season = GameState.season_target
	game = GameScript.new()
	if args.has("pos"):
		var p: PackedStringArray = String(args.pos).split(",")
		game.start_pos_m = Vector2(float(p[0]), float(p[1]))
	add_child(game)
	move_child(game, 0)
	get_tree().paused = false
	if not args.has("no-ui"):  # dev: perf A/B
		ui.show_hud()


func _process(_d: float) -> void:
	if args.has("perf") and Engine.get_process_frames() % 120 == 0:  # dev: frame-time breakdown
		print("perf fps=%d process=%.2fms physics=%.2fms draws=%d objs=%d" % [
			Engine.get_frames_per_second(),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])


func _shot() -> void:
	get_viewport().get_texture().get_image().save_png(String(args.shot))
	print("shot size ", get_viewport().get_texture().get_size(), " visible ", get_viewport().get_visible_rect().size,
		" window ", DisplayServer.window_get_size())
	get_tree().quit()


func back_to_menu() -> void:
	if game:
		game.queue_free()
		game = null
	get_tree().paused = false
	ui.show_main_menu()
