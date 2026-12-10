extends "res://scripts/world/objects/nature.gd"
## Wooden signpost: shows props.text as a toast.

var text := ""
var id := ""
var interact_radius := 12.0


func setup(data: Dictionary) -> void:
	super.setup(data)
	text = data.get("props", {}).get("text", "")
	id = object_id(data)
	add_to_group("interactable")


func get_prompt() -> String:
	return "Read"


func interact(_player: Node2D) -> void:
	Events.toast.emit(text)
	GameState.set_flag("read:" + id)
