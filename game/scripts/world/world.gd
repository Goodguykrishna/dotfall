extends Node2D
## A loaded world: ground, y-sorted entities, overlay (docs/architecture.md §9,
## docs/world-lumen.md). Objects stream in 64 m chunks around the camera: each chunk =
## procedural scatter (from biome.png) + the authored sites inside it. Persistent state
## (shards taken, chests opened…) lives in GameState flags, so freeing chunks loses nothing.

const TerrainScript := preload("res://scripts/world/terrain.gd")
const ObjectFactory := preload("res://scripts/world/objects/object_factory.gd")
const OverlayScript := preload("res://scripts/world/overlay.gd")
const Scatter := preload("res://scripts/world/scatter.gd")
const DOTS_PER_M := 8.0
const REGION_CHECK := 0.25
const REVEAL_RADIUS_M := 32.0
const CHUNK_M := 64.0
const CHUNK := CHUNK_M * DOTS_PER_M  # dots
const KEEP_MARGIN := 2   # chunks beyond the build ring before a chunk is freed
const BUILD_BUDGET_MS := 4.0

var world_name := ""
var world_seed := 1
var size_dots := Vector2(4000, 4000)
var spawn_dots := Vector2(2000, 2000)
var regions: Dictionary = {}
var towns: Array = []
var landmarks: Array = []
var terrain: Terrain
var player: Node2D
var ground: ColorRect
var entities: Node2D
var overlay: Node2D
var _region_t := 0.0
var _region := -1
var _sites: Dictionary = {}   # Vector2i chunk -> Array of site dicts
var _site_list: Array = []    # all authored sites (for map markers / fast travel)
var _chunks: Dictionary = {}  # Vector2i -> Node2D (y-sorted, nested under entities)
var _queue: Array[Vector2i] = []
var _cam_origin := Vector2.ZERO
var _view_dots := Vector2(386, 218)
var _no_objects := "--no-objects" in OS.get_cmdline_user_args()


func load_world(id: String) -> void:
	add_to_group("world")
	var dir := "res://data/worlds/%s" % id
	if not FileAccess.file_exists(dir + "/world.json") and id == "lumen":
		dir = "res://data/worlds/w1"  # big world not generated yet: fall back
	var meta := {}
	if FileAccess.file_exists(dir + "/world.json"):
		meta = JSON.parse_string(FileAccess.get_file_as_string(dir + "/world.json"))
	world_name = meta.get("name", id)
	world_seed = int(meta.get("seed", 1))
	var size_m: Array = meta.get("size_m", [500, 500])
	size_dots = Vector2(size_m[0], size_m[1]) * DOTS_PER_M
	var spawn_m: Array = meta.get("spawn_m", [size_m[0] / 2.0, size_m[1] / 2.0])
	spawn_dots = Vector2(spawn_m[0], spawn_m[1]) * DOTS_PER_M
	regions = meta.get("regions", {})
	towns = meta.get("towns", [])
	landmarks = meta.get("landmarks", [])
	GameState.init_discovery(Vector2(size_m[0], size_m[1]))

	terrain = TerrainScript.new()
	terrain.load_from(dir, Vector2(size_m[0], size_m[1]), float(meta.get("m_per_px", 1.0)))

	ground = ColorRect.new()
	ground.z_index = -100
	var gm := ShaderMaterial.new()
	gm.shader = load("res://shaders/ground.gdshader")
	gm.set_shader_parameter("terrain_tex", terrain.terrain_texture())
	gm.set_shader_parameter("world_size", size_dots)
	gm.set_shader_parameter("m_per_px", terrain.m_per_px)
	if terrain.biome_img:
		gm.set_shader_parameter("biome_tex", terrain.biome_texture())
		gm.set_shader_parameter("has_biome", true)
	ground.material = gm
	add_child(ground)

	entities = Node2D.new()
	entities.y_sort_enabled = true
	add_child(entities)

	overlay = OverlayScript.new()
	overlay.z_index = 100
	add_child(overlay)
	overlay.visible = not "--no-overlay" in OS.get_cmdline_user_args()  # dev: perf A/B
	ground.visible = not "--no-ground" in OS.get_cmdline_user_args()

	var sites_path := dir + ("/sites.json" if FileAccess.file_exists(dir + "/sites.json") else "/objects.json")
	if FileAccess.file_exists(sites_path):
		_site_list = JSON.parse_string(FileAccess.get_file_as_string(sites_path))
		for d in _site_list:
			var k := _key(Vector2(d.x, d.y) * DOTS_PER_M)
			if not _sites.has(k):
				_sites[k] = []
			_sites[k].append(d)


func _key(pos_dots: Vector2) -> Vector2i:
	return Vector2i(floori(pos_dots.x / CHUNK), floori(pos_dots.y / CHUNK))


# --- chunk streaming ---------------------------------------------------------------

## Chunks that should exist for the current view (view + 1 chunk ring for tall trees).
func _wanted() -> Rect2i:
	var lo := _key(_cam_origin) - Vector2i.ONE
	var hi := _key(_cam_origin + _view_dots) + Vector2i.ONE
	return Rect2i(lo, hi - lo + Vector2i.ONE)


func _update_chunks() -> void:
	if _no_objects:
		return
	var want := _wanted()
	var keep := want.grow(KEEP_MARGIN)
	for k in _chunks.keys():
		if not keep.has_point(k):
			_free_chunk(k)
	_queue.clear()
	var centre := want.get_center()
	for y in range(want.position.y, want.end.y):
		for x in range(want.position.x, want.end.x):
			var k := Vector2i(x, y)
			if not _chunks.has(k):
				_queue.append(k)
	_queue.sort_custom(func(a, b): return Vector2(a - centre).length_squared() < Vector2(b - centre).length_squared())


## Build every wanted chunk right now (spawn, respawn, fast travel).
func build_all_now() -> void:
	_update_chunks()
	while not _queue.is_empty():
		_build_chunk(_queue.pop_front())


func _build_chunk(k: Vector2i) -> void:
	if _chunks.has(k):
		return
	var c := Node2D.new()
	c.y_sort_enabled = true  # nested y-sort: still sorts together with the player
	entities.add_child(c)
	_chunks[k] = c
	var objs: Array = Scatter.scatter(k, CHUNK_M, terrain, world_seed)
	objs.append_array(_sites.get(k, []))
	for d in objs:
		var node: Node2D = ObjectFactory.create(d)
		node.position = Vector2(d.x, d.y) * DOTS_PER_M
		c.add_child(node)
		node.setup(d)
		if node.is_in_group("walkable_deck"):
			terrain.decks.append(node)


func _free_chunk(k: Vector2i) -> void:
	var c: Node2D = _chunks[k]
	_chunks.erase(k)
	for n in c.get_children():
		terrain.decks.erase(n)
	c.queue_free()


func _process(delta: float) -> void:
	# build queued chunks a few ms per frame so crossing a chunk edge never hitches
	var t0 := Time.get_ticks_usec()
	while not _queue.is_empty() and (Time.get_ticks_usec() - t0) < BUILD_BUDGET_MS * 1000.0:
		_build_chunk(_queue.pop_front())
	if player == null:
		return
	_region_t -= delta
	if _region_t > 0.0:
		return
	_region_t = REGION_CHECK
	GameState.reveal(player.position, REVEAL_RADIUS_M)
	var r := terrain.region_at(player.position)
	if r != _region:
		_region = r
		if r > 0:
			Events.region_entered.emit(r, region_name(r))


# --- API -----------------------------------------------------------------------------

func add_entity(node: Node2D) -> void:
	entities.add_child(node)


func set_screen_dots(dots: Vector2i) -> void:
	ground.size = Vector2(dots)
	_view_dots = Vector2(dots)
	_update_chunks()


var _last_key := Vector2i(-99999, -99999)

func set_camera_origin(origin: Vector2) -> void:
	ground.position = origin
	overlay.position = origin
	_cam_origin = origin
	var k := _key(origin)
	if k != _last_key:
		_last_key = k
		_update_chunks()


func region_name(id: int) -> String:
	return regions.get(str(id), "")


## Map markers from the authored data (works for the whole map, loaded or not).
func get_markers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in _site_list:
		var id: String = d.get("id", "")
		var pos := Vector2(d.x, d.y) * DOTS_PER_M
		match d.type:
			"shrine":
				out.append({"kind": "checkpoint", "pos": pos, "id": id, "active": id in GameState.activated_checkpoints})
			"shard":
				out.append({"kind": "shard", "pos": pos, "id": id, "active": not GameState.has_flag("taken:" + id)})
			"chest":
				out.append({"kind": "chest", "pos": pos, "id": id, "active": not GameState.has_flag("opened:" + id)})
			"npc":
				var npc_id: String = d.get("props", {}).get("npc_id", "")
				out.append({"kind": "npc", "pos": pos, "id": npc_id, "active": Quests.npc_marker(npc_id) in ["!", "?"],
					"label": Dialogue.npc_name(npc_id)})
	for t in towns:
		out.append({"kind": "town", "pos": Vector2(t.x, t.y) * DOTS_PER_M, "id": t.name, "active": true, "label": t.name})
	for l in landmarks:
		out.append({"kind": "landmark", "pos": Vector2(l.x, l.y) * DOTS_PER_M, "id": l.name, "active": true, "label": l.name})
	return out


## Where a saved checkpoint really is in this world: in front of its shrine if the id is
## known, else the saved point if it is inside the map and walkable, else the world spawn.
func checkpoint_pos(cp: Dictionary) -> Vector2:
	for d in _site_list:
		if d.type == "shrine" and d.get("id", "") == cp.get("id", ""):
			return Vector2(d.x, d.y + 2.5) * DOTS_PER_M
	var pos: Vector2 = cp.get("pos", spawn_dots)
	if Rect2(Vector2.ZERO, size_dots).has_point(pos) and not terrain.is_blocked(pos):
		return pos
	return spawn_dots


## Teleport the player to an awakened shrine. Returns false if not allowed.
func fast_travel(shrine_id: String) -> bool:
	if player == null or Dialogue.active or shrine_id not in GameState.activated_checkpoints:
		return false
	for d in _site_list:
		if d.type == "shrine" and d.get("id", "") == shrine_id:
			var pos := Vector2(d.x, d.y + 2.5) * DOTS_PER_M  # just in front of the shrine
			player.respawn_at(pos)
			GameState.set_checkpoint(shrine_id, pos)
			_cam_origin = pos - _view_dots * 0.5
			build_all_now()
			return true
	return false
