extends "res://scripts/world/objects/nature.gd"
## Checkpoint shrine: a stone lantern that lights up when touched or used.
## Activation sets the checkpoint and saves (docs/architecture.md §8).

var id := ""
var active := false
var interact_radius := 14.0
var _lit: Array[Node2D] = []


func setup(data: Dictionary) -> void:
	super.setup(data)
	id = object_id(data)
	add_to_group("interactable")
	var over := Sprite2D.new()
	over.centered = false
	over.texture = baked.lit
	over.offset = baked.offset
	sprite.add_child(over)
	var halo := Sprite2D.new()
	halo.texture = _halo_tex(40, 30, Color(1.0, 0.7, 0.3, 0.45))
	halo.position = Vector2(0, baked.glow_y)
	halo.material = _add_mat()
	sprite.add_child(halo)
	var pool := Sprite2D.new()
	pool.texture = _halo_tex(44, 14, Color(1.0, 0.65, 0.3, 0.3))
	pool.position = Vector2(0, 1)
	pool.material = _add_mat()
	pool.z_index = -9
	add_child(pool)
	_lit = [over, halo, pool]
	add_touch_area(9.0)
	_set_active(id in GameState.activated_checkpoints)


func get_prompt() -> String:
	return "Rest" if active else "Awaken"


func interact(_player: Node2D) -> void:
	activate()


func on_touch(_body: Node2D) -> void:
	if GameState.checkpoint.get("id", "") != id:
		activate()


func activate() -> void:
	var first := not active
	_set_active(true)
	GameState.set_checkpoint(id, global_position)
	GameState.save_game()
	Events.toast.emit("Shrine awakened" if first else "Saved")


func get_marker() -> Dictionary:
	return {"kind": "checkpoint", "pos": position, "active": active, "id": id}


func _set_active(on: bool) -> void:
	active = on
	for n in _lit:
		n.visible = on


static var _halos := {}


static func _halo_tex(w: int, h: int, col: Color) -> ImageTexture:
	var key := "%d_%d_%s" % [w, h, col]
	if not _halos.has(key):
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		for y in h:
			for x in w:
				var d := Vector2((x + 0.5) / w * 2.0 - 1.0, (y + 0.5) / h * 2.0 - 1.0).length()
				var a := pow(clampf(1.0 - d, 0.0, 1.0), 1.8) * col.a
				img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
		_halos[key] = ImageTexture.create_from_image(img)
	return _halos[key]


static func _add_mat() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m
