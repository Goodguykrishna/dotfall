extends CharacterBody2D
## Villager of Emberhold (docs/town-quests.md). Type "npc", props {"npc_id", "wander": m}.
## Origin = feet. Wanders slowly around home inside the wander radius, stops and faces the
## player when they come close, talks through Dialogue, shows its quest marker above the head.
## NPCs are few, so they use _physics_process (allowed by the spec).

const Art := preload("res://scripts/npc/npc_art.gd")

const SPEED := 13.0          # dots/s (~1.6 m/s, a stroll)
const FACE_DIST := 24.0      # 3 m: stop and look at the player
const STEP_DOTS := 2.5       # walk frame advance
const WET := 0.3             # never wander into water deeper than this (ice melts)
const DOTS_PER_M := 8.0

var npc_id := "child_pip"
var interact_radius := 14.0
var wander_m := 0.0
var home := Vector2.ZERO
var facing := "down"
var marker := ""

var _rng := RandomNumberGenerator.new()
var _walking := false
var _target := Vector2.ZERO
var _t := 0.0               # time left in the current idle / walk
var _stuck := 0.0
var _talking := false
var _anim_t := 0.0
var _walk_dist := 0.0
var _rect := Rect2()
var _mark: MarkerGlyph


func setup(data: Dictionary) -> void:
	var p: Dictionary = data.get("props", {})
	npc_id = str(p.get("npc_id", npc_id))
	wander_m = float(p.get("wander", 0.0))
	home = position
	_rng.seed = hash(npc_id) + int(data.get("seed", 0))
	_t = _rng.randf_range(0.5, 2.5)
	_anim_t = _rng.randf() * 2.0
	motion_mode = MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 3.0
	shape.shape = circle
	add_child(shape)
	add_to_group("interactable")
	Art.ensure(npc_id)
	_rect = Art.frame(npc_id, "idle", facing, 0)
	_mark = MarkerGlyph.new()
	_mark.z_index = 50
	_mark.position = Vector2(0, Art.head_top(npc_id) - Art.FOOT - 3)
	add_child(_mark)
	Events.dialogue_started.connect(_on_dialogue_started)
	Events.dialogue_finished.connect(_on_dialogue_finished)
	Events.quest_started.connect(_on_quest_event)
	Events.quest_updated.connect(_on_quest_event)
	Events.quest_completed.connect(_on_quest_event)
	Events.flag_set.connect(_on_quest_event)
	Events.checkpoint_activated.connect(_on_quest_event)
	Events.item_added.connect(_on_item_event)
	Events.item_removed.connect(_on_item_event)
	refresh_marker()


func get_prompt() -> String:
	return "Talk"


func interact(player: Node2D) -> void:
	if player != null:
		_face_towards(player.global_position)
	Dialogue.start(npc_id)


func get_marker() -> Dictionary:
	return {"kind": "npc", "pos": position, "active": Quests.npc_marker(npc_id) != "",
			"id": npc_id, "label": Dialogue.npc_name(npc_id)}


func refresh_marker() -> void:
	marker = Quests.npc_marker(npc_id)
	if _mark != null:
		_mark.glyph = marker
		_mark.visible = marker != ""
		_mark.queue_redraw()


func is_talking() -> bool:
	return _talking


# --- events ---------------------------------------------------------------------------

func _on_dialogue_started(id: String, _lines: Array, _choices: Array) -> void:
	if id != npc_id:
		return
	_talking = true
	_walking = false
	var pl := _player()
	if pl != null:
		_face_towards(pl.global_position)


func _on_dialogue_finished(id: String) -> void:
	if id == npc_id:
		_talking = false
		_t = _rng.randf_range(1.5, 3.0)
	refresh_marker()


func _on_quest_event(_x: String) -> void:
	refresh_marker()


func _on_item_event(_id: String, _n: int) -> void:
	refresh_marker()


# --- behaviour -------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	_anim_t += dt
	var pl := _player()
	var near := pl != null and pl.global_position.distance_to(global_position) < FACE_DIST
	if _talking and not Dialogue.active:
		_talking = false  # dialogue closed without a signal (e.g. a new game)
	velocity = Vector2.ZERO
	if _talking or near:
		_walking = false
		_face_towards(pl.global_position if pl != null else global_position + Vector2.DOWN)
	elif wander_m <= 0.0:
		_look_around(dt)
	else:
		_wander(dt)
	if velocity != Vector2.ZERO:
		var before := global_position
		move_and_slide()
		var moved := global_position.distance_to(before)
		_walk_dist += moved
		_stuck = _stuck + dt if moved < SPEED * dt * 0.3 else 0.0
		if _stuck > 0.8:  # blocked by a wall / the player: rest, then pick a new point
			_stuck = 0.0
			_walking = false
			_t = _rng.randf_range(1.0, 2.5)
	_update_anim()
	if _mark.visible:
		_mark.queue_redraw()
	queue_redraw()


func _look_around(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = _rng.randf_range(2.5, 5.5)
		facing = ["down", "down", "left", "right", "down"][_rng.randi() % 5]


func _wander(dt: float) -> void:
	_t -= dt
	if not _walking:
		if _t > 0.0:
			return
		var r := wander_m * DOTS_PER_M
		var cand := home + Vector2.from_angle(_rng.randf() * TAU) * r * sqrt(_rng.randf())
		if _ok(cand) and _ok(global_position.lerp(cand, 0.5)) and cand.distance_to(global_position) > 4.0:
			_target = cand
			_walking = true
			_t = cand.distance_to(global_position) / SPEED + 2.0
		else:
			_t = 0.5
		return
	var to := _target - global_position
	if to.length() < 1.5 or _t <= 0.0 or not _ok(global_position + to.normalized() * 4.0):
		_walking = false
		_t = _rng.randf_range(1.5, 4.5)
		return
	velocity = to.normalized() * SPEED
	_face_dir(to)


func _ok(p: Vector2) -> bool:
	var t := _terrain()
	return t == null or (not t.is_blocked(p) and t.water_depth(p) < WET)


func _face_towards(p: Vector2) -> void:
	var d := p - global_position
	if d.length() > 0.5:
		_face_dir(d)


func _face_dir(d: Vector2) -> void:
	if absf(d.x) >= absf(d.y):
		facing = "right" if d.x > 0.0 else "left"
	else:
		facing = "down" if d.y > 0.0 else "up"


func _update_anim() -> void:
	if _talking:
		_rect = Art.frame(npc_id, "talk", facing, [0, 1, 2, 1][int(_anim_t / 0.18) % 4])
	elif velocity != Vector2.ZERO:
		_rect = Art.frame(npc_id, "walk", facing, int(_walk_dist / STEP_DOTS) % 6)
	else:
		_walk_dist = 0.0
		_rect = Art.frame(npc_id, "idle", facing, int(_anim_t / 0.45) % 4)


func _world() -> Node:
	return get_tree().get_first_node_in_group("world") if is_inside_tree() else null


func _terrain() -> Terrain:
	var w := _world()
	return w.terrain if w != null else null


func _player() -> Node2D:
	var w := _world()
	if w == null or not ("player" in w):
		return null
	var p = w.player
	return p if p is Node2D and is_instance_valid(p) else null


# --- drawing -------------------------------------------------------------------------

func _draw() -> void:
	var hw := Art.shadow_half_width(npc_id)
	var col := Color(0.02, 0.03, 0.08, 0.32)
	draw_rect(Rect2(-hw + 1, -2, hw * 2 - 1, 1), col)
	draw_rect(Rect2(-hw, -1, hw * 2 + 1, 1), col)
	draw_rect(Rect2(-hw + 1, 0, hw * 2 - 1, 1), col)
	draw_texture_rect_region(Art.atlas(npc_id), Rect2(Art.ORIGIN, Vector2(Art.FW, Art.FH)), _rect)


## Quest marker above the head: "!" gold, "?" bright cyan, "…" dim; bobs by a dot.
class MarkerGlyph extends Node2D:
	const GLYPHS := {
		"!": [".X.", ".X.", ".X.", "...", ".X."],
		"?": ["XXX", "..X", ".XX", "...", ".X."],
		"…": ["X.X.X"],
	}
	const COLS := {"!": [Color("#fff3a0"), Color("#ffc830")], "?": [Color("#dfffff"), Color("#4ff0ff")],
			"…": [Color(0.75, 0.78, 0.88, 0.75), Color(0.55, 0.58, 0.7, 0.75)]}
	var glyph := ""

	func _draw() -> void:
		if not GLYPHS.has(glyph):
			return
		var rows: Array = GLYPHS[glyph]
		var bob := roundi(sin(Time.get_ticks_msec() * 0.004)) if glyph != "…" else 0
		var w: int = rows[0].length()
		var o := Vector2(-int(w / 2.0), -rows.size() + bob)
		var cols: Array = COLS[glyph]
		if glyph != "…":
			var glow := Color(cols[1].r, cols[1].g, cols[1].b, 0.18)
			draw_circle(o + Vector2(1.5, 2.5), 4.5, glow)
		var on := {}
		for y in rows.size():
			var s: String = rows[y]
			for x in s.length():
				if s[x] == "X":
					on[Vector2i(x, y)] = true
		var ink := Color(0.04, 0.03, 0.09, 0.9 if glyph != "…" else 0.6)
		for k in on:
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if not on.has(k + d):
					draw_rect(Rect2(o + Vector2(k + d), Vector2.ONE), ink)
		for k in on:
			draw_rect(Rect2(o + Vector2(k), Vector2.ONE), cols[0] if k.y == 0 else cols[1])
