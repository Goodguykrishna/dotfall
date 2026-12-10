extends "res://tests/test_base.gd"


func test_main_quest_flow() -> void:
	Quests.start("main")
	check(Quests.stage("main") == 0, "starts at stage 0")
	check(Quests.npc_marker("elder_maren") == "?", "maren has something to say")
	check(Dialogue.start("elder_maren"), "talk to maren")
	Dialogue.finish()
	check(Quests.stage("main") == 1, "talking advances to shards")
	GameState.add_item("light_shard", 3)
	check(Quests.goal_met("main"), "3 shards meets goal")
	check(Quests.objective_text("main").begins_with("Return to Elder Maren"), "objective says return")
	Dialogue.start("elder_maren")
	Dialogue.finish()
	check(GameState.item_count("light_shard") == 0, "shards taken")
	check(GameState.get_flag("lantern_level") == 1, "lantern brightens")
	check(Quests.stage("main") == 2, "on to Lantern Isle")
	GameState.set_checkpoint("shrine_lantern_isle", Vector2.ZERO)
	check(Quests.goal_met("main"), "isle shrine meets goal")
	var hp := GameState.max_health
	Dialogue.start("elder_maren")
	Dialogue.finish()
	check(Quests.is_done("main"), "main done")
	check(GameState.max_health == hp + 1, "+1 max heart")


func test_side_quest_give_and_turn_in() -> void:
	check(Quests.npc_marker("herbalist_ivy") == "!", "ivy offers a quest")
	Dialogue.start("herbalist_ivy")
	Dialogue.finish()
	check(Quests.is_active("herb"), "herb started")
	GameState.add_item("sunberry", 5)
	check(Quests.npc_marker("herbalist_ivy") == "?", "ready to hand in")
	Dialogue.start("herbalist_ivy")
	Dialogue.finish()
	check(Quests.is_done("herb"), "herb done")
	check(GameState.item_count("sunberry") == 1, "4 berries taken")
	check(GameState.item_count("ember_seed") == 3, "reward given")


func test_flags_and_quests_saved() -> void:
	Quests.start("ford")
	GameState.set_flag("read:sign_ford")
	GameState.save_game(8)
	GameState.new_game()
	GameState.load_game(8)
	check(GameState.has_flag("read:sign_ford"), "flag restored")
	check(Quests.is_active("ford") and Quests.goal_met("ford"), "quest restored and ready")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://saves/slot_8.json"))


func test_dialogue_blocks_player_input_flag() -> void:
	Dialogue.start("child_pip")
	check(Dialogue.active, "dialogue active")
	Dialogue.finish()
	check(not Dialogue.active, "dialogue closed")
