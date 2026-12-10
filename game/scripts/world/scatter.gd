extends RefCounted
## Procedural detail objects for one chunk (docs/world-lumen.md): trees, bushes, rocks,
## flowers, grass, reeds — placed on jittered grids, chosen by biome, deterministic per
## (world seed, chunk). Authored objects (towns, shrines…) come from sites.json instead.

const DOTS_PER_M := 8.0
const TREE_CELL := 5.0   # m
const SMALL_CELL := 3.0  # m

# biome id -> [tree chance multiplier, tree types with weights]
const TREES := {
	0: [0.25, {"tree_oak": 3, "tree_willow": 1}],
	1: [1.0, {"tree_oak": 8, "tree_pine": 1}],
	2: [1.0, {"tree_pine": 9, "tree_oak": 1}],
	3: [0.35, {"tree_willow": 1}],
	4: [0.05, {"tree_pine": 1}],
	5: [1.0, {"tree_oak": 1}],
	6: [0.35, {"tree_pine": 1}],
	7: [0.04, {"stump": 1}],
	8: [0.15, {"tree_oak": 1}],
	9: [0.0, {}],
	10: [0.03, {"tree_oak": 1}],
	11: [0.0, {}],
}
# biome id -> small things with weights (chance per 3 m cell is the sum / 100)
const SMALL := {
	0: {"flowers": 7, "grass_tuft": 9, "bush": 2, "rock": 1},
	1: {"bush": 5, "grass_tuft": 4, "stump": 1, "rock": 1, "flowers": 2},
	2: {"rock": 3, "stump": 2, "bush": 2, "grass_tuft": 2},
	3: {"grass_tuft": 8, "bush": 2},
	4: {"rock": 2, "grass_tuft": 2},
	5: {"bush": 5, "stump": 2, "grass_tuft": 3, "flowers": 1},
	6: {"rock": 4, "boulder": 1},
	7: {"grass_tuft": 3, "rock": 2, "stump": 1},
	8: {"boulder": 3, "rock": 4, "grass_tuft": 3},
	9: {"rock": 5, "boulder": 2},
	10: {"grass_tuft": 2, "flowers": 1},
	11: {},
}


## Returns object dicts (same shape as sites.json entries, metres) for chunk `key`.
static func scatter(key: Vector2i, chunk_m: float, terrain: Terrain, world_seed: int) -> Array:
	var out: Array = []
	if terrain.biome_img == null:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, world_seed))
	var origin := Vector2(key) * chunk_m
	# trees
	var n := int(chunk_m / TREE_CELL)
	for cy in n:
		for cx in n:
			var p := origin + (Vector2(cx, cy) + Vector2(0.15 + rng.randf() * 0.7, 0.15 + rng.randf() * 0.7)) * TREE_CELL
			var d := p * DOTS_PER_M
			var b := terrain.biome(d)
			var bid := roundi(b.r * 255.0)
			var rule: Array = TREES.get(bid, TREES[0])
			var roll := rng.randf()
			if b.b >= 0.5 or roll > b.g * rule[0] or rule[1].is_empty():
				continue
			var water := terrain.water_depth(d)
			if water > 0.04 or terrain.path_amount(d) > 0.12:
				continue
			var t := _pick(rule[1], rng)
			if t == "tree_oak" and bid in [0, 1] and _near_water(terrain, d):
				t = "tree_willow"
			out.append({"type": t, "x": p.x, "y": p.y, "seed": rng.randi_range(0, 99999)})
	# small things + reeds in shallows
	n = int(chunk_m / SMALL_CELL)
	for cy in n:
		for cx in n:
			var p := origin + (Vector2(cx, cy) + Vector2(rng.randf(), rng.randf())) * SMALL_CELL
			var d := p * DOTS_PER_M
			var b := terrain.biome(d)
			if b.b >= 0.5:
				continue
			var water := terrain.water_depth(d)
			var roll := rng.randf() * 100.0
			if water > 0.05:
				if water < 0.3 and roll < 22.0 and terrain.path_amount(d) < 0.1:
					out.append({"type": "reeds", "x": p.x, "y": p.y, "seed": rng.randi_range(0, 99999)})
				continue
			var path := terrain.path_amount(d)
			if path > 0.25:
				continue
			var table: Dictionary = SMALL.get(roundi(b.r * 255.0), SMALL[0])
			var total := 0.0
			for k in table:
				total += table[k]
			if roll >= total:
				continue
			var t := _pick(table, rng)
			var obj := {"type": t, "x": p.x, "y": p.y, "seed": rng.randi_range(0, 99999)}
			if t == "bush" and rng.randf() < 0.18:
				# some bushes bear Sunberries; stable id so picking persists
				obj["props"] = {"berries": true}
				obj["id"] = "berry_%d_%d" % [roundi(p.x * 10.0), roundi(p.y * 10.0)]
			out.append(obj)
	return out


static func _pick(table: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for k in table:
		total += table[k]
	var r := rng.randf() * total
	for k in table:
		r -= table[k]
		if r <= 0.0:
			return k
	return table.keys()[0]


static func _near_water(terrain: Terrain, d: Vector2) -> bool:
	for o in [Vector2(48, 0), Vector2(-48, 0), Vector2(0, 48), Vector2(0, -48)]:
		if terrain.water_depth(d + o) > 0.1:
			return true
	return false
