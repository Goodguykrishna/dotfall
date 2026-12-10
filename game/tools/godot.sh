#!/bin/bash
# Run Godot on this project, one process at a time (several agents share this folder).
# Usage: tools/godot.sh [godot args...]   e.g. tools/godot.sh --headless -- --scene=res://tests/run_tests.gd
cd "$(dirname "$0")/.." || exit 1
exec lockf -k /tmp/dotfall_godot_v2.lock "$HOME/Applications/Godot.app/Contents/MacOS/Godot" --path . "$@"
