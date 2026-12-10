extends "res://tests/test_base.gd"


func test_inventory_add_remove_and_stack_cap() -> void:
	GameState.add_item("sunberry", 3)
	check(GameState.item_count("sunberry") == 3, "add 3")
	check(GameState.remove_item("sunberry", 2), "remove 2 ok")
	check(GameState.item_count("sunberry") == 1, "1 left")
	check(not GameState.remove_item("sunberry", 5), "can't remove more than held")
	GameState.add_item("frost_key", 50)
	check(GameState.item_count("frost_key") == 9, "capped at stack_max 9")


func test_ability_cycle_wraps() -> void:
	check(GameState.ability_selected == "dash", "starts on dash")
	GameState.cycle_ability(1)
	check(GameState.ability_selected == "season", "next = season")
	GameState.cycle_ability(1)
	check(GameState.ability_selected == "dash", "wraps to dash")
	GameState.select_ability("echo")
	check(GameState.ability_selected == "dash", "can't select locked ability")


func test_damage_to_zero_emits_died() -> void:
	var died := [false]
	var cb := func(): died[0] = true
	Events.player_died.connect(cb)
	GameState.damage(2)
	check(GameState.health == 3, "5-2=3")
	check(not died[0], "not dead yet")
	GameState.damage(10)
	check(GameState.health == 0 and died[0], "dead at 0")
	Events.player_died.disconnect(cb)


func test_frozen_only_in_winter() -> void:
	for pair in [[0.0, false], [1.0, false], [2.0, true], [3.0, false], [6.0, true]]:
		GameState.season = pair[0]
		check(GameState.is_frozen() == pair[1], "season %s frozen=%s" % pair)


func test_reveal_marks_discovered() -> void:
	var p := Vector2(1000, 1000)
	check(not GameState.is_discovered(p), "unseen at start")
	GameState.reveal(p, 20.0)
	check(GameState.is_discovered(p), "seen after reveal")
	check(not GameState.is_discovered(Vector2(3900, 3900)), "far corner still unseen")


func test_save_load_roundtrip() -> void:
	GameState.add_item("light_shard", 2)
	GameState.unlock_ability("vine")
	GameState.set_checkpoint("shrine_a", Vector2(800, 640))
	GameState.reveal(Vector2(800, 640), 10.0)
	GameState.season_target = 2
	check(GameState.save_game(9), "saved")
	GameState.new_game()
	check(GameState.load_game(9), "loaded")
	check(GameState.item_count("light_shard") == 2, "shards restored")
	check("vine" in GameState.abilities_unlocked, "ability restored")
	check(GameState.checkpoint.get("pos", Vector2.ZERO) == Vector2(800, 640), "checkpoint pos restored")
	check(GameState.is_discovered(Vector2(800, 640)), "discovery restored")
	check(GameState.season_target == 2, "season restored")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://saves/slot_9.json"))
