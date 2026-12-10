# Dotfall — where things stand (2026-12-10)

Paused to focus on other work. Read this first when you come back.

## Run it
- Godot 4.7.2 at `~/Applications/Godot.app`. Always run through `game/tools/godot.sh`.
- Play: open `game/` in Godot, or `game/tools/godot.sh`.
- Tests: `game/tools/godot.sh --headless -- --scene=res://tests/run_tests.gd` (52 pass).
- Regenerate the 8 km world: `game/tools/godot.sh --headless -- --scene=res://tools/gen_lumen.gd --overview=/tmp/map.png`

## Done
- Main world: "The Lantern Vale", 8 km × 8 km, 8 regions, from the owner's drawn map.
  Layout + how to add content: `docs/world-lumen.md`. Contracts: `docs/architecture.md`.
- Emberhold town, villagers and quests carried over from the old 500 m Willow Lake map (`data/worlds/w1`, still the dev/test world).
- Visual fixes: NPCs no longer placeholders, well roof on posts, no clipped sprites, clearings round buildings, lighter forests.
- Old saves load into the new map at the same shrine.

## Next
- Look over the menu/inventory/pause/wheel/death/settings screens and autumn/spring views.
- Measure fps while walking across chunk borders (130 fps standing).
- Real art for castle, Citadel, boss arenas (boulder rings now); diagonal bridges are long axis-aligned decks.
- Save the world map image into `docs/` (it was only shared in chat).
- Roadmap weeks 2+ in `docs/superpowers/plans/2026-12-08-dotfall-roadmap.md` (abilities, co-op, combat, story).
