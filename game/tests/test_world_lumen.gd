extends "res://tests/test_base.gd"
## "The Lantern Vale" (8 km world, tools/gen_lumen.gd) data checks.

const DIR := "res://data/worlds/lumen"
const DPM := 8.0

static var _t: Terrain
static var _meta: Dictionary
static var _sites: Array


func _load() -> bool:
	if _t != null:
		return true
	for f in ["world.json", "terrain.png", "biome.png", "regions.png", "sites.json"]:
		check(FileAccess.file_exists(DIR + "/" + f), "missing " + f)
	if not FileAccess.file_exists(DIR + "/sites.json"):
		return false
	_meta = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/world.json"))
	_sites = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/sites.json"))
	_t = Terrain.new()
	_t.load_from(DIR, Vector2(_meta.size_m[0], _meta.size_m[1]), float(_meta.m_per_px))
	return true


func _at(d: Dictionary) -> Vector2:
	return Vector2(d.x, d.y) * DPM


func test_size_and_regions() -> void:
	if not _load():
		return
	check(_meta.size_m == [8000.0, 8000.0], "8 km x 8 km")
	check(_t.terrain_img.get_width() * float(_meta.m_per_px) == 8000.0, "terrain covers the map")
	check(_meta.regions.size() == 8, "8 regions")
	var spawn := Vector2(_meta.spawn_m[0], _meta.spawn_m[1]) * DPM
	check(not _t.is_blocked(spawn), "spawn walkable")
	check(_t.region_at(spawn) == 1, "spawn in Emberhold")
	check(_t.region_at(Vector2(5350, 1900) * DPM) == 2, "Willow Lake region")
	check(_t.region_at(Vector2(7000, 4000) * DPM) == 4, "Greenvale region")
	check(_t.region_at(Vector2(4600, 7000) * DPM) == 8, "Southern Wilds region")


func test_sites_ids_unique_and_placed() -> void:
	if not _load():
		return
	var seen := {}
	for d in _sites:
		var id: String = d.get("id", "")
		if id != "":
			check(not seen.has(id), "duplicate id " + id)
			seen[id] = true
		if d.type in ["shrine", "shard", "chest", "npc", "house", "signpost", "sign"]:
			check(not _t.is_blocked(_at(d)), "%s %s on walkable ground" % [d.type, id])
	for id in ["shrine_lantern_isle", "great_lantern", "npc_elder_maren", "shard_01", "shard_12", "chest_lantern_isle"]:
		check(seen.has(id), "quest site %s present" % id)


func test_lantern_isle_needs_ice() -> void:
	if not _load():
		return
	for d in _sites:
		if d.get("id", "") == "shrine_lantern_isle":
			var p := _at(d)
			var walled := true
			for a in 16:  # every straight line out to 400 m crosses deep water
				var hit := false
				for r in range(2, 400, 2):
					if _t.water_depth(p + Vector2.from_angle(TAU * a / 16.0) * r * DPM) > Terrain.DEEP:
						hit = true
						break
				walled = walled and hit
			check(walled, "Lantern Isle is cut off by deep water")


func test_bridges_span_deep_water() -> void:
	if not _load():
		return
	var n := 0
	for d in _sites:
		if d.type == "bridge":
			n += 1
			var len_m: float = d.props.len
			var v: bool = d.props.dir == "v"
			var a := _at(d)
			var b := a + (Vector2(0, len_m) if v else Vector2(len_m, 0)) * DPM
			check(not _t.is_blocked(a) and not _t.is_blocked(b - (Vector2(0, 1) if v else Vector2(1, 0)) * DPM),
				"bridge %s lands on ground" % d.id)
	check(n >= 3, "roads cross rivers on bridges (%d)" % n)


func test_old_w1_checkpoint_maps_into_the_vale() -> void:
	if not _load():
		return
	var W := load("res://scripts/world/world.gd")
	var w: Node2D = W.new()
	add_child(w)
	w.load_world("lumen")
	var p: Vector2 = w.checkpoint_pos({"id": "shrine_willow_shore", "pos": Vector2(2064, 3088)})
	check(p.distance_to(Vector2(2064, 3088)) > 1000.0 and not w.terrain.is_blocked(p), "W1 shrine checkpoint moved to its Vale shrine")
	p = w.checkpoint_pos({"id": "nope", "pos": Vector2(-50, -50)})
	check(p == w.spawn_dots, "unknown off-map checkpoint falls back to spawn")
	w.free()
