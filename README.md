# Dotfall

A 2D action-adventure drawn in glowing dots. A silent storm called the Fade is unmaking the world of Lumen, and you are the Keeper who brings the light back. Made with Godot 4.7.

![Emberhold, the last lit village](docs/pictures/town.jpg)

![Autumn in the Old Kingdom](docs/pictures/autumn.jpg)

## What is in it

- One continuous world of 8 x 8 km, the Lantern Vale, with eight regions
- Every frame drawn as round dots, with four seasons that change the look and the way through: in winter you can walk on frozen water
- Emberhold, a town with villagers, conversations and quests
- Shrines, a map, an inventory and saved games

## Where it stands

An early version, paused since 10 December 2026. Co-op, most abilities, and the full story are planned, not built. [STATUS.md](STATUS.md) says what is done and what comes next.

## Run it

Install [Godot 4.7](https://godotengine.org/download), open `game/project.godot` and press Play.

| Key | Action |
|---|---|
| WASD or arrows | Move |
| Space or J | Use ability |
| Q, R, Tab | Choose ability |
| E or K | Talk, interact |
| Shift | Dodge |
| I, M, Esc | Inventory, map, pause |

Tests: `game/tools/godot.sh --headless -- --scene=res://tests/run_tests.gd`. The script expects Godot in `~/Applications`.

## Where things are

| Folder | What it holds |
|---|---|
| `game/` | The Godot project |
| `docs/` | Design, architecture, world and quests |

## Rights

Copyright (c) 2026 Goodguykrishna. All rights reserved. You may read the code and play the game. Ask before you copy, sell or publish any part of it.

Made with the help of AI tools.
