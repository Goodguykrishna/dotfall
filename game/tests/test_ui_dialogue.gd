extends "res://tests/test_base.gd"
## Dialogue box + quest tracker + journal, built directly (not via UIRoot).

const DialogueBox := preload("res://scripts/ui/ui_dialogue.gd")
const HUD := preload("res://scripts/ui/ui_hud.gd")
const Inventory := preload("res://scripts/ui/ui_inventory.gd")


func _cleanup(nodes: Array) -> void:
	if Dialogue.active:
		Dialogue.finish()
	Quests.reset()
	for n in nodes:
		n.free()  # now, so they don't catch the next test's signals


func test_talk_through_dialogue_advances_main() -> void:
	var box: Control = DialogueBox.new()
	add_child(box)
	Quests.start("main")
	check(Quests.stage("main") == 0, "main at stage 0")
	check(Dialogue.start("elder_maren"), "maren starts talking")
	check(box.open and box.lines.size() == 3, "box open with 3 lines")
	box.advance()  # completes the first line instantly
	check(box.line_done() and box.index == 0, "first press completes the line")
	var presses := 0
	while box.open and presses < 20:
		box.advance()
		presses += 1
	check(not box.open, "box closed after the last line")
	check(not Dialogue.active, "Dialogue.active false")
	check(Quests.stage("main") == 1, "main advanced to stage 1, got %d" % Quests.stage("main"))
	_cleanup([box])


func test_esc_finishes_without_choice() -> void:
	var box: Control = DialogueBox.new()
	add_child(box)
	Quests.start("main")
	Dialogue.start("elder_maren")
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	check(box.handle_input(esc), "esc consumed")
	check(not box.open and not Dialogue.active, "esc closes and finishes")
	_cleanup([box])


func test_choices_shown_then_chosen() -> void:
	var box: Control = DialogueBox.new()
	add_child(box)
	box.show_dialogue("smith_brann", [{"who": "Brann", "text": "Hm."}], [{"text": "Yes"}, {"text": "No"}])
	box.advance()  # complete
	box.advance()  # -> choices
	check(box.open and box._choice_box.get_child_count() == 2, "two choice buttons")
	box.advance()  # ignored while choosing
	check(box.open, "advance does not skip choices")
	(box._choice_box.get_child(1) as Button).pressed.emit()
	check(not box.open, "choice closes the box")
	_cleanup([box])


func test_tracker_follows_objective() -> void:
	var hud: Control = HUD.new()
	add_child(hud)
	check(hud.tracker_text() == "", "no tracked quest: tracker hidden")
	Quests.start("main")
	check(hud.tracker_text() == Quests.objective_text("main"), "tracker shows stage 0 objective")
	Dialogue.start("elder_maren")
	Dialogue.finish()
	GameState.add_item("light_shard", 1)
	check(Quests.objective_text("main").contains("(1/3)"), "objective counts shards")
	check(hud.tracker_text() == Quests.objective_text("main"), "tracker == objective after item: '%s'" % hud.tracker_text())
	_cleanup([hud])


func test_journal_lists_and_tracks() -> void:
	for q in ["main", "herb", "ford"]:
		Quests.start(q)
	Quests.complete("ford")
	var inv: Control = Inventory.new()
	add_child(inv)
	inv.set_tab(3)
	var ids: Array = inv.quest_buttons.map(func(b): return b.get_meta("id"))
	check(ids == ["main", "herb", "ford"], "active main first, completed last: %s" % [ids])
	inv.track_quest("herb")
	check(GameState.quest_tracked == "herb", "journal sets tracked quest")
	inv.track_quest("ford")
	check(GameState.quest_tracked == "herb", "completed quest not trackable")
	_cleanup([inv])


func test_map_travel_targets_only_awakened() -> void:
	var mv: Control = preload("res://scripts/ui/ui_map_view.gd").new()
	add_child(mv)
	mv._markers.assign([{"kind": "checkpoint", "id": "a", "pos": Vector2.ZERO}, {"kind": "checkpoint", "id": "b", "pos": Vector2.ZERO},
		{"kind": "npc", "pos": Vector2.ZERO, "active": true, "label": "Ivy"}])
	GameState.activated_checkpoints.assign(["b"])
	var ids: Array = mv.travel_targets().map(func(m): return m.id)
	check(ids == ["b"], "only awakened shrines are destinations: %s" % [ids])
	_cleanup([mv])
