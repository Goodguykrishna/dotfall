extends Node
## Dev sheet: every Keeper frame at dot scale through the dot shader, plus the live
## player (autopilot demo) next to a stand-in tree, bush and a strip of shallows/deep water.
## Run: tools/godot.sh -- --windowed --scene=res://scenes/dev/player_sheet.gd
## --dump=<abs path.png>  save the raw atlas on grass (no shader) and quit (works headless).

const Art := preload("res://scripts/player/player_art.gd")
const DotScreenScript := preload("res://scripts/core/dot_screen.gd")
const WorldScript := preload("res://scripts/world/world.gd")
const PlayerScript := preload("res://scripts/player/player.gd")
const GRASS := Color(0.32, 0.5, 0.22)


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else true
	if args.has("dump"):
		var img := Art.image()
		var bg := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
		bg.fill(GRASS)
		bg.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
		bg.save_png(args.dump)
		get_tree().quit()
		return

	var ds: Node = DotScreenScript.new()
	add_child(ds)
	# minimal world so the live player has terrain: water pond inside the live strip
	var world: Node2D = WorldScript.new()
	world.add_to_group("world")
	var t := Terrain.new()
	t.terrain_img = Image.create(500, 500, false, Image.FORMAT_RGBA8)
	t.terrain_img.fill(Color(0, 0, 0, 1))
	for y in range(17, 26):
		for x in range(18, 24):
			t.terrain_img.set_pixel(x, y, Color(0.2 if x < 20 else 1.0, 0, 0, 1))
	world.terrain = t
	ds.viewport.add_child(world)
	var sheet := Sheet.new()
	sheet.terrain = t
	world.add_child(sheet)
	var ents := Node2D.new()
	ents.y_sort_enabled = true
	world.add_child(ents)
	var tree := Prop.new()
	tree.kind = "tree"
	tree.position = Vector2(298, 172)
	ents.add_child(tree)
	var bush := Prop.new()
	bush.kind = "bush"
	bush.position = Vector2(262, 174)
	ents.add_child(bush)
	var p: CharacterBody2D = PlayerScript.new()
	p.position = Vector2(110, 150)
	p.autopilot = args.get("autowalk", "demo")
	ents.add_child(p)
	var still: CharacterBody2D = PlayerScript.new()  # idle one right beside the tree for scale
	still.position = Vector2(279, 176)
	still.autopilot = "none"
	ents.add_child(still)


class Sheet extends Node2D:
	var terrain: Terrain

	func _draw() -> void:
		draw_rect(Rect2(0, 0, 400, 260), GRASS)
		# pond (matches terrain: shallows x 144..160, deep 160..192, y 136..208)
		draw_rect(Rect2(144, 136, 16, 72), Color(0.3, 0.6, 0.55))
		draw_rect(Rect2(160, 136, 32, 72), Color(0.1, 0.3, 0.5))
		var y := 2
		for dir in Art.DIRS:
			var x := 2
			for anim in ["idle", "walk", "cast", "hurt"]:
				for i in Art.ANIM_LEN[anim]:
					draw_texture_rect_region(Art.atlas(), Rect2(x, y, Art.FW, Art.FH), Art.frame(anim, dir, i).rect)
					x += Art.FW + 1
				x += 4
			y += Art.FH + 1
		for k in 4:  # roll: two directions per row
			var x2 := 2 + (k % 2) * (6 * (Art.FW + 1) + 6)
			for i in 6:
				draw_texture_rect_region(Art.atlas(), Rect2(x2 + i * (Art.FW + 1), y + (k / 2) * (Art.FH + 1), Art.FW, Art.FH),
						Art.frame("roll", Art.DIRS[k], i).rect)


## Stand-in tree / bush, only for scale (the objects workstream owns the real art).
class Prop extends Node2D:
	var kind := "tree"

	func _ready() -> void:
		var body := StaticBody2D.new()
		var cs := CollisionShape2D.new()
		var c := CircleShape2D.new()
		c.radius = 4.0 if kind == "tree" else 6.0
		cs.shape = c
		body.add_child(cs)
		add_child(body)

	func _draw() -> void:
		var sh := Color(0.02, 0.05, 0.03, 0.35)
		if kind == "tree":
			draw_rect(Rect2(-7, -1, 15, 3), sh)
			draw_rect(Rect2(-2, -24, 5, 24), Color(0.42, 0.28, 0.18))
			draw_rect(Rect2(1, -24, 2, 24), Color(0.3, 0.2, 0.13))
			for b in [[Vector2(0, -38), 15.0, 0.2], [Vector2(-7, -44), 10.0, 0.32], [Vector2(6, -46), 10.0, 0.26], [Vector2(-1, -52), 8.0, 0.4]]:
				draw_circle(b[0], b[1], Color(0.12, 0.3 + b[2] * 0.6, 0.14))
		else:
			draw_rect(Rect2(-9, -1, 19, 3), sh)
			draw_circle(Vector2(-3, -6), 6.0, Color(0.15, 0.4, 0.17))
			draw_circle(Vector2(4, -7), 6.0, Color(0.17, 0.46, 0.2))
			draw_circle(Vector2(0, -10), 5.0, Color(0.22, 0.55, 0.24))
