extends "res://tests/test_base.gd"
## Terrain sampling on the dev_terrain world (scenes/dev/terrain_gen.gd).

const TerrainScript := preload("res://scripts/world/terrain.gd")
const M := 8.0  # dots per metre

var _t: Terrain


func _terrain() -> Terrain:
	if _t == null:
		_t = TerrainScript.new()
		_t.load_from("res://data/worlds/dev_terrain")
	return _t


func test_deep_water_blocks_unless_frozen() -> void:
	var lake := Vector2(140, 120) * M
	check(_terrain().water_depth(lake) > 0.35, "lake centre is deep")
	check(_terrain().is_blocked(lake), "deep water blocks in summer")
	GameState.season = 2.0
	GameState.season_target = 2
	check(not _terrain().is_blocked(lake), "deep water walkable when frozen")
	GameState.season = 2.5
	check(_terrain().is_blocked(lake), "blocks again once thawed (2.5)")


func test_shallows_and_land_walkable() -> void:
	var pond := Vector2(85, 185) * M
	var d := _terrain().water_depth(pond)
	check(d > 0.05 and d <= 0.35, "pond is shallow, got %f" % d)
	check(not _terrain().is_blocked(pond), "shallows walkable")
	check(not _terrain().is_blocked(Vector2(40, 300) * M), "dry land walkable")
	check(_terrain().water_depth(Vector2(40, 300) * M) == 0.0, "dry land has no water")
	check(not _terrain().is_blocked(Vector2(241, 150) * M), "river ford walkable")
	check(_terrain().path_amount(Vector2(60.5, 70.5) * M) > 0.5, "path start has path")


func test_region_lookup() -> void:
	check(_terrain().region_at(Vector2(100, 100) * M) == 1, "west is region 1")
	check(_terrain().region_at(Vector2(300, 100) * M) == 2, "east is region 2")
	check(_terrain().region_at(Vector2(-10, 5) * M) == 0, "outside world is 0")


func test_map_image() -> void:
	var img := _terrain().build_map_image()
	check(img.get_width() == 500 and img.get_height() == 500, "map is 500x500")
	var water := img.get_pixel(140, 120)
	var land := img.get_pixel(40, 300)
	check(water.b > water.r, "deep water is blue on the map")
	check(land.r > land.b, "land is warm on the map")
