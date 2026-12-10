class_name Player
extends CharacterBody2D
## The Keeper (docs/architecture.md §10, §11). Origin = feet.
## Sprite baked by player_art.gd; scarf, lantern, shadow and effects drawn live.
##
## Dev arg: --autowalk=demo | right | left | up | down | down_right | ...
##   demo = scripted loop (walk 4 ways, roll, dash, season cast) for renders without a keyboard.

const Art := preload("res://scripts/player/player_art.gd")

const SPEED := 40.0
const ACCEL := 560.0
const DECEL := 720.0
const TURN := 1100.0
const ROLL_TIME := 0.25
const ROLL_MULT := 1.6
const ROLL_COOLDOWN := 0.5
const DASH_TIME := 0.18
const DASH_MULT := 3.0
const DASH_COOLDOWN := 0.6
const CAST_TIME := 0.42
const HURT_INVULN := 1.0
const PICKUP_RADIUS := 6.0
const SAFE_DEPTH := 0.25  # below Terrain.DEEP with margin: ice never becomes last_safe
const SHALLOW := 0.05
const BUFFER := 0.15
const STEP_DOTS := 4.0
const ORIGIN := Vector2(-7, -19)  # frame top-left relative to the feet
const SCARF_N := 6
const SCARF_SEG := 1.7

enum State { MOVE, ROLL, DASH, CAST }

const SEASON_COLORS := [Color(1.0, 0.9, 0.45), Color(1.0, 0.55, 0.2), Color(0.75, 0.92, 1.0), Color(1.0, 0.65, 0.85)]
const DEMO := [  # [seconds, direction, action]
	[1.1, Vector2.RIGHT, ""], [0.5, Vector2.DOWN, ""], [0.0, Vector2.LEFT, "dodge"],
	[1.0, Vector2.LEFT, ""], [0.5, Vector2.UP, ""], [0.6, Vector2.ZERO, ""],
	[0.0, Vector2.RIGHT, "dash"], [0.6, Vector2.ZERO, ""], [0.0, Vector2.ZERO, "season"],
	[1.0, Vector2.ZERO, ""], [0.3, Vector2.LEFT, ""],
]

var facing := Vector2.DOWN
var last_safe := Vector2.ZERO
var current_interactable: Node2D = null
var state := State.MOVE
var autopilot := ""

var _state_t := 0.0
var _act_dir := Vector2.DOWN
var _roll_cd := 0.0
var _dash_cd := 0.0
var _invuln := 0.0
var _hurt_invuln := 0.0
var _flash := 0.0
var _hurt_t := 0.0
var _buf_dodge := 0.0
var _buf_ability := 0.0
var _walk_dist := 0.0
var _idle_t := 0.0
var _anim := "idle"
var _frame_i := 0
var _frame: Dictionary
var _time := 0.0
var _auto_t := 0.0
var _auto_step := -1
var _ghost_t := 0.0
var _scarf := PackedVector2Array()
var _scarf_prev := PackedVector2Array()
var _lantern_a := 0.0
var _lantern_v := 0.0
var _hand_prev := Vector2.ZERO
var _hand_vel := Vector2.ZERO
var _fx: Fx
var _glow: Glow


func _ready() -> void:
	motion_mode = MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 3.0
	shape.shape = circle
	add_child(shape)
	last_safe = position
	Art.ensure()
	_fx = Fx.new()
	_fx.top_level = true
	_fx.z_index = -1
	_fx.player = self
	add_child(_fx)
	_glow = Glow.new()
	add_child(_glow)
	Events.player_hurt.connect(_on_hurt)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autowalk="):
			autopilot = a.trim_prefix("--autowalk=")
	_frame = Art.frame("idle", "down", 0)
	_reset_scarf()


func respawn_at(pos: Vector2) -> void:
	position = pos
	last_safe = pos
	velocity = Vector2.ZERO
	state = State.MOVE
	_reset_scarf()


func is_invulnerable() -> bool:
	return _invuln > 0.0 or _hurt_invuln > 0.0


# --- input -----------------------------------------------------------------------

func _can_act() -> bool:
	return GameState.health > 0 and not get_tree().paused and not Dialogue.active


func _unhandled_input(e: InputEvent) -> void:
	if not _can_act() or autopilot != "":
		return
	if e.is_action_pressed("dodge"):
		_buf_dodge = BUFFER
	elif e.is_action_pressed("use_ability"):
		_buf_ability = BUFFER
	elif e.is_action_pressed("interact"):
		_interact()
	elif e.is_action_pressed("ability_next"):
		GameState.cycle_ability(1)
	elif e.is_action_pressed("ability_prev"):
		GameState.cycle_ability(-1)
	else:
		for i in 8:
			if e.is_action_pressed("ability_%d" % (i + 1)):
				GameState.select_ability(AbilityDB.ORDER[i])


func _input_dir(dt: float) -> Vector2:
	if autopilot == "":
		return Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if autopilot != "demo":
		var d := Vector2.ZERO
		for part in autopilot.split("_"):
			d += {"left": Vector2.LEFT, "right": Vector2.RIGHT, "up": Vector2.UP, "down": Vector2.DOWN}.get(part, Vector2.ZERO)
		return d.normalized()
	_auto_t -= dt
	while _auto_t <= 0.0:
		_auto_step = (_auto_step + 1) % DEMO.size()
		var s: Array = DEMO[_auto_step]
		_auto_t += s[0]
		match s[2]:
			"dodge":
				_buf_dodge = BUFFER
			"dash":
				_try_ability("dash", s[1])
			"season":
				_try_ability("season", s[1])
		if s[0] > 0.0:
			break
	return DEMO[_auto_step][1]


# --- physics -----------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	_time += dt
	var can := _can_act()
	var dir := _input_dir(dt) if can else Vector2.ZERO
	_roll_cd -= dt
	_dash_cd -= dt
	_invuln -= dt
	_hurt_invuln -= dt
	_flash = maxf(0.0, _flash - dt * 4.0)
	_hurt_t -= dt
	_buf_dodge -= dt
	_buf_ability -= dt
	_state_t += dt

	if can and state == State.MOVE:
		if _buf_dodge > 0.0 and _roll_cd <= 0.0:
			_start_roll(dir)
		elif _buf_ability > 0.0:
			_buf_ability = 0.0
			_try_ability(GameState.ability_selected, dir)

	match state:
		State.MOVE:
			var target := dir * SPEED
			var rate := DECEL
			if dir != Vector2.ZERO:
				rate = TURN if velocity.dot(dir) < 0.0 else ACCEL
			velocity = velocity.move_toward(target, rate * dt)
			_face(dir)
		State.ROLL:
			velocity = _act_dir * SPEED * ROLL_MULT * lerpf(1.0, 0.7, _state_t / ROLL_TIME)
			if _state_t >= ROLL_TIME:
				state = State.MOVE
				velocity = _act_dir * SPEED * (1.0 if dir != Vector2.ZERO else 0.4)
				_roll_cd = ROLL_COOLDOWN
				_fx.burst(global_position, _surface(), 3)
		State.DASH:
			velocity = _act_dir * SPEED * DASH_MULT
			_ghost_t -= dt
			if _ghost_t <= 0.0:
				_ghost_t = 0.03
				_fx.ghost(global_position.round() + ORIGIN, _frame.rect)
			if _state_t >= DASH_TIME:
				state = State.MOVE
				velocity = _act_dir * SPEED
		State.CAST:
			velocity = velocity.move_toward(Vector2.ZERO, DECEL * dt)
			if _state_t >= CAST_TIME:
				state = State.MOVE

	_move(dt)
	if not _check_hazard():
		_update_safe()
	_update_anim(dt)
	_update_scarf(dt)
	_update_lantern(dt)
	_scan_interactables()
	_scan_pickups()
	RenderingServer.global_shader_parameter_set("player_world", global_position)
	queue_redraw()


func _move(dt: float) -> void:
	var t := _terrain()
	if t != null:
		var p := global_position
		if velocity.x != 0.0 and t.is_blocked(p + Vector2(velocity.x * dt + signf(velocity.x) * 3.0, 0)):
			velocity.x = 0.0
		if velocity.y != 0.0 and t.is_blocked(p + Vector2(0, velocity.y * dt + signf(velocity.y) * 2.0)):
			velocity.y = 0.0
	var before := global_position
	var was_blocked := t != null and t.is_blocked(before)
	move_and_slide()
	if t != null and not was_blocked and t.is_blocked(global_position):
		global_position = before  # slid off an object into deep water: undo


func _face(dir: Vector2) -> void:
	if dir.length() < 0.2:
		return
	if absf(dir.x) > 0.2 and absf(dir.y) > 0.2:
		# diagonal: keep the current facing if it is one of the two components
		if facing.x != 0.0 and signf(facing.x) == signf(dir.x):
			return
		if facing.y != 0.0 and signf(facing.y) == signf(dir.y):
			return
	facing = Vector2(signf(dir.x), 0) if absf(dir.x) >= absf(dir.y) else Vector2(0, signf(dir.y))


func _dir_name() -> String:
	if facing.x > 0.0:
		return "right"
	if facing.x < 0.0:
		return "left"
	return "up" if facing.y < 0.0 else "down"


# --- actions -------------------------------------------------------------------------

func _start_roll(dir: Vector2) -> void:
	_buf_dodge = 0.0
	state = State.ROLL
	_state_t = 0.0
	_act_dir = dir.normalized() if dir != Vector2.ZERO else facing
	_face(_act_dir)
	_invuln = maxf(_invuln, ROLL_TIME)
	_fx.burst(global_position, _surface(), 4)


func _try_ability(id: String, dir: Vector2) -> void:
	if state != State.MOVE:
		return
	match id:
		"dash":
			if _dash_cd > 0.0:
				return
			state = State.DASH
			_state_t = 0.0
			_ghost_t = 0.0
			_act_dir = dir.normalized() if dir != Vector2.ZERO else facing
			_face(_act_dir)
			_dash_cd = DASH_COOLDOWN
			_invuln = maxf(_invuln, DASH_TIME)
			_fx.burst(global_position, _surface(), 5)
			Events.ability_used.emit("dash")
		"season":
			state = State.CAST
			_state_t = 0.0
			GameState.shift_season()
			_fx.ring(global_position, SEASON_COLORS[GameState.season_target % 4])
			Events.ability_used.emit("season")


func _interact() -> void:
	if current_interactable != null and is_instance_valid(current_interactable):
		current_interactable.interact(self)


func _on_hurt(_n: int) -> void:
	_flash = 1.0
	_hurt_invuln = HURT_INVULN
	_hurt_t = 0.3


# --- world -----------------------------------------------------------------------

func _terrain() -> Terrain:
	if not is_inside_tree():
		return null
	var w := get_tree().get_first_node_in_group("world")
	return w.terrain if w != null else null


## Deep water while not frozen (e.g. ice melted): splash, -1 heart, back to last_safe.
func _check_hazard() -> bool:
	var t := _terrain()
	if t == null or not t.is_blocked(global_position):
		return false
	_fx.splash(global_position)
	GameState.damage(1)
	position = last_safe
	velocity = Vector2.ZERO
	state = State.MOVE
	_reset_scarf()
	_fx.splash(global_position, false)
	return true


func _update_safe() -> void:
	if state != State.MOVE:
		return
	var t := _terrain()
	if t == null or t.water_depth(global_position) < SAFE_DEPTH:
		last_safe = global_position


## "dust" | "water" | "snow"
func _surface() -> String:
	var t := _terrain()
	if t != null and t.water_depth(global_position) > SHALLOW:
		return "water"
	var s := fposmod(GameState.season, 4.0)
	return "snow" if s > 1.5 and s < 2.5 else "dust"


func _scan_interactables() -> void:
	var best: Node2D = null
	var bd := INF
	for n in get_tree().get_nodes_in_group("interactable"):
		if not (n is Node2D) or n.is_queued_for_deletion():
			continue
		var r = n.get("interact_radius")
		var d: float = n.global_position.distance_to(global_position)
		if d <= (r if r != null else 12.0) and d < bd:
			best = n
			bd = d
	if current_interactable != null and not is_instance_valid(current_interactable):
		current_interactable = null
		Events.interact_target_changed.emit(null)
	if best != current_interactable:
		current_interactable = best
		Events.interact_target_changed.emit(best)


func _scan_pickups() -> void:
	if GameState.health <= 0:
		return
	for n in get_tree().get_nodes_in_group("pickup"):
		if n is Node2D and not n.is_queued_for_deletion() \
				and n.global_position.distance_to(global_position) <= PICKUP_RADIUS:
			n.collect(self)


# --- animation -------------------------------------------------------------------

func _update_anim(dt: float) -> void:
	var dirn := _dir_name()
	var speed := velocity.length()
	match state:
		State.ROLL:
			_set_frame("roll", dirn, mini(5, int(_state_t / ROLL_TIME * 6.0)))
		State.DASH:
			_set_frame("walk", dirn, 0)
		State.CAST:
			_set_frame("cast", dirn, mini(2, int(_state_t / 0.08)))
		_:
			if _hurt_t > 0.0:
				_set_frame("hurt", dirn, 0 if _hurt_t > 0.15 else 1)
			elif speed > 6.0:
				_walk_dist += speed * dt
				var i := int(_walk_dist / STEP_DOTS) % 6
				if (i == 0 or i == 3) and (i != _frame_i or _anim != "walk"):
					_footstep(i == 0)
				_set_frame("walk", dirn, i)
				_idle_t = 0.0
			else:
				_walk_dist = 0.0
				_idle_t += dt
				_set_frame("idle", dirn, int(_idle_t / 0.4) % 4)


func _set_frame(anim: String, dirn: String, i: int) -> void:
	_anim = anim
	_frame_i = i
	_frame = Art.frame(anim, dirn, i)


func _footstep(left: bool) -> void:
	var off := Vector2(-2 if left else 2, 0)
	if facing.x != 0.0:
		off = Vector2(facing.x * 2.0, 0)
	_fx.step(global_position + off, _surface())


# --- scarf + lantern secondary motion --------------------------------------------

func _wind() -> float:
	var t: float = GameState._wind_t  # mirrors GameState's gust formula (no public wind var yet)
	return 0.6 + 0.35 * sin(t * 0.3) + 0.2 * sin(t * 1.1) + 0.1 * sin(t * 2.7)


func _scarf_root() -> Vector2:
	var a: Vector2i = _frame.scarf
	if a == Art.NONE:
		a = Vector2i(7, 12)
	return global_position.round() + ORIGIN + Vector2(a) + Vector2(0.5, 0.5)


func _reset_scarf() -> void:
	_scarf.resize(SCARF_N)
	_scarf_prev.resize(SCARF_N)
	var r := _scarf_root()
	for i in SCARF_N:
		_scarf[i] = r + Vector2(-i * 0.6, i * SCARF_SEG * 0.8)
		_scarf_prev[i] = _scarf[i]
	_hand_prev = global_position
	_lantern_a = 0.0
	_lantern_v = 0.0


func _update_scarf(dt: float) -> void:
	var w := _wind()
	_scarf[0] = _scarf_root()
	_scarf_prev[0] = _scarf[0]
	for i in range(1, SCARF_N):
		var p := _scarf[i]
		var v := (p - _scarf_prev[i]) * 0.9
		_scarf_prev[i] = p
		var flutter := sin(_time * 9.0 + i * 1.3) * (6.0 + 10.0 * w)
		var force := Vector2(18.0 * w, 26.0 + flutter * 0.6)
		_scarf[i] = p + v + force * dt * dt * (0.5 + i * 0.15)
	for _k in 3:
		for i in range(1, SCARF_N):
			var d := _scarf[i] - _scarf[i - 1]
			var l := d.length()
			if l > 0.001:
				_scarf[i] = _scarf[i - 1] + d / l * SCARF_SEG


func _update_lantern(dt: float) -> void:
	var hand := global_position
	var hv := (hand - _hand_prev) / maxf(dt, 0.001)
	var acc := (hv - _hand_vel) / maxf(dt, 0.001)
	_hand_prev = hand
	_hand_vel = hv
	_lantern_v += (-60.0 * _lantern_a - 5.0 * _lantern_v - acc.x * 0.012 + _wind() * 0.8) * dt
	_lantern_a = clampf(_lantern_a + _lantern_v * dt, -0.9, 0.9)


# --- drawing -----------------------------------------------------------------------

func _draw() -> void:
	var dirn := _dir_name()
	var front_scarf := dirn == "up"
	var back_lantern := dirn == "up"
	var hidden := _hurt_invuln > 0.0 and int(_time * 20.0) % 2 == 0 and _flash < 0.5
	var mod := Color(1, 1, 1, 0.45 if hidden else 1.0)
	_draw_shadow()
	if not front_scarf:
		_draw_scarf()
	if back_lantern:
		_draw_lantern()
	var dst := Rect2(ORIGIN, Vector2(Art.FW, Art.FH))
	draw_texture_rect_region(Art.atlas(), dst, _frame.rect, mod)
	if _flash > 0.0:
		draw_texture_rect_region(Art.flash_atlas(), dst, _frame.rect, Color(1, 1, 1, _flash))
	if front_scarf:
		_draw_scarf()
	if not back_lantern:
		_draw_lantern()


func _draw_shadow() -> void:
	var col := Color(0.02, 0.03, 0.08, 0.32)
	for row in [[-2, -3, 4], [-1, -4, 5], [0, -3, 4]]:
		draw_rect(Rect2(row[1], row[0], row[2] - row[1] + 1, 1), col)


func _px(px: Dictionary, p: Vector2i, c: Color) -> void:
	if not px.has(p):
		px[p] = c


func _draw_scarf() -> void:
	var o := global_position.round()
	var px := {}
	var pal: Array = Art.SCARF
	for i in SCARF_N - 1:
		var a := _scarf[i] - o
		var b := _scarf[i + 1] - o
		var n := maxi(1, ceili(a.distance_to(b) * 1.5))
		for s in n + 1:
			var q := Vector2i(a.lerp(b, float(s) / n).floor())
			var tone: int = 1 if i < 2 else (2 if i < 4 else 3)
			_px(px, q, pal[tone])
			if i < 2:
				_px(px, q + Vector2i(0, 1), pal[mini(tone + 1, 3)])
	var tail := Vector2i((_scarf[SCARF_N - 1] - o).floor())
	_px(px, tail + Vector2i(1, 1), pal[3])
	_px(px, tail + Vector2i(-1, 1), pal[3])
	var outline: Color = pal[3].lerp(Color("#0b0818"), 0.72)
	for p in px:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not px.has(p + d):
				draw_rect(Rect2(Vector2(p + d), Vector2.ONE), outline)
	for p in px:
		draw_rect(Rect2(Vector2(p), Vector2.ONE), px[p])


func _draw_lantern() -> void:
	var h: Vector2i = _frame.hand
	if h == Art.NONE:
		_glow.visible = false
		return
	var hp := ORIGIN + Vector2(h)
	var s := roundi(sin(_lantern_a) * 1.6)
	var gold := Color("#e8a848")
	var dark := Color("#8a5a2e")
	var lit := Color("#fff4b8")
	var core := Color("#ffd36a")
	var pts := [
		[Vector2(s, 1), dark],
		[Vector2(s - 1, 2), gold], [Vector2(s, 2), gold], [Vector2(s + 1, 2), dark],
		[Vector2(s - 1, 3), gold], [Vector2(s, 3), lit], [Vector2(s + 1, 3), core],
		[Vector2(s - 1, 4), gold], [Vector2(s, 4), core], [Vector2(s + 1, 4), dark],
		[Vector2(s, 5), dark],
	]
	var occ := {}
	for q in pts:
		occ[Vector2i(q[0])] = true
	var outline := Color("#1a1008")
	for k in occ:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not occ.has(k + d):
				draw_rect(Rect2(hp + Vector2(k + d), Vector2.ONE), outline)
	for q in pts:
		draw_rect(Rect2(hp + q[0], Vector2.ONE), q[1])
	_glow.visible = true
	_glow.position = hp + Vector2(s + 0.5, 3.5)
	_glow.strength = 1.0 + (1.8 if state == State.CAST else 0.0)
	_glow.queue_redraw()


# --- helper nodes ------------------------------------------------------------------

class Glow extends Node2D:
	var strength := 1.0

	func _ready() -> void:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = m

	func _draw() -> void:
		var f := strength * (0.9 + 0.1 * sin(Time.get_ticks_msec() * 0.013))
		draw_circle(Vector2.ZERO, 8.0, Color(1.0, 0.6, 0.25, 0.05 * f))
		draw_circle(Vector2.ZERO, 5.0, Color(1.0, 0.7, 0.3, 0.07 * f))
		draw_circle(Vector2.ZERO, 2.5, Color(1.0, 0.85, 0.5, 0.12 * f))


## World-space effects under the player (dust, ripples, splashes, rings, afterimages).
class Fx extends Node2D:
	var player: Node2D
	var parts: Array = []

	func _process(dt: float) -> void:
		for p in parts:
			p.life -= dt
			if p.has("v"):
				p.v += p.get("g", Vector2.ZERO) * dt
				p.pos += p.v * dt
		parts = parts.filter(func(p): return p.life > 0.0)
		queue_redraw()

	func _dot(pos: Vector2, v: Vector2, life: float, col: Color, g := Vector2.ZERO) -> void:
		parts.append({"k": "dot", "pos": pos, "v": v, "life": life, "max": life, "col": col, "g": g})

	func step(pos: Vector2, surface: String) -> void:
		match surface:
			"water":
				parts.append({"k": "ring", "pos": pos, "life": 0.6, "max": 0.6, "r0": 1.5, "r1": 6.0,
						"col": Color(0.75, 0.95, 1.0, 0.8)})
				for i in 2:
					_dot(pos, Vector2(randf_range(-10, 10), randf_range(-22, -14)), 0.3,
							Color(0.85, 0.97, 1.0), Vector2(0, 90))
			"snow":
				for i in 3:
					_dot(pos + Vector2(randf_range(-1, 1), 0), Vector2(randf_range(-9, 9), randf_range(-8, -3)),
							0.45, Color(0.95, 0.97, 1.0))
			_:
				for i in 2:
					_dot(pos + Vector2(randf_range(-1, 1), 0), Vector2(randf_range(-7, 7), randf_range(-6, -2)),
							0.35, Color(0.86, 0.8, 0.62, 0.85))

	func burst(pos: Vector2, surface: String, n: int) -> void:
		for i in n:
			step(pos + Vector2(randf_range(-3, 3), randf_range(-1, 1)), surface)

	func splash(pos: Vector2, big := true) -> void:
		parts.append({"k": "ring", "pos": pos, "life": 0.7, "max": 0.7, "r0": 2.0, "r1": 10.0 if big else 6.0,
				"col": Color(0.8, 0.97, 1.0, 0.9)})
		for i in (10 if big else 4):
			_dot(pos, Vector2(randf_range(-22, 22), randf_range(-45, -20)), 0.5,
					Color(0.9, 0.98, 1.0), Vector2(0, 140))

	func ring(pos: Vector2, col: Color) -> void:
		parts.append({"k": "ring", "pos": pos, "life": 0.8, "max": 0.8, "r0": 3.0, "r1": 34.0, "col": col})
		parts.append({"k": "ring", "pos": pos, "life": 0.6, "max": 0.6, "r0": 2.0, "r1": 20.0, "col": col})

	func ghost(top_left: Vector2, rect: Rect2) -> void:
		parts.append({"k": "ghost", "pos": top_left, "rect": rect, "life": 0.22, "max": 0.22})

	func _draw() -> void:
		for p in parts:
			var k: float = p.life / p.max
			match p.k:
				"dot":
					var c: Color = p.col
					c.a *= k
					draw_rect(Rect2(p.pos.floor(), Vector2.ONE), c)
				"ring":
					var r: float = lerpf(p.r0, p.r1, 1.0 - k * k)
					var c: Color = p.col
					c.a *= k
					var n := maxi(8, int(r * 5.0))
					var seen := {}
					for i in n:
						var a := TAU * i / n
						var q := Vector2i((p.pos + Vector2(cos(a) * r, sin(a) * r * 0.5)).floor())
						if not seen.has(q):
							seen[q] = true
							draw_rect(Rect2(Vector2(q), Vector2.ONE), c)
				"ghost":
					draw_texture_rect_region(Art.flash_atlas(), Rect2(p.pos, Vector2(Art.FW, Art.FH)), p.rect,
							Color(0.45, 0.9, 1.0, 0.55 * k))
