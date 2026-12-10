extends "res://tests/test_base.gd"

const ObjectFactory := preload("res://scripts/world/objects/object_factory.gd")
const Placeholder := preload("res://scripts/world/objects/placeholder.gd")
const TYPES := [
	["house", {"style": "elder"}], ["house", {"style": "smithy"}], ["house", {"style": "herbalist"}],
	["house", {"style": "mapmaker"}], ["house", {"style": "inn"}], ["house", {"style": "cottage"}],
	["house", {"style": "cottage", "facing": "e"}], ["great_lantern", {}], ["well", {}], ["stall", {}],
	["bench", {}], ["lamp_post", {}], ["fence", {"len": 3, "dir": "v"}], ["crate", {}], ["barrel", {}],
	["mill", {"water": true}], ["windmill", {}], ["field", {"w": 4, "h": 3, "crop": "cabbage"}],
	["dock", {"len": 4, "dir": "h"}], ["bridge", {"len": 5, "dir": "v"}], ["signpost", {"text": "hi"}],
]


func _make(data: Dictionary) -> Node2D:
	var n := ObjectFactory.create(data)
	n.position = Vector2(data.get("x", 0), data.get("y", 0)) * 8.0
	add_child(n)
	n.setup(data)
	return n


func test_every_town_type_builds() -> void:
	for t in TYPES:
		var d := {"type": t[0], "x": 1, "y": 1, "seed": 1, "props": t[1]}
		var n := _make(d)
		check(n.get_script() != Placeholder, "%s %s is not the placeholder" % t)
		check(n.get_child_count() > 0, "%s %s has visuals" % t)
		n.free()


func test_house_collision_rect() -> void:
	var n := _make({"type": "house", "x": 10, "y": 10, "props": {"style": "elder"}})
	var shapes := n.find_children("*", "CollisionShape2D", true, false)
	var rect: RectangleShape2D = null
	var pos := Vector2.ZERO
	for cs in shapes:
		if cs.shape is RectangleShape2D:
			rect = cs.shape
			pos = cs.position
	check(rect != null, "house has a rectangle collision")
	if rect != null:
		check(rect.size == Vector2(72, 48), "elder footprint 9x6 m (got %s)" % rect.size)
		check(pos == Vector2(0, -24), "rect from the front wall back (got %s)" % pos)
	n.free()


func test_lantern_level_sets_window_light() -> void:
	var n := _make({"type": "house", "x": 3, "y": 3, "props": {"style": "cottage"}})
	GameState.set_flag("lantern_level", 2)
	check(n.baked.material.get_shader_parameter("light_level") == 2.0, "windows follow lantern_level")
	n.free()
	GameState.set_flag("lantern_level", 0)  # freed listener must not break emitting


func test_deck_covers() -> void:
	var n := _make({"type": "dock", "x": 10, "y": 10, "props": {"len": 5, "dir": "h"}})
	check(n.is_in_group("walkable_deck"), "dock in walkable_deck")
	check(n.covers(Vector2(80 + 20, 80)), "dock covers a point on it")
	check(not n.covers(Vector2(80 + 20, 80 + 30)), "dock does not cover water beside it")
	check(not n.covers(Vector2(80 + 60, 80)), "dock ends at len")
	n.free()
	var b := _make({"type": "bridge", "x": 0, "y": 0, "props": {"len": 4, "dir": "v"}})
	check(b.covers(Vector2(0, 16)) and not b.covers(Vector2(0, 50)), "v bridge covers along +y")
	b.free()


func test_signpost_read() -> void:
	var n := _make({"type": "signpost", "id": "sp_t", "x": 1, "y": 1, "props": {"text": "To the lake"}})
	check(n.is_in_group("interactable") and n.get_prompt() == "Read", "signpost readable")
	n.interact(null)
	check(GameState.has_flag("read:sp_t"), "read flag set")
	n.free()


func test_berry_bush_pick_and_regrow() -> void:
	var bush := _make({"type": "bush", "id": "bush_t", "x": 2, "y": 2, "seed": 1, "props": {"berries": true}})
	var pick: Node2D = null
	for c in bush.get_children():
		if c.has_method("interact"):
			pick = c
	check(pick != null and pick.is_in_group("interactable"), "berry bush is interactable")
	if pick == null:
		bush.free()
		return
	check(pick.get_prompt() == "Pick", "prompt Pick")
	pick.interact(null)
	check(GameState.item_count("sunberry") == 1, "picked one sunberry")
	check(GameState.get_flag("picked:bush_t") == GameState.playtime, "picked flag = playtime")
	pick.interact(null)
	check(GameState.item_count("sunberry") == 1, "cannot pick again at once")
	check(not pick.is_in_group("interactable"), "picked bush not interactable")
	GameState.playtime += 60.0
	pick.interact(null)
	check(GameState.item_count("sunberry") == 1, "not regrown after 60 s")
	GameState.playtime += 61.0
	check(pick.get_prompt() == "Pick" and pick.is_in_group("interactable"), "regrown after 120 s")
	pick.interact(null)
	check(GameState.item_count("sunberry") == 2, "picked again after regrow")
	bush.free()
