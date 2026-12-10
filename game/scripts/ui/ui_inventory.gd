extends Control
## Inventory: tabs Items / Abilities / Map / Journal. LB/RB (Q/R) or click switches tabs.

const UITheme := preload("res://scripts/ui/ui_theme.gd")
const UIIcons := preload("res://scripts/ui/ui_icons.gd")
const MapView := preload("res://scripts/ui/ui_map_view.gd")

const TABS := ["Items", "Abilities", "Map", "Journal"]
const COLS := 6
const SLOTS := 24
const SLOT := 100.0

var ui: Node
var first_focus: Control
var tab := 0
var slots: Array[Button] = []  # item slots; slot.get_meta("id") = item id or ""
var ability_cards: Array[Button] = []
var selected_item := ""
var selected_ability := ""

var _tab_buttons: Array[Button] = []
var _pages: Array[Control] = []
var _item_icon: Control
var _item_name: Label
var _item_kind: Label
var _item_desc: Label
var _item_use: Button
var _ab_icon: Control
var _ab_name: Label
var _ab_desc: Label
var _ab_state: Label
var _quest_list: VBoxContainer
var quest_buttons: Array[Button] = []
var selected_quest := ""
var _q_name: Label
var _q_meta: Label
var _q_obj: Label
var _q_track: Button
var _stats: HBoxContainer
var _map: Control


class Glyph extends Control:
	var text := ""
	var root: Node

	func _draw() -> void:
		var pad: bool = root != null and root.ui != null and root.ui.using_pad
		UIIcons.draw_key(self, size * 0.5, (("LB" if text == "Q" else "RB") if pad else text), false, 30.0)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(UITheme.backdrop(0.65))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var vp := get_viewport_rect().size
	var panel := UITheme.panel(Vector2(minf(1400, vp.x - 120), minf(820, vp.y - 120)))
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)

	# tab row with discreet bumper glyphs
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	head.add_child(_glyph("Q"))
	for i in TABS.size():
		var b := Button.new()
		b.text = TABS[i].to_upper()
		b.custom_minimum_size = Vector2(190, 50)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", UITheme.font(5, 0.3))
		b.add_theme_font_size_override("font_size", 21)
		b.pressed.connect(set_tab.bind(i))
		head.add_child(b)
		_tab_buttons.append(b)
	head.add_child(_glyph("R"))
	v.add_child(HSeparator.new())

	var body := Control.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	for p in [_build_items(), _build_abilities(), _build_map(), _build_journal()]:
		p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		body.add_child(p)
		_pages.append(p)

	Events.item_added.connect(func(_a, _b): refresh_items())
	Events.item_removed.connect(func(_a, _b): refresh_items())
	Events.health_changed.connect(func(_a, _b): _show_item(selected_item))
	refresh_items()
	refresh_abilities()
	set_tab(0)


func _glyph(t: String) -> Control:
	var g := Glyph.new()
	g.text = t
	g.root = self
	g.custom_minimum_size = Vector2(56, 50)
	return g


func set_tab(i: int) -> void:
	tab = posmod(i, TABS.size())
	for k in _pages.size():
		_pages[k].visible = k == tab
		var on := k == tab
		_tab_buttons[k].add_theme_stylebox_override("normal", UITheme.box(Color(UITheme.TEAL, 0.12) if on else Color(0, 0, 0, 0),
			Color(UITheme.TEAL, 0.7) if on else Color(0, 0, 0, 0), 1, 12, Color(UITheme.TEAL, 0.15) if on else Color(0, 0, 0, 0), 8 if on else 0, 10.0))
		_tab_buttons[k].add_theme_color_override("font_color", UITheme.TEXT if on else UITheme.DIM)
	_map.interactive = tab == 2
	if tab == 3:
		_refresh_journal()
	match tab:
		0: first_focus = _first_enabled(slots)
		1: first_focus = ability_cards[0]
		2: first_focus = null
		3: first_focus = quest_buttons[0] if not quest_buttons.is_empty() else null
	if is_inside_tree():
		if first_focus:
			first_focus.grab_focus.call_deferred()
		else:
			get_viewport().gui_release_focus()
		if _pages[tab].is_inside_tree():
			_pages[tab].modulate.a = 0.0
			_pages[tab].create_tween().set_ignore_time_scale(true).tween_property(_pages[tab], "modulate:a", 1.0, 0.15)


func _first_enabled(list: Array) -> Control:
	for b in list:
		if not b.disabled:
			return b
	return null


## UIRoot forwards unhandled input here first. Returns true if consumed.
func handle_input(e: InputEvent) -> bool:
	if e is InputEventMouseButton:
		return false
	if e.is_action_pressed("ability_prev"):
		set_tab(tab - 1)
		return true
	if e.is_action_pressed("ability_next"):
		set_tab(tab + 1)
		return true
	if e.is_action_pressed("inventory"):
		ui.close_screen()
		return true
	return false


# --- items -------------------------------------------------------------------

func _build_items() -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 28)
	var grid := GridContainer.new()
	grid.columns = COLS
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	hb.add_child(grid)
	for i in SLOTS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(SLOT, SLOT)
		b.set_meta("id", "")
		b.mouse_entered.connect(func(): if not b.disabled: b.grab_focus())
		b.focus_entered.connect(func(): _show_item(b.get_meta("id")))
		b.pressed.connect(func(): use_item(b.get_meta("id")))
		b.draw.connect(_draw_slot.bind(b))
		grid.add_child(b)
		slots.append(b)

	var d := _detail_panel()
	hb.add_child(d[0])
	var dv: VBoxContainer = d[1]
	_item_icon = Control.new()
	_item_icon.custom_minimum_size = Vector2(0, 130)
	_item_icon.draw.connect(func():
		if selected_item != "":
			UIIcons.draw_item(_item_icon, selected_item, _item_icon.size * 0.5, 120))
	dv.add_child(_item_icon)
	_item_name = UITheme.label("", 30, UITheme.GOLD, 3, 0.3)
	_item_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(_item_name)
	_item_kind = UITheme.label("", 17, UITheme.DIM, 6)
	_item_kind.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(_item_kind)
	dv.add_child(HSeparator.new())
	_item_desc = UITheme.label("", 22, Color(UITheme.TEXT, 0.85), 1)
	_item_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_item_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dv.add_child(_item_desc)
	_item_use = UITheme.button("Use", 240)
	_item_use.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_item_use.pressed.connect(func(): use_item(selected_item))
	dv.add_child(_item_use)
	return hb


func _detail_panel() -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color(1, 1, 1, 0.025), Color(UITheme.TEAL, 0.14), 1, 16,
		Color(0, 0, 0, 0), 0, 24.0))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 10)
	p.add_child(dv)
	return [p, dv]


func _draw_slot(b: Button) -> void:
	var id: String = b.get_meta("id")
	var c := b.size * 0.5
	if id == "":
		b.draw_circle(c, 2.5, Color(UITheme.TEAL, 0.18), true, -1.0, true)
		return
	UIIcons.draw_item(b, id, c + Vector2(0, -4), SLOT * 0.62)
	var n := GameState.item_count(id)
	if n > 1:
		var f := UITheme.font(0, 0.6)
		var t := str(n)
		var ts := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
		var p := b.size - Vector2(ts.x + 10, 9)
		b.draw_string_outline(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 5, Color(0, 0, 0, 0.85))
		b.draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UITheme.TEXT)


func _sorted_items() -> Array:
	var order := ItemDB.ITEMS.keys()
	var ids := GameState.inventory.keys()
	ids.sort_custom(func(a, b):
		var ia := order.find(a)
		var ib := order.find(b)
		return (ia if ia >= 0 else 999) < (ib if ib >= 0 else 999))
	return ids


func refresh_items() -> void:
	var ids := _sorted_items()
	for i in slots.size():
		var id: String = ids[i] if i < ids.size() else ""
		slots[i].set_meta("id", id)
		slots[i].disabled = id == ""
		slots[i].focus_mode = Control.FOCUS_NONE if id == "" else Control.FOCUS_ALL
		slots[i].queue_redraw()
	if selected_item != "" and GameState.item_count(selected_item) == 0:
		var f := _first_enabled(slots)
		if f and is_inside_tree() and tab == 0:
			f.grab_focus()
		_show_item(f.get_meta("id") if f else "")
	else:
		_show_item(selected_item if selected_item != "" else (ids[0] if not ids.is_empty() else ""))
	if tab == 0:
		first_focus = _first_enabled(slots)


func slot_count(id: String) -> int:
	## Count shown in the slot holding id (-1 if no slot shows it).
	for b in slots:
		if b.get_meta("id") == id:
			return GameState.item_count(id)
	return -1


func _show_item(id: String) -> void:
	selected_item = id
	if _item_name == null:
		return
	var it: Dictionary = ItemDB.get_item(id) if id != "" else {}
	_item_name.text = it.get("name", "Empty")
	_item_kind.text = (String(it.kind).to_upper() + "   ·   ×%d" % GameState.item_count(id)) if id != "" else ""
	_item_desc.text = it.get("desc", "Nothing here yet. Explore to find things.")
	var consumable: bool = it.get("kind", "") == "consumable"
	_item_use.visible = consumable
	_item_use.disabled = consumable and GameState.health >= GameState.max_health
	_item_use.text = "Use" if not _item_use.disabled else "Hearts full"
	_item_icon.queue_redraw()


## Consumables: heal one heart and spend one. Returns true if used.
func use_item(id: String) -> bool:
	if id == "" or ItemDB.get_item(id).kind != "consumable" or GameState.health >= GameState.max_health:
		return false
	if not GameState.remove_item(id, 1):
		return false
	GameState.heal(1)
	return true


# --- abilities ---------------------------------------------------------------

func _build_abilities() -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 28)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	hb.add_child(grid)
	for id in AbilityDB.ORDER:
		var b := Button.new()
		b.custom_minimum_size = Vector2(160, 176)
		b.set_meta("id", id)
		b.mouse_entered.connect(b.grab_focus)
		b.focus_entered.connect(func(): _show_ability(id))
		b.pressed.connect(func(): select_ability(id))
		b.draw.connect(_draw_card.bind(b))
		grid.add_child(b)
		ability_cards.append(b)
	var d := _detail_panel()
	hb.add_child(d[0])
	var dv: VBoxContainer = d[1]
	_ab_icon = Control.new()
	_ab_icon.custom_minimum_size = Vector2(0, 130)
	_ab_icon.draw.connect(func():
		if selected_ability != "":
			UIIcons.draw_ability(_ab_icon, selected_ability, _ab_icon.size * 0.5, 112, not _unlocked(selected_ability)))
	dv.add_child(_ab_icon)
	_ab_name = UITheme.label("", 30, UITheme.GOLD, 3, 0.3)
	_ab_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(_ab_name)
	_ab_state = UITheme.label("", 17, UITheme.DIM, 6)
	_ab_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(_ab_state)
	dv.add_child(HSeparator.new())
	_ab_desc = UITheme.label("", 22, Color(UITheme.TEXT, 0.85), 1)
	_ab_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(_ab_desc)
	return hb


func _unlocked(id: String) -> bool:
	return id in GameState.abilities_unlocked


func _draw_card(b: Button) -> void:
	var id: String = b.get_meta("id")
	var on := _unlocked(id)
	var c := Vector2(b.size.x * 0.5, 72)
	UIIcons.draw_ability(b, id, c, 84, not on, id == GameState.ability_selected)
	var f := UITheme.font(3, 0.3)
	var t: String = AbilityDB.get_ability(id).name.to_upper() if on else "???"
	var fs := 16
	var ts := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	b.draw_string(f, Vector2((b.size.x - ts.x) * 0.5, 146), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
		UITheme.TEXT if on else Color(UITheme.DIM, 0.6))
	if id == GameState.ability_selected:
		b.draw_circle(Vector2(b.size.x * 0.5, 162), 3.5, UITheme.GOLD, true, -1.0, true)


func refresh_abilities() -> void:
	for b in ability_cards:
		b.queue_redraw()
	_show_ability(selected_ability if selected_ability != "" else GameState.ability_selected)


func _show_ability(id: String) -> void:
	selected_ability = id
	if _ab_name == null or id == "":
		return
	var on := _unlocked(id)
	var ab: Dictionary = AbilityDB.get_ability(id)
	_ab_name.text = ab.name if on else "???"
	_ab_desc.text = ab.desc if on else "Not yet awakened. Somewhere in the world, this power waits."
	_ab_state.text = ("EQUIPPED" if id == GameState.ability_selected else "SELECT TO EQUIP") if on else "LOCKED"
	_ab_state.add_theme_color_override("font_color", UITheme.GOLD if on and id == GameState.ability_selected else UITheme.DIM)
	_ab_icon.queue_redraw()


func select_ability(id: String) -> void:
	if not _unlocked(id):
		return
	GameState.select_ability(id)
	refresh_abilities()


# --- map & journal -----------------------------------------------------------

func _build_map() -> Control:
	_map = MapView.new()
	_map.interactive = false
	return _map


## Journal: quest log (active, main first; then completed) + detail, stats as a footer.
func _build_journal() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 28)
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(hb)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(500, 0)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	hb.add_child(sc)
	_quest_list = VBoxContainer.new()
	_quest_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_list.add_theme_constant_override("separation", 8)
	sc.add_child(_quest_list)

	var d := _detail_panel()
	hb.add_child(d[0])
	var dv: VBoxContainer = d[1]
	_q_name = UITheme.label("", 30, UITheme.GOLD, 3, 0.3)
	_q_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(_q_name)
	_q_meta = UITheme.label("", 17, UITheme.DIM, 6)
	dv.add_child(_q_meta)
	dv.add_child(HSeparator.new())
	var oh := UITheme.label("CURRENT OBJECTIVE", 15, Color(UITheme.TEAL, 0.8), 6, 0.3)
	oh.name = "ObjHead"
	dv.add_child(oh)
	_q_obj = UITheme.label("", 25, Color(UITheme.TEXT, 0.92), 1)
	_q_obj.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_q_obj.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dv.add_child(_q_obj)
	_q_track = UITheme.button("Track quest", 280)
	_q_track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_q_track.pressed.connect(func(): track_quest(selected_quest))
	dv.add_child(_q_track)

	v.add_child(HSeparator.new())
	_stats = HBoxContainer.new()
	_stats.alignment = BoxContainer.ALIGNMENT_CENTER
	_stats.add_theme_constant_override("separation", 56)
	v.add_child(_stats)
	return v


func _journal_ids() -> Array:
	var active: Array = Quests.active_ids()  # definition order: main first
	var done: Array = []
	for id in Quests.QUESTS:
		if Quests.is_done(id):
			done.append(id)
	return [active, done]


func _refresh_journal() -> void:
	for ch in _quest_list.get_children():
		ch.free()
	quest_buttons.clear()
	var groups := _journal_ids()
	for g in 2:
		if groups[g].is_empty():
			continue
		var h := UITheme.label("ACTIVE" if g == 0 else "COMPLETED", 15, Color(UITheme.TEAL, 0.8), 6, 0.3)
		if g == 1:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(0, 8)
			_quest_list.add_child(gap)
		_quest_list.add_child(h)
		for id in groups[g]:
			var b := Button.new()
			b.custom_minimum_size = Vector2(0, 62)
			b.set_meta("id", id)
			b.mouse_entered.connect(b.grab_focus)
			b.focus_entered.connect(func(): _show_quest(id))
			b.pressed.connect(func(): track_quest(id))
			b.draw.connect(_draw_quest_row.bind(b))
			_quest_list.add_child(b)
			quest_buttons.append(b)
	if quest_buttons.is_empty():
		var l := UITheme.label("No quests yet. Talk to the people of Emberhold.", 22, UITheme.DIM, 1)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_quest_list.add_child(l)
	var keep := selected_quest if GameState.quests.has(selected_quest) else GameState.quest_tracked
	if keep == "" and not quest_buttons.is_empty():
		keep = quest_buttons[0].get_meta("id")
	_show_quest(keep)
	_refresh_stats()


func _draw_quest_row(b: Button) -> void:
	var id: String = b.get_meta("id")
	var done := Quests.is_done(id)
	var main: bool = Quests.QUESTS[id].get("main", false)
	var cy := b.size.y * 0.5
	var c := Vector2(30, cy)
	if done:
		b.draw_polyline(PackedVector2Array([c + Vector2(-7, 0), c + Vector2(-2, 6), c + Vector2(8, -6)]), Color(UITheme.TEAL, 0.55), 3.0, true)
	elif main:
		UIIcons.glow(b, c, 8, UITheme.GOLD, 0.35)
		b.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -9), c + Vector2(7, 0), c + Vector2(0, 9), c + Vector2(-7, 0)]), UITheme.GOLD)
	else:
		b.draw_circle(c, 5, UITheme.TEAL, true, -1.0, true)
	var f := UITheme.font(2, 0.15)
	var fs := 23
	var t: String = Quests.QUESTS[id].name
	var ts := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var p := Vector2(58, cy + f.get_ascent(fs) * 0.5 - f.get_descent(fs) * 0.5)
	var col := Color(UITheme.DIM, 0.75) if done else (UITheme.GOLD if main else UITheme.TEXT)
	b.draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	if done:
		b.draw_line(Vector2(56, cy), Vector2(60 + ts.x, cy), Color(UITheme.DIM, 0.6), 1.5, true)
	var tag := "TRACKED" if id == GameState.quest_tracked and not done else ("MAIN" if main and not done else "")
	if tag != "":
		var tf := UITheme.font(4, 0.3)
		var tw := tf.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		b.draw_string(tf, Vector2(b.size.x - 22 - tw, cy + 5), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			UITheme.GOLD if tag == "TRACKED" else Color(UITheme.GOLD, 0.6))


func _show_quest(id: String) -> void:
	selected_quest = id
	if _q_name == null:
		return
	var has := Quests.QUESTS.has(id) and GameState.quests.has(id)
	_q_name.get_parent().get_parent().visible = has
	if not has:
		return
	var q: Dictionary = Quests.QUESTS[id]
	var done := Quests.is_done(id)
	_q_name.text = q.name
	var meta := "FROM " + Dialogue.npc_name(q.giver).to_upper()
	if q.get("main", false):
		meta += "   ·   MAIN QUEST"
	if q.stages.size() > 1 and not done:
		meta += "   ·   STEP %d OF %d" % [Quests.stage(id) + 1, q.stages.size()]
	_q_meta.text = meta
	_q_obj.get_parent().get_node("ObjHead").visible = not done
	_q_obj.text = "Completed. The people of Emberhold remember it." if done else Quests.objective_text(id)
	_q_obj.add_theme_color_override("font_color", Color(UITheme.DIM, 0.9) if done else Color(UITheme.TEXT, 0.92))
	_q_track.visible = not done
	_q_track.disabled = id == GameState.quest_tracked
	_q_track.text = "Tracking" if _q_track.disabled else "Track quest"


## Track an active quest on the HUD.
func track_quest(id: String) -> void:
	if not Quests.is_active(id):
		return
	GameState.quest_tracked = id
	for b in quest_buttons:
		b.queue_redraw()
	_show_quest(id)


func _refresh_stats() -> void:
	for ch in _stats.get_children():
		ch.free()
	var seen := 0
	var n := 0
	var img: Image = GameState.discovered
	var step := maxi(1, img.get_width() / 250)  # sampled: big worlds have a 1000x1000 fog image
	for y in range(0, img.get_height(), step):
		for x in range(0, img.get_width(), step):
			n += 1
			if img.get_pixel(x, y).r > 0.5:
				seen += 1
	var t := int(GameState.playtime)
	var rows := [
		["light_shard", "Shards", str(GameState.item_count("light_shard"))],
		["shrine", "Shrines", str(GameState.activated_checkpoints.size())],
		["map", "Explored", "%s%%" % String.num(100.0 * seen / float(maxi(n, 1)), 1 if seen * 10 < n else 0)],
		["time", "Time", "%d:%02d:%02d" % [t / 3600, (t / 60) % 60, t % 60]],
	]
	for r in rows:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		var ic := Control.new()
		ic.custom_minimum_size = Vector2(36, 36)
		ic.draw.connect(_draw_journal_icon.bind(ic, String(r[0])))
		hb.add_child(ic)
		for k in 2:
			var l := UITheme.label(r[1 + k], 19 if k == 0 else 22, UITheme.DIM if k == 0 else UITheme.GOLD, 2, 0.0 if k == 0 else 0.3)
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l.size_flags_vertical = Control.SIZE_FILL
			hb.add_child(l)
		_stats.add_child(hb)


func _draw_journal_icon(ic: Control, kind: String) -> void:
	var cc := ic.size * 0.5
	match kind:
		"light_shard": UIIcons.draw_item(ic, "light_shard", cc, 40)
		"shrine": MapView.draw_marker(ic, "checkpoint", cc, true, 1.8)
		"map":
			ic.draw_arc(cc, 15, 0, TAU, 32, UITheme.TEAL, 2.0, true)
			ic.draw_colored_polygon(PackedVector2Array([cc + Vector2(0, -11), cc + Vector2(4, 0), cc + Vector2(0, 11), cc + Vector2(-4, 0)]), UITheme.TEAL)
		_:
			ic.draw_arc(cc, 15, 0, TAU, 32, UITheme.GOLD, 2.0, true)
			ic.draw_line(cc, cc + Vector2(0, -10), UITheme.GOLD, 2.0, true)
			ic.draw_line(cc, cc + Vector2(7, 3), UITheme.GOLD, 2.0, true)
