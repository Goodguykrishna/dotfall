extends RefCounted
## Builds world objects from objects.json entries (docs/architecture.md §8).
## Unknown types get a magenta placeholder (never null).

const Placeholder := preload("res://scripts/world/objects/placeholder.gd")
const SCRIPTS := {
	"tree_willow": preload("res://scripts/world/objects/nature.gd"),
	"tree_oak": preload("res://scripts/world/objects/nature.gd"),
	"tree_pine": preload("res://scripts/world/objects/nature.gd"),
	"bush": preload("res://scripts/world/objects/nature.gd"),
	"rock": preload("res://scripts/world/objects/nature.gd"),
	"boulder": preload("res://scripts/world/objects/nature.gd"),
	"reeds": preload("res://scripts/world/objects/nature.gd"),
	"flowers": preload("res://scripts/world/objects/nature.gd"),
	"grass_tuft": preload("res://scripts/world/objects/nature.gd"),
	"stump": preload("res://scripts/world/objects/nature.gd"),
	"shrine": preload("res://scripts/world/objects/shrine.gd"),
	"shard": preload("res://scripts/world/objects/shard.gd"),
	"chest": preload("res://scripts/world/objects/chest.gd"),
	"sign": preload("res://scripts/world/objects/sign.gd"),
	"npc": preload("res://scripts/world/objects/npc.gd"),
}
## Town buildings and props (docs/town-quests.md, docs/world-lumen.md "Towns").
const TOWN_TYPES := ["house", "great_lantern", "well", "stall", "bench", "lamp_post", "fence", "crate",
	"barrel", "mill", "windmill", "field", "dock", "bridge", "signpost"]
const TownObject := preload("res://scripts/world/objects/town_object.gd")


static func create(data: Dictionary) -> Node2D:
	if data.get("type", "") in TOWN_TYPES:
		return TownObject.new()
	var script: GDScript = SCRIPTS.get(data.get("type", ""), Placeholder)
	return script.new()
