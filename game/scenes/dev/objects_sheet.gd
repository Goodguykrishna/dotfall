extends Node
## Dev scene: every object type on flat grass through the dot screen, independent of
## the world/player code. Args: --season=N --sheet=trees|small --v=variant
## Run: tools/godot.sh --write-movie out/f.png --fixed-fps 30 --quit-after 40 -- --windowed --scene=res://scenes/dev/objects_sheet.gd --sheet=trees

const DotScreenScript := preload("res://scripts/core/dot_screen.gd")
const ObjectFactory := preload("res://scripts/world/objects/object_factory.gd")


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var s := int(args.get("season", "0"))
	GameState.season_target = s
	GameState.season = s
	var v := int(args.get("v", "0"))
	var ds: Node = DotScreenScript.new()
	add_child(ds)
	var ground := ColorRect.new()
	ground.color = Color(0.30, 0.52, 0.18) if s != 2 else Color(0.78, 0.82, 0.88)
	ground.size = Vector2(ds.dots)
	ground.z_index = -100
	ds.viewport.add_child(ground)
	var ents := Node2D.new()
	ents.y_sort_enabled = true
	ds.viewport.add_child(ents)
	var items := []
	match args.get("sheet", "trees"):
		"trees":
			items = [["tree_willow", 62, 168], ["tree_oak", 165, 168], ["tree_pine", 262, 168]]
		"trees2":
			items = [["tree_oak", 50, 168], ["tree_oak", 125, 168], ["tree_oak", 200, 168], ["tree_oak", 275, 168]]
		"small":
			items = [["bush", 25, 70], ["bush", 60, 70, {"berries": true}], ["rock", 95, 70], ["boulder", 135, 70],
				["stump", 180, 70], ["reeds", 215, 70], ["grass_tuft", 245, 70], ["flowers", 280, 70],
				["shrine", 30, 150], ["shrine", 75, 150, {}, "lit"], ["shard", 120, 150], ["chest", 160, 150],
				["chest", 200, 150, {"items": {}}, "open"], ["sign", 240, 150, {"text": "hi"}], ["sign", 280, 150, {}, "", 1]]
	for it in items:
		var d := {"type": it[0], "x": it[1], "y": it[2], "seed": it[5] if it.size() > 5 else v,
			"props": it[3] if it.size() > 3 else {}}
		var n: Node2D = ObjectFactory.create(d)
		n.position = Vector2(it[1], it[2])
		ents.add_child(n)
		n.setup(d)
		var state: String = it[4] if it.size() > 4 else ""
		if state == "lit":
			n._set_active(true)
		elif state == "open":
			n.interact(null)
