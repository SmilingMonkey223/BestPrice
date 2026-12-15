class_name RumorModal
extends Control

signal locate_pos_requested(world_pos: Vector2)
signal title_selected(title: String)
signal closed()

const C_BACKDROP := Color(0.03, 0.04, 0.06, 0.80)
const C_BG := Color("#111419")
const C_CARD := Color("#181C23")
const C_CARD_ACTIVE := Color("#1E2433")
const C_URGENT_BG := Color("#231519")
const C_BORDER := Color("#2B313D")
const C_TEXT := Color("#E8ECF2")
const C_MUTED := Color("#8B94A6")
const C_AMBER := Color("#E58A3C")
const C_CYAN := Color("#4DC9D6")
const C_VIOLET := Color("#9B6BFF")
const C_CRIMSON := Color("#E05252")
const C_GOLD := Color("#E8B84A")
const C_EMERALD := Color("#46C980")

var _built: bool = false
var _veylan_pos: Vector2 = Vector2(860.0, 1780.0)
var _last_rumors_sig: String = ""
var _last_titles_sig: String = ""

var _fate_summary_lbl: Label = null
var _dossier_panel: PanelContainer = null
var _rank_badge: Label = null
var _rank_panel: PanelContainer = null
var _bounty_badge: Label = null
var _bounty_panel: PanelContainer = null
var _locate_veylan_btn: Button = null
var _stage_val_lbl: Label = null
var _fate_val_lbl: Label = null
var _obj_val_lbl: Label = null
var _eta_val_lbl: Label = null
var _clues_count_lbl: Label = null
var _clues_vb: VBoxContainer = null
var _titles_flow: HFlowContainer = null


func _ready() -> void:
	_ensure_ui()


func sync_state(sim: Simulation) -> void:
	_ensure_ui()
	if sim == null or sim.world == null:
		return
	var world: SimTypes.WorldState = sim.world

	_fate_summary_lbl.text = "Your Fate: %d  ·  World Threat: %d  ·  Active Title: %s" % [
		world.player_fate,
		world.world_threat,
		world.active_title,
	]

	_sync_rival_dossier(world)
	_sync_rumors_list(world)
	_sync_titles_bar(world)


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
	panel.custom_minimum_size = Vector2(920, 570)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _make_style(C_BG, C_BORDER, 1, 10, 20, 16))
	center.add_child(panel)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 10)
	panel.add_child(root_vb)

	# Header
	var hdr_hb := HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 12)
	root_vb.add_child(hdr_hb)

	var title_lbl := Label.new()
	title_lbl.text = "FORESIGHT BOARD [B]"
	title_lbl.add_theme_font_size_override("font_size", 20)
	title_lbl.add_theme_color_override("font_color", C_VIOLET)
	hdr_hb.add_child(title_lbl)

	_fate_summary_lbl = Label.new()
	_fate_summary_lbl.text = "Your Fate: 0  ·  World Threat: 0  ·  Active Title: Ash-Born Nobody"
	_fate_summary_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fate_summary_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fate_summary_lbl.add_theme_font_size_override("font_size", 12)
	_fate_summary_lbl.add_theme_color_override("font_color", C_MUTED)
	_fate_summary_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hdr_hb.add_child(_fate_summary_lbl)

	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.tooltip_text = "Close Foresight Board [B / Esc]"
	close_btn.custom_minimum_size = Vector2(32, 30)
	close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_apply_button_style(close_btn, C_CARD, C_BORDER, C_TEXT)
	close_btn.pressed.connect(_on_close_pressed)
	hdr_hb.add_child(close_btn)

	root_vb.add_child(_make_divider())

	# Rival Dossier Card
	_dossier_panel = PanelContainer.new()
	_dossier_panel.add_theme_stylebox_override("panel", _make_style(C_CARD, C_BORDER, 1, 8, 14, 12))
	root_vb.add_child(_dossier_panel)

	var dos_vb := VBoxContainer.new()
	dos_vb.add_theme_constant_override("separation", 10)
	_dossier_panel.add_child(dos_vb)

	var dos_top_hb := HBoxContainer.new()
	dos_top_hb.add_theme_constant_override("separation", 10)
	dos_vb.add_child(dos_top_hb)

	var riv_name_lbl := Label.new()
	riv_name_lbl.text = "RIVAL DOSSIER · VEYLAN, THE CHOSEN"
	riv_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	riv_name_lbl.add_theme_font_size_override("font_size", 15)
	riv_name_lbl.add_theme_color_override("font_color", C_TEXT)
	dos_top_hb.add_child(riv_name_lbl)

	_rank_panel = PanelContainer.new()
	_rank_panel.add_theme_stylebox_override("panel", _make_style(C_BG, C_VIOLET, 1, 4, 8, 3))
	dos_top_hb.add_child(_rank_panel)

	_rank_badge = Label.new()
	_rank_badge.text = "RANK: AWAKENED"
	_rank_badge.add_theme_font_size_override("font_size", 11)
	_rank_badge.add_theme_color_override("font_color", C_VIOLET)
	_rank_panel.add_child(_rank_badge)

	_bounty_panel = PanelContainer.new()
	_bounty_panel.add_theme_stylebox_override("panel", _make_style(C_BG, C_AMBER, 1, 4, 8, 3))
	dos_top_hb.add_child(_bounty_panel)

	_bounty_badge = Label.new()
	_bounty_badge.text = "RIVALRY ACTIVE"
	_bounty_badge.add_theme_font_size_override("font_size", 11)
	_bounty_badge.add_theme_color_override("font_color", C_AMBER)
	_bounty_panel.add_child(_bounty_badge)

	_locate_veylan_btn = Button.new()
	_locate_veylan_btn.text = "Locate Veylan"
	_locate_veylan_btn.custom_minimum_size = Vector2(124, 30)
	_locate_veylan_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_locate_veylan_btn.add_theme_font_size_override("font_size", 12)
	_apply_button_style(_locate_veylan_btn, C_CARD_ACTIVE, C_CYAN, C_CYAN)
	_locate_veylan_btn.pressed.connect(func() -> void:
		locate_pos_requested.emit(_veylan_pos)
	)
	dos_top_hb.add_child(_locate_veylan_btn)

	var metrics_hb := HBoxContainer.new()
	metrics_hb.add_theme_constant_override("separation", 10)
	dos_vb.add_child(metrics_hb)

	_stage_val_lbl = _make_metric_cell(metrics_hb, "CURRENT STAGE", "OUTPOST PREP", 170)
	_fate_val_lbl = _make_metric_cell(metrics_hb, "FATE POWER", "35", 105)
	_obj_val_lbl = _make_metric_cell(metrics_hb, "NEXT OBJECTIVE", "Preparing at Cinderwatch", 0)
	_eta_val_lbl = _make_metric_cell(metrics_hb, "LIVE ETA", "30.0s", 110)

	# Foresight Clues Feed
	var clues_hdr_hb := HBoxContainer.new()
	clues_hdr_hb.add_theme_constant_override("separation", 8)
	root_vb.add_child(clues_hdr_hb)

	var clues_hdr := Label.new()
	clues_hdr.text = "FORESIGHT CLUES (NEWEST FIRST)"
	clues_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clues_hdr.add_theme_font_size_override("font_size", 11)
	clues_hdr.add_theme_color_override("font_color", C_CYAN)
	clues_hdr_hb.add_child(clues_hdr)

	_clues_count_lbl = Label.new()
	_clues_count_lbl.text = "0 entries"
	_clues_count_lbl.add_theme_font_size_override("font_size", 11)
	_clues_count_lbl.add_theme_color_override("font_color", C_MUTED)
	clues_hdr_hb.add_child(_clues_count_lbl)

	var clues_panel := PanelContainer.new()
	clues_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	clues_panel.add_theme_stylebox_override("panel", _make_style(C_CARD, C_BORDER, 1, 8, 10, 10))
	root_vb.add_child(clues_panel)

	var clues_scroll := ScrollContainer.new()
	clues_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	clues_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	clues_panel.add_child(clues_scroll)

	_clues_vb = VBoxContainer.new()
	_clues_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clues_vb.add_theme_constant_override("separation", 8)
	clues_scroll.add_child(_clues_vb)

	# Unlocked Titles Bar
	var titles_panel := PanelContainer.new()
	titles_panel.add_theme_stylebox_override("panel", _make_style(C_CARD, C_BORDER, 1, 8, 12, 8))
	root_vb.add_child(titles_panel)

	var titles_vb := VBoxContainer.new()
	titles_vb.add_theme_constant_override("separation", 6)
	titles_panel.add_child(titles_vb)

	var titles_hdr := Label.new()
	titles_hdr.text = "UNLOCKED TITLES (CLICK TO EQUIP)"
	titles_hdr.add_theme_font_size_override("font_size", 11)
	titles_hdr.add_theme_color_override("font_color", C_GOLD)
	titles_vb.add_child(titles_hdr)

	_titles_flow = HFlowContainer.new()
	_titles_flow.add_theme_constant_override("h_separation", 8)
	_titles_flow.add_theme_constant_override("v_separation", 6)
	titles_vb.add_child(_titles_flow)


func _sync_rival_dossier(world: SimTypes.WorldState) -> void:
	var rival: SimTypes.RivalState = world.rival
	if rival == null:
		return
	var veylan: SimTypes.Unit = world.units.get(rival.unit_id, null)
	if veylan != null:
		_veylan_pos = veylan.pos
	else:
		_veylan_pos = rival.next_target_pos

	var rank_str: String = veylan.rank if veylan != null else "Awakened"
	_rank_badge.text = "RANK: %s" % rank_str.to_upper()
	var rank_col: Color = C_GOLD if rank_str == "Ascended" else (C_VIOLET if rank_str == "Awakened" else C_MUTED)
	_rank_badge.add_theme_color_override("font_color", rank_col)
	_rank_panel.add_theme_stylebox_override("panel", _make_style(C_BG, rank_col, 1, 4, 8, 3))

	if rival.stage == "DEFEATED" or world.fate_usurped:
		_bounty_badge.text = "DETHRONED"
		_bounty_badge.add_theme_color_override("font_color", C_GOLD)
		_bounty_panel.add_theme_stylebox_override("panel", _make_style(C_BG, C_GOLD, 1, 4, 8, 3))
		_dossier_panel.add_theme_stylebox_override("panel", _make_style(C_CARD, C_GOLD, 1, 8, 14, 12))
	elif rival.bounty_active:
		_bounty_badge.text = "BLOOD BOUNTY ACTIVE"
		_bounty_badge.add_theme_color_override("font_color", C_CRIMSON)
		_bounty_panel.add_theme_stylebox_override("panel", _make_style(C_URGENT_BG, C_CRIMSON, 1, 4, 8, 3))
		_dossier_panel.add_theme_stylebox_override("panel", _make_style(C_URGENT_BG, C_CRIMSON, 1, 8, 14, 12))
	else:
		_bounty_badge.text = "RACING FOR FATE"
		_bounty_badge.add_theme_color_override("font_color", C_AMBER)
		_bounty_panel.add_theme_stylebox_override("panel", _make_style(C_BG, C_AMBER, 1, 4, 8, 3))
		_dossier_panel.add_theme_stylebox_override("panel", _make_style(C_CARD, C_BORDER, 1, 8, 14, 12))

	_stage_val_lbl.text = _format_stage_label(rival.stage)
	_stage_val_lbl.add_theme_color_override("font_color", C_CRIMSON if rival.stage == "HOSTILE_PURSUIT" else C_TEXT)

	_fate_val_lbl.text = "%d  (%d kills)" % [rival.fate_power, rival.kills]
	_fate_val_lbl.add_theme_color_override("font_color", C_GOLD)

	_obj_val_lbl.text = _format_next_objective(world, rival)
	_obj_val_lbl.add_theme_color_override("font_color", C_CYAN if rival.stage != "DEFEATED" else C_EMERALD)

	if rival.stage == "DEFEATED":
		_eta_val_lbl.text = "Dethroned"
		_eta_val_lbl.add_theme_color_override("font_color", C_EMERALD)
	else:
		_eta_val_lbl.text = "%.1fs" % maxf(0.0, rival.eta_seconds)
		_eta_val_lbl.add_theme_color_override("font_color", C_AMBER if rival.eta_seconds <= 15.0 else C_TEXT)

	_locate_veylan_btn.disabled = (veylan == null and rival.next_target_pos == Vector2.ZERO)


func _sync_rumors_list(world: SimTypes.WorldState) -> void:
	var sig_parts: Array[String] = []
	for i in range(world.rumors.size()):
		var rm: SimTypes.RumorEvent = world.rumors[i]
		if rm != null:
			sig_parts.append("%s:%d:%s" % [rm.id, rm.tick, rm.title])
	var sig: String = "|".join(sig_parts)
	if sig == _last_rumors_sig:
		return
	_last_rumors_sig = sig

	_clues_count_lbl.text = "%d entries" % world.rumors.size()

	for c in _clues_vb.get_children():
		_clues_vb.remove_child(c)
		c.queue_free()

	if world.rumors.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No foresight clues recorded yet."
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", C_MUTED)
		_clues_vb.add_child(empty_lbl)
		return

	# Newest first
	for idx in range(world.rumors.size() - 1, -1, -1):
		var rm: SimTypes.RumorEvent = world.rumors[idx]
		if rm == null:
			continue
		var is_urg: bool = rm.urgent or rm.category == "rival"
		var accent: Color = C_CRIMSON if is_urg else C_VIOLET
		var row_bg: Color = C_URGENT_BG if is_urg else C_BG

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_style(row_bg, accent if is_urg else C_BORDER, 1, 6, 12, 8))
		_clues_vb.add_child(card)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		card.add_child(hb)

		var text_vb := VBoxContainer.new()
		text_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_vb.add_theme_constant_override("separation", 3)
		hb.add_child(text_vb)

		var meta_hb := HBoxContainer.new()
		meta_hb.add_theme_constant_override("separation", 8)
		text_vb.add_child(meta_hb)

		var time_lbl := Label.new()
		time_lbl.text = "T+%.0fs" % rm.time_sec
		time_lbl.add_theme_font_size_override("font_size", 10)
		time_lbl.add_theme_color_override("font_color", C_MUTED)
		meta_hb.add_child(time_lbl)

		var cat_lbl := Label.new()
		cat_lbl.text = "URGENT" if rm.urgent else rm.category.to_upper()
		cat_lbl.add_theme_font_size_override("font_size", 10)
		cat_lbl.add_theme_color_override("font_color", accent)
		meta_hb.add_child(cat_lbl)

		if rm.eta_seconds > 0.0:
			var eta_lbl := Label.new()
			eta_lbl.text = "ETA %.0fs" % rm.eta_seconds
			eta_lbl.add_theme_font_size_override("font_size", 10)
			eta_lbl.add_theme_color_override("font_color", C_AMBER)
			meta_hb.add_child(eta_lbl)

		var t_lbl := Label.new()
		t_lbl.text = rm.title
		t_lbl.add_theme_font_size_override("font_size", 13)
		t_lbl.add_theme_color_override("font_color", C_TEXT if not is_urg else C_GOLD)
		text_vb.add_child(t_lbl)

		var d_lbl := Label.new()
		d_lbl.text = rm.detail
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d_lbl.add_theme_font_size_override("font_size", 12)
		d_lbl.add_theme_color_override("font_color", C_MUTED)
		text_vb.add_child(d_lbl)

		var loc_btn := Button.new()
		loc_btn.text = "Locate"
		loc_btn.custom_minimum_size = Vector2(78, 30)
		loc_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		loc_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		loc_btn.add_theme_font_size_override("font_size", 11)
		_apply_button_style(loc_btn, C_CARD, accent, C_TEXT)
		var pos_cap: Vector2 = rm.target_pos
		loc_btn.pressed.connect(func() -> void:
			locate_pos_requested.emit(pos_cap)
		)
		hb.add_child(loc_btn)


func _sync_titles_bar(world: SimTypes.WorldState) -> void:
	var title_strs: Array[String] = []
	for t in world.titles:
		title_strs.append(str(t))
	var sig: String = "|".join(title_strs) + "::" + world.active_title
	if sig == _last_titles_sig:
		return
	_last_titles_sig = sig

	for c in _titles_flow.get_children():
		_titles_flow.remove_child(c)
		c.queue_free()

	for t_str in title_strs:
		var is_active: bool = (t_str == world.active_title)
		var btn := Button.new()
		btn.text = ("★ " + t_str) if is_active else t_str
		btn.custom_minimum_size = Vector2(0, 28)
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_font_size_override("font_size", 11)
		if is_active:
			_apply_button_style(btn, C_CARD_ACTIVE, C_GOLD, C_GOLD)
		else:
			_apply_button_style(btn, C_BG, C_BORDER, C_MUTED)
		var chosen_title: String = t_str
		btn.pressed.connect(func() -> void:
			title_selected.emit(chosen_title)
		)
		_titles_flow.add_child(btn)


func _format_stage_label(stage: String) -> String:
	match stage:
		"OUTPOST_PREP":
			return "Outpost Prep"
		"HUNT_PATROL":
			return "Hunting Wastes"
		"MARCH_CACHE":
			return "Marching to Cache"
		"CLAIM_CACHE":
			return "Claiming Cache"
		"MARCH_RIFT":
			return "Marching to Rift"
		"ATTEMPT_RIFT":
			return "Challenging Rift"
		"HOSTILE_PURSUIT":
			return "HOSTILE PURSUIT"
		"DEFEATED":
			return "Defeated"
		_:
			return stage


func _format_next_objective(world: SimTypes.WorldState, rival: SimTypes.RivalState) -> String:
	match rival.stage:
		"OUTPOST_PREP":
			return "Depart perimeter to hunt Wastes patrols"
		"HUNT_PATROL":
			var target: SimTypes.Unit = world.units.get(rival.next_target_id, null)
			if target != null:
				return "Eliminate %s" % target.name
			return "Hunt Scrap Wastes patrol"
		"MARCH_CACHE", "CLAIM_CACHE":
			return "Seize Hidden Relic Cache (3150, 980)"
		"MARCH_RIFT", "ATTEMPT_RIFT":
			if rival.last_rumor_stage == "RIFT_PATROL":
				return "Patrol Minor Rift perimeter"
			return "Ascend at Minor Rift Gate (3220, 3050)"
		"HOSTILE_PURSUIT":
			var ptarget: SimTypes.Unit = world.units.get(rival.next_target_id, null)
			if ptarget != null:
				return "Track & eliminate %s" % ptarget.name
			return "Hunt player squad"
		"DEFEATED":
			return "None — Fate Usurped"
		_:
			return rival.next_target_id if not rival.next_target_id.is_empty() else "Advancing"


func _make_metric_cell(parent: HBoxContainer, label_txt: String, val_txt: String, min_w: int) -> Label:
	var cell := PanelContainer.new()
	if min_w > 0:
		cell.custom_minimum_size = Vector2(min_w, 0)
	else:
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_theme_stylebox_override("panel", _make_style(C_BG, C_BORDER, 1, 6, 10, 6))
	parent.add_child(cell)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	cell.add_child(vb)

	var k_lbl := Label.new()
	k_lbl.text = label_txt
	k_lbl.add_theme_font_size_override("font_size", 10)
	k_lbl.add_theme_color_override("font_color", C_MUTED)
	vb.add_child(k_lbl)

	var v_lbl := Label.new()
	v_lbl.text = val_txt
	v_lbl.add_theme_font_size_override("font_size", 12)
	v_lbl.add_theme_color_override("font_color", C_TEXT)
	v_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vb.add_child(v_lbl)
	return v_lbl


func _on_close_pressed() -> void:
	visible = false
	closed.emit()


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


func _apply_button_style(btn: Button, bg: Color, border: Color, font_col: Color) -> void:
	var hov_bg := Color(minf(1.0, bg.r + 0.06), minf(1.0, bg.g + 0.06), minf(1.0, bg.b + 0.06), 1.0)
	btn.add_theme_stylebox_override("normal", _make_style(bg, border, 1, 5, 10, 4))
	btn.add_theme_stylebox_override("hover", _make_style(hov_bg, border, 1, 5, 10, 4))
	btn.add_theme_stylebox_override("pressed", _make_style(hov_bg, C_TEXT, 1, 5, 10, 4))
	btn.add_theme_stylebox_override("disabled", _make_style(C_BG, C_BORDER, 1, 5, 10, 4))
	btn.add_theme_stylebox_override("focus", _make_style(hov_bg, border, 1, 5, 10, 4))
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", C_TEXT)
	btn.add_theme_color_override("font_pressed_color", C_TEXT)
	btn.add_theme_color_override("font_disabled_color", C_MUTED)
