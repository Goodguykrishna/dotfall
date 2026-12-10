extends Node2D
## Makes a berry bush pickable (docs/town-quests.md). nature.gd adds this as a child of
## bushes with props.berries. Picking gives a sunberry and stores the flag
## "picked:<object_id>" = playtime; the berries regrow after REGROW_S of playtime.
## Picked bushes swap to a material that draws the berry dots as leaves (same silhouette).

const REGROW_S := 120.0

var interact_radius := 10.0
var id := ""
var _bush: Node2D
var _timer: Timer


func setup(bush: Node2D, object_id: String) -> void:
	_bush = bush
	id = object_id
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_refresh)
	add_child(_timer)
	_refresh()


func is_ripe() -> bool:
	var t: Variant = GameState.get_flag("picked:" + id, null)
	return t == null or GameState.playtime - float(t) >= REGROW_S


func get_prompt() -> String:
	_refresh()
	return "Pick" if is_ripe() else ""


func interact(_player: Node2D) -> void:
	if not is_ripe():
		return
	GameState.add_item("sunberry", 1)
	GameState.set_flag("picked:" + id, GameState.playtime)
	Events.toast.emit("Picked a Sunberry")
	_refresh()


func _refresh() -> void:
	var ripe := is_ripe()
	var baked: Dictionary = _bush.baked
	if not baked.has("picked_material"):
		var m: ShaderMaterial = baked.material.duplicate()
		m.set_shader_parameter("special_vis", Vector4.ZERO)
		baked["picked_material"] = m
	_bush.sprite.material = baked.material if ripe else baked.picked_material
	if ripe:
		add_to_group("interactable")
		return
	remove_from_group("interactable")
	var t: float = GameState.get_flag("picked:" + id, 0.0)
	_timer.wait_time = maxf(0.5, REGROW_S - (GameState.playtime - t))
	if _timer.is_inside_tree():
		_timer.start()
	else:
		_timer.autostart = true
