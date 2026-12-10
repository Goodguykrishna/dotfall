# DOTFALL — Game Design (working title)

## Intent
A big (~8 hour) 2D co-op action-adventure with a glowing dot-matrix art style.
Inspired by the *feel* of Evoland (the world's look evolves as you progress) and by
procedural dot-art (swaying trees, light rays, water shimmer, seasons blending).
Original story, original world, original code. No copying of any existing game or artwork.

## Story (proposal)
The world of **Lumen** was painted out of light, one dot at a time.
A silent storm called **the Fade** is unmaking it: first colors drain, then shapes,
until only a bare dark grid is left.

Two **Keepers** (player 1 and player 2) wake inside an old hollow tree at the
edge of the last living lake. Each world they restore brings back one *layer*
of reality — and the game's visuals evolve with it:

| World | Name | What returns (visual layer) |
|---|---|---|
| 1 | Grey Meadow | Shape — sparse monochrome dots (tutorial) |
| 2 | Willow Lake | Color — greens, blues, water shimmer |
| 3 | Ember Woods | Light — sun rays, shadows, autumn palette |
| 4 | Frost Peaks | Weather — snow, wind, fog |
| 5 | Sunken Ruins | Life — creatures, fish, butterflies, sound |
| 6 | Heart of the Fade | Time — all four seasons cycling live |

The progression *is* the evolution: world 1 looks like an old monochrome screen,
world 6 looks like the full lush reference scene.

## Abilities (8, metroidvania gating)
Abilities unlock across the worlds. Earlier worlds contain locked paths and secrets
that need later abilities, so players travel back and forth.

1. **Dash** — cross gaps, break dot-walls
2. **Season Shift** — swap summer/winter locally: freeze water to walk on, melt ice
3. **Vine Grapple** — pull to anchor points, swing
4. **Leaf Glide** — float across long drops / ride wind currents
5. **Lantern** — light dark zones, reveal hidden dots/paths
6. **Burrow** — dig under walls, through soft ground
7. **Dive** — swim underwater areas
8. **Echo** — leave a ghost copy that holds switches (solo substitute for a partner)

Co-op: both players share abilities, plus combo moves (e.g. one freezes the lake,
the other grapples across it; one holds the lantern while the other burrows).

## Length math
6 worlds × ~70 min + backtracking/secrets/bosses ~1 h ≈ 8 hours.

## Multiplayer (assumption — confirm)
2-player online co-op (drop-in), fully playable solo (Echo replaces the partner).

## Tech
- **Engine:** Godot 4 (free, strong 2D, built-in high-level multiplayer, shaders).
- **Dot look:** game renders into a low-res SubViewport (256×144), then a screen
  shader draws every pixel as a round glowing dot on a dark grid.
- **Procedural visuals:** foliage/water/grass from noise + palettes; wind sway,
  light rays, particles (leaves, snow), season blend via shader uniforms.
- **Perspective:** top-down 3/4 (oblique), free 8-direction movement. Ground seen
  from above, everything standing on it drawn upright and y-sorted (walk behind
  trunks, in front of rocks). Side view was tried: lovely depth but it locks
  movement to one line. Top-down 3/4 keeps the free movement *and* the upright,
  layered look.
- **Display:** fullscreen at the player's screen size, laid out at 1080p,
  rendered at native resolution (sharp on 4K/Retina). World = 320×180 dots.
- **Scale:** 1 m = 8 dots. Each world is 500 m × 500 m (4000×4000 dots,
  ~12×22 screens). 6 worlds ≈ 1.5 km² total.
- **Connectedness rule:** nothing floats. Leaves grow from branches, branches
  from trunks, trunks flare into roots in the grass, shores blend into sand into
  grass, rocks sit in the ground with contact shadows.

## Game systems
- **Menus:** main menu (Continue / New Game / Settings / Quit), pause menu,
  settings (fullscreen/windowed, volume, vsync). No on-screen control hints.
- **HUD (minimal):** hearts, selected ability + hotbar of unlocked abilities,
  minimap, region name when entering a region, short toasts.
- **Inventory:** tabs Items / Abilities / Map / Journal. Items stack; shards,
  keys, consumables, materials.
- **Ability switching:** 1–8 keys, mouse wheel or Q/R to cycle, hold Tab for a
  radial wheel (game slows while open). Space uses the selected ability.
- **Checkpoints:** stone shrines. Touch/interact = light up + autosave + respawn
  point.
- **Death:** hearts. Small hazards (falling in deep water, thorns) cost 1 heart
  and put you back where you were (last safe ground). At 0 hearts: death screen,
  respawn at last shrine with full hearts, inventory kept.
- **Map:** full map screen (M) with fog of war revealed as you explore,
  shrines, collected/uncollected markers, region names; minimap in HUD.
- **Save:** autosave at shrines, manual from pause menu; JSON in user://saves.

## Build phases
1. Week 1 — Foundation: display, core state, player + real sprite, World 1
   terrain + connected nature art, all UI systems, checkpoints/death, save.
2. Netcode: 2-player online co-op in the test scene.
3. Vertical slice: World 1 complete (tutorial + Dash + first boss).
4. Worlds 2–6, abilities 2–8, save system, menus.
5. Audio (needs composer or licensed packs), polish, export.

## Non-goals
- No copying of Evoland's or any other game's names, characters, art, music or levels.
- No reuse of the reference video's scene or code.
