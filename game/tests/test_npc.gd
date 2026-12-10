extends "res://tests/test_base.gd"

const ObjectFactory := preload("res://scripts/world/objects/object_factory.gd")
const Placeholder := preload("res://scripts/world/objects/placeholder.gd")
const Art := preload("res://scripts/npc/npc_art.gd")


func _make(id: String) -> Node2D:
	var d := {"type": "npc", "x": 3, "y": 4, "seed": 1, "props": {"npc_id": id, "wander": 2}}
	var n := ObjectFactory.create(d)
	n.position = Vector2(3, 4) * 8.0
	add_child(n)
	n.setup(d)
	return n


func test_factory_creates_every_npc() -> void:
	for id in Art.IDS:
		var n := _make(id)
		check(n.get_script() != Placeholder, "%s is not the placeholder" % id)
		check(n.is_in_group("interactable"), "%s interactable" % id)
		check(n.get_prompt() == "Talk", "%s prompt" % id)
		check(n.npc_id == id and n.home == Vector2(24, 32), "%s id + home" % id)
		var m: Dictionary = n.get_marker()
		check(m.get("kind") == "npc" and m.get("id") == id and m.get("label") == Dialogue.npc_name(id), "%s marker dict" % id)
		n.free()


func test_interact_starts_dialogue_and_talks() -> void:
	var n := _make("child_pip")
	n.interact(null)
	check(Dialogue.active, "dialogue active after interact")
	check(n.is_talking(), "npc in talk state")
	Dialogue.finish()
	check(not Dialogue.active, "dialogue closed")
	check(not n.is_talking(), "talk state cleared")
	n.free()


func test_marker_follows_quest_state() -> void:
	var n := _make("herbalist_ivy")
	check(n.marker == "!", "ivy offers her quest on a new game (got '%s')" % n.marker)
	Quests.start("herb")
	check(n.marker == "…", "in progress after accepting")
	GameState.add_item("sunberry", 4)
	check(n.marker == "?", "ready to hand in")
	Quests.complete("herb")
	check(n.marker == "", "no marker once done")
	check(not n.get_marker().active, "map marker inactive once done")
	n.free()


func test_portraits() -> void:
	for id in Art.IDS + ["player"]:
		var t: Texture2D = Art.portrait(id)
		check(t != null and t.get_width() == 32 and t.get_height() == 32, "%s portrait 32x32" % id)
	check(Art.portrait("Elder Maren") == Art.portrait("elder_maren"), "display name lookup")
	check(Art.portrait("nobody") != null, "unknown -> non-null fallback")
