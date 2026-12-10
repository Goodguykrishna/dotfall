extends "res://tests/test_base.gd"
## Inventory screen built directly (not via UIRoot, so the tree is never paused here).

const Inventory := preload("res://scripts/ui/ui_inventory.gd")


func _make() -> Control:
	var inv: Control = Inventory.new()
	add_child(inv)
	return inv


func test_items_show_in_slots_with_counts() -> void:
	GameState.add_item("light_shard", 4)
	GameState.add_item("sunberry", 2)
	var inv := _make()
	check(inv.slot_count("light_shard") == 4, "shard slot shows 4")
	check(inv.slot_count("sunberry") == 2, "sunberry slot shows 2")
	check(inv.slot_count("frost_key") == -1, "no slot for missing item")
	var filled: int = inv.slots.filter(func(b): return b.get_meta("id") != "").size()
	check(filled == 2, "exactly 2 filled slots, got %d" % filled)
	GameState.add_item("frost_key", 1)
	check(inv.slot_count("frost_key") == 1, "new item appears live")
	inv.queue_free()


func test_select_ability_updates_state() -> void:
	var inv := _make()
	inv.set_tab(1)
	inv.select_ability("season")
	check(GameState.ability_selected == "season", "season selected")
	inv.select_ability("echo")
	check(GameState.ability_selected == "season", "locked echo not selectable")
	inv.queue_free()


func test_sunberry_heals() -> void:
	GameState.add_item("sunberry", 2)
	GameState.damage(2)
	var inv := _make()
	var hp := GameState.health
	check(inv.use_item("sunberry"), "sunberry used")
	check(GameState.health == hp + 1, "healed one heart")
	check(GameState.item_count("sunberry") == 1, "one sunberry spent")
	check(inv.slot_count("sunberry") == 1, "slot count updated")
	check(not inv.use_item("light_shard"), "shard is not usable")
	GameState.heal(10)
	check(not inv.use_item("sunberry"), "not used at full health")
	check(GameState.item_count("sunberry") == 1, "nothing spent at full health")
	inv.queue_free()
