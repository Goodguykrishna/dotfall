extends Control
## Pause menu (tree is paused by UIRoot while any in-game screen is open).

const UITheme := preload("res://scripts/ui/ui_theme.gd")

var ui: Node
var first_focus: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m: Array = UITheme.modal("Paused", Vector2(460, 0))
	add_child(m[0])
	var v: VBoxContainer = m[1]
	var made: Array[Button] = []
	var items := [
		["Resume", func(): ui.close_screen()],
		["Inventory", func(): ui.open_screen("inventory")],
		["Map", func(): ui.open_screen("map")],
		["Settings", func(): ui.open_screen("settings")],
		["Save Game", _save],
		["Main Menu", func(): ui.main_menu_requested.emit()],
		["Quit", func(): ui.quit_requested.emit()],
	]
	for it in items:
		var b := UITheme.button(it[0], 400)
		b.pressed.connect(it[1].bind(b) if it[0] == "Save Game" else it[1])
		v.add_child(b)
		made.append(b)
	made[0].focus_neighbor_top = made[0].get_path_to(made[-1])
	made[-1].focus_neighbor_bottom = made[-1].get_path_to(made[0])
	first_focus = made[0]


func _save(b: Button) -> void:
	var ok := GameState.save_game()
	b.text = "Saved" if ok else "Save failed"
	if not ok:
		Events.toast.emit("Could not save the game")
	get_tree().create_timer(1.6, true, false, true).timeout.connect(func():
		if is_instance_valid(b): b.text = "Save Game")
