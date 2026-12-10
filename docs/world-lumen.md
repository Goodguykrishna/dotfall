# Lumen — the 8 km × 8 km world ("The Lantern Vale")

Replaces the separate 500 m worlds with **one continuous continent, 8000 m × 8000 m**
(64 km², 256× the old Willow Lake). All six realms from design.md live on it.
Willow Lake + Emberhold become the starting basin.

## Scale & travel (decisions)
- Walking 5 m/s → crossing the whole map ≈ 27 min. So:
  - **Roads** connect every town and realm; most travel follows them.
  - **Fast travel** between awakened shrines (from the full map). Shrines every ~600–900 m.
  - Sprint/mount is a later ability (not this sprint).
- Content is **authored at the macro level** (coastlines, rivers, lakes, mountains, roads,
  towns, landmarks, quest sites) and **procedural at the detail level** (trees, rocks,
  flowers, grass) generated per chunk at runtime from biome maps, deterministic by seed.

## Geography — "The Lantern Vale" (north up; metres; source: the owner's world map, 2026-12-09)
Eight regions; generator `game/tools/gen_lumen.gd` holds every control point below.

| id | Region | Area | Levels | Where | Character |
|---|---|---|---|---|---|
| 1 | Emberhold (main town) | 1 km² | 1–10 | centre (4200, 4250) | hub, Great Lantern, shops, quests (town copied from W1) |
| 2 | Willow Lake | 4 km² | 30–40 | north-east-centre (5350, 1900) | big lake, Lantern Isle (shrine, needs winter ice), Lake Town pier, river from the north falls |
| 3 | Whispering Woods | 12 km² | 20–30 | south-west | dense oak/pine forest, hidden shrines, forest dungeon |
| 4 | Greenvale | 8 km² | 10–20 | east | farms, windmill, fields, Greenvale village |
| 5 | Old Kingdom | 8 km² | 40–50 | west | ruined castle (1000, 2800), Stone Circle, Ancient Citadel boss (1100, 4600), autumn woods |
| 6 | Ashen Ridge | 8 km² | 50–60 | north band | pine → snow peaks, cliffs, Frostpeak Pass (3150, 300), Obsidian Mine, volcanic NW corner |
| 7 | Sunken Marsh | 8 km² | 60–70 | north-east | marsh pools, Mirewatch hamlet, late dungeon |
| 8 | Southern Wilds | 15 km² | 70–80 | south | untamed forest below a cliff line, Misty Falls, Elder Grove final boss (4600, 7000), Hollow Barrow (7300, 7400) |

- Rivers: north river falls into Willow Lake; one outflow runs east off the map; the other
  runs south past Emberhold's east side (ford on the east road), over the cliff at Misty
  Falls and on through the Southern Wilds.
- Roads: four out of Emberhold (N lake, W Old Kingdom, E Greenvale, S Elder Grove), plus
  Old Kingdom → Ashen Ridge → Frostpeak Pass, lake → Mirewatch, Greenvale → marsh,
  Whispering Woods loop, Citadel spur, Southern Wilds east. Bridges are generated where a
  road crosses deep water.
- A cliff band rings the map edge (no invisible walls); a cliff line splits the Southern
  Wilds from the middle, broken only by roads (passes) and rivers (waterfalls).

## Towns — every building has a reason
Towns sit where people would really settle: water, a crossing, a resource, a road junction.
Layout rule: **main street follows the road; the square sits where roads meet; work
buildings sit next to their resource; homes cluster behind the street; fields and pens
outside the houses; a signpost and a lamp at every entrance.**
- **Emberhold** — the start village, on the **south shore of Willow Lake where the river
  leaves it**. Fishing **docks** on the lake, a **water mill** on the outflow river, **wheat
  fields** on the flat meadow to the south, the **square** at the junction of the lake road
  and the east–west road, the **Great Lantern** in the square, the **Elder hall** facing the
  square, **smithy** at the east road gate (travellers' horses and carts), **herbalist** by the
  gardens, **mapmaker** next to the inn, an **inn** on the square, cottages along the lanes.
- **Pinewatch** — logging/mining town at the foot of Frost Peaks where the north road
  enters the pass: sawmill on the river, mine entrance, log piles.
- **Ashford** — trade town at the river **ford/bridge** inside Ember Woods: market square,
  bridge, warehouses.
- **Saltreach** — west-coast **port** by the Sunken Ruins: harbour, piers, lighthouse on the point.
- **Lastlight** — a fortified outpost camp facing the Heart of the Fade.
- Farms and hamlets dot the roads between towns.

## Data (data/worlds/lumen/)
- `world.json`: `{"name": "Lumen", "size_m": [8000, 8000], "m_per_px": 2, "spawn_m": [x, y],
  "regions": {"id": "name"}, "seed": int}`
- `terrain.png` 4000×4000 RGBA8, **2 m per pixel**, same channels as before
  (R water depth, G road/path, B sand, A 255).
- `biome.png` 4000×4000 RGBA8, 2 m/px: **R = biome id** (see below), **G = tree density**
  0..1, **B = rock/cliff** 0..1 (≥0.5 = impassable cliff), A 255.
- `regions.png` 1000×1000 (8 m/px), R = region id.
- `sites.json`: every authored object (towns, NPCs, shrines, shards, chests, signs, landmark
  objects) in metres, same object format as objects.json. Loaded per chunk.
- Biome ids: 0 meadow · 1 oak forest · 2 pine forest · 3 marsh · 4 beach/coast ·
  5 autumn forest (Ember Woods) · 6 snow/alpine · 7 grey (faded) plains · 8 ruins ·
  9 fade crater · 10 farmland · 11 town (no scatter).

## Engine (runtime)
- Terrain: one texture for the shader (4000² fits the GPU), CPU sampling at 2 m/px with
  bilinear + the existing noise-warped edges. `Terrain.m_per_px` comes from world.json.
- Objects stream by **64 m chunks**; chunks within ~2 of the view are built, others freed.
  Built = procedural scatter for the chunk (seeded by chunk x,y + world seed, densities from
  biome.png) + the authored sites inside it. Collected/opened state uses GameState flags,
  so freeing chunks loses nothing.
- Discovery (fog of war): 8 m cells → 1000×1000.
- Map UI: a 1000×1000 map image built from the macro data.

## How to add content (the workflow)
Macro content is data the generator writes; detail is procedural at runtime. So:
1. **A place** (dungeon entrance, village, ruin, boss arena): add its objects in
   `_sites()` of `tools/gen_lumen.gd` (any type from architecture.md §5/§8, with a unique
   `id` if it has state), and a `LANDMARKS`/`TOWNS` entry so it shows on the map.
2. **A road / river / cliff**: add control points to `ROADS` / `RIVERS` / `CLIFFS`.
   Bridges and passes follow automatically.
3. **A new region or biome look**: region seeds in `SEEDS`; biome rules in `_coarse()`;
   what grows there in `scripts/world/scatter.gd` (`TREES`, `SMALL`).
4. **A new object type**: art + script under `scripts/world/objects/`, register it in
   `object_factory.gd`, add a contact-sheet check in `scenes/dev/`.
5. **Persistent state** (taken, opened, solved): store it as a GameState flag keyed by the
   object's `id`, read it in `setup()`. Chunks are freed and rebuilt, so nodes never hold state.
6. Re-run `tools/godot.sh --headless -- --scene=res://tools/gen_lumen.gd --overview=/tmp/x.png`,
   look at the overview, run the tests, commit `data/worlds/lumen/`.
Budget: one 64 m chunk builds in a few ms; keep authored sites per chunk to a few dozen.
