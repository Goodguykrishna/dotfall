# DOTFALL Implementation Plan — Roadmap + Week 1

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** An ~8 hour, 2-player co-op, top-down 3/4 action-adventure in a glowing dot-matrix style, built week by week.

**Architecture:** Godot 4.7 project in `game/`. World renders into a low-res dot viewport shown through a dot shader; UI is crisp on top. Autoload state (`GameState`, `Events`) is the seam between workstreams. Contracts: `docs/architecture.md`.

**Tech Stack:** Godot 4.7.2, GDScript, Compatibility renderer, procedural pixel art baked at load.

**Spec:** `docs/design.md`

## Global Constraints
- Fullscreen at the player's screen size, 1080p layout, native-res rendering; no letterbox.
- 1 m = 8 dots; each world 500 m × 500 m.
- Top-down 3/4: upright y-sorted objects, free 8-direction movement.
- Nothing floats or looks disconnected (leaves on branches, roots in grass, blended shores).
- No on-screen control hints in the HUD.
- Original content only; no copying of existing games or the reference video's scene.
- Run Godot only via `game/tools/godot.sh`; never `--import`.

## Review Focus
1. Screen shapes other than 16:9 (MacBook 16:10, ultrawide) → world fills the screen, UI stays inside it.
2. Ice melts while the player stands on it → splash, −1 heart, back on last safe ground, never stuck in water.
3. Death while a menu/inventory is open → death screen wins, input frozen until respawn.
4. Load a save made before shrines/regions existed or with missing keys → loads with defaults, no crash.
5. Thousands of objects in a forest → steady 60 fps, no per-object `_process`.

---

## Roadmap (one plan per week)
| Week | Plan | Outcome |
|---|---|---|
| 1 | **Foundation** (below) | Willow Lake world walkable end to end: real character, connected nature art, all menus, inventory, ability switching, map, shrines, death/respawn, save |
| 2 | Abilities 1–2 + puzzles | Dash breaks dot-walls, Season Shift puzzles, ice bridges, first enemy type, sound hooks |
| 3 | Co-op netcode | 2-player online co-op (host/join), shared world state, Echo fallback for solo |
| 4 | Combat + boss 1 | Enemy roster for World 1, Willow Lake boss, hearts upgrades |
| 5 | Story layer | Intro, Keepers, NPC spirits, dialogue system, journal |
| 6–7 | World 2 + 3 | Ember Woods, Frost Peaks; Vine + Glide + Lantern |
| 8–9 | World 4 + 5 | Sunken Ruins, Grey Meadow intro; Burrow + Dive |
| 10 | World 6 + finale | Heart of the Fade; Echo; ending |
| 11–12 | Audio, polish, export | Music/SFX, settings, controller polish, builds |

## Week 1 — Foundation (parallel workstreams; ownership in architecture.md §14)

### Task 0 (lead): Core scaffold — DONE
Files: `project.godot`, `scripts/core/*`, `tests/run_tests.gd`, `tests/test_base.gd`, `tests/test_game_state.gd`, `tools/godot.sh`, stubs for every other workstream.
- [x] Fullscreen + expand stretch, dynamic dot count, camera, world loader
- [x] GameState (inventory, abilities, health, season, checkpoints, discovery, save/load, input map)
- [x] `test_game_state.gd`: 6 tests pass

### Task 1 (terrain-graphics): Ground, water, overlay
Produces: `shaders/ground.gdshader`, `scripts/world/overlay.gd`, `Terrain.build_map_image()`.
- [ ] Ground: grass/path/sand/shallows/deep water/ice blended with noise-warped edges, all 4 seasons
- [ ] Overlay: wind particles per season, light rays, cloud shadows
- [ ] Test `test_terrain_blocked`: deep water blocks unless frozen; shallows walkable
- [ ] Verify: shoreline close-up renders in 4 seasons, no blocky/diamond edges

### Task 2 (objects): Connected nature art + interactables
Produces: `ObjectFactory.create()` for every type in architecture.md §5; shrine, shard, chest behaviour.
- [ ] Baked procedural sprites: trunk → branches → leaf clusters, roots + contact shadow; season + wind shaders
- [ ] Shrine checkpoint, shard pickup, chest, sign
- [ ] Test `test_objects_factory`: every type returns a Node2D with setup(); unknown → placeholder
- [ ] Verify: contact sheet every type × 4 seasons on real ground through the dot shader

### Task 3 (character): Player
Produces: `Player` per architecture.md §10.
- [ ] Baked 16×20 sprite, 4 directions, idle/walk/roll/hurt, cloak + scarf secondary motion
- [ ] Movement, roll, Dash, Season Shift, interact, pickups, water soft-respawn, footstep dust, splash
- [ ] Test `test_player_soft_respawn`: entering deep unfrozen water → −1 heart, back at last_safe
- [ ] Verify: sprite sheet at dot scale next to a tree and a bush

### Task 4 (ui): All UI systems
Produces: `UIRoot` per architecture.md §3/§12.
- [ ] Main menu, pause, settings, HUD (hearts, ability hotbar, minimap, region toast), inventory (Items/Abilities/Map/Journal), ability wheel, full map with fog, death screen, interact prompt
- [ ] Test `test_ui_inventory`: adding items shows them; selecting ability updates GameState
- [ ] Verify: render each screen via `--open=`

### Task 5 (world design): World 1 "Willow Lake"
Produces: `data/worlds/w1/{world.json,terrain.png,regions.png,objects.json}` via `tools/gen_w1.gd`.
- [ ] 500×500 m: lake, river, islands reachable only in winter, paths, forests, meadows, 6–8 regions
- [ ] 6+ shrines, 12 shards, chests, signs; forests dense but walkable
- [ ] Test `test_world_w1`: spawn is dry land; every shrine/shard reachable (flood fill, with ice for winter-only ones)

### Task 6 (lead): Integrate and fix
- [ ] Full-game renders: menu, HUD, inventory, map, world in each season
- [ ] Fix anything disconnected, ugly, or broken; repeat until clean
