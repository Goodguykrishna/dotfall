extends Node
## Item definitions. UI draws icons from color + shape.

const ITEMS := {
	"light_shard": {"name": "Light Shard", "desc": "A splinter of the old light. Restores a layer of the world.",
		"kind": "shard", "stack_max": 99, "color": Color(1.0, 0.95, 0.7), "shape": "diamond"},
	"frost_key": {"name": "Frost Key", "desc": "Cold to the touch. Opens a sealed door.",
		"kind": "key", "stack_max": 9, "color": Color(0.7, 0.9, 1.0), "shape": "key"},
	"sunberry": {"name": "Sunberry", "desc": "Sweet and warm. Restores one heart.",
		"kind": "consumable", "stack_max": 20, "color": Color(1.0, 0.45, 0.3), "shape": "circle"},
	"willow_leaf": {"name": "Willow Leaf", "desc": "Soft and silver-green. Used for crafting.",
		"kind": "material", "stack_max": 99, "color": Color(0.6, 0.9, 0.4), "shape": "leaf"},
	"ember_seed": {"name": "Ember Seed", "desc": "Glows faintly. Something might grow from it.",
		"kind": "material", "stack_max": 99, "color": Color(1.0, 0.6, 0.2), "shape": "seed"},
}


func get_item(id: String) -> Dictionary:
	return ITEMS.get(id, {"name": id, "desc": "", "kind": "material", "stack_max": 99,
		"color": Color.MAGENTA, "shape": "circle"})
