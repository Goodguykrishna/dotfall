extends Node
## Dev scene: town buildings and props through the dot screen on grass, a plaza patch
## and (for docks/bridges) water, with 16x20 player-sized figures for scale.
## Args: --season=N --sheet=houses|houses2|houses3|props|works --lantern=0..2 --col (collision outlines)
## Run: tools/godot.sh --write-movie out/f.png --fixed-fps 30 --quit-after 40 -- --windowed --scene=res://scenes/dev/town_sheet.gd --sheet=houses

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
	GameState.set_flag("lantern_level", int(args.get("lantern", "1")))
	var ds: Node = DotScreenScript.new()
	add_child(ds)
	var winter := s == 2
	_rect(ds, Rect2(-10, -10, 420, 250), Color(0.30, 0.52, 0.18) if not winter else Color(0.80, 0.84, 0.90))
	var sheet: String = args.get("sheet", "houses")
	if sheet == "works":
		_rect(ds, Rect2(250, -10, 160, 250), Color(0.10, 0.36, 0.42) if not winter else Color(0.62, 0.74, 0.82))
	else:
		_rect(ds, Rect2(128, 128, 300, 120), Color(0.52, 0.40, 0.24) if not winter else Color(0.64, 0.64, 0.68))
	var ents := Node2D.new()
	ents.y_sort_enabled = true
	ds.viewport.add_child(ents)
	var items := []  # [type, x, y, props, seed]
	var figs := []
	match sheet:
		"houses":
			items = [["house", 62, 150, {"style": "elder"}], ["house", 188, 150, {"style": "smithy"}],
				["house", 315, 150, {"style": "herbalist"}]]
			figs = [Vector2(62, 162), Vector2(180, 162), Vector2(345, 150)]
		"houses2":
			items = [["house", 50, 150, {"style": "mapmaker"}], ["house", 145, 150, {"style": "cottage"}, 0],
				["house", 240, 150, {"style": "cottage"}, 1], ["house", 335, 150, {"style": "cottage", "facing": "e"}, 0]]
			figs = [Vector2(50, 162), Vector2(145, 162), Vector2(231, 162)]
		"houses3":
			items = [["house", 70, 160, {"style": "inn"}], ["mill", 190, 160, {"water": true}], ["windmill", 315, 160, {}]]
			figs = [Vector2(70, 172), Vector2(184, 172), Vector2(338, 160)]
		"props":
			items = [["great_lantern", 50, 110, {}], ["well", 120, 100, {}], ["stall", 175, 100, {}],
				["bench", 225, 100, {}], ["lamp_post", 255, 100, {}], ["signpost", 285, 100, {"text": "Emberhold"}],
				["crate", 315, 100, {}, 0], ["crate", 332, 102, {}, 1], ["barrel", 350, 100, {}, 0], ["barrel", 364, 103, {}, 1],
				["fence", 140, 175, {"len": 6, "dir": "h"}], ["fence", 200, 150, {"len": 4, "dir": "v"}],
				["bush", 240, 185, {"berries": true}], ["bush", 270, 185, {"berries": true}, 0, "picked"],
				["field", 290, 140, {"w": 10, "h": 6, "crop": "wheat"}], ["field", 20, 160, {"w": 8, "h": 5, "crop": "cabbage"}]]
			figs = [Vector2(50, 135), Vector2(225, 112)]
		"works":
			items = [["field", 20, 30, {"w": 14, "h": 8, "crop": "wheat"}], ["field", 20, 120, {"w": 12, "h": 7, "crop": "cabbage"}],
				["fence", 18, 103, {"len": 15, "dir": "h"}],
				["dock", 250, 60, {"len": 10, "dir": "h"}], ["dock", 290, 100, {"len": 11, "dir": "v"}],
				["bridge", 236, 175, {"len": 18, "dir": "h"}], ["bridge", 350, 20, {"len": 8, "dir": "v"}]]
			figs = [Vector2(300, 62), Vector2(290, 160), Vector2(270, 178)]
	for it in items:
		var d := {"type": it[0], "x": it[1] / 8.0, "y": it[2] / 8.0, "seed": it[4] if it.size() > 4 else 0,
			"props": it[3], "id": "%s_%d" % [it[0], it[1]]}
		var n: Node2D = ObjectFactory.create(d)
		n.position = Vector2(it[1], it[2])
		ents.add_child(n)
		n.setup(d)
		if it.size() > 5 and it[5] == "picked":
			for c in n.get_children():
				if c.has_method("interact"):
					c.interact(null)
		if args.has("col"):
			_outlines(n)
	for f in figs:
		ents.add_child(_figure(f))


func _rect(ds: Node, r: Rect2, col: Color) -> void:
	var cr := ColorRect.new()
	cr.color = col
	cr.position = r.position
	cr.size = r.size
	cr.z_index = -100
	ds.viewport.add_child(cr)


## Magenta outlines of every collision rect (dev check: footprint vs art).
func _outlines(n: Node) -> void:
	for cs in n.find_children("*", "CollisionShape2D", true, false):
		if cs.shape is RectangleShape2D:
			var l := Line2D.new()
			var h: Vector2 = cs.shape.size * 0.5
			l.points = PackedVector2Array([-h, Vector2(h.x, -h.y), h, Vector2(-h.x, h.y), -h])
			l.width = 1.0
			l.default_color = Color(1, 0, 1)
			l.global_position = cs.global_position
			l.z_index = 90
			cs.get_parent().add_child(l)
			l.global_position = cs.global_position


## 16x20 stand-in for the player, origin at the feet.
func _figure(pos: Vector2) -> Sprite2D:
	var img := Image.create(16, 20, false, Image.FORMAT_RGBA8)
	for y in 20:
		for x in 16:
			var c := Color(0, 0, 0, 0)
			if Vector2(x - 7.5, y - 4.5).length() < 3.6:
				c = Color(0.95, 0.80, 0.62)
			elif y >= 8 and y < 16 and absf(x - 7.5) < 4.0:
				c = Color(0.25, 0.45, 0.85)
			elif y >= 16 and (absf(x - 5.5) < 1.2 or absf(x - 9.5) < 1.2):
				c = Color(0.30, 0.22, 0.15)
			img.set_pixel(x, y, c)
	var sp := Sprite2D.new()
	sp.texture = ImageTexture.create_from_image(img)
	sp.centered = false
	sp.offset = Vector2(-8, -20)
	sp.position = pos
	return sp
