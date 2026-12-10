extends Node
## Saves Terrain.build_map_image() for a world as PNG, with timing.
## Run: tools/godot.sh --headless -- --scene=res://scenes/dev/terrain_map.gd --world=dev_terrain --out=/abs/map.png

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var t := Terrain.new()
	t.load_from("res://data/worlds/%s" % args.get("world", "dev_terrain"))
	var t0 := Time.get_ticks_msec()
	var img := t.build_map_image()
	print("map built in %d ms" % (Time.get_ticks_msec() - t0))
	img.save_png(args.get("out", "user://map.png"))
	get_tree().quit()
