extends Node2D
## Light shard pickup: a floating, glowing crystal. Touch to collect.

const Art := preload("res://scripts/world/objects/art.gd")
const Shrine := preload("res://scripts/world/objects/shrine.gd")
const ShardShader := preload("res://shaders/objects/shard.gdshader")

var id := ""
var _collected := false


func setup(data: Dictionary) -> void:
	id = data.get("id", "shard_%d_%d" % [roundi(position.x), roundi(position.y)])
	if GameState.has_flag("taken:" + id):  # collected in an earlier session
		_collected = true
		visible = false
		return
	add_to_group("pickup")
	var b: Dictionary = Art.get_baked("shard", 0)
	var sh := Sprite2D.new()
	sh.centered = false
	sh.texture = b.shadow
	sh.offset = b.shadow_offset
	sh.material = b.shadow_material
	sh.z_index = -10
	add_child(sh)
	var mat := ShaderMaterial.new()
	mat.shader = ShardShader
	var halo := Sprite2D.new()
	halo.texture = Shrine._halo_tex(26, 26, Color(1.0, 0.9, 0.55, 0.5))
	halo.position = Vector2(0, -12)
	halo.material = Shrine._add_mat()
	add_child(halo)
	var spr := Sprite2D.new()
	spr.centered = false
	spr.texture = b.main
	spr.offset = b.offset
	spr.material = mat
	add_child(spr)
	var area := Area2D.new()
	area.collision_layer = 0
	area.collision_mask = 1
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 6.0
	shape.shape = circle
	area.add_child(shape)
	area.body_entered.connect(func(body: Node2D) -> void:
		if body is CharacterBody2D:
			collect(body))
	add_child(area)


func collect(_player: Node2D) -> void:
	if _collected:
		return
	_collected = true
	GameState.set_flag("taken:" + id)
	GameState.add_item("light_shard")
	var parent := get_parent()
	if parent != null:
		var p := CPUParticles2D.new()
		p.position = position + Vector2(0, -12)
		p.z_index = 50
		p.amount = 28
		p.one_shot = true
		p.explosiveness = 1.0
		p.lifetime = 0.7
		p.spread = 180.0
		p.gravity = Vector2(0, 30)
		p.initial_velocity_min = 25.0
		p.initial_velocity_max = 55.0
		p.damping_min = 40.0
		p.damping_max = 60.0
		var grad := Gradient.new()
		grad.set_color(0, Color(1.0, 1.0, 0.85, 1.0))
		grad.set_color(1, Color(1.0, 0.7, 0.3, 0.0))
		p.color_ramp = grad
		p.emitting = true
		p.finished.connect(p.queue_free)
		parent.add_child(p)
	queue_free()


func get_marker() -> Dictionary:
	return {"kind": "shard", "pos": position, "active": not _collected, "id": id}
