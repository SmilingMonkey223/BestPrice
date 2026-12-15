class_name OutpostModal
extends Control

signal recruit_requested()
signal trade_requested(action: String, item_id: String)
signal closed()

const C_BACKDROP := Color(0.03, 0.04, 0.06, 0.80)
const C_BG := Color("#111419")
const C_CARD := Color("#181C23")
const C_CARD_ACTIVE := Color("#1C2430")
const C_SAFE_BG := Color("#12221B")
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
var _last_squad_sig: String = ""
var _last_inv_sig: String = ""
var _med_rows: Dictionary = {}

var _res_scrap_lbl: Label = null
var _res_alloy_lbl: Label = null
var _res_essence_lbl: Label = null

var _squad_cap_lbl: Label = null
var _recruit_desc_lbl: Label = null
var _recruit_btn: Button = null

var _med_vb: VBoxContainer = null

var _buy_alloys_btn: Button = null
var _buy_essence_btn: Button = null
var _sell_alloys_btn: Button = null
var _sell_list_vb: VBoxContainer = null


func _ready() -> void:
	_ensure_ui()


func sync_state(sim: Simulation) -> void:
	_ensure_ui()
	if sim == null or sim.world == null:
		return
	var world: SimTypes.WorldState = sim.world

	var scrap: int = int(world.resources.get("scrap", 0))
	var alloys: int = int(world.resources.get("alloys", 0))
	var essence: int = int(world.resources.get("essence_shards", 0))

	_res_scrap_lbl.text = "Scrap %d" % scrap
	_res_alloy_lbl.text = "Alloys %d" % alloys
	_res_essence_lbl.text = "Essence %d" % essence

	_sync_recruit(world, scrap)
	_sync_medical_bay(world)
	_sync_trader(world, scrap, alloys)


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
	panel.custom_minimum_size = Vector2(860, 540)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _make_style(C_BG, C_BORDER, 1, 10, 20, 16))
	center.add_child(panel)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 10)
	panel.add_child(root_vb)

	# Header
	var hdr_hb := HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 10)
	root_vb.add_child(hdr_hb)

	var title_lbl := Label.new()
	title_lbl.text = "CINDERWATCH ASH-OUTPOST [T]"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 20)
	title_lbl.add_theme_color_override("font_color", C_EMERALD)
	hdr_hb.add_child(title_lbl)

	_res_scrap_lbl = _make_resource_pill(hdr_hb, "Scrap 0", C_AMBER)
	_res_alloy_lbl = _make_resource_pill(hdr_hb, "Alloys 0", C_TEXT)
	_res_essence_lbl = _make_resource_pill(hdr_hb, "Essence 0", C_CYAN)

	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.tooltip_text = "Close Outpost Hub [T / Esc]"
	close_btn.custom_minimum_size = Vector2(32, 30)
	close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_apply_button_style(close_btn, C_CARD, C_BORDER, C_TEXT)
	close_btn.pressed.connect(_on_close_pressed)
	hdr_hb.add_child(close_btn)

	root_vb.add_child(_make_divider())

	# 2-Column Body
	var body_hb := HBoxContainer.new()
	body_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hb.add_theme_constant_override("separation", 14)
	root_vb.add_child(body_hb)

	# Left Column: Recruit Quarter + Medical Bay
	var left_vb := VBoxContainer.new()
	left_vb.custom_minimum_size = Vector2(396, 0)
	left_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_vb.add_theme_constant_override("separation", 12)
	body_hb.add_child(left_vb)

	# Recruit Quarter
	var rec_panel := PanelContainer.new()
	rec_panel.add_theme_stylebox_override("panel", _make_style(C_CARD, C_BORDER, 1, 8, 14, 12))
	left_vb.add_child(rec_panel)

	var rec_vb := VBoxContainer.new()
	rec_vb.add_theme_constant_override("separation", 8)
	rec_panel.add_child(rec_vb)

	var rec_top := HBoxContainer.new()
	rec_vb.add_child(rec_top)

	var rec_hdr := Label.new()
	rec_hdr.text = "RECRUIT QUARTER"
	rec_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rec_hdr.add_theme_font_size_override("font_size", 11)
	rec_hdr.add_theme_color_override("font_color", C_AMBER)
	rec_top.add_child(rec_hdr)

	_squad_cap_lbl = Label.new()
	_squad_cap_lbl.text = "Squad 1 / 3"
	_squad_cap_lbl.add_theme_font_size_override("font_size", 11)
	_squad_cap_lbl.add_theme_color_override("font_color", C_MUTED)
	rec_top.add_child(_squad_cap_lbl)

	var k_name := Label.new()
	k_name.text = "Kaelen, Rust-Slinger"
	k_name.add_theme_font_size_override("font_size", 15)
	k_name.add_theme_color_override("font_color", C_TEXT)
	rec_vb.add_child(k_name)

	_recruit_desc_lbl = Label.new()
	_recruit_desc_lbl.text = "Rail-Carbine · Iron Oath · Cost 45 Scrap\nSteadfast ranged marksman with +25% damage mitigation."
	_recruit_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_recruit_desc_lbl.add_theme_font_size_override("font_size", 12)
	_recruit_desc_lbl.add_theme_color_override("font_color", C_MUTED)
	rec_vb.add_child(_recruit_desc_lbl)

	_recruit_btn = Button.new()
	_recruit_btn.text = "Recruit Kaelen (45 Scrap)"
	_recruit_btn.custom_minimum_size = Vector2(0, 36)
	_recruit_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_recruit_btn.add_theme_font_size_override("font_size", 12)
	_apply_cta_style(_recruit_btn, C_AMBER)
	_recruit_btn.pressed.connect(func() -> void:
		recruit_requested.emit()
	)
	rec_vb.add_child(_recruit_btn)

	# Medical Bay
	var med_panel := PanelContainer.new()
	med_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	med_panel.add_theme_stylebox_override("panel", _make_style(C_CARD, C_BORDER, 1, 8, 14, 12))
	left_vb.add_child(med_panel)

	var med_outer_vb := VBoxContainer.new()
	med_outer_vb.add_theme_constant_override("separation", 8)
	med_panel.add_child(med_outer_vb)

	var med_hdr_hb := HBoxContainer.new()
	med_outer_vb.add_child(med_hdr_hb)

	var med_hdr := Label.new()
	med_hdr.text = "MEDICAL BAY"
	med_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	med_hdr.add_theme_font_size_override("font_size", 11)
	med_hdr.add_theme_color_override("font_color", C_EMERALD)
	med_hdr_hb.add_child(med_hdr)

	var med_sub := Label.new()
	med_sub.text = "4x Regen & Bleed Clotting inside Radius"
	med_sub.add_theme_font_size_override("font_size", 10)
	med_sub.add_theme_color_override("font_color", C_MUTED)
	med_hdr_hb.add_child(med_sub)

	var med_scroll := ScrollContainer.new()
	med_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	med_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	med_outer_vb.add_child(med_scroll)

	_med_vb = VBoxContainer.new()
	_med_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_med_vb.add_theme_constant_override("separation", 8)
	med_scroll.add_child(_med_vb)

	# Right Column: Scrap Trader
	var tr_panel := PanelContainer.new()
	tr_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tr_panel.add_theme_stylebox_override("panel", _make_style(C_CARD, C_BORDER, 1, 8, 14, 12))
	body_hb.add_child(tr_panel)

	var tr_vb := VBoxContainer.new()
	tr_vb.add_theme_constant_override("separation", 8)
	tr_panel.add_child(tr_vb)

	var tr_hdr := Label.new()
	tr_hdr.text = "SCRAP TRADER · BARTER EXCHANGE"
	tr_hdr.add_theme_font_size_override("font_size", 11)
	tr_hdr.add_theme_color_override("font_color", C_CYAN)
	tr_vb.add_child(tr_hdr)

	_buy_alloys_btn = _make_exchange_button("20 Scrap  ->  4 Alloys", C_AMBER)
	_buy_alloys_btn.pressed.connect(func() -> void: trade_requested.emit("buy_alloys", ""))
	tr_vb.add_child(_buy_alloys_btn)

	_buy_essence_btn = _make_exchange_button("25 Scrap  ->  10 Essence Shards", C_CYAN)
	_buy_essence_btn.pressed.connect(func() -> void: trade_requested.emit("buy_essence", ""))
	tr_vb.add_child(_buy_essence_btn)

	_sell_alloys_btn = _make_exchange_button("3 Alloys  ->  14 Scrap", C_GOLD)
	_sell_alloys_btn.pressed.connect(func() -> void: trade_requested.emit("sell_alloys", ""))
	tr_vb.add_child(_sell_alloys_btn)

	tr_vb.add_child(_make_divider())

	var sell_hdr := Label.new()
	sell_hdr.text = "SELLABLE INVENTORY"
	sell_hdr.add_theme_font_size_override("font_size", 11)
	sell_hdr.add_theme_color_override("font_color", C_MUTED)
	tr_vb.add_child(sell_hdr)

	var sell_scroll := ScrollContainer.new()
	sell_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sell_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tr_vb.add_child(sell_scroll)

	_sell_list_vb = VBoxContainer.new()
	_sell_list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sell_list_vb.add_theme_constant_override("separation", 6)
	sell_scroll.add_child(_sell_list_vb)


func _sync_recruit(world: SimTypes.WorldState, scrap: int) -> void:
	var hired: bool = bool(world.outpost.get("recruit_hired", false))
	var cost: int = int(world.outpost.get("recruit_cost", 45))
	var squad_count: int = world.squad_ids.size()
	var squad_full: bool = squad_count >= SimTypes.MAX_SQUAD_M1

	_squad_cap_lbl.text = "Squad %d / %d" % [squad_count, SimTypes.MAX_SQUAD_M1]
	_recruit_desc_lbl.text = "Rail-Carbine · Iron Oath · Cost %d Scrap\nSteadfast ranged marksman with +25%% damage mitigation." % cost

	if hired:
		_recruit_btn.text = "Hired"
		_recruit_btn.disabled = true
	elif squad_full:
		_recruit_btn.text = "Squad Full"
		_recruit_btn.disabled = true
	else:
		_recruit_btn.text = "Recruit Kaelen (%d Scrap)" % cost
		_recruit_btn.disabled = (scrap < cost)


func _sync_medical_bay(world: SimTypes.WorldState) -> void:
	var sq_sig: String = "|".join(world.squad_ids)
	if sq_sig != _last_squad_sig:
		_last_squad_sig = sq_sig
		_med_rows.clear()
		for c in _med_vb.get_children():
			_med_vb.remove_child(c)
			c.queue_free()

		for sid in world.squad_ids:
			var uid: String = str(sid)
			var u: SimTypes.Unit = world.units.get(uid, null)
			if u == null:
				continue
			var card := PanelContainer.new()
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.add_theme_stylebox_override("panel", _make_style(C_BG, C_BORDER, 1, 6, 10, 8))
			_med_vb.add_child(card)

			var vb := VBoxContainer.new()
			vb.add_theme_constant_override("separation", 4)
			card.add_child(vb)

			var top := HBoxContainer.new()
			top.add_theme_constant_override("separation", 6)
			vb.add_child(top)

			var name_lbl := Label.new()
			name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_lbl.add_theme_font_size_override("font_size", 12)
			name_lbl.add_theme_color_override("font_color", C_TEXT)
			name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			top.add_child(name_lbl)

			var heal_badge := Label.new()
			heal_badge.add_theme_font_size_override("font_size", 10)
			top.add_child(heal_badge)

			var bar_hb := HBoxContainer.new()
			bar_hb.add_theme_constant_override("separation", 8)
			vb.add_child(bar_hb)

			var hp_bar := ProgressBar.new()
			hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hp_bar.custom_minimum_size = Vector2(0, 8)
			hp_bar.show_percentage = false
			hp_bar.add_theme_stylebox_override("background", _make_style(C_CARD, C_BORDER, 1, 3, 0, 0))
			hp_bar.add_theme_stylebox_override("fill", _make_style(C_EMERALD, C_EMERALD, 0, 3, 0, 0))
			bar_hb.add_child(hp_bar)

			var hp_lbl := Label.new()
			hp_lbl.custom_minimum_size = Vector2(82, 0)
			hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			hp_lbl.add_theme_font_size_override("font_size", 10)
			hp_lbl.add_theme_color_override("font_color", C_MUTED)
			bar_hb.add_child(hp_lbl)

			var detail_lbl := Label.new()
			detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			detail_lbl.add_theme_font_size_override("font_size", 10)
			detail_lbl.add_theme_color_override("font_color", C_MUTED)
			vb.add_child(detail_lbl)

			_med_rows[uid] = {
				"panel": card,
				"name_lbl": name_lbl,
				"heal_badge": heal_badge,
				"hp_bar": hp_bar,
				"hp_lbl": hp_lbl,
				"detail_lbl": detail_lbl,
			}

	for sid in world.squad_ids:
		var uid: String = str(sid)
		if not _med_rows.has(uid):
			continue
		var u: SimTypes.Unit = world.units.get(uid, null)
		if u == null:
			continue
		var row: Dictionary = _med_rows[uid]
		var rp: PanelContainer = row["panel"]
		var nl: Label = row["name_lbl"]
		var hb: Label = row["heal_badge"]
		var bar: ProgressBar = row["hp_bar"]
		var hl: Label = row["hp_lbl"]
		var dl: Label = row["detail_lbl"]

		var total_hp: float = u.total_hp()
		var max_hp: float = u.total_max_hp()
		bar.max_value = max_hp
		bar.value = total_hp
		hl.text = "%.0f / %.0f" % [total_hp, max_hp]
		nl.text = "%s (%s)" % [u.name, u.status]

		var injured: int = 0
		var crippled: int = 0
		var bleed_total: float = 0.0
		for lk in SimTypes.LIMB_KEYS:
			if u.limbs.has(lk):
				var ls: SimTypes.LimbState = u.limbs[lk]
				if ls.hp < ls.max_hp - 0.5:
					injured += 1
				if ls.crippled or ls.hp <= 0.0:
					crippled += 1
				bleed_total += ls.bleed_rate

		if u.status == "DEAD":
			rp.add_theme_stylebox_override("panel", _make_style(C_BG, C_CRIMSON, 1, 6, 10, 8))
			hb.text = "DECEASED"
			hb.add_theme_color_override("font_color", C_CRIMSON)
			dl.text = "Vital limbs lost."
			dl.add_theme_color_override("font_color", C_CRIMSON)
		elif u.in_outpost:
			rp.add_theme_stylebox_override("panel", _make_style(C_SAFE_BG, Color(C_EMERALD.r, C_EMERALD.g, C_EMERALD.b, 0.55), 1, 6, 10, 8))
			hb.text = "FAST HEAL · CLOTTED"
			hb.add_theme_color_override("font_color", C_EMERALD)
			if u.status == "KO":
				dl.text = "Inside Cinderwatch: KO stabilizing (%.1fs) · Bleeds clotted" % u.ko_timer
			elif injured > 0 or crippled > 0:
				var limb_word: String = "limb" if injured == 1 else "limbs"
				dl.text = "Inside Cinderwatch: Treating %d wounded %s (%d crippled) · Bleed 0.0/s" % [injured, limb_word, crippled]
			else:
				dl.text = "Inside Cinderwatch: Full combat readiness · Bleed clotted"
			dl.add_theme_color_override("font_color", C_EMERALD)
		else:
			rp.add_theme_stylebox_override("panel", _make_style(C_BG, C_BORDER, 1, 6, 10, 8))
			hb.text = "OUTSIDE PERIMETER"
			hb.add_theme_color_override("font_color", C_AMBER)
			var status_parts: Array[String] = []
			if u.status == "KO":
				status_parts.append("KO %.1fs" % u.ko_timer)
			if bleed_total > 0.01:
				status_parts.append("Bleed %.1f/s" % bleed_total)
			if crippled > 0:
				status_parts.append("%d crippled" % crippled)
			if injured > 0:
				status_parts.append("%d wounded" % injured)
			if status_parts.is_empty():
				dl.text = "Outside Cinderwatch · All 7 limbs healthy"
				dl.add_theme_color_override("font_color", C_MUTED)
			else:
				dl.text = "Return to Outpost: " + " · ".join(status_parts)
				dl.add_theme_color_override("font_color", C_CRIMSON if bleed_total > 0.01 or crippled > 0 else C_AMBER)


func _sync_trader(world: SimTypes.WorldState, scrap: int, alloys: int) -> void:
	_buy_alloys_btn.disabled = (scrap < 20)
	_buy_essence_btn.disabled = (scrap < 25)
	_sell_alloys_btn.disabled = (alloys < 3)

	var sig_parts: Array[String] = []
	for it in world.inventory:
		if it != null:
			sig_parts.append("%s:%s:%s:%d" % [it.id, it.name, it.rarity, it.value_scrap])
	var sig: String = "|".join(sig_parts)
	if sig == _last_inv_sig:
		return
	_last_inv_sig = sig

	for c in _sell_list_vb.get_children():
		_sell_list_vb.remove_child(c)
		c.queue_free()

	if world.inventory.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No unequipped gear to sell."
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", C_MUTED)
		_sell_list_vb.add_child(empty_lbl)
		return

	for i in range(world.inventory.size() - 1, -1, -1):
		var it: SimTypes.ItemInstance = world.inventory[i]
		if it == null:
			continue
		var rcol: Color = _rarity_color(it.rarity)

		var row := PanelContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_stylebox_override("panel", _make_style(C_BG, C_BORDER, 1, 5, 10, 6))
		_sell_list_vb.add_child(row)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		row.add_child(hb)

		var info_lbl := Label.new()
		info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_lbl.text = "[%s] %s (%s)" % [it.rarity.left(3).to_upper(), it.name, it.slot]
		info_lbl.add_theme_font_size_override("font_size", 11)
		info_lbl.add_theme_color_override("font_color", rcol if it.rarity != "Common" else C_TEXT)
		info_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		info_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hb.add_child(info_lbl)

		var sell_btn := Button.new()
		sell_btn.text = "Sell (+%d Scrap)" % maxi(0, it.value_scrap)
		sell_btn.custom_minimum_size = Vector2(114, 26)
		sell_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		sell_btn.add_theme_font_size_override("font_size", 11)
		_apply_button_style(sell_btn, C_CARD, C_AMBER, C_AMBER)
		var iid: String = it.id
		sell_btn.pressed.connect(func() -> void:
			trade_requested.emit("sell_item", iid)
		)
		hb.add_child(sell_btn)


func _rarity_color(rarity: String) -> Color:
	match rarity:
		"Uncommon":
			return C_EMERALD
		"Rare":
			return C_CYAN
		"Epic":
			return C_VIOLET
		"Legendary":
			return C_AMBER
		"Mythic":
			return C_GOLD
		_:
			return C_MUTED


func _make_exchange_button(text_str: String, accent: Color) -> Button:
	var btn := Button.new()
	btn.text = text_str
	btn.custom_minimum_size = Vector2(0, 34)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 12)
	_apply_button_style(btn, C_BG, accent, accent)
	return btn


func _make_resource_pill(parent: HBoxContainer, text_str: String, col: Color) -> Label:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _make_style(C_CARD, C_BORDER, 1, 5, 8, 4))
	parent.add_child(p)
	var l := Label.new()
	l.text = text_str
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", col)
	p.add_child(l)
	return l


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


func _apply_cta_style(btn: Button, accent: Color) -> void:
	var hov := Color(minf(1.0, accent.r + 0.08), minf(1.0, accent.g + 0.08), minf(1.0, accent.b + 0.08), 1.0)
	var prs := Color(maxf(0.0, accent.r - 0.08), maxf(0.0, accent.g - 0.08), maxf(0.0, accent.b - 0.08), 1.0)
	btn.add_theme_stylebox_override("normal", _make_style(accent, accent, 1, 6, 12, 6))
	btn.add_theme_stylebox_override("hover", _make_style(hov, hov, 1, 6, 12, 6))
	btn.add_theme_stylebox_override("pressed", _make_style(prs, prs, 1, 6, 12, 6))
	btn.add_theme_stylebox_override("disabled", _make_style(C_BG, C_BORDER, 1, 6, 12, 6))
	btn.add_theme_stylebox_override("focus", _make_style(hov, C_TEXT, 1, 6, 12, 6))
	btn.add_theme_color_override("font_color", C_BG)
	btn.add_theme_color_override("font_hover_color", C_BG)
	btn.add_theme_color_override("font_pressed_color", C_BG)
	btn.add_theme_color_override("font_disabled_color", C_MUTED)
