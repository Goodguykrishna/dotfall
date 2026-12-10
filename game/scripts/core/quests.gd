extends Node
## Quest definitions + progress (docs/town-quests.md). State lives in GameState.quests.
## Each stage has a goal; "talk" goals are advanced by Dialogue actions, all other goals
## are checked here whenever items / shrines / flags change.

const QUESTS := {
	"main": {
		"name": "The Last Lantern", "giver": "elder_maren", "main": true,
		"stages": [
			{"text": "Speak with Elder Maren at the Great Lantern.", "goal": {"type": "talk", "npc": "elder_maren"}},
			{"text": "Gather 3 Light Shards.", "goal": {"type": "collect", "item": "light_shard", "count": 3},
				"turn_in": "elder_maren"},
			{"text": "Wake the shrine on Lantern Isle. Winter turns the lake to ice.",
				"goal": {"type": "checkpoint", "id": "shrine_lantern_isle"}, "turn_in": "elder_maren"},
		],
		"rewards": {"max_health": 1, "flag": ["lantern_level", 2]},
	},
	"herb": {
		"name": "Berries for the Pot", "giver": "herbalist_ivy",
		"stages": [
			{"text": "Bring Ivy 4 Sunberries.", "goal": {"type": "collect", "item": "sunberry", "count": 4},
				"turn_in": "herbalist_ivy"},
		],
		"rewards": {"items": {"ember_seed": 3}, "heal": true},
	},
	"maps": {
		"name": "Ink and Stone", "giver": "mapmaker_wren",
		"stages": [
			{"text": "Awaken 3 shrines.", "goal": {"type": "checkpoints", "count": 3}, "turn_in": "mapmaker_wren"},
		],
		"rewards": {"items": {"willow_leaf": 5}, "reveal_map": true},
	},
	"ford": {
		"name": "Across the Ford", "giver": "fisher_otto",
		"stages": [
			{"text": "Find the old sign at the river Ford, north of the lake.",
				"goal": {"type": "flag", "flag": "read:sign_ford"}, "turn_in": "fisher_otto"},
		],
		"rewards": {"items": {"sunberry": 2}},
	},
}


func reset() -> void:
	_announced.clear()


func _ready() -> void:
	Events.item_added.connect(func(_id, _n): _recheck())
	Events.checkpoint_activated.connect(func(_id): _recheck())
	Events.flag_set.connect(func(_f): _recheck())


# --- queries -------------------------------------------------------------------

func stage(id: String) -> int:
	return GameState.quests.get(id, {}).get("stage", -1)


func is_active(id: String) -> bool:
	return GameState.quests.has(id) and not GameState.quests[id].done


func is_done(id: String) -> bool:
	return GameState.quests.get(id, {}).get("done", false)


func active_ids() -> Array[String]:
	var out: Array[String] = []
	for id in QUESTS:  # definition order: main first
		if is_active(id):
			out.append(id)
	return out


func _stage_def(id: String) -> Dictionary:
	var s := stage(id)
	var st: Array = QUESTS[id].stages
	return st[s] if s >= 0 and s < st.size() else {}


func goal_met(id: String) -> bool:
	if not is_active(id):
		return false
	var g: Dictionary = _stage_def(id).get("goal", {})
	match g.get("type", ""):
		"collect":
			return GameState.item_count(g.item) >= g.count
		"checkpoint":
			return g.id in GameState.activated_checkpoints
		"checkpoints":
			return GameState.activated_checkpoints.size() >= g.count
		"flag":
			return GameState.has_flag(g.flag)
	return false  # "talk": advanced by Dialogue


func objective_text(id: String) -> String:
	if not is_active(id):
		return ""
	var sd := _stage_def(id)
	var t: String = sd.get("text", "")
	var g: Dictionary = sd.get("goal", {})
	if g.get("type", "") == "collect":
		t += "  (%d/%d)" % [mini(GameState.item_count(g.item), g.count), g.count]
	elif g.get("type", "") == "checkpoints":
		t += "  (%d/%d)" % [mini(GameState.activated_checkpoints.size(), g.count), g.count]
	if goal_met(id) and sd.has("turn_in"):
		t = "Return to %s." % Dialogue.npc_name(sd.turn_in)
	return t


## "" nothing · "!" has a quest to give · "?" quest ready to hand in · "…" quest in progress
func npc_marker(npc_id: String) -> String:
	for id in QUESTS:
		var q: Dictionary = QUESTS[id]
		if not GameState.quests.has(id) and q.giver == npc_id:
			return "!"
		if is_active(id):
			var sd := _stage_def(id)
			if sd.get("turn_in", "") == npc_id and goal_met(id):
				return "?"
			if sd.get("goal", {}).get("type", "") == "talk" and sd.goal.npc == npc_id:
				return "?"
	for id in QUESTS:
		if is_active(id) and _stage_def(id).get("turn_in", "") == npc_id:
			return "…"
	return ""


# --- changes -------------------------------------------------------------------

func start(id: String) -> void:
	if GameState.quests.has(id) or not QUESTS.has(id):
		return
	GameState.quests[id] = {"stage": 0, "done": false}
	if GameState.quest_tracked == "" or QUESTS[id].get("main", false):
		GameState.quest_tracked = id
	Events.quest_started.emit(id)
	Events.toast.emit("New quest: " + QUESTS[id].name)
	_recheck()


func advance(id: String) -> void:
	if not is_active(id):
		return
	var q: Dictionary = GameState.quests[id]
	q.stage += 1
	if q.stage >= QUESTS[id].stages.size():
		complete(id)
		return
	Events.quest_updated.emit(id)


func complete(id: String) -> void:
	if not GameState.quests.has(id) or is_done(id):
		return
	GameState.quests[id].done = true
	var r: Dictionary = QUESTS[id].get("rewards", {})
	for item in r.get("items", {}):
		GameState.add_item(item, r.items[item])
	if r.has("max_health"):
		GameState.max_health += r.max_health
		GameState.heal(GameState.max_health)
	if r.get("heal", false):
		GameState.heal(GameState.max_health)
	if r.has("flag"):
		GameState.set_flag(r.flag[0], r.flag[1])
	if r.get("reveal_map", false):
		GameState.discovered.fill(Color.WHITE)
	if GameState.quest_tracked == id:
		var rest := active_ids()
		GameState.quest_tracked = rest[0] if not rest.is_empty() else ""
	Events.quest_completed.emit(id)
	Events.toast.emit("Quest complete: " + QUESTS[id].name)


var _announced: Dictionary = {}

func _recheck() -> void:
	for id in active_ids():
		var met := goal_met(id)
		var key := "%s:%d" % [id, stage(id)]
		if met and not _announced.has(key):
			_announced[key] = true
			Events.quest_updated.emit(id)
			var sd := _stage_def(id)
			if sd.has("turn_in"):
				Events.toast.emit("%s — return to %s" % [QUESTS[id].name, Dialogue.npc_name(sd.turn_in)])
