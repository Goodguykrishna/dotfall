# DOTFALL — Architecture & Contracts

This is the contract every workstream builds against. Change it only by agreement;
if you need something it doesn't give you, add it in your own files and note it
in your report.

Project root: `game/` (Godot 4.7.2, GDScript, Compatibility renderer).
Godot binary: `~/Applications/Godot.app/Contents/MacOS/Godot`.

## 1. Display

- Base resolution **1920×1080**, window **fullscreen** on the player's screen,
  stretch mode `canvas_items`, aspect **`expand`** (fills any screen shape, no bars). 2D and UI render at native
  resolution, so on a 4K / Retina screen everything is drawn at full sharpness
  but laid out as 1080p.
- The world is rendered into a low-res **SubViewport of "dots"**. Dot pitch is fixed
  at 5 logical px; the dot COUNT follows the screen: 384×216 at 16:9, 384×241 on a
  16:10 Mac. **Never hard-code 320×180**: use the shader global `screen_dots` or
  `DotScreen.dots` / signal `dots_changed`. A screen shader (`shaders/dots.gdshader`)
  draws every low-res pixel as a round glowing dot.
- UI is **not** dotted: it is drawn crisp on top, but styled to match (dark
  translucent panels, dot-pattern accents, glow).
- `--windowed` user arg forces a 1920×1080 window (for dev renders).

## 2. Units, scale, perspective

- All code works in **dots** (world pixels). **1 m = 8 dots.**
- The main world "lumen" (The Lantern Vale) is **8000 m × 8000 m = 64000² dots**, streamed in
  64 m chunks (docs/world-lumen.md). Dev world `w1` is 500 m × 500 m. Screen shows ~48 m × 27 m.
- Perspective: **top-down 3/4 (oblique)**. Ground is seen from above; everything
  standing on it (trees, rocks, shrines, player) is drawn **upright**, its
  origin at the point where it touches the ground. Entities are y-sorted, so the
  player walks behind a trunk or in front of it. Free 8-direction movement.
- Player sprite frame: 16×20 dots. Trees: 40–90 dots tall. Bushes ~12–20.

## 3. Scene tree at runtime

```
Main (scripts/core/main.gd)                  flow: menu <-> game
├── Game (scripts/core/game.gd)              only while playing; pausable
│   └── DotScreen (scripts/core/dot_screen.gd)
│       ├── SubViewport 320x180
│       │   ├── World (scripts/world/world.gd, group "world")
│       │   │   ├── Ground  ColorRect + shaders/ground.gdshader (follows camera)
│       │   │   ├── Entities Node2D, y_sort_enabled  (objects + Player)
│       │   │   └── Overlay  Node2D z_index 100 (particles, light rays; follows camera)
│       │   └── Camera2D (follows player, limited to world bounds)
│       └── TextureRect full screen + shaders/dots.gdshader
└── UIRoot (scripts/ui/ui_root.gd)           CanvasLayer layer 10, PROCESS_MODE_ALWAYS
```

## 4. Autoloads (scripts/core/)

### Events (`events.gd`) — signal bus only
```
signal item_added(id: String, count: int)
signal item_removed(id: String, count: int)
signal ability_unlocked(id: String)
signal ability_selected(id: String)
signal ability_used(id: String)
signal health_changed(current: int, max_value: int)
signal player_hurt(amount: int)
signal player_died()
signal respawn_requested()
signal player_respawned(pos: Vector2)
signal checkpoint_activated(id: String)
signal season_changed(target: int)          # 0 summer 1 autumn 2 winter 3 spring
signal region_entered(region_id: int, region_name: String)
signal toast(text: String)                  # short message shown by the UI
signal game_saved()
signal interact_target_changed(node: Node2D)  # nearest interactable in range, or null
```

### GameState (`game_state.gd`)
Fields: `inventory: Dictionary` (id→count), `abilities_unlocked: Array[String]`,
`ability_selected: String`, `health: int`, `max_health: int`,
`season: float` (continuous, wraps at 4), `season_target: int`,
`world_id: String`, `checkpoint: Dictionary` ({"id": String, "pos": Vector2 dots}),
`activated_checkpoints: Array[String]`, `discovered: Image` (L8, 125×125,
1 px = 4 m; 255 = seen), `playtime: float`.

Functions:
```
new_game() -> void
add_item(id: String, n: int = 1) -> void
remove_item(id: String, n: int = 1) -> bool
item_count(id: String) -> int
unlock_ability(id: String) -> void
select_ability(id: String) -> void
cycle_ability(step: int) -> void
damage(n: int) -> void            # emits player_hurt, health_changed, player_died at 0
heal(n: int) -> void
shift_season() -> void            # season_target += 1, emits season_changed
is_frozen() -> bool               # fposmod(season,4) in (1.6, 2.4)
set_checkpoint(id: String, pos: Vector2) -> void
reveal(pos_dots: Vector2, radius_m: float) -> void
is_discovered(pos_dots: Vector2) -> bool
save_game(slot: int = 0) -> bool  # user://saves/slot_N.json
load_game(slot: int = 0) -> bool
has_save(slot: int = 0) -> bool
```
GameState owns the **shader globals** (see §7) and the **input map** (§6).

### ItemDB (`item_db.gd`)
`ITEMS: Dictionary` id → `{name, desc, kind ("shard"|"key"|"consumable"|"material"),
stack_max, color: Color, shape ("diamond"|"circle"|"key"|"leaf"|"seed")}`.
`get_item(id) -> Dictionary`. UI draws icons procedurally from color+shape.

### AbilityDB (`ability_db.gd`)
`ORDER: Array[String] = ["dash","season","vine","glide","lantern","burrow","dive","echo"]`,
`ABILITIES: Dictionary` id → `{name, desc, color: Color, glyph: String}`.

## 5. World data (`data/worlds/<id>/`)

- `world.json`: `{"name": String, "size_m": [500, 500], "spawn_m": [x, y],
  "regions": {"1": "Willow Shore", ...}}`
- `terrain.png`: 500×500 RGBA8, **1 px = 1 m, sampled with linear filtering** so
  every edge blends (shores, paths). Channels:
  - **R = water depth** 0..1. 0 dry; 0–0.35 shallows/wet (walkable);
    **> 0.35 deep (blocks walking unless `GameState.is_frozen()`)**.
  - **G = path / dirt** amount 0..1.
  - **B = sand / beach** amount 0..1.
  - **A = 255** always.
- `regions.png`: 500×500, nearest filtering, **R channel = region id** (0 = none).
- `objects.json`: array of `{"type": String, "x": m, "y": m, "seed": int,
  "id": String (optional, unique), "props": {} (optional)}`.
  Types: `tree_willow, tree_oak, tree_pine, bush, rock, boulder, reeds, flowers,
  grass_tuft, stump, shrine (checkpoint), shard (pickup), chest, sign`.

## 6. Input actions (created in code by GameState)

| action | keys | pad |
|---|---|---|
| move_up/down/left/right | WASD, arrows | left stick, d-pad |
| use_ability | Space, J | A |
| interact | E, K | X |
| dodge | Shift | B |
| ability_next / ability_prev | mouse wheel, R / Q | RB / LB |
| ability_wheel (hold) | Tab | Y |
| inventory | I | Select |
| map | M | — |
| pause | Esc | Start |
| ability_1..ability_8 | 1..8 | — |

## 7. Shader globals (project.godot `[shader_globals]`, set by GameState / player)

`global uniform float season;` `global uniform float wind;` (0.2–1.2, gusty)
`global uniform vec2 player_world;` (player feet, dots)
`global uniform vec2 cam_origin;` (world position of the screen's top-left, dots, whole numbers)
`global uniform vec2 screen_dots;` (size of the dot viewport, e.g. 320×180)

## 8. World objects contract (`scripts/world/objects/`)

- `object_factory.gd`: `static func create(data: Dictionary) -> Node2D`
  (unknown type → magenta placeholder, never null).
- Every object script `extends Node2D`, has `func setup(data: Dictionary) -> void`,
  is positioned by the World **before** `setup()` (origin = ground contact).
- Solid objects add their own `StaticBody2D` + `CollisionShape2D` (circle at the
  base; layer 1).
- Interactables: in group `"interactable"`, `var interact_radius: float`,
  `func interact(player: Node2D) -> void`, `func get_prompt() -> String`.
- Pickups: in group `"pickup"`, `func collect(player: Node2D) -> void`.
- Optional `func get_marker() -> Dictionary` (shown on the map), e.g.
  `{kind: "checkpoint", pos: position, active: bool, id: String}`; `{}` = none.
- **No per-object `_process`.** Animation (wind, season) lives in shaders reading the
  globals. Cache baked textures per (type, variant); at most ~8 variants per type
  (thousands of objects per world).
- Shrine (checkpoint): on interact or touch → light up, `GameState.set_checkpoint`,
  `GameState.save_game()`, `Events.checkpoint_activated`.
- Visuals are **baked at setup into textures** (procedural pixel art on CPU,
  cached per type+seed variant) and animated by small shaders (wind sway grows
  with height; season blend). **Everything must look connected**: leaves grow
  from branches, branches from the trunk, trunk flares into roots that sit in
  the grass, rocks sit in the ground with contact shadow.

## 9. World (`scripts/world/world.gd`) API (group "world")
```
var world_name: String
var size_dots: Vector2
var terrain: Terrain                  # scripts/world/terrain.gd, class_name Terrain
var player: Node2D
func region_name(id: int) -> String
func get_markers() -> Array[Dictionary]   # {kind: "checkpoint"|"shard"|"chest", pos: Vector2, active: bool, id: String}
```
### Terrain (`scripts/world/terrain.gd`, class_name Terrain)
```
func load_from(dir: String) -> void
func water_depth(pos_dots: Vector2) -> float     # bilinear
func path_amount(pos_dots: Vector2) -> float
func is_blocked(pos_dots: Vector2) -> bool       # deep water and not frozen
func region_at(pos_dots: Vector2) -> int
func terrain_texture() -> ImageTexture            # for the ground shader
func build_map_image() -> Image                   # 500x500 stylised colour map for the UI
```

## 10. Player (`scripts/player/player.gd`, class_name Player, extends CharacterBody2D)
- Speed 5 m/s (40 dots/s), 8-dir, smooth accel. Collision circle r = 3 dots at feet.
- `var facing: Vector2`, `var last_safe: Vector2`, `func respawn_at(pos: Vector2) -> void`.
- `var current_interactable: Node2D` (nearest in range, or null); emits
  `Events.interact_target_changed` when it changes. UI shows the prompt from
  `node.get_prompt()` next to it.
- `dodge` (Shift): quick roll in the move direction, ~0.25 s, brief invulnerability,
  0.5 s cooldown. Different from the **Dash** ability (longer, breaks dot-walls).
- Ignores all input while `GameState.health == 0` or the tree is paused.
- Uses `world.terrain.is_blocked()` per axis before moving (slides along shores).
- Deep water while not frozen (e.g. ice melts) → splash, `GameState.damage(1)`,
  teleport to `last_safe` (soft respawn near where it happened).
- `use_ability` → dispatch on `GameState.ability_selected`; week 1: `dash`
  (short burst, 0.6 s cooldown) and `season` (`GameState.shift_season()`).
- `interact` → nearest node in group "interactable" within its radius.
- Touching a "pickup" → `collect(self)`.
- Sets shader global `player_world` every frame.

## 11. Death & respawn
- Health in hearts (start 5). Hazard → `GameState.damage(n)`.
- Health 0 → `Events.player_died` → UI death screen (fade, ~2 s) → UI emits
  `Events.respawn_requested` → Game moves player to `GameState.checkpoint.pos`
  (or world spawn), restores health, emits `player_respawned`. Inventory kept.

## 12. UI notes
- UI must initialise from `GameState` when shown (don't rely only on signals;
  some fire before the HUD exists).
- Dev hook: `--open=inventory|map|pause|wheel|death|settings` (read in `ui_root.gd`)
  opens that screen right after the game starts, for renders.

## 13. Tests & verification
- **Always run Godot through `game/tools/godot.sh`** (adds `--path .` and a lock so
  parallel agents don't corrupt `.godot/`). **Never run `--import`.**
- Logic tests: `tests/test_<area>_*.gd` extending `res://tests/test_base.gd`, methods
  `func test_*() -> void` using `check(cond, msg)`. Run all:
  `game/tools/godot.sh --headless -- --scene=res://tests/run_tests.gd` (exit 0 = pass).
- Visual checks: render frames, then **look at them** (Read the PNG):
  `game/tools/godot.sh --write-movie <DIR>/f.png --fixed-fps 30 --quit-after 60 -- --windowed --skip-menu [--world=id] [--season=N] [--pos=x,y (m)] [--open=screen]`
  Dev scenes/scripts: `-- --windowed --scene=res://scenes/dev/<prefix>_foo.gd`.
  Use a fresh output folder name each time; don't `rm -rf` variables.

## 14. File ownership (week 1)
| Owner | Files |
|---|---|
| core (lead) | `project.godot`, `scripts/core/*`, `tests/run_tests.gd`, `tests/test_base.gd`, `tools/godot.sh`, `docs/*` |
| terrain-graphics | `shaders/ground.gdshader`, `shaders/dots.gdshader`, `shaders/overlay_*.gdshader`, `scripts/world/overlay.gd`, `scripts/world/terrain.gd` (sampling + `build_map_image` only, keep the API), `data/worlds/dev_terrain/`, `scenes/dev/terrain_*`, `tests/test_terrain_*` |
| objects (nature art) | `scripts/world/objects/*`, `shaders/objects/*`, `data/worlds/dev_objects/`, `scenes/dev/objects_*`, `tests/test_objects_*` |
| character | `scripts/player/*`, `shaders/player/*`, `scenes/dev/player_*`, `tests/test_player_*` |
| ui | `scripts/ui/*`, `shaders/ui/*`, `scenes/dev/ui_*`, `tests/test_ui_*` |
| world design | `tools/gen_w1.gd`, `data/worlds/w1/*`, `tests/test_world_*` |
`scripts/world/world.gd` is core; ask the lead for changes. `docs/architecture.md` is read-only for agents.
