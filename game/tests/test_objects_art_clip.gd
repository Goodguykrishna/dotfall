extends "res://tests/test_base.gd"
## No baked nature sprite may touch its canvas edge (art would be cut off flat).

const Art := preload("res://scripts/world/objects/art.gd")


func test_no_baked_art_touches_canvas_edge() -> void:
	for kind in Art.VARIANTS:
		for v in Art.variants(kind):
			var c = Art.get_baked(kind, v).get("canvas")
			if c == null:
				continue
			var hit := false
			for y in c.h:
				for x in c.w:
					if (x == 0 or y == 0 or x == c.w - 1 or y == c.h - 1):
						var i: int = y * c.w + x
						if c.wood[i].a > 0.0 or c.leaf[i].a > 0.0:
							hit = true
			check(not hit, "%s:%d art clipped by canvas %dx%d" % [kind, v, c.w, c.h])
