extends Node
## The 8 abilities, in unlock order.

const ORDER: Array[String] = ["dash", "season", "vine", "glide", "lantern", "burrow", "dive", "echo"]

const ABILITIES := {
	"dash": {"name": "Dash", "desc": "A quick burst of speed. Cross gaps, break dot-walls.",
		"color": Color(0.4, 0.95, 1.0), "glyph": "»"},
	"season": {"name": "Season Shift", "desc": "Turn the world to the next season. Winter freezes water.",
		"color": Color(0.7, 1.0, 0.5), "glyph": "❄"},
	"vine": {"name": "Vine Grapple", "desc": "Pull yourself to an anchor point.",
		"color": Color(0.4, 0.85, 0.35), "glyph": "⌇"},
	"glide": {"name": "Leaf Glide", "desc": "Float across long drops and ride the wind.",
		"color": Color(0.95, 0.85, 0.45), "glyph": "⌒"},
	"lantern": {"name": "Lantern", "desc": "Light dark places. Reveal hidden paths.",
		"color": Color(1.0, 0.8, 0.4), "glyph": "✦"},
	"burrow": {"name": "Burrow", "desc": "Dig under walls through soft ground.",
		"color": Color(0.75, 0.55, 0.35), "glyph": "▾"},
	"dive": {"name": "Dive", "desc": "Swim beneath the water.",
		"color": Color(0.3, 0.6, 1.0), "glyph": "≈"},
	"echo": {"name": "Echo", "desc": "Leave a ghost of yourself to hold switches.",
		"color": Color(0.85, 0.7, 1.0), "glyph": "◌"},
}


func get_ability(id: String) -> Dictionary:
	return ABILITIES.get(id, {"name": id, "desc": "", "color": Color.MAGENTA, "glyph": "?"})
