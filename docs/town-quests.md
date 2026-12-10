# Emberhold, NPCs, Dialogue & Quests — Design + Contracts

Extends docs/architecture.md (all its rules still apply: 1 m = 8 dots, top-down 3/4,
origin = ground contact, y-sorted, nothing floats, no per-object `_process` for scenery,
run Godot via `game/tools/godot.sh`, never `--import`).

## Why
The game had no purpose: you only explored. Emberhold gives the player a home, people,
a goal and reasons to explore: quests send you to every region of Willow Lake.

## Story frame (chapter 1)
The Fade is erasing Lumen. Emberhold is the last lit village; its **Great Lantern** in
the plaza is dimming. Elder Maren asks the new Keeper (the player) to gather Light
Shards and wake the shrine on Lantern Isle so the Lantern can burn again. The town
visibly brightens as the main quest advances (`GameState.get_flag("lantern_level")`
0..3 drives the Great Lantern's glow and lit windows).

## Emberhold layout (World 1, meters; centre T = (246, 452), region 9 "Emberhold")
- Cobbled plaza radius ~9 m at T; the spawn lane from the lake ends in the plaza.
- Great Lantern at T. Houses around it with doors facing the plaza:
  elder hall (big) T+(0,-17) · smithy T+(-20,-5) · herbalist T+(20,-5) ·
  mapmaker T+(-17,14) · cottages T+(17,14), T+(-31,6), T+(31,8).
- Well, market stall, benches, lamp posts along the lane, fences, crates, barrels.
- Player spawns on the plaza's south edge.

## People
| npc_id | Name | Where | Role |
|---|---|---|---|
| elder_maren | Elder Maren | by the Great Lantern | main quest |
| smith_brann | Brann | smithy door | flavour now, upgrades later |
| herbalist_ivy | Ivy | herbalist door | side quest "Berries for the Pot" |
| mapmaker_wren | Wren | mapmaker door | side quest "Ink and Stone" |
| fisher_otto | Otto | south beach near (214, 352) | side quest "Across the Ford" |
| child_pip | Pip | wanders the plaza | hints, flavour |

## Quests
- **main "The Last Lantern"** (giver Maren, starts automatically on new game)
  0. Speak with Elder Maren at the Great Lantern.
  1. Gather 3 Light Shards (collect light_shard ×3) → return to Maren (she takes them; lantern_level 1).
  2. Wake the shrine on Lantern Isle — Season Shift to winter to cross the ice (checkpoint shrine_lantern_isle) → return.
  3. Done: +1 max heart, lantern_level 2, chapter-1 ending line.
- **herb "Berries for the Pot"** (Ivy): bring 4 Sunberries (berry bushes can be picked; chests) → reward 3 Ember Seeds, full heal.
- **maps "Ink and Stone"** (Wren): awaken 3 shrines → reward: whole map revealed, 5 Willow Leaves.
- **ford "Across the Ford"** (Otto): read the sign at the Ford (flag `read:sign_ford`) → reward 2 Sunberries.

## Contracts (code)
### GameState additions
`flags: Dictionary` (name → Variant), `quests: Dictionary` (id → {"stage": int, "done": bool}),
`quest_tracked: String`. Functions: `set_flag(name, value = true)`, `get_flag(name, default = null)`,
`has_flag(name) -> bool`. Saved/loaded. World objects use flags for persistence:
`taken:<object_id>` (shards), `opened:<object_id>` (chests), `read:<object_id>` (signs),
`picked:<object_id>` (berry bush, value = playtime when picked; regrows after 120 s).

### Quests autoload (`scripts/core/quests.gd`)
`QUESTS` const (defs). `start(id)`, `stage(id) -> int`, `is_active(id)`, `is_done(id)`,
`goal_met(id) -> bool`, `advance(id)`, `complete(id)`, `objective_text(id) -> String`,
`active_ids() -> Array[String]`, `npc_marker(npc_id) -> String` ("" | "!" new quest | "?" ready to turn in | "…" in progress).
Signals on Events: `quest_started(id)`, `quest_updated(id)`, `quest_completed(id)`.

### Dialogue autoload (`scripts/core/dialogue.gd`)
`start(npc_id: String) -> bool`, `finish(choice := -1)`, `var active: bool`, `npc_name(npc_id) -> String`.
Events: `dialogue_started(npc_id: String, lines: Array, choices: Array)` where each line is
`{"who": String, "text": String}` and each choice `{"text": String}`; `dialogue_finished(npc_id)`.
The UI shows lines (typewriter), then choices if any, then calls `Dialogue.finish(i)`.
While `Dialogue.active`, the player ignores movement/ability input (tree is NOT paused).

### New world object types (objects.json)
`house` (props {"style": "elder"|"smithy"|"herbalist"|"mapmaker"|"cottage", "facing": "s"|"e"|"w"|"n"}),
`great_lantern`, `well`, `stall`, `bench`, `lamp_post`, `fence` (props {"len": m, "dir": "h"|"v"}),
`crate`, `barrel`, `npc` (props {"npc_id": String, "wander": m}).
Buildings: rectangle collision at the footprint, door gap readable, roof overhang drawn
above, snow on roofs in winter, contact shadow; nothing floats.

### File ownership (this sprint)
| Owner | Files |
|---|---|
| lead | `scripts/core/*`, `tools/gen_w1.gd`, `data/worlds/w1/*`, `scripts/world/world.gd`, `scripts/player/player.gd` (input gating only), `docs/*` |
| town-art | `scripts/world/objects/town_*.gd`, `shaders/objects/town_*.gdshader`, `scripts/world/objects/object_factory.gd` (add types), `scripts/world/objects/nature.gd` + `art.gd` (berry-bush picking only), `scenes/dev/town_*`, `tests/test_town_*` |
| npc | `scripts/world/objects/npc*.gd`, `scripts/npc/*`, `shaders/npc/*`, `scenes/dev/npc_*`, `tests/test_npc_*` |
| ui | `scripts/ui/*`, `shaders/ui/*`, `scenes/dev/ui_*`, `tests/test_ui_*` |
