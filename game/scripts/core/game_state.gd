extends Node
## Global game state: inventory, abilities, health, season, checkpoints, discovery,
## save/load, input map and shader globals. See docs/architecture.md §4.

const SAVE_DIR := "user://saves"
const START_HEALTH := 5
const DISCOVERY_CELL_M := 4.0
const DOTS_PER_M := 8.0
const WORLD_M := 500
const SEASON_SECONDS := 2.0

var inventory: Dictionary = {}
var abilities_unlocked: Array[String] = []
var ability_selected: String = ""
var health := START_HEALTH
var max_health := START_HEALTH
var season := 0.0
var season_target := 0
var world_id := "w1"
var checkpoint: Dictionary = {}
var activated_checkpoints: Array[String] = []
var discovered: Image
var playtime := 0.0
var flags: Dictionary = {}
var quests: Dictionary = {}        # id -> {"stage": int, "done": bool}
var quest_tracked := ""
var _wind_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	new_game()


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	playtime += delta
	season = move_toward(season, season_target, delta / SEASON_SECONDS)
	_wind_t += delta
	var wind := 0.6 + 0.35 * sin(_wind_t * 0.3) + 0.2 * sin(_wind_t * 1.1) + 0.1 * sin(_wind_t * 2.7)
	RenderingServer.global_shader_parameter_set("season", season)
	RenderingServer.global_shader_parameter_set("wind", wind)


func new_game() -> void:
	inventory = {}
	abilities_unlocked = ["dash", "season"]  # week 1: both available from the start
	ability_selected = "dash"
	health = START_HEALTH
	max_health = START_HEALTH
	season = 0.0
	season_target = 0
	world_id = "lumen"
	checkpoint = {}
	activated_checkpoints = []
	var cells := int(WORLD_M / DISCOVERY_CELL_M)
	discovered = Image.create(cells, cells, false, Image.FORMAT_L8)
	playtime = 0.0
	flags = {}
	quests = {}
	if has_node("/root/Quests"):
		get_node("/root/Quests").reset()
	quest_tracked = ""


# --- inventory ---------------------------------------------------------------

func add_item(id: String, n: int = 1) -> void:
	var max_n: int = ItemDB.get_item(id).stack_max
	inventory[id] = mini(item_count(id) + n, max_n)
	Events.item_added.emit(id, n)


func remove_item(id: String, n: int = 1) -> bool:
	if item_count(id) < n:
		return false
	inventory[id] = item_count(id) - n
	if inventory[id] == 0:
		inventory.erase(id)
	Events.item_removed.emit(id, n)
	return true


func item_count(id: String) -> int:
	return inventory.get(id, 0)


# --- abilities ---------------------------------------------------------------

func unlock_ability(id: String) -> void:
	if id in abilities_unlocked:
		return
	abilities_unlocked.append(id)
	abilities_unlocked.sort_custom(func(a, b): return AbilityDB.ORDER.find(a) < AbilityDB.ORDER.find(b))
	Events.ability_unlocked.emit(id)
	if ability_selected == "":
		select_ability(id)


func select_ability(id: String) -> void:
	if id not in abilities_unlocked or id == ability_selected:
		return
	ability_selected = id
	Events.ability_selected.emit(id)


func cycle_ability(step: int) -> void:
	if abilities_unlocked.is_empty():
		return
	var i := abilities_unlocked.find(ability_selected)
	select_ability(abilities_unlocked[posmod(i + step, abilities_unlocked.size())])


# --- health ------------------------------------------------------------------

func damage(n: int) -> void:
	if health <= 0:
		return
	health = maxi(0, health - n)
	Events.player_hurt.emit(n)
	Events.health_changed.emit(health, max_health)
	if health == 0:
		Events.player_died.emit()


func heal(n: int) -> void:
	health = mini(max_health, health + n)
	Events.health_changed.emit(health, max_health)


# --- season ------------------------------------------------------------------

func shift_season() -> void:
	season_target += 1
	Events.season_changed.emit(season_target % 4)


func is_frozen() -> bool:
	var s := fposmod(season, 4.0)
	return s > 1.6 and s < 2.4


## Size the fog-of-war image for the loaded world (keeps what was already seen).
func init_discovery(size_m: Vector2) -> void:
	var w := int(ceil(size_m.x / DISCOVERY_CELL_M))
	var h := int(ceil(size_m.y / DISCOVERY_CELL_M))
	if discovered and discovered.get_width() == w and discovered.get_height() == h:
		return
	# a different size means a different world (e.g. a save from the 500 m W1): start unexplored
	discovered = Image.create(w, h, false, Image.FORMAT_L8)


# --- flags (world persistence, story state) -----------------------------------

func set_flag(flag: String, value: Variant = true) -> void:
	flags[flag] = value
	Events.flag_set.emit(flag)


func get_flag(flag: String, default: Variant = null) -> Variant:
	return flags.get(flag, default)


func has_flag(flag: String) -> bool:
	return flags.has(flag)


# --- checkpoints & discovery -------------------------------------------------

func set_checkpoint(id: String, pos: Vector2) -> void:
	checkpoint = {"id": id, "pos": pos}
	if id not in activated_checkpoints:
		activated_checkpoints.append(id)
		Events.checkpoint_activated.emit(id)


func reveal(pos_dots: Vector2, radius_m: float) -> void:
	var c := pos_dots / DOTS_PER_M / DISCOVERY_CELL_M
	var r := radius_m / DISCOVERY_CELL_M
	var size := discovered.get_width()
	for y in range(maxi(0, int(c.y - r)), mini(size, int(c.y + r) + 1)):
		for x in range(maxi(0, int(c.x - r)), mini(size, int(c.x + r) + 1)):
			if Vector2(x + 0.5, y + 0.5).distance_to(c) <= r:
				discovered.set_pixel(x, y, Color.WHITE)


func is_discovered(pos_dots: Vector2) -> bool:
	var c := Vector2i(pos_dots / DOTS_PER_M / DISCOVERY_CELL_M)
	var size := discovered.get_width()
	if c.x < 0 or c.y < 0 or c.x >= size or c.y >= size:
		return false
	return discovered.get_pixel(c.x, c.y).r > 0.5


# --- save / load -------------------------------------------------------------

func _save_path(slot: int) -> String:
	return "%s/slot_%d.json" % [SAVE_DIR, slot]


func has_save(slot: int = 0) -> bool:
	return FileAccess.file_exists(_save_path(slot))


func save_game(slot: int = 0) -> bool:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var cp := {}
	if not checkpoint.is_empty():
		cp = {"id": checkpoint.id, "pos": [checkpoint.pos.x, checkpoint.pos.y]}
	var data := {
		"version": 1, "inventory": inventory, "abilities_unlocked": abilities_unlocked,
		"ability_selected": ability_selected, "health": health, "max_health": max_health,
		"season_target": season_target, "world_id": world_id, "checkpoint": cp,
		"activated_checkpoints": activated_checkpoints, "playtime": playtime,
		"discovered": Marshalls.raw_to_base64(discovered.save_png_to_buffer()),
		"flags": flags, "quests": quests, "quest_tracked": quest_tracked,
	}
	var f := FileAccess.open(_save_path(slot), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	Events.game_saved.emit()
	return true


func load_game(slot: int = 0) -> bool:
	if not has_save(slot):
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(_save_path(slot)))
	if typeof(data) != TYPE_DICTIONARY:
		return false
	new_game()
	for k in data.get("inventory", {}):
		inventory[k] = int(data.inventory[k])
	abilities_unlocked.assign(data.get("abilities_unlocked", abilities_unlocked))
	ability_selected = data.get("ability_selected", ability_selected)
	max_health = int(data.get("max_health", START_HEALTH))
	health = clampi(int(data.get("health", max_health)), 1, max_health)
	season_target = int(data.get("season_target", 0))
	season = season_target
	world_id = data.get("world_id", "lumen")
	if world_id == "w1" and FileAccess.file_exists("res://data/worlds/lumen/world.json"):
		world_id = "lumen"  # W1's sites live on in the Lantern Vale under the same ids
	var cp: Dictionary = data.get("checkpoint", {})
	if not cp.is_empty():
		checkpoint = {"id": cp.id, "pos": Vector2(cp.pos[0], cp.pos[1])}
	activated_checkpoints.assign(data.get("activated_checkpoints", []))
	playtime = float(data.get("playtime", 0.0))
	flags = data.get("flags", {})
	for q in data.get("quests", {}):
		var qd: Dictionary = data.quests[q]
		quests[q] = {"stage": int(qd.get("stage", 0)), "done": bool(qd.get("done", false))}
	quest_tracked = data.get("quest_tracked", "")
	var img := Image.new()
	if img.load_png_from_buffer(Marshalls.base64_to_raw(data.get("discovered", ""))) == OK:
		img.convert(Image.FORMAT_L8)
		discovered = img
	return true


# --- input -------------------------------------------------------------------

func _setup_input() -> void:
	var keys := {
		"move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"use_ability": [KEY_SPACE, KEY_J], "interact": [KEY_E, KEY_K], "dodge": [KEY_SHIFT],
		"ability_next": [KEY_R], "ability_prev": [KEY_Q], "ability_wheel": [KEY_TAB],
		"inventory": [KEY_I], "map": [KEY_M], "pause": [KEY_ESCAPE],
	}
	for i in 8:
		keys["ability_%d" % (i + 1)] = [KEY_1 + i]
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.25)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	var pad_buttons := {
		"use_ability": JOY_BUTTON_A, "interact": JOY_BUTTON_X, "dodge": JOY_BUTTON_B,
		"ability_next": JOY_BUTTON_RIGHT_SHOULDER, "ability_prev": JOY_BUTTON_LEFT_SHOULDER,
		"ability_wheel": JOY_BUTTON_Y, "inventory": JOY_BUTTON_BACK, "pause": JOY_BUTTON_START,
		"move_up": JOY_BUTTON_DPAD_UP, "move_down": JOY_BUTTON_DPAD_DOWN,
		"move_left": JOY_BUTTON_DPAD_LEFT, "move_right": JOY_BUTTON_DPAD_RIGHT,
	}
	for action in pad_buttons:
		var jb := InputEventJoypadButton.new()
		jb.button_index = pad_buttons[action]
		InputMap.action_add_event(action, jb)
	for pair in [["move_left", JOY_AXIS_LEFT_X, -1.0], ["move_right", JOY_AXIS_LEFT_X, 1.0],
			["move_up", JOY_AXIS_LEFT_Y, -1.0], ["move_down", JOY_AXIS_LEFT_Y, 1.0]]:
		var jm := InputEventJoypadMotion.new()
		jm.axis = pair[1]
		jm.axis_value = pair[2]
		InputMap.action_add_event(pair[0], jm)
	for pair in [["ability_next", MOUSE_BUTTON_WHEEL_DOWN], ["ability_prev", MOUSE_BUTTON_WHEEL_UP]]:
		var mb := InputEventMouseButton.new()
		mb.button_index = pair[1]
		InputMap.action_add_event(pair[0], mb)
