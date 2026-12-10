extends "res://tests/test_base.gd"

const ObjectFactory := preload("res://scripts/world/objects/object_factory.gd")
const Placeholder := preload("res://scripts/world/objects/placeholder.gd")
const TYPES := ["tree_willow", "tree_oak", "tree_pine", "bush", "rock", "boulder", "reeds",
	"flowers", "grass_tuft", "stump", "shrine", "shard", "chest", "sign"]
const SAVE := "user://saves/slot_0.json"


func _make(data: Dictionary) -> Node2D:
	var n := ObjectFactory.create(data)
	n.position = Vector2(data.get("x", 0), data.get("y", 0)) * 8.0
	add_child(n)
	n.setup(data)
	return n


func test_every_type_builds() -> void:
	for t in TYPES:
		var n := ObjectFactory.create({"type": t, "x": 1, "y": 1, "seed": 3})
		check(n is Node2D and n.has_method("setup"), "%s is Node2D with setup" % t)
		check(n.get_script() != Placeholder, "%s is not the placeholder" % t)
		add_child(n)
		n.setup({"type": t, "x": 1, "y": 1, "seed": 3})
		check(n.get_child_count() > 0, "%s has visuals" % t)
		n.free()


func test_unknown_type_is_placeholder() -> void:
	var n := ObjectFactory.create({"type": "dragon"})
	check(n != null and n.get_script() == Placeholder, "unknown -> placeholder")
	n.setup({"type": "dragon"})
	n.free()


func test_shard_collect_adds_light_shard() -> void:
	var n := _make({"type": "shard", "x": 2, "y": 2, "seed": 0})
	check(n.is_in_group("pickup"), "shard in pickup group")
	n.collect(null)
	n.collect(null)  # second call must not double-count
	check(GameState.item_count("light_shard") == 1, "one light_shard collected")


func test_shrine_sets_checkpoint() -> void:
	var had := FileAccess.file_exists(SAVE)
	var backup := FileAccess.get_file_as_bytes(SAVE) if had else PackedByteArray()
	var n := _make({"type": "shrine", "id": "shrine_t", "x": 10, "y": 5, "seed": 0})
	check(n.is_in_group("interactable"), "shrine interactable")
	check(n.get_prompt() != "", "shrine has a prompt")
	n.interact(null)
	check(GameState.checkpoint.get("id", "") == "shrine_t", "checkpoint id set")
	check(GameState.checkpoint.get("pos", Vector2.ZERO) == Vector2(80, 40), "checkpoint pos set")
	check(n.get_marker().get("active", false), "marker active")
	n.free()
	if had:
		var f := FileAccess.open(SAVE, FileAccess.WRITE)
		f.store_buffer(backup)
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func test_chest_gives_items_once() -> void:
	var n := _make({"type": "chest", "x": 3, "y": 3, "seed": 0, "props": {"items": {"sunberry": 2}}})
	n.interact(null)
	n.interact(null)
	check(GameState.item_count("sunberry") == 2, "chest gave 2 sunberries once")
	check(not n.is_in_group("interactable"), "open chest no longer interactable")
	n.free()
