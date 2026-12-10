extends Node2D
## A baked nature object (tree, bush, rock, ...): sprite + ground shadow + optional
## collision circle at the base. All animation is in shaders/objects/nature.gdshader.

const Art := preload("res://scripts/world/objects/art.gd")
const BerryPick := preload("res://scripts/world/objects/town_berry.gd")

var kind := ""
var baked: Dictionary = {}
var sprite: Sprite2D


func setup(data: Dictionary) -> void:
	kind = data.get("type", "")
	var bake_kind := kind
	if kind == "bush" and data.get("props", {}).get("berries", false):
		bake_kind = "bush_berry"
	baked = Art.get_baked(bake_kind, posmod(int(data.get("seed", 0)), Art.variants(bake_kind)))
	if baked.has("shadow"):
		var sh := Sprite2D.new()
		sh.centered = false
		sh.texture = baked.shadow
		sh.offset = baked.shadow_offset
		sh.material = baked.shadow_material
		sh.z_index = -10  # on the ground: below every entity, above the ground layer
		add_child(sh)
	sprite = Sprite2D.new()
	sprite.centered = false
	sprite.texture = baked.main
	sprite.offset = baked.offset
	sprite.material = baked.material
	add_child(sprite)
	var r: float = baked.get("solid", 0.0)
	if r > 0.0:
		var body := StaticBody2D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = r
		shape.shape = circle
		body.add_child(shape)
		add_child(body)
	if bake_kind == "bush_berry":  # pickable (docs/town-quests.md)
		var pick: Node2D = BerryPick.new()
		add_child(pick)
		pick.setup(self, object_id(data))


## Stable id for objects that need one: explicit "id", else type + position.
func object_id(data: Dictionary) -> String:
	return data.get("id", "%s_%d_%d" % [data.get("type", "obj"), roundi(position.x), roundi(position.y)])


## Area that reports a touching CharacterBody2D (the player) to on_touch().
func add_touch_area(radius: float) -> void:
	var area := Area2D.new()
	area.collision_layer = 0
	area.collision_mask = 1
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius
	shape.shape = circle
	area.add_child(shape)
	area.body_entered.connect(func(b: Node2D) -> void:
		if b is CharacterBody2D:
			on_touch(b))
	add_child(area)


func on_touch(_body: Node2D) -> void:
	pass
