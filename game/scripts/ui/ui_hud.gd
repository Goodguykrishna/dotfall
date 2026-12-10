extends Control
## In-game HUD: dot hearts (top-left), ability slot + hotbar (bottom-left), circular minimap
## (top-right), region banner (top-centre), toasts (right, under the minimap), interact prompt
## (bottom-centre), quest tracker (left, under the hearts) + quest banner (under the region
## banner). No control hints. Initialises from GameState (signals may predate the HUD).

const UITheme := preload("res://scripts/ui/ui_theme.gd")
const UIIcons := preload("res://scripts/ui/ui_icons.gd")
const MapView := preload("res://scripts/ui/ui_map_view.gd")

const MARGIN := 44.0
const HEART_PITCH := 7.0
const HEART_GAP := 60.0
const BIG := 84.0
const SMALL := 46.0
const MINIMAP := 232.0
# shortcut: Events.ability_used carries no cooldown, so mirror the player's values here;
# move to AbilityDB if cooldowns become data.
const COOLDOWNS := {"dash": 0.6, "season": 2.0}

var ui: Node  # UIRoot, for using_pad
var _shown_health := 0
var _max_health := 0
var _pop := {}  # heart index -> 1..0 heal pop
var _lost := {}  # heart index -> 1..0 burst
var _shake := 0.0
var _sel_flash := 0.0
var _name_t := 0.0
var _cool := 0.0
var _cool_total := 1.0
var _time := 0.0
var _prompt: PanelContainer
var _prompt_label: Label
var _prompt_glyph: Control
var _prompt_node: Node
var _banner: Control
var _banner_title: Label
var _banner_tween: Tween
var _toasts: VBoxContainer
var _tracker: PanelContainer
var _tracker_name: Label
var _tracker_text: Label
var _tracked := ""  # quest the tracker shows
var _objective := ""
var _hold := 0.0  # "Quest complete" flourish time left
var _qbanner: VBoxContainer
var _qbanner_sub: Label
var _qbanner_title: Label
var _qbanner_tween: Tween


class Glyph extends Control:
	var text := "E"
	var pad := false

	func _draw() -> void:
		UIIcons.draw_key(self, size * 0.5, text, pad, 36.0)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shown_health = GameState.health
	_max_health = GameState.max_health

	# minimap: dark disc + map view (top-right)
	var mm := Control.new()
	mm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mm.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	mm.offset_left = -MARGIN - MINIMAP
	mm.offset_right = -MARGIN
	mm.offset_top = MARGIN - 8
	mm.offset_bottom = MARGIN - 8 + MINIMAP
	mm.draw.connect(func():
		UIIcons.glow(mm, mm.size * 0.5, MINIMAP * 0.5, Color(0, 0, 0), 0.5)
		mm.draw_circle(mm.size * 0.5, MINIMAP * 0.5, Color(0.02, 0.035, 0.045, 0.9), true, -1.0, true))
	add_child(mm)
	var mv := MapView.new()
	mv.minimap = true
	mv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mm.add_child(mv)

	# region banner
	_banner = VBoxContainer.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_left = -500
	_banner.offset_right = 500
	_banner.offset_top = 96
	_banner.add_theme_constant_override("separation", 6)
	_banner.modulate.a = 0.0
	var sub := UITheme.label("", 18, UITheme.DIM, 6)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.name = "Sub"
	_banner.add_child(sub)
	_banner_title = UITheme.heading("", 44)
	_banner_title.add_theme_color_override("font_color", UITheme.TEXT)
	_banner_title.add_theme_color_override("font_shadow_color", Color(UITheme.TEAL, 0.3))
	_banner.add_child(_banner_title)
	var rule := Control.new()
	rule.custom_minimum_size = Vector2(0, 10)
	rule.draw.connect(func():
		var c := rule.size * 0.5
		for sgn in [-1.0, 1.0]:
			for i in 14:
				rule.draw_circle(c + Vector2(sgn * (14 + i * 12), 0), 2.2 - i * 0.12, Color(UITheme.GOLD, 0.9 - i * 0.06), true, -1.0, true)
		rule.draw_circle(c, 3.5, UITheme.GOLD, true, -1.0, true))
	_banner.add_child(rule)
	add_child(_banner)

	# toasts, right side under the minimap
	_toasts = VBoxContainer.new()
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toasts.offset_right = -MARGIN
	_toasts.offset_left = -MARGIN - 420
	_toasts.offset_top = MARGIN + MINIMAP + 24
	_toasts.add_theme_constant_override("separation", 10)
	add_child(_toasts)

	# interact prompt
	_prompt = PanelContainer.new()
	_prompt.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL_BG, Color(UITheme.TEAL, 0.4), 1, 26,
		Color(UITheme.TEAL, 0.1), 12, 10.0))
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt.offset_bottom = -170
	_prompt.offset_top = -170
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	_prompt.add_child(hb)
	_prompt_glyph = Glyph.new()
	_prompt_glyph.custom_minimum_size = Vector2(44, 40)
	hb.add_child(_prompt_glyph)
	_prompt_label = UITheme.label("", 24, UITheme.TEXT, 2)
	hb.add_child(_prompt_label)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(6, 0)
	hb.add_child(pad)
	_prompt.modulate.a = 0.0
	_prompt.visible = false
	add_child(_prompt)

	_build_tracker()
	_build_quest_banner()

	Events.health_changed.connect(_on_health)
	Events.ability_selected.connect(_on_ability_selected)
	Events.ability_unlocked.connect(func(_id): _sel_flash = 1.0)
	Events.ability_used.connect(_on_ability_used)
	Events.region_entered.connect(_on_region)
	# shortcut: Quests also toasts "New quest: …"/"Quest complete: …"; the quest banner shows those,
	# so they are filtered by prefix here. Drop the filter if quests.gd stops emitting them.
	Events.toast.connect(func(t: String): if not (t.begins_with("New quest:") or t.begins_with("Quest complete:")): toast(t))
	Events.item_added.connect(func(id, n): toast("+%d %s" % [n, ItemDB.get_item(id).name], id))
	Events.game_saved.connect(func(): toast("Game saved"))
	Events.checkpoint_activated.connect(func(_id): toast("Shrine awakened"))
	Events.interact_target_changed.connect(_on_interact)
	Events.dialogue_started.connect(func(_a, _b, _c): _on_interact(null))
	Events.dialogue_finished.connect(func(_a): _on_interact(_player_target()))
	Events.quest_started.connect(_on_quest_started)
	Events.quest_completed.connect(_on_quest_completed)
	Events.quest_updated.connect(func(_id): refresh_tracker())
	Events.item_added.connect(func(_id, _n): refresh_tracker())
	Events.item_removed.connect(func(_id, _n): refresh_tracker())
	Events.flag_set.connect(func(_f): refresh_tracker())
	Events.checkpoint_activated.connect(func(_id): refresh_tracker())
	# catch up with anything emitted before the HUD existed
	_on_interact(_player_target())


func _player_target() -> Node:
	var w := MapView.get_world(get_tree())
	if w and is_instance_valid(w.get("player")):
		return w.player.get("current_interactable")
	return null


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.01)
	_time += real
	for d in [_pop, _lost]:
		for k in d.keys():
			d[k] -= real * 1.6
			if d[k] <= 0.0:
				d.erase(k)
	_shake = maxf(0.0, _shake - real * 3.0)
	_sel_flash = maxf(0.0, _sel_flash - real * 2.5)
	_name_t = maxf(0.0, _name_t - real)
	if _cool > 0.0:
		_cool = maxf(0.0, _cool - delta)  # game time: cooldowns slow with the wheel too
	if _prompt.visible and not is_instance_valid(_prompt_node):
		_on_interact(null)
	if _hold > 0.0:
		_hold -= real
		if _hold <= 0.0:
			refresh_tracker()
	elif GameState.quest_tracked != _tracked:  # the journal sets it without a signal
		refresh_tracker()
	if _prompt_glyph.pad != _using_pad():
		_prompt_glyph.pad = _using_pad()
		_prompt_glyph.text = "X" if _prompt_glyph.pad else "E"
		_prompt_glyph.queue_redraw()
	queue_redraw()


func _using_pad() -> bool:
	return ui != null and ui.using_pad


func _on_health(cur: int, mx: int) -> void:
	for i in range(cur, _shown_health):
		_lost[i] = 1.0
	for i in range(_shown_health, cur):
		_pop[i] = 1.0
	if cur < _shown_health:
		_shake = 1.0
	_shown_health = cur
	_max_health = mx


func _on_ability_selected(_id: String) -> void:
	_sel_flash = 1.0
	_name_t = 2.2


func _on_ability_used(id: String) -> void:
	_sel_flash = 0.6
	if COOLDOWNS.has(id):
		_cool_total = COOLDOWNS[id]
		_cool = _cool_total


func _on_region(_id: int, region_name: String) -> void:
	if region_name == "":
		return
	var w := MapView.get_world(get_tree())
	(_banner.get_node("Sub") as Label).text = String(w.world_name).to_upper() if w else ""
	_banner_title.text = region_name.to_upper()
	if _banner_tween:
		_banner_tween.kill()
	_banner_tween = create_tween().set_ignore_time_scale(true)
	_banner_tween.tween_property(_banner, "modulate:a", 1.0, 0.8).set_trans(Tween.TRANS_SINE)
	_banner_tween.tween_interval(2.6)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 1.2).set_trans(Tween.TRANS_SINE)


func _on_interact(node: Node) -> void:
	_prompt_node = node
	var vis := is_instance_valid(node) and not Dialogue.active
	if vis:
		_prompt_label.text = node.get_prompt() if node.has_method("get_prompt") else "Interact"
		_prompt.reset_size()
		_prompt.visible = true
	var tw := _prompt.create_tween().set_ignore_time_scale(true)
	tw.tween_property(_prompt, "modulate:a", 1.0 if vis else 0.0, 0.15)
	if not vis:
		tw.tween_callback(func(): if not is_instance_valid(_prompt_node) or Dialogue.active: _prompt.visible = false)


func toast(text: String, item_id := "") -> void:
	if _toasts.get_child_count() >= 4:
		_toasts.get_child(0).queue_free()
	var p := PanelContainer.new()
	var sb := UITheme.box(UITheme.PANEL_BG, Color(UITheme.TEAL, 0.32), 1, 22, Color(0, 0, 0, 0.3), 8, 8.0)
	sb.content_margin_left = 16
	sb.content_margin_right = 20
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	p.add_child(hb)
	if item_id != "":
		var ic := Control.new()
		ic.custom_minimum_size = Vector2(34, 34)
		ic.draw.connect(func(): UIIcons.draw_item(ic, item_id, ic.size * 0.5, 34))
		hb.add_child(ic)
	else:
		var dot := Control.new()
		dot.custom_minimum_size = Vector2(14, 34)
		dot.draw.connect(func(): dot.draw_circle(dot.size * 0.5, 4, UITheme.GOLD, true, -1.0, true))
		hb.add_child(dot)
	var l := UITheme.label(text, 22, UITheme.TEXT, 1)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_FILL
	hb.add_child(l)
	_toasts.add_child(p)
	p.modulate.a = 0.0
	var tw := p.create_tween().set_ignore_time_scale(true)
	tw.tween_property(p, "modulate:a", 1.0, 0.2)
	tw.tween_interval(2.6)
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(p.queue_free)


func _draw() -> void:
	_draw_hearts()
	if not Dialogue.active:  # the dialogue box covers the hotbar's row
		_draw_abilities()


func _draw_hearts() -> void:
	var shake := Vector2(sin(_time * 70.0), cos(_time * 53.0)) * 5.0 * _shake
	var hw := 7 * HEART_PITCH
	for i in _max_health:
		var o := Vector2(MARGIN + i * HEART_GAP, MARGIN) + shake
		var full := i < _shown_health
		var col := UITheme.ROSE
		var sc := 1.0
		if _pop.has(i):
			sc = 1.0 + 0.35 * sin(_pop[i] * PI)
		if full and _shown_health == 1:
			sc *= 1.0 + 0.06 * sin(_time * 6.0)  # last heart beats
		draw_set_transform(o + Vector2(hw, hw * 0.85) * 0.5, 0, Vector2.ONE * sc)
		UIIcons.draw_heart(self, -Vector2(hw, hw * 0.85) * 0.5, HEART_PITCH, 1.0 if full else 0.0, col)
		draw_set_transform(Vector2.ZERO)
		if _lost.has(i):
			var t: float = 1.0 - _lost[i]
			var c := o + Vector2(hw, hw * 0.85) * 0.5
			for k in 14:
				var a := k * TAU / 14.0 + i
				var p := c + Vector2.from_angle(a) * (6.0 + t * 46.0) + Vector2(0, t * t * 30.0)
				draw_circle(p, 3.2 * (1.0 - t), Color(col, 1.0 - t), true, -1.0, true)


func _draw_abilities() -> void:
	var list: Array = GameState.abilities_unlocked
	if list.is_empty():
		return
	var sel := GameState.ability_selected
	var bc := Vector2(MARGIN + BIG * 0.5, size.y - MARGIN - BIG * 0.5)
	var big := BIG * (1.0 + 0.08 * _sel_flash)
	UIIcons.draw_ability(self, sel, bc, big, false, true)
	draw_arc(bc, big * 0.5 + 5, 0, TAU, 64, Color(UITheme.GOLD, 0.35 + 0.5 * _sel_flash), 2.0, true)
	if _cool > 0.0:
		var frac := _cool / _cool_total
		var pts := PackedVector2Array([bc])
		for k in 41:
			pts.append(bc + Vector2.from_angle(-PI / 2 + TAU * frac * k / 40.0) * big * 0.5)
		if pts.size() >= 3:
			draw_colored_polygon(pts, Color(0, 0.02, 0.03, 0.6))
		draw_arc(bc, big * 0.5 + 5, -PI / 2, -PI / 2 + TAU * frac, 48, Color(UITheme.TEXT, 0.9), 3.0, true)
	var x := MARGIN + BIG + 26 + SMALL * 0.5
	var y := bc.y + BIG * 0.5 - SMALL * 0.5
	for id in list:
		var on: bool = id == sel
		UIIcons.draw_ability(self, id, Vector2(x, y), SMALL, false, on)
		if on:
			draw_circle(Vector2(x, y + SMALL * 0.5 + 9), 3, UITheme.GOLD, true, -1.0, true)
		x += SMALL + 12
	if _name_t > 0.0:
		var f := UITheme.font(5, 0.4)
		var nm: String = AbilityDB.get_ability(sel).name.to_upper()
		var a := clampf(_name_t / 0.5, 0.0, 1.0)
		var p := Vector2(MARGIN + BIG + 26, y - SMALL * 0.5 - 16)
		draw_string_outline(f, p, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 6, Color(0, 0, 0, 0.5 * a))
		draw_string(f, p, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(UITheme.GOLD, a))


# --- quests ------------------------------------------------------------------

func _build_tracker() -> void:
	_tracker = PanelContainer.new()
	var sb := UITheme.box(Color(0.02, 0.035, 0.045, 0.62), Color(0, 0, 0, 0), 0, 14, Color(0, 0, 0, 0.18), 10, 10.0)
	sb.content_margin_left = 18
	sb.content_margin_right = 20
	sb.border_width_left = 2
	sb.border_color = Color(UITheme.GOLD, 0.55)
	_tracker.add_theme_stylebox_override("panel", sb)
	_tracker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tracker.position = Vector2(MARGIN - 6, MARGIN + 62)
	add_child(_tracker)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	_tracker.add_child(v)
	_tracker_name = UITheme.label("", 17, UITheme.GOLD, 5, 0.35)
	v.add_child(_tracker_name)
	_tracker_text = UITheme.label("", 21, Color(UITheme.TEXT, 0.92), 1)
	_tracker_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_tracker_text)
	refresh_tracker()


## Tracked quest name + objective (from GameState). Flashes when the objective changes.
func refresh_tracker() -> void:
	if _hold > 0.0:
		return
	var id := GameState.quest_tracked
	var obj := Quests.objective_text(id) if id != "" else ""
	var changed := id == _tracked and obj != _objective and _objective != ""
	_tracked = id
	_objective = obj
	_tracker.visible = obj != ""
	if obj == "":
		return
	_set_tracker(String(Quests.QUESTS[id].name).to_upper(), obj, UITheme.TEXT)
	if changed:
		_flash()


func tracker_text() -> String:
	return _tracker_text.text if _tracker.visible else ""


func _set_tracker(title: String, text: String, col: Color) -> void:
	_tracker_name.text = title
	_tracker_text.text = text
	_tracker_text.add_theme_color_override("font_color", Color(col, 0.92))
	# wrap long objectives at ~440 px; short ones keep the panel snug
	var f := _tracker_text.get_theme_font("font")
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x + 4
	_tracker_text.custom_minimum_size.x = minf(w, 440.0)
	_tracker.reset_size()
	_tracker.reset_size.call_deferred()  # autowrap height settles after the first layout pass


func _flash() -> void:
	var tw := _tracker.create_tween().set_ignore_time_scale(true)
	_tracker.modulate = Color(1.7, 1.55, 1.2)
	tw.tween_property(_tracker, "modulate", Color.WHITE, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _on_quest_started(id: String) -> void:
	refresh_tracker()
	_quest_banner("NEW QUEST", Quests.QUESTS[id].name)


func _on_quest_completed(id: String) -> void:
	_quest_banner("QUEST COMPLETE", Quests.QUESTS[id].name)
	_hold = 0.0
	_tracker.visible = true
	_set_tracker(String(Quests.QUESTS[id].name).to_upper(), "Quest complete", UITheme.GOLD)
	_flash()
	_hold = 2.6
	_tracked = ""  # re-read the next tracked quest when the hold ends


func _build_quest_banner() -> void:
	_qbanner = VBoxContainer.new()
	_qbanner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_qbanner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_qbanner.offset_left = -500
	_qbanner.offset_right = 500
	_qbanner.offset_top = 250
	_qbanner.add_theme_constant_override("separation", 4)
	_qbanner.modulate.a = 0.0
	_qbanner_sub = UITheme.label("", 17, UITheme.GOLD, 8, 0.3)
	_qbanner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_qbanner.add_child(_qbanner_sub)
	_qbanner_title = UITheme.label("", 34, UITheme.TEXT, 2, 0.2)
	_qbanner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_qbanner_title.add_theme_color_override("font_shadow_color", Color(UITheme.GOLD, 0.3))
	_qbanner_title.add_theme_constant_override("shadow_outline_size", 12)
	_qbanner_title.add_theme_constant_override("shadow_offset_y", 0)
	_qbanner.add_child(_qbanner_title)
	var rule := Control.new()
	rule.custom_minimum_size = Vector2(0, 14)
	rule.draw.connect(func():
		var c := rule.size * 0.5
		for sgn in [-1.0, 1.0]:
			rule.draw_line(c + Vector2(sgn * 16, 0), c + Vector2(sgn * 120, 0), Color(UITheme.GOLD, 0.35), 1.0, true)
		var d := PackedVector2Array([c + Vector2(0, -6), c + Vector2(6, 0), c + Vector2(0, 6), c + Vector2(-6, 0)])
		rule.draw_colored_polygon(d, UITheme.GOLD))
	_qbanner.add_child(rule)
	add_child(_qbanner)


func _quest_banner(sub: String, title: String) -> void:
	_qbanner_sub.text = sub
	_qbanner_title.text = title
	if _qbanner_tween:
		_qbanner_tween.kill()
	_qbanner_tween = create_tween().set_ignore_time_scale(true)
	_qbanner_tween.tween_property(_qbanner, "modulate:a", 1.0, 0.5).set_trans(Tween.TRANS_SINE)
	_qbanner_tween.tween_interval(2.8)
	_qbanner_tween.tween_property(_qbanner, "modulate:a", 0.0, 1.0).set_trans(Tween.TRANS_SINE)
