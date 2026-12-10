extends "res://scripts/world/objects/nature.gd"
## Treasure chest: opens once, gives props.items ({"sunberry": 2}) and stays open.
## Opened state persists via GameState flag "opened:<id>".

var id := ""
var opened := false
var items: Dictionary = {}
var interact_radius := 12.0


func setup(data: Dictionary) -> void:
	super.setup(data)
	id = object_id(data)
	items = data.get("props", {}).get("items", {})
	if GameState.has_flag("opened:" + id):
		opened = true
		sprite.texture = baked.open
		return
	add_to_group("interactable")


func get_prompt() -> String:
	return "" if opened else "Open"


func interact(_player: Node2D) -> void:
	if opened:
		return
	opened = true
	GameState.set_flag("opened:" + id)
	sprite.texture = baked.open
	remove_from_group("interactable")
	var got: Array[String] = []
	for item in items:
		var n := int(items[item])
		GameState.add_item(item, n)
		got.append("%d %s" % [n, ItemDB.get_item(item).name])
	Events.toast.emit("Found " + ", ".join(got) if not got.is_empty() else "Empty")


func get_marker() -> Dictionary:
	return {"kind": "chest", "pos": position, "active": not opened, "id": id}
