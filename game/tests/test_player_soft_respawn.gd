extends "res://tests/test_base.gd"
## Deep unfrozen water -> -1 heart and back to last_safe; frozen -> nothing.

const WorldScript := preload("res://scripts/world/world.gd")
const PlayerScript := preload("res://scripts/player/player.gd")
const DRY := Vector2(80, 80)  # dots
const DEEP := Vector2(400, 400)


func _make() -> Array:
	var world: Node2D = WorldScript.new()  # no load_world(): no ground shader, no objects
	world.add_to_group("world")
	var t := Terrain.new()
	t.terrain_img = Image.create(500, 500, false, Image.FORMAT_RGBA8)
	t.terrain_img.fill(Color(0, 0, 0, 1))
	t.terrain_img.fill_rect(Rect2i(40, 40, 20, 20), Color(1, 0, 0, 1))  # 320..480 dots deep
	world.terrain = t
	add_child(world)
	var p: CharacterBody2D = PlayerScript.new()
	world.add_child(p)
	p.last_safe = DRY
	return [world, p]


func test_deep_water_hurts_and_returns_to_last_safe() -> void:
	var made := _make()
	var p: CharacterBody2D = made[1]
	p.position = DEEP
	check(p._check_hazard(), "hazard triggered in deep water")
	check(GameState.health == GameState.max_health - 1, "lost one heart, health=%d" % GameState.health)
	check(p.position == DRY, "back at last_safe, pos=%s" % p.position)
	check(not p._check_hazard(), "no hazard on dry ground")
	check(GameState.health == GameState.max_health - 1, "no second hit")
	made[0].free()


func test_frozen_water_is_safe() -> void:
	GameState.season = 2.0
	GameState.season_target = 2
	var made := _make()
	var p: CharacterBody2D = made[1]
	p.position = DEEP
	check(not p._check_hazard(), "frozen: no hazard")
	check(GameState.health == GameState.max_health, "frozen: no damage")
	check(p.position == DEEP, "frozen: not moved")
	p._update_safe()
	check(p.last_safe == DRY, "ice never becomes last_safe")
	made[0].free()


func test_shore_blocks_walking() -> void:
	var made := _make()
	var p: CharacterBody2D = made[1]
	p.position = Vector2(300, 400)  # 20 dots west of the deep square
	p.autopilot = "right"  # walk east for real physics frames
	for i in 180:
		await get_tree().physics_frame
	check(not made[0].terrain.is_blocked(p.position), "stopped at the shore, pos=%s" % p.position)
	check(p.position.x > 310, "walked up to the shore, x=%s" % p.position.x)
	made[0].free()
