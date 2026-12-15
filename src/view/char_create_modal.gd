class_name CharCreateModal
extends Control

signal character_created(hero_name: String, aspect_id: String, weapon_id: String)

const C_BACKDROP := Color(0.03, 0.04, 0.06, 0.82)
const C_BG := Color("#111419")
const C_CARD := Color("#181C23")
const C_CARD_SELECTED := Color("#1C2430")
const C_FLAW_BG := Color("#21161A")
const C_BORDER := Color("#2B313D")
const C_TEXT := Color("#E8ECF2")
const C_MUTED := Color("#8B94A6")
const C_AMBER := Color("#E58A3C")
const C_CYAN := Color("#4DC9D6")
const C_VIOLET := Color("#9B6BFF")
const C_CRIMSON := Color("#E05252")
const C_GOLD := Color("#E8B84A")
const C_EMERALD := Color("#46C980")

const ASPECT_ORDER: Array[String] = ["umbral_veil", "crimson_conduit", "aegis_bulwark"]
const WEAPON_DEFS: Array[Dictionary] = [
	{
		"id": "monoblade",
		"title": "Monoblade — Fast Melee + Bleed",
		"fallback_stats": "18 DMG · 0.65s CD · 2.8 Bleed · 15% AP",
	},
	{
		"id": "rail_carbine",
		"title": "Scrap Rail-Carbine — Ranged + Armor Pierce",
		"fallback_stats": "22 DMG · 45% AP · 6-Mag · 340px Range",
	},
	{
		"id": "essence_conduit",
		"title": "Essence Conduit — Spell Amp + Bolt",
		"fallback_stats": "13 DMG · +28% Spell Power · Arcana",
	},
]

const FALLBACK_ASPECTS: Dictionary = {
	"umbral_veil": {
		"name": "Umbral Veil",
		"flaw_id": "ash_blind",
		"desc": "+25% attack damage inside shadows or during Shadow Step ambush; -25% Shadow Step cooldown.",
	},
	"crimson_conduit": {
		"name": "Crimson Conduit",
		"flaw_id": "glass_pulse",
		"desc": "+25 max Essence and +20% Essence regen.",
	},
	"aegis_bulwark": {
		"name": "Aegis Bulwark",
		"flaw_id": "iron_oath",
		"desc": "+15% limb max HP and +15 Ward Shield on combat start.",
	},
}

const FALLBACK_FLAWS: Dictionary = {
	"ash_blind": {
		"name": "Ash-Blind",
		"desc": "Sight range reduced by 30% outside shadow cover; +60% limb & essence regen inside shadows.",
	},
	"glass_pulse": {
		"name": "Glass Pulse",
		"desc": "+35% spell output; every cast inflicts 3.0 chest damage and 1.2 chest bleed.",
	},
	"iron_oath": {
		"name": "Iron Oath",
		"desc": "+25% damage mitigation; cannot flee below 40% vital HP while an ally within 650px is downed.",
	},
}

var _built: bool = false
var _selected_aspect_id: String = "umbral_veil"
var _selected_weapon_id: String = "monoblade"
var _last_data: DataRegistry = null

var _name_input: LineEdit = null
var _summary_label: Label = null
var _awaken_btn: Button = null
var _aspect_cards: Dictionary = {}
var _weapon_buttons: Dictionary = {}


func _ready() -> void:
	_ensure_ui()


func open_modal(data: DataRegistry) -> void:
	_ensure_ui()
	_last_data = data
	if _name_input != null and _name_input.text.strip_edges().is_empty():
		_name_input.text = "Cinder"
	_populate_aspect_cards(data)
	_populate_weapon_buttons(data)
	_refresh_selection_visuals()
	visible = true


func _ensure_ui() -> void:
	if _built:
		return
	_built = true

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = C_BACKDROP
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(940, 590)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _make_style(C_BG, C_BORDER, 1, 10, 24, 20))
	center.add_child(panel)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 12)
	panel.add_child(root_vb)

	# Atmospheric Header
	var header_hb := HBoxContainer.new()
	header_hb.add_theme_constant_override("separation", 12)
	root_vb.add_child(header_hb)

	var title_vb := VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vb.add_theme_constant_override("separation", 2)
	header_hb.add_child(title_vb)

	var title_lbl := Label.new()
	title_lbl.text = "ASH & FATE"
	title_lbl.add_theme_font_size_override("font_size", 28)
	title_lbl.add_theme_color_override("font_color", C_TEXT)
	title_vb.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = "Post-Collapse Arcanotech Sandbox — Begin as Fate 0"
	sub_lbl.add_theme_font_size_override("font_size", 13)
	sub_lbl.add_theme_color_override("font_color", C_MUTED)
	title_vb.add_child(sub_lbl)

	var tag_panel := PanelContainer.new()
	tag_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tag_panel.add_theme_stylebox_override("panel", _make_style(C_CARD, C_AMBER, 1, 6, 12, 6))
	header_hb.add_child(tag_panel)

	var tag_lbl := Label.new()
	tag_lbl.text = "CINDERWATCH ORIGIN · FATE 0"
	tag_lbl.add_theme_font_size_override("font_size", 11)
	tag_lbl.add_theme_color_override("font_color", C_AMBER)
	tag_panel.add_child(tag_lbl)

	root_vb.add_child(_make_divider())

	# Character Name Input Row
	var name_hb := HBoxContainer.new()
	name_hb.add_theme_constant_override("separation", 12)
	root_vb.add_child(name_hb)

	var name_lbl := Label.new()
	name_lbl.text = "CHARACTER NAME"
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.add_theme_color_override("font_color", C_MUTED)
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_hb.add_child(name_lbl)

	_name_input = LineEdit.new()
	_name_input.text = "Cinder"
	_name_input.placeholder_text = "Enter name..."
	_name_input.max_length = 28
	_name_input.custom_minimum_size = Vector2(260, 36)
	_apply_line_edit_style(_name_input)
	_name_input.text_changed.connect(_on_name_changed)
	_name_input.text_submitted.connect(func(_t: String) -> void:
		if _name_input.is_inside_tree():
			_name_input.release_focus()
	)
	name_hb.add_child(_name_input)

	var origin_hint := Label.new()
	origin_hint.text = "Awaken at Cinderwatch Outpost · Fate 0 vs. Veylan, The Chosen"
	origin_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	origin_hint.add_theme_font_size_override("font_size", 12)
	origin_hint.add_theme_color_override("font_color", C_MUTED)
	origin_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	origin_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_hb.add_child(origin_hint)

	# Aspect + Flaw Cards Section
	var asp_hdr := Label.new()
	asp_hdr.text = "CHOOSE ASPECT & MANDATORY FLAW"
	asp_hdr.add_theme_font_size_override("font_size", 12)
	asp_hdr.add_theme_color_override("font_color", C_CYAN)
	root_vb.add_child(asp_hdr)

	var asp_row := HBoxContainer.new()
	asp_row.add_theme_constant_override("separation", 14)
	asp_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vb.add_child(asp_row)

	for aid in ASPECT_ORDER:
		var card := _build_aspect_card(aid)
		asp_row.add_child(card["root"])
		_aspect_cards[aid] = card

	# Starter Weapon Class Section
	var wpn_hdr := Label.new()
	wpn_hdr.text = "STARTER WEAPON CLASS"
	wpn_hdr.add_theme_font_size_override("font_size", 12)
	wpn_hdr.add_theme_color_override("font_color", C_AMBER)
	root_vb.add_child(wpn_hdr)

	var wpn_row := HBoxContainer.new()
	wpn_row.add_theme_constant_override("separation", 12)
	root_vb.add_child(wpn_row)

	for wd in WEAPON_DEFS:
		var wid: String = str(wd["id"])
		var btn := _build_weapon_button(wid, str(wd["title"]))
		wpn_row.add_child(btn)
		_weapon_buttons[wid] = btn

	root_vb.add_child(_make_divider())

	# Bottom CTA Row
	var footer_hb := HBoxContainer.new()
	footer_hb.add_theme_constant_override("separation", 16)
	root_vb.add_child(footer_hb)

	_summary_label = Label.new()
	_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_summary_label.add_theme_font_size_override("font_size", 13)
	_summary_label.add_theme_color_override("font_color", C_MUTED)
	_summary_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	footer_hb.add_child(_summary_label)

	_awaken_btn = Button.new()
	_awaken_btn.text = "AWAKEN IN THE ASHES"
	_awaken_btn.custom_minimum_size = Vector2(248, 44)
	_awaken_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_awaken_btn.add_theme_font_size_override("font_size", 14)
	_apply_primary_cta_style(_awaken_btn, C_AMBER)
	_awaken_btn.pressed.connect(_on_awaken_pressed)
	footer_hb.add_child(_awaken_btn)

	_populate_aspect_cards(null)
	_populate_weapon_buttons(null)
	_refresh_selection_visuals()


func _build_aspect_card(aspect_id: String) -> Dictionary:
	var card_panel := PanelContainer.new()
	card_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_panel.custom_minimum_size = Vector2(276, 224)
	card_panel.add_theme_stylebox_override("panel", _make_style(C_CARD, C_BORDER, 1, 8, 0, 0))

	var click_btn := Button.new()
	click_btn.flat = true
	click_btn.text = ""
	click_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	click_btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_overlay_button_style(click_btn)
	click_btn.pressed.connect(func() -> void:
		_selected_aspect_id = aspect_id
		_refresh_selection_visuals()
	)
	card_panel.add_child(click_btn)

	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 12)
	card_panel.add_child(pad)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 8)
	pad.add_child(vb)

	var top_hb := HBoxContainer.new()
	top_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top_hb)

	var asp_name_lbl := Label.new()
	asp_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	asp_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	asp_name_lbl.add_theme_font_size_override("font_size", 16)
	asp_name_lbl.add_theme_color_override("font_color", C_TEXT)
	top_hb.add_child(asp_name_lbl)

	var sel_badge := Label.new()
	sel_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sel_badge.text = "ACTIVE"
	sel_badge.add_theme_font_size_override("font_size", 11)
	sel_badge.add_theme_color_override("font_color", C_CYAN)
	top_hb.add_child(sel_badge)

	# Aspect Bonus block
	var bonus_tag := Label.new()
	bonus_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bonus_tag.text = "ASPECT BONUS"
	bonus_tag.add_theme_font_size_override("font_size", 10)
	bonus_tag.add_theme_color_override("font_color", C_EMERALD)
	vb.add_child(bonus_tag)

	var bonus_lbl := Label.new()
	bonus_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bonus_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bonus_lbl.add_theme_font_size_override("font_size", 12)
	bonus_lbl.add_theme_color_override("font_color", C_CYAN)
	bonus_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(bonus_lbl)

	# Mandatory Flaw block
	var flaw_box := PanelContainer.new()
	flaw_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flaw_box.add_theme_stylebox_override("panel", _make_style(C_FLAW_BG, Color(C_CRIMSON.r, C_CRIMSON.g, C_CRIMSON.b, 0.55), 1, 6, 10, 8))
	vb.add_child(flaw_box)

	var flaw_vb := VBoxContainer.new()
	flaw_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flaw_vb.add_theme_constant_override("separation", 3)
	flaw_box.add_child(flaw_vb)

	var flaw_tag := Label.new()
	flaw_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flaw_tag.add_theme_font_size_override("font_size", 10)
	flaw_tag.add_theme_color_override("font_color", C_CRIMSON)
	flaw_vb.add_child(flaw_tag)

	var flaw_lbl := Label.new()
	flaw_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flaw_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	flaw_lbl.add_theme_font_size_override("font_size", 11)
	flaw_lbl.add_theme_color_override("font_color", C_GOLD)
	flaw_vb.add_child(flaw_lbl)

	return {
		"root": card_panel,
		"name_lbl": asp_name_lbl,
		"sel_badge": sel_badge,
		"bonus_lbl": bonus_lbl,
		"flaw_tag": flaw_tag,
		"flaw_lbl": flaw_lbl,
	}


func _build_weapon_button(weapon_id: String, title_text: String) -> Button:
	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(280, 66)
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.text = title_text
	btn.add_theme_font_size_override("font_size", 12)
	_apply_choice_button_style(btn, false)
	btn.pressed.connect(func() -> void:
		_selected_weapon_id = weapon_id
		_refresh_selection_visuals()
	)
	return btn


func _populate_aspect_cards(data: DataRegistry) -> void:
	for aid in ASPECT_ORDER:
		if not _aspect_cards.has(aid):
			continue
		var card: Dictionary = _aspect_cards[aid]
		var fb: Dictionary = FALLBACK_ASPECTS.get(aid, {})
		var asp_name: String = str(fb.get("name", aid))
		var asp_desc: String = str(fb.get("desc", ""))
		var flaw_id: String = str(fb.get("flaw_id", ""))
		var fb_flaw: Dictionary = FALLBACK_FLAWS.get(flaw_id, {})
		var flaw_name: String = str(fb_flaw.get("name", flaw_id))
		var flaw_desc: String = str(fb_flaw.get("desc", ""))

		if data != null:
			var adef: SimTypes.AspectDef = data.get_aspect_def(aid)
			if adef != null:
				if not adef.name.is_empty():
					asp_name = adef.name
				if not adef.description.is_empty():
					asp_desc = adef.description
				if not adef.flaw_id.is_empty():
					flaw_id = adef.flaw_id
			var fdef: SimTypes.FlawDef = data.get_flaw_def(flaw_id)
			if fdef != null:
				if not fdef.name.is_empty():
					flaw_name = fdef.name
				if not fdef.description.is_empty():
					flaw_desc = fdef.description

		(card["name_lbl"] as Label).text = asp_name
		(card["bonus_lbl"] as Label).text = asp_desc
		(card["flaw_tag"] as Label).text = "MANDATORY FLAW · %s" % flaw_name.to_upper()
		(card["flaw_lbl"] as Label).text = flaw_desc


func _populate_weapon_buttons(data: DataRegistry) -> void:
	for wd in WEAPON_DEFS:
		var wid: String = str(wd["id"])
		if not _weapon_buttons.has(wid):
			continue
		var btn: Button = _weapon_buttons[wid]
		var title: String = str(wd["title"])
		var stats_line: String = str(wd["fallback_stats"])
		if data != null:
			var item_def: Dictionary = data.get_item_def(wid)
			if not item_def.is_empty():
				var dmg: float = float(item_def.get("damage", 0.0))
				var cd: float = float(item_def.get("attack_cooldown", 1.0))
				var ap: float = float(item_def.get("armor_pen", 0.0)) * 100.0
				var bleed: float = float(item_def.get("bleed_on_hit", 0.0))
				var sp: float = float(item_def.get("spell_power_bonus", 0.0)) * 100.0
				var rng_px: float = float(item_def.get("attack_range", 54.0))
				var mag: int = int(item_def.get("mag_size", 0))
				var parts: Array[String] = ["%.0f DMG" % dmg, "%.2fs CD" % cd]
				if ap > 0.0:
					parts.append("%.0f%% AP" % ap)
				if bleed > 0.0:
					parts.append("%.1f Bleed" % bleed)
				if sp > 0.0:
					parts.append("+%.0f%% Spell" % sp)
				if mag > 0:
					parts.append("%d-Mag · %.0fpx" % [mag, rng_px])
				stats_line = " · ".join(parts)
		btn.text = "%s\n%s" % [title, stats_line]


func _refresh_selection_visuals() -> void:
	for aid in ASPECT_ORDER:
		if not _aspect_cards.has(aid):
			continue
		var card: Dictionary = _aspect_cards[aid]
		var is_sel: bool = (aid == _selected_aspect_id)
		var root_panel: PanelContainer = card["root"]
		var badge: Label = card["sel_badge"]
		badge.visible = is_sel
		if is_sel:
			root_panel.add_theme_stylebox_override("panel", _make_style(C_CARD_SELECTED, C_CYAN, 2, 8, 0, 0))
		else:
			root_panel.add_theme_stylebox_override("panel", _make_style(C_CARD, C_BORDER, 1, 8, 0, 0))

	for wd in WEAPON_DEFS:
		var wid: String = str(wd["id"])
		if not _weapon_buttons.has(wid):
			continue
		var btn: Button = _weapon_buttons[wid]
		_apply_choice_button_style(btn, wid == _selected_weapon_id)

	_update_summary()


func _update_summary() -> void:
	if _summary_label == null:
		return
	var hero_name: String = _name_input.text.strip_edges() if _name_input != null else "Cinder"
	if hero_name.is_empty():
		hero_name = "Cinder"

	var asp_name: String = _selected_aspect_id
	var flaw_name: String = ""
	if _aspect_cards.has(_selected_aspect_id):
		asp_name = (_aspect_cards[_selected_aspect_id]["name_lbl"] as Label).text
		var ft: String = (_aspect_cards[_selected_aspect_id]["flaw_tag"] as Label).text
		flaw_name = ft.replace("MANDATORY FLAW · ", "").capitalize()
	var wpn_name: String = _selected_weapon_id.capitalize()
	for wd in WEAPON_DEFS:
		if str(wd["id"]) == _selected_weapon_id:
			wpn_name = str(wd["title"]).split(" — ")[0]
			break

	_summary_label.text = "%s  ·  %s (%s)  ·  %s" % [hero_name, asp_name, flaw_name, wpn_name]


func _on_name_changed(_new_text: String) -> void:
	_update_summary()


func _on_awaken_pressed() -> void:
	var hero_name: String = _name_input.text.strip_edges() if _name_input != null else "Cinder"
	if hero_name.is_empty():
		hero_name = "Cinder"
	visible = false
	character_created.emit(hero_name, _selected_aspect_id, _selected_weapon_id)


func _make_divider() -> HSeparator:
	var sep := HSeparator.new()
	var st := StyleBoxLine.new()
	st.color = C_BORDER
	st.thickness = 1
	sep.add_theme_stylebox_override("separator", st)
	return sep


func _make_style(bg: Color, border: Color, border_w: int, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


func _apply_line_edit_style(le: LineEdit) -> void:
	le.add_theme_stylebox_override("normal", _make_style(C_CARD, C_BORDER, 1, 6, 10, 6))
	le.add_theme_stylebox_override("focus", _make_style(C_CARD_SELECTED, C_CYAN, 2, 6, 10, 6))
	le.add_theme_stylebox_override("read_only", _make_style(C_BG, C_BORDER, 1, 6, 10, 6))
	le.add_theme_color_override("font_color", C_TEXT)
	le.add_theme_color_override("font_placeholder_color", C_MUTED)
	le.add_theme_color_override("caret_color", C_CYAN)


func _apply_overlay_button_style(btn: Button) -> void:
	var normal := _make_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 8, 0, 0)
	var hover := _make_style(Color(1, 1, 1, 0.04), C_MUTED, 1, 8, 0, 0)
	var pressed := _make_style(Color(0.30, 0.79, 0.84, 0.10), C_CYAN, 2, 8, 0, 0)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", normal)
	btn.add_theme_stylebox_override("focus", hover)


func _apply_choice_button_style(btn: Button, selected: bool) -> void:
	var border_col: Color = C_AMBER if selected else C_BORDER
	var bg_col: Color = C_CARD_SELECTED if selected else C_CARD
	var bw: int = 2 if selected else 1
	btn.add_theme_stylebox_override("normal", _make_style(bg_col, border_col, bw, 6, 12, 8))
	btn.add_theme_stylebox_override("hover", _make_style(C_CARD_SELECTED, C_AMBER if selected else C_MUTED, bw, 6, 12, 8))
	btn.add_theme_stylebox_override("pressed", _make_style(C_CARD_SELECTED, C_AMBER, 2, 6, 12, 8))
	btn.add_theme_stylebox_override("focus", _make_style(bg_col, border_col, bw, 6, 12, 8))
	btn.add_theme_color_override("font_color", C_TEXT if selected else C_MUTED)
	btn.add_theme_color_override("font_hover_color", C_TEXT)
	btn.add_theme_color_override("font_pressed_color", C_TEXT)


func _apply_primary_cta_style(btn: Button, accent: Color) -> void:
	var hover_col := Color(minf(1.0, accent.r + 0.08), minf(1.0, accent.g + 0.08), minf(1.0, accent.b + 0.08), 1.0)
	var press_col := Color(maxf(0.0, accent.r - 0.08), maxf(0.0, accent.g - 0.08), maxf(0.0, accent.b - 0.08), 1.0)
	btn.add_theme_stylebox_override("normal", _make_style(accent, accent, 1, 6, 16, 10))
	btn.add_theme_stylebox_override("hover", _make_style(hover_col, hover_col, 1, 6, 16, 10))
	btn.add_theme_stylebox_override("pressed", _make_style(press_col, press_col, 1, 6, 16, 10))
	btn.add_theme_stylebox_override("focus", _make_style(hover_col, C_TEXT, 1, 6, 16, 10))
	btn.add_theme_color_override("font_color", C_BG)
	btn.add_theme_color_override("font_hover_color", C_BG)
	btn.add_theme_color_override("font_pressed_color", C_BG)
