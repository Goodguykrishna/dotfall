extends Node
## Conversations (docs/town-quests.md). For each NPC the first entry whose "if" matches
## is played. The UI shows the lines, then the choices, then calls finish(choice).
## Conditions: {} always · {"stage": [quest, n]} · {"ready": quest} · {"new": quest}
##             {"active": quest} · {"done": quest} · {"flag": name}
## Actions:    ["start", q] ["advance", q] ["take", item, n] ["give", item, n]
##             ["flag", name, value] ["heal"]

const NAMES := {
	"elder_maren": "Elder Maren", "smith_brann": "Brann", "herbalist_ivy": "Ivy",
	"mapmaker_wren": "Wren", "fisher_otto": "Otto", "child_pip": "Pip", "player": "You",
}

const DIALOGUE := {
	"elder_maren": [
		{"if": {"stage": ["main", 0]}, "lines": [
			["elder_maren", "So the light still finds new Keepers. Welcome to Emberhold — the last village that glows."],
			["elder_maren", "Look at the Great Lantern. Every night it burns lower. The Fade is eating the edges of the world."],
			["elder_maren", "Light Shards are scattered across Willow Lake — splinters of the old light. Bring me three, and the Lantern will drink them."],
		], "do": [["advance", "main"]]},
		{"if": {"ready": "main"}, "when_stage": 1, "lines": [
			["elder_maren", "Three shards… I can feel them humming from here. Give them to the flame."],
			["elder_maren", "There. Hear it? The Lantern breathes again. But it needs a root, not just fuel."],
			["elder_maren", "Out on the lake lies Lantern Isle, where the first shrine sleeps. No boat crosses that deep water."],
			["elder_maren", "You carry the turning of seasons, Keeper. Bring winter, and the lake will become a road."],
		], "do": [["take", "light_shard", 3], ["flag", "lantern_level", 1], ["advance", "main"]]},
		{"if": {"ready": "main"}, "lines": [
			["elder_maren", "The isle shrine is awake — I saw its light from the plaza, like a star coming home."],
			["elder_maren", "Emberhold will not fall tonight. Take this; the light has made you stronger."],
			["elder_maren", "But the Fade is wider than one lake. When you are ready, there is more of Lumen to relight."],
		], "do": [["advance", "main"]]},
		{"if": {"stage": ["main", 1]}, "lines": [
			["elder_maren", "Shards hide where the light once pooled: beaches, stone circles, deep in the woods. Three is all I ask."],
		]},
		{"if": {"stage": ["main", 2]}, "lines": [
			["elder_maren", "Lantern Isle, in the middle of the lake. Turn the season to winter and walk across the ice."],
		]},
		{"if": {"done": "main"}, "lines": [
			["elder_maren", "The Lantern burns steady. Rest a while, Keeper. You have earned it."],
		]},
	],
	"herbalist_ivy": [
		{"if": {"new": "herb"}, "lines": [
			["herbalist_ivy", "Oh! A Keeper! Could you help? My stew needs Sunberries and the Fade has the bushes trembling."],
			["herbalist_ivy", "Four would do. Red bushes, near the orchard and the meadows. Pick them gently."],
		], "do": [["start", "herb"]]},
		{"if": {"ready": "herb"}, "lines": [
			["herbalist_ivy", "Four! And still warm from the sun. Here — Ember Seeds, and let me patch you up."],
		], "do": [["take", "sunberry", 4], ["advance", "herb"]]},
		{"if": {"active": "herb"}, "lines": [["herbalist_ivy", "Four Sunberries, please. The red bushes!"]]},
		{"if": {}, "lines": [["herbalist_ivy", "Eat a Sunberry when you're hurt. Healing is mostly patience and sugar."]]},
	],
	"mapmaker_wren": [
		{"if": {"new": "maps"}, "lines": [
			["mapmaker_wren", "My maps keep going blank at the edges. The Fade erases ink too, you know."],
			["mapmaker_wren", "The old shrines remember the land. Wake three of them and I can redraw the whole lake."],
		], "do": [["start", "maps"]]},
		{"if": {"ready": "maps"}, "lines": [
			["mapmaker_wren", "Three shrines! The lines are coming back… there. Your map is whole again."],
		], "do": [["advance", "maps"]]},
		{"if": {"active": "maps"}, "lines": [["mapmaker_wren", "Touch a shrine and it wakes. Three, then come back to me."]]},
		{"if": {}, "lines": [["mapmaker_wren", "Press M to look at your map. Mine is nicer, but yours walks with you."]]},
	],
	"fisher_otto": [
		{"if": {"new": "ford"}, "lines": [
			["fisher_otto", "Fish don't bite since the Fade came. Even the river forgets which way to run."],
			["fisher_otto", "My father nailed a sign at the Ford, north where the river meets the lake. Tell me it still stands?"],
		], "do": [["start", "ford"]]},
		{"if": {"ready": "ford"}, "lines": [
			["fisher_otto", "Still standing, eh? Then so are we. Here, berries from my boat. Don't ask how long they've been there."],
		], "do": [["advance", "ford"]]},
		{"if": {"active": "ford"}, "lines": [["fisher_otto", "Follow the shore path north. The Ford is the shallow crossing."]]},
		{"if": {}, "lines": [["fisher_otto", "Quiet water today. Quiet is better than gone."]]},
	],
	"smith_brann": [
		{"if": {"done": "main"}, "lines": [["smith_brann", "Lantern's bright again. My forge burns easier for it. Come back when you need steel."]]},
		{"if": {}, "lines": [
			["smith_brann", "Hm. Keeper. Your hands are empty."],
			["smith_brann", "The Fade's creatures are coming closer each night. Bring me ore and I'll make you something to answer them."],
		]},
	],
	"child_pip": [
		{"if": {"stage": ["main", 2]}, "lines": [["child_pip", "Lantern Isle! Grandpa says in winter you can walk on the lake! Can you make it winter? Can you??"]]},
		{"if": {"done": "main"}, "lines": [["child_pip", "You did it! The Lantern is SO bright. I'm going to be a Keeper too."]]},
		{"if": {}, "lines": [["child_pip", "Shards glow, you know. If you see something twinkling in the grass, that's one!"]]},
	],
}

var active := false
var _npc := ""
var _entry: Dictionary = {}


func npc_name(npc_id: String) -> String:
	return NAMES.get(npc_id, npc_id.capitalize())


func start(npc_id: String) -> bool:
	if active or not DIALOGUE.has(npc_id):
		return false
	for e in DIALOGUE[npc_id]:
		if _matches(e):
			_entry = e
			break
	if _entry.is_empty():
		return false
	active = true
	_npc = npc_id
	var lines: Array = []
	for l in _entry.lines:
		lines.append({"who": npc_name(l[0]), "text": l[1]})
	var choices: Array = []
	for c in _entry.get("choices", []):
		choices.append({"text": c.text})
	Events.dialogue_started.emit(npc_id, lines, choices)
	return true


func finish(choice := -1) -> void:
	if not active:
		return
	var actions: Array = _entry.get("do", []).duplicate()
	var cs: Array = _entry.get("choices", [])
	if choice >= 0 and choice < cs.size():
		actions.append_array(cs[choice].get("do", []))
	var npc := _npc
	active = false
	_entry = {}
	_npc = ""
	for a in actions:
		_apply(a)
	Events.dialogue_finished.emit(npc)


func _matches(e: Dictionary) -> bool:
	var c: Dictionary = e.get("if", {})
	if e.has("when_stage") and Quests.stage(e.if.get("ready", "")) != e.when_stage:
		return false
	if c.has("stage"):
		return Quests.is_active(c.stage[0]) and Quests.stage(c.stage[0]) == c.stage[1]
	if c.has("ready"):
		return Quests.goal_met(c.ready)
	if c.has("new"):
		return not GameState.quests.has(c.new)
	if c.has("active"):
		return Quests.is_active(c.active)
	if c.has("done"):
		return Quests.is_done(c.done)
	if c.has("flag"):
		return GameState.has_flag(c.flag)
	return true


func _apply(a: Array) -> void:
	match a[0]:
		"start":
			Quests.start(a[1])
		"advance":
			Quests.advance(a[1])
		"take":
			GameState.remove_item(a[1], a[2])
		"give":
			GameState.add_item(a[1], a[2])
		"flag":
			GameState.set_flag(a[1], a[2])
		"heal":
			GameState.heal(GameState.max_health)
