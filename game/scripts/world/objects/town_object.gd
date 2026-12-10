extends Node2D
## A building or prop of a town (docs/town-quests.md, docs/world-lumen.md): house (styles
## elder/smithy/herbalist/mapmaker/inn/cottage), great_lantern, well, stall, bench,
## lamp_post, fence, crate, barrel, mill, windmill, field, dock, bridge, signpost.
## Baked by town_art.gd, animated only by shaders (no _process). Window and lantern light
## follow the flag "lantern_level" (0..2), read at setup and on Events.flag_set.
## Docks and bridge decks are in group "walkable_deck" with covers(pos_dots).

const TownArt := preload("res://scripts/world/objects/town_art.gd")
const Shrine := preload("res://scripts/world/objects/shrine.gd")
const GlowShader := preload("res://shaders/objects/town_glow.gdshader")
const SmokeShader := preload("res://shaders/objects/town_smoke.gdshader")
const RotorShader := preload("res://shaders/objects/town_rotor.gdshader")
const DECK_W := 24.0  # dots across a dock / bridge
## Light strength per lantern_level for "window" lights / the great lantern's halo + pool.
const LIGHT := {"window": [0.25, 0.8, 1.2], "fire": [1.0, 1.0, 1.0], "lantern": [0.3, 0.85, 1.3], "pool": [0.0, 0.7, 1.25]}

var kind := ""
var id := ""
var text := ""
var interact_radius := 12.0
var baked: Dictionary = {}
var sprite: Sprite2D
var deck_rect := Rect2()  # local, dots; size 0 = no deck
var _glows: Array = []  # [sprite, light kind, base alpha]
var _lit := false


func setup(data: Dictionary) -> void:
	kind = data.get("type", "")
	id = data.get("id", "%s_%d_%d" % [kind, roundi(position.x), roundi(position.y)])
	var props: Dictionary = data.get("props", {})
	y_sort_enabled = true  # children (anvil, benches, rails) sort with the player
	match kind:
		"fence":
			_fence(props)
			return
		"dock", "bridge":
			_deck(props)
			return
		"field":
			_field(props)
			return
	baked = TownArt.get_baked(TownArt.key_for(kind, props, int(data.get("seed", 0))))
	sprite = _place(self, baked, Vector2.ZERO)
	for ch in baked.get("children", []):
		var cb := TownArt.get_baked(ch[0])
		_place(self, cb, ch[1])
	if baked.has("rotor"):
		_rotor(baked.rotor, props.get("water", true) if kind == "mill" else true)
	if kind == "signpost":
		text = props.get("text", "")
		add_to_group("interactable")
	if baked.get("lit", false):
		_lit = true
		Events.flag_set.connect(_on_flag_set)
		_apply_light()


## Sprite (+ shadow, smoke, lights, collision) for one baked piece at pos.
func _place(parent: Node2D, b: Dictionary, pos: Vector2, z := 0) -> Sprite2D:
	var holder := Node2D.new()
	holder.position = pos
	holder.z_index = z
	parent.add_child(holder)
	if b.has("shadow"):
		var sh := Sprite2D.new()
		sh.centered = false
		sh.texture = b.shadow
		sh.offset = b.shadow_offset
		sh.material = b.shadow_material
		sh.z_index = -10 - z
		holder.add_child(sh)
	var sp := Sprite2D.new()
	sp.centered = false
	sp.texture = b.main
	sp.offset = b.offset
	sp.material = b.material
	holder.add_child(sp)
	for s in b.get("smoke", []):
		var sm := Sprite2D.new()
		sm.centered = false
		sm.texture = _blank(22, 44)
		sm.offset = s - Vector2(6, 44)
		var m := ShaderMaterial.new()
		m.shader = SmokeShader
		sm.material = m
		sp.add_child(sm)
	for l in b.get("lights", []):
		var g := Sprite2D.new()
		var sz: Vector2 = l[1]
		var col: Color = l[2]
		g.texture = Shrine._halo_tex(int(sz.x), int(sz.y), Color(col.r, col.g, col.b, 1.0))
		g.position = l[0]
		var gm := ShaderMaterial.new()
		gm.shader = GlowShader
		g.material = gm
		if l[3] == "pool":
			g.z_index = -9 - z
			holder.add_child(g)
		else:
			sp.add_child(g)
		_glows.append([g, l[3], col.a])
		g.modulate = Color(1, 1, 1, col.a)
	if b.has("rect") or b.has("solid") or b.has("ellipse") or b.has("rects"):
		var body := StaticBody2D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var rects: Array = b.get("rects", [])
		if b.has("rect"):
			rects = rects + [b.rect]
		for r: Rect2 in rects:
			var cs := CollisionShape2D.new()
			var rs := RectangleShape2D.new()
			rs.size = r.size
			cs.shape = rs
			cs.position = r.get_center()
			body.add_child(cs)
		if b.has("solid"):
			var cs := CollisionShape2D.new()
			var cc := CircleShape2D.new()
			cc.radius = b.solid
			cs.shape = cc
			body.add_child(cs)
		if b.has("ellipse"):
			var cs := CollisionShape2D.new()
			var cap := CapsuleShape2D.new()
			cap.radius = b.ellipse.y
			cap.height = b.ellipse.x * 2.0
			cs.shape = cap
			cs.rotation = PI * 0.5
			body.add_child(cs)
		holder.add_child(body)
	return sp


static var _blanks := {}


static func _blank(w: int, h: int) -> ImageTexture:
	var k := Vector2i(w, h)
	if not _blanks.has(k):
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_blanks[k] = ImageTexture.create_from_image(img)
	return _blanks[k]


func _rotor(r: Dictionary, turning: bool) -> void:
	var sp := Sprite2D.new()
	var d := int(r.radius * 2.0 + 8.0)
	sp.texture = _blank(d, d)
	sp.position = r.pos
	sp.offset = r.offset
	var m := ShaderMaterial.new()
	m.shader = RotorShader
	m.set_shader_parameter("mode", r.mode)
	m.set_shader_parameter("radius", r.radius)
	m.set_shader_parameter("speed", r.speed if turning else 0.0)
	sp.material = m
	add_child(sp)


func _on_flag_set(flag: String) -> void:
	if flag == "lantern_level":
		_apply_light()


func _apply_light() -> void:
	var lv := clampi(int(GameState.get_flag("lantern_level", 0)), 0, 2)
	var mat: ShaderMaterial = baked.material
	mat.set_shader_parameter("light_level", float(lv))
	if baked.get("fire", false):
		mat.set_shader_parameter("fire_level", 0.25 + 0.45 * lv)
	for g in _glows:
		g[0].modulate = Color(1, 1, 1, g[2] * LIGHT[g[1]][lv])


# --- signpost ------------------------------------------------------------------

func get_prompt() -> String:
	return "Read" if kind == "signpost" else ""


func interact(_player: Node2D) -> void:
	if kind != "signpost":
		return
	Events.toast.emit(text)
	GameState.set_flag("read:" + id)


# --- tiled pieces --------------------------------------------------------------

## props: len (m), dir h|v. Posts every metre from the origin along +x (h) or +y (v).
func _fence(props: Dictionary) -> void:
	var vert: bool = props.get("dir", "h") == "v"
	var n := maxi(1, int(props.get("len", 4)))
	_rails(Vector2.ZERO, n, vert)
	var length := n * 8.0
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = Vector2(3, length + 3) if vert else Vector2(length + 3, 3)
	cs.shape = rs
	cs.position = Vector2(0, length * 0.5 - 1) if vert else Vector2(length * 0.5, -1)
	body.add_child(cs)
	add_child(body)


func _rails(from: Vector2, n: int, vert: bool) -> void:
	var seg := TownArt.get_baked("fence_v" if vert else "fence_h")
	var end_ := TownArt.get_baked("fence_v_end" if vert else "fence_h_end")
	for k in n + 1:
		if vert:
			# segment k is the post at y = 8k with the rail running up to post k-1
			_place(self, seg if k > 0 else end_, from + Vector2(0, k * 8))
		else:
			_place(self, seg if k < n else end_, from + Vector2(k * 8, 0))


## Dock (pier on posts) / bridge (deck + railings). props: len (m), dir h|v. The deck
## runs from the origin along +x (h) or +y (v), DECK_W dots wide, centred on the axis.
func _deck(props: Dictionary) -> void:
	var vert: bool = props.get("dir", "h") == "v"
	var n := maxi(1, int(props.get("len", 6)))
	var length := n * 8.0
	var half := DECK_W * 0.5
	deck_rect = Rect2(-half, 0, DECK_W, length) if vert else Rect2(0, -half, length, DECK_W)
	add_to_group("walkable_deck")
	var key := "deck_%s_%s" % ["v" if vert else "h", kind]
	for k in n:
		var b := TownArt.get_baked(key if k < n - 1 else key + "_end")
		_place(self, b, Vector2(0, k * 8) if vert else Vector2(k * 8, 0), -9)
	if kind == "dock":
		var tip := Vector2(-half + 2, length - 2) if vert else Vector2(length - 3, half - 1)
		_place(self, TownArt.get_baked("mooring"), tip)
		var boat := Vector2(half + 9, length - 14) if vert else Vector2(length - 16, half + 9)
		_place(self, TownArt.get_baked("boat"), boat, -9)
	else:
		if vert:
			_rails(Vector2(-half, 0), n, true)
			_rails(Vector2(half - 1, 0), n, true)
		else:
			_rails(Vector2(0, -half + 1), n, false)
			_rails(Vector2(0, half), n, false)
		var body := StaticBody2D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		for side in [-1.0, 1.0]:
			var cs := CollisionShape2D.new()
			var rs := RectangleShape2D.new()
			rs.size = Vector2(3, length) if vert else Vector2(length, 3)
			cs.shape = rs
			cs.position = Vector2(side * (half - 0.5), length * 0.5) if vert else Vector2(length * 0.5, side * (half - 0.5))
			body.add_child(cs)
		add_child(body)


## True if the world point (dots) is on this deck: the terrain treats it as walkable.
func covers(pos_dots: Vector2) -> bool:
	return deck_rect.size.x > 0.0 and deck_rect.grow(1.0).has_point(pos_dots - global_position)


## Tilled field, origin = its top-left corner, props w, h (m), crop wheat|cabbage.
func _field(props: Dictionary) -> void:
	var w := clampi(int(props.get("w", 8)), 2, 24)
	var h := clampi(int(props.get("h", 6)), 2, 24)
	var crop: String = props.get("crop", "wheat")
	baked = TownArt.get_baked("field:%d:%d:%s" % [w, h, "cabbage" if crop == "cabbage" else "wheat"])
	sprite = _place(self, baked, Vector2.ZERO, -9)
