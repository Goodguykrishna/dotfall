extends CanvasLayer
## Root of all UI (crisp, not dotted). Contract: signals below + show_main_menu() / show_hud().
## Owns a full-rect Control with the code-built Theme; screens stack on top of the HUD.
## Routes UI hotkeys (pause, inventory, map, ability wheel, ability 1-8 / next / prev).
## Dev hook: --open=inventory|map|pause|wheel|death|settings|mainmenu|hud|dialogue|dialogue_choices|journal
##   (--winsize=WxH)

signal new_game_requested
signal continue_requested
signal main_menu_requested
signal quit_requested

const UITheme := preload("res://scripts/ui/ui_theme.gd")
const UISettings := preload("res://scripts/ui/ui_settings.gd")
const SCREENS := {
	"pause": preload("res://scripts/ui/ui_pause.gd"),
	"settings": preload("res://scripts/ui/ui_settings.gd"),
	"inventory": preload("res://scripts/ui/ui_inventory.gd"),
	"map": preload("res://scripts/ui/ui_map_screen.gd"),
}
const MainMenu := preload("res://scripts/ui/ui_main_menu.gd")
const HUD := preload("res://scripts/ui/ui_hud.gd")
const Wheel := preload("res://scripts/ui/ui_wheel.gd")
const Death := preload("res://scripts/ui/ui_death.gd")
const DialogueBox := preload("res://scripts/ui/ui_dialogue.gd")
const WHEEL_TIME_SCALE := 0.2
const TRAVEL_SHADER := preload("res://shaders/ui/travel.gdshader")
const TRAVEL_FADE := 0.6

var root: Control
var using_pad := false
var hud: Control
var menu: Control
var wheel: Control
var death: Control
var dialogue: Control  # lives under the screens; created with the HUD
var _stack: Array[Control] = []
var _focus_memory: Array = []  # focus owner below each pushed screen
var _in_game := false
var _args := {}
var _traveling := false


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else true
	root = Control.new()
	root.name = "UI"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UITheme.build()
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(root)
	UISettings.load_and_apply(_args.has("windowed") or _args.has("winsize"))
	if _args.has("winsize"):
		var s: PackedStringArray = String(_args.winsize).split("x")
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(int(s[0]), int(s[1])))
	Events.player_died.connect(_on_player_died)
	if _args.has("open"):
		get_tree().create_timer(0.5, true, false, true).timeout.connect(_dev_open)


func show_main_menu() -> void:
	_clear()
	_in_game = false
	menu = MainMenu.new()
	menu.ui = self
	root.add_child(menu)
	_focus(menu.first_focus)


func show_hud() -> void:
	_clear()
	_in_game = true
	hud = HUD.new()
	hud.ui = self
	root.add_child(hud)
	dialogue = DialogueBox.new()
	root.add_child(dialogue)


## Removes every screen and restores time scale / pause / focus.
func _clear() -> void:
	for c in root.get_children():
		c.queue_free()
	if Dialogue.active:
		Dialogue.finish()  # the player is locked while a dialogue is active
	hud = null
	dialogue = null
	_traveling = false
	menu = null
	wheel = null
	death = null
	_stack.clear()
	_focus_memory.clear()
	_reset_overlays()


func _reset_overlays() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	if root.is_inside_tree():
		root.get_viewport().gui_release_focus()


# --- screen stack ------------------------------------------------------------

func open_screen(id: String) -> Control:
	if is_instance_valid(death) or not SCREENS.has(id):
		return null
	if is_instance_valid(wheel):
		close_wheel(false)
	var s: Control = SCREENS[id].new()
	s.ui = self
	_focus_memory.append(root.get_viewport().gui_get_focus_owner())
	if not _stack.is_empty():
		_stack[-1].visible = false
	_stack.append(s)
	root.add_child(s)
	UITheme.animate_in(s)
	_focus(s.first_focus)
	_update_pause()
	return s


func close_screen() -> void:
	if _stack.is_empty():
		return
	var s: Control = _stack.pop_back()
	var prev_focus = _focus_memory.pop_back()
	UITheme.animate_out_and_free(s)
	if not _stack.is_empty():
		_stack[-1].visible = true
	if is_instance_valid(prev_focus) and prev_focus.is_visible_in_tree():
		_focus(prev_focus)
	else:
		root.get_viewport().gui_release_focus()
	_update_pause()


func top_screen() -> Control:
	return _stack[-1] if not _stack.is_empty() else null


func _update_pause() -> void:
	if _in_game:
		get_tree().paused = not _stack.is_empty()


func _focus(c: Control) -> void:
	if is_instance_valid(c):
		c.grab_focus.call_deferred()


# --- ability wheel -----------------------------------------------------------

func open_wheel(sticky := false) -> void:
	if is_instance_valid(wheel) or GameState.abilities_unlocked.is_empty():
		return
	wheel = Wheel.new()
	wheel.ui = self
	wheel.sticky = sticky
	root.add_child(wheel)
	Engine.time_scale = WHEEL_TIME_SCALE


func close_wheel(apply := true) -> void:
	if not is_instance_valid(wheel):
		return
	if apply and wheel.hovered != "":
		GameState.select_ability(wheel.hovered)
	var w := wheel
	wheel = null
	Engine.time_scale = 1.0
	var tw := w.create_tween().set_ignore_time_scale(true)
	tw.tween_property(w, "modulate:a", 0.0, 0.12)
	tw.tween_callback(w.queue_free)


# --- death -------------------------------------------------------------------

func _on_player_died() -> void:
	if not _in_game or is_instance_valid(death):
		return
	for s in _stack:
		s.queue_free()
	_stack.clear()
	_focus_memory.clear()
	if is_instance_valid(wheel):
		wheel.queue_free()
	wheel = null
	if is_instance_valid(dialogue):
		dialogue.close()
	if Dialogue.active:
		Dialogue.finish()
	_reset_overlays()
	death = Death.new()
	root.add_child(death)


# --- fast travel -------------------------------------------------------------

## "" if fast travel is allowed now, else the reason.
func travel_block_reason() -> String:
	if Dialogue.active:
		return "Not while talking."
	var w := get_tree().get_first_node_in_group("world")
	if w == null or not w.has_method("fast_travel"):
		return "The shrines are silent."
	var p = w.get("player")
	if is_instance_valid(p) and w.terrain and w.terrain.is_blocked(p.position):
		return "You can't travel from deep water."
	return ""


## Dots dissolve to dark, World.fast_travel(id), close the map, dots dissolve back.
func fast_travel(id: String) -> void:
	if _traveling or travel_block_reason() != "":
		return
	_traveling = true
	var veil := ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	var mat := ShaderMaterial.new()
	mat.shader = TRAVEL_SHADER
	veil.material = mat
	root.add_child(veil)
	var tw := veil.create_tween().set_ignore_time_scale(true)
	tw.tween_method(func(v): mat.set_shader_parameter("progress", v), 0.0, 1.0, TRAVEL_FADE)
	tw.tween_callback(func():
		var w := get_tree().get_first_node_in_group("world")
		var ok: bool = w != null and w.fast_travel(id)
		while not _stack.is_empty():
			close_screen()
		if not ok:
			Events.toast.emit("The shrine did not answer."))
	tw.tween_interval(0.15)
	tw.tween_method(func(v): mat.set_shader_parameter("progress", v), 1.0, 0.0, TRAVEL_FADE)
	tw.tween_callback(func():
		veil.queue_free()
		_traveling = false)


# --- input -------------------------------------------------------------------

func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		using_pad = true
	elif e is InputEventKey or e is InputEventMouseButton:
		using_pad = false


func _unhandled_input(e: InputEvent) -> void:
	if is_instance_valid(death):
		get_viewport().set_input_as_handled()  # input frozen until respawn
		return
	if _traveling:
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(dialogue) and dialogue.open:
		dialogue.handle_input(e)
		get_viewport().set_input_as_handled()  # no hotkeys, and the closing press never reaches the player
		return
	if is_instance_valid(wheel):
		return
	var top := top_screen()
	if top:
		if top.has_method("handle_input") and top.handle_input(e):
			get_viewport().set_input_as_handled()
		elif e.is_action_pressed("ui_cancel") or (_in_game and e.is_action_pressed("pause")):
			close_screen()
			get_viewport().set_input_as_handled()
		return
	if not _in_game:
		return
	var handled := true
	if e.is_action_pressed("pause"):
		open_screen("pause")
	elif e.is_action_pressed("inventory"):
		open_screen("inventory")
	elif e.is_action_pressed("map"):
		open_screen("map")
	elif e.is_action_pressed("ability_wheel"):
		open_wheel()
	elif e.is_action_pressed("ability_next"):
		GameState.cycle_ability(1)
	elif e.is_action_pressed("ability_prev"):
		GameState.cycle_ability(-1)
	else:
		handled = false
		for i in AbilityDB.ORDER.size():
			if e.is_action_pressed("ability_%d" % (i + 1)):
				GameState.select_ability(AbilityDB.ORDER[i])
				handled = true
	if handled:
		get_viewport().set_input_as_handled()


# --- dev ---------------------------------------------------------------------

func _dev_open() -> void:
	match String(_args.open):
		"mainmenu":
			show_main_menu()
		"settings":
			open_screen("settings")
		"pause":
			open_screen("pause")
		"map":
			open_screen("map")
		"wheel":
			open_wheel(true)
		"death":
			_on_player_died()
		"inventory":
			for pair in [["light_shard", 7], ["sunberry", 3], ["frost_key", 1], ["willow_leaf", 12], ["ember_seed", 2]]:
				GameState.add_item(pair[0], pair[1])
			GameState.damage(2)
			open_screen("inventory")
		"hud":
			GameState.damage(1)
			Events.region_entered.emit(1, "Willow Shore")
			GameState.add_item("light_shard", 1)
			Events.ability_used.emit(GameState.ability_selected)
		"dialogue":
			Dialogue.start("elder_maren")
			if _args.has("complete"):  # dev: render the finished line with its "next" mark
				dialogue.advance()
		"dialogue_choices":  # synthetic: choices + a long wrapping line (Dialogue.finish ignores it)
			Events.dialogue_started.emit("smith_brann", [{"who": "Brann", "text":
				"The forge has been cold for three days. Without a spark from the Lantern the steel won't take an edge, and a Keeper without a blade is a Keeper with a short story. Will you carry a coal for me?"}],
				[{"text": "I'll carry it"}, {"text": "Not now"}])
			dialogue.advance()
			dialogue.advance()
		"travel":  # dev: awaken every loaded shrine, open the map and ask to travel to the first
			var w := get_tree().get_first_node_in_group("world")
			for m in (w.get_markers() if w else []):
				if m.get("kind", "") == "checkpoint" and not GameState.activated_checkpoints.has(m.id):
					GameState.activated_checkpoints.append(m.id)
			var ms := open_screen("map")
			ms.map._refresh()
			var t: Array = ms.map.travel_targets()
			if not t.is_empty():
				ms._select(t[0])
				ms.ask_travel()
		"journal":
			for q in ["main", "herb", "ford"]:
				Quests.start(q)
			GameState.add_item("light_shard", 1)
			if _args.has("done"):  # dev: also show a completed quest
				Quests.complete("ford")
			var inv := open_screen("inventory")
			inv.set_tab(3)
