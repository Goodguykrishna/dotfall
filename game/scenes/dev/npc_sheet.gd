extends Node
## Dev sheet for the Emberhold villagers (scripts/npc/npc_art.gd), through the dot screen.
## Run: tools/godot.sh -- --windowed --scene=res://scenes/dev/npc_sheet.gd [--page=N]
##   page 0 (default): every villager in 4 directions + walk + talk, the Keeper for scale,
##                     all portraits, and live wandering NPCs on a cobble plaza.
##   page 1..6: one villager, every animation in every direction (on grass and cobble).
## --dump=<abs path.png>  save all raw atlases + the Keeper on grass (no shader) and quit.
## --flat  draw frames as flat silhouettes (readability check).

const Art := preload("res://scripts/npc/npc_art.gd")
const PlayerArt := preload("res://scripts/player/player_art.gd")
const DotScreenScript := preload("res://scripts/core/dot_screen.gd")
const WorldScript := preload("res://scripts/world/world.gd")
const PlayerScript := preload("res://scripts/player/player.gd")
const ObjectFactory := preload("res://scripts/world/objects/object_factory.gd")
const GRASS := Color(0.32, 0.5, 0.22)
const COBBLE := Color(0.46, 0.43, 0.42)


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else true
	if args.has("dump"):
		_dump(args.dump, args.has("flat"))
		get_tree().quit()
		return
	var ds: Node = DotScreenScript.new()
	add_child(ds)
	var world: Node2D = WorldScript.new()
	world.add_to_group("world")
	var t := Terrain.new()
	t.terrain_img = Image.create(500, 500, false, Image.FORMAT_RGBA8)
	t.terrain_img.fill(Color(0, 0, 0, 1))
	world.terrain = t
	ds.viewport.add_child(world)
	var sheet := Sheet.new()
	sheet.page = int(args.get("page", "0"))
	sheet.flat = args.has("flat")
	world.add_child(sheet)
	var ents := Node2D.new()
	ents.y_sort_enabled = true
	world.add_child(ents)
	var p: CharacterBody2D = PlayerScript.new()
	p.autopilot = "none"
	p.position = Vector2(370, 205) if sheet.page == 0 else Vector2(360, 120)
	ents.add_child(p)
	world.player = p
	if sheet.page == 0:  # live villagers on the plaza strip
		for k in Art.IDS.size():
			var n := ObjectFactory.create({"type": "npc", "props": {"npc_id": Art.IDS[k], "wander": 1.5 if k % 2 == 0 else 0}, "seed": k})
			n.position = Vector2(258 + (k % 3) * 34, 160 + (k / 3) * 40)
			ents.add_child(n)
			n.setup({"type": "npc", "props": {"npc_id": Art.IDS[k], "wander": 1.5 if k % 2 == 0 else 0}, "seed": k})
	else:
		var n := ObjectFactory.create({"type": "npc"})
		n.position = Vector2(335, 120)
		ents.add_child(n)
		n.setup({"type": "npc", "props": {"npc_id": Art.IDS[sheet.page - 1], "wander": 2}})


func _dump(path: String, flat: bool) -> void:
	var w := Art.COLS * Art.FW
	var pimg := PlayerArt.image()
	var out := Image.create(w * Art.IDS.size() + 6 * PlayerArt.FW + 8, Art.ANIM_ORDER.size() * 4 * Art.FH, false, Image.FORMAT_RGBA8)
	out.fill(GRASS)
	for k in Art.IDS.size():
		var img := Art.image(Art.IDS[k]).duplicate()
		if flat:
			for y in img.get_height():
				for x in img.get_width():
					if img.get_pixel(x, y).a > 0.0:
						img.set_pixel(x, y, Color(0.05, 0.05, 0.08))
		out.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(k * w, 0))
	out.blend_rect(pimg, Rect2i(0, 0, 6 * PlayerArt.FW, 4 * PlayerArt.FH), Vector2i(w * Art.IDS.size() + 8, 0))
	for k in Art.IDS.size():
		var pt: Texture2D = Art.portrait(Art.IDS[k])
		out.blend_rect(pt.get_image(), Rect2i(0, 0, 32, 32), Vector2i(w * Art.IDS.size() + 8 + (k % 3) * 34, 90 + (k / 3) * 34))
	out.blend_rect(Art.portrait("player").get_image(), Rect2i(0, 0, 32, 32), Vector2i(w * Art.IDS.size() + 8, 160))
	out.save_png(path)


class Sheet extends Node2D:
	var page := 0
	var flat := false

	func _frame(id: String, anim: String, dir: String, i: int, at: Vector2) -> void:
		var col := Color(0.05, 0.05, 0.08) if flat else Color.WHITE
		draw_texture_rect_region(Art.atlas(id), Rect2(at, Vector2(Art.FW, Art.FH)), Art.frame(id, anim, dir, i), col)

	func _process(_dt: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var tick := int(Time.get_ticks_msec() / 160)
		if page == 0:
			draw_rect(Rect2(0, 0, 400, 260), GRASS)
			draw_rect(Rect2(240, 140, 160, 100), COBBLE)
			for k in Art.IDS.size():
				var id: String = Art.IDS[k]
				var y := 2 + k * 23
				var x := 0
				for dir in Art.DIRS:
					_frame(id, "idle", dir, 0, Vector2(x, y))
					x += 17
				x += 3
				for i in 6:
					_frame(id, "walk", "right", i, Vector2(x, y))
					x += 17
				x += 3
				for i in 3:
					_frame(id, "talk", "down", i, Vector2(x, y))
					x += 17
				x += 3
				_frame(id, "walk", "down", tick % 6, Vector2(x, y))
			# Keeper for scale + portraits
			draw_texture_rect_region(PlayerArt.atlas(), Rect2(300, 4, 16, 20), PlayerArt.frame("idle", "down", 0).rect)
			for k in Art.IDS.size():
				draw_texture(Art.portrait(Art.IDS[k]), Vector2(250 + (k % 3) * 34, 30 + (k / 3) * 34))
			draw_texture(Art.portrait("player"), Vector2(352, 30))
			return
		var id: String = Art.IDS[clampi(page - 1, 0, 5)]
		draw_rect(Rect2(0, 0, 400, 106), GRASS)
		draw_rect(Rect2(0, 106, 400, 160), COBBLE)
		for half in 2:
			for r in Art.DIRS.size():
				var y := 2 + half * 106 + r * 25
				var x := 2
				for anim in Art.ANIM_ORDER:
					for i in Art.ANIM_LEN[anim]:
						_frame(id, anim, Art.DIRS[r], i, Vector2(x, y))
						x += 18
					x += 6
		draw_texture_rect_region(PlayerArt.atlas(), Rect2(270, 6, 16, 20), PlayerArt.frame("idle", "down", 0).rect)
		draw_texture(Art.portrait(id), Vector2(292, 2))
