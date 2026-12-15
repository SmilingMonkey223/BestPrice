class_name ForgeModal
extends Control

signal craft_requested(crafter_id: String, recipe_id: String, use_rift_core: bool, custom_name: String)
signal equip_requested(unit_id: String, item_id: String)
signal socket_requested(item_id: String, rune_id: String)
signal rename_requested(item_id: String, new_name: String)
signal closed()

const C_BACKDROP := Color(0.03, 0.04, 0.06, 0.80)
const C_BG := Color("#111419")
const C_CARD := Color("#181C23")
const C_CARD_ACTIVE := Color("#1C2430")
const C_EGO_BG := Color("#231D12")
const C_BORDER := Color("#2B313D")
const C_TEXT := Color("#E8ECF2")
const C_MUTED := Color("#8B94A6")
const C_AMBER := Color("#E58A3C")
const C_CYAN := Color("#4DC9D6")
const C_VIOLET := Color("#9B6BFF")
const C_CRIMSON := Color("#E05252")
const C_GOLD := Color("#E8B84A")
const C_EMERALD := Color("#46C980")

const RUNE_ORDER: Array[String] = ["ember_weave", "phase_weave", "siphon_weave"]
const FALLBACK_RUNES: Dictionary = {
	"ember_weave": {"name": "Ember-Weave", "desc": "+3.5 DMG, +1.2 Bleed (10 Ess)"},
	"phase_weave": {"name": "Phase-Weave", "desc": "+10% AP, -8% CD, +12px (10 Ess)"},
	"siphon_weave": {"name": "Siphon-Weave", "desc": "+12% Spell, +2.0 ARM (10 Ess)"},
}

var _built: bool = false
var _selected_recipe_id: String = "craft_monoblade"
var _active_unit_id: String = "hero_1"
var _last_passed_unit_id: String = ""
var _inspected_item_id: String = ""
var _last_highlight_item_id: String = ""
var _last_rename_item_id: String = ""
var _last_inv_sig: String = ""
var _last_equipped_sig: String = ""

# Header widgets
var _crafter_lbl: Label = null
var _res_scrap_lbl: Label = null
var _res_alloy_lbl: Label = null
var _res_essence_lbl: Label = null
var _res_core_lbl: Label = null

# Left column (Recipes)
var _recipe_list_vb: VBoxContainer = null
var _recipe_rows: Dictionary = {}

# Center column (Config & Odds)
var _cfg_title_lbl: Label = null
var _cfg_slot_lbl: Label = null
var _cfg_desc_lbl: Label = null
var _cfg_cost_lbl: Label = null
var _odds_bars: Dictionary = {}
var _odds_pcts: Dictionary = {}
var _rift_core_cb: CheckBox = null
var _cores_avail_lbl: Label = null
var _custom_name_edit: LineEdit = null
var _forge_btn: Button = null
var _forge_hint_lbl: Label = null

# Right column (Equipped + Inspected Item + Inventory)
var _unit_switch_hb: HBoxContainer = null
var _equipped_hb: HBoxContainer = null
var _item_empty_lbl: Label = null
var _item_content_vb: VBoxContainer = null
var _item_name_lbl: Label = null
var _item_rarity_badge: Label = null
var _item_rarity_panel: PanelContainer = null
var _item_slot_lbl: Label = null
var _ego_banner: PanelContainer = null
var _ego_title_lbl: Label = null
var _ego_desc_lbl: Label = null
var _stat_pills: Dictionary = {}
var _affix_lbl: Label = null
var _rename_hb: HBoxContainer = null
var _rename_edit: LineEdit = null
var _rename_btn: Button = null
var _rune_status_lbl: Label = null
var _rune_btns: Dictionary = {}
var _equip_btn: Button = null
var _inv_list_vb: VBoxContainer = null

var _cached_sim: Simulation = null


func _ready() -> void:
	_ensure_ui()


func sync_state(sim: Simulation, selected_unit_id: String, highlight_item_id: String = "") -> void:
	_ensure_ui()
	_cached_sim = sim
	if sim == null or sim.world == null:
		return
	var world: SimTypes.WorldState = sim.world

	# Resolve crafter / selected unit
	if not selected_unit_id.is_empty() and selected_unit_id != _last_passed_unit_id:
		if world.units.has(selected_unit_id) and world.squad_ids.has(selected_unit_id):
			_active_unit_id = selected_unit_id
		_last_passed_unit_id = selected_unit_id
	if _active_unit_id.is_empty() or not world.units.has(_active_unit_id) or not world.squad_ids.has(_active_unit_id):
		if not selected_unit_id.is_empty() and world.units.has(selected_unit_id):
			_active_unit_id = selected_unit_id
		elif world.units.has("hero_1"):
			_active_unit_id = "hero_1"
		elif not world.squad_ids.is_empty():
			_active_unit_id = str(world.squad_ids[0])

	var crafter: SimTypes.Unit = world.units.get(_active_unit_id, null)

	# Highlight newly crafted item if requested
	if not highlight_item_id.is_empty() and highlight_item_id != _last_highlight_item_id:
		_inspected_item_id = highlight_item_id
		_last_highlight_item_id = highlight_item_id

	# Header resources + crafter
	var scrap: int = int(world.resources.get("scrap", 0))
	var alloys: int = int(world.resources.get("alloys", 0))
	var essence: int = int(world.resources.get("essence_shards", 0))
	var cores: int = int(world.resources.get("rift_cores", 0))

	if crafter != null:
		var sm: float = float(crafter.stats.get("smithing", 5.0))
		_crafter_lbl.text = "Crafter: %s  ·  Smithing %.1f  ·  %s" % [crafter.name, sm, crafter.status]
		_crafter_lbl.add_theme_color_override("font_color", C_CYAN if crafter.status == "ACTIVE" else C_CRIMSON)
	else:
		_crafter_lbl.text = "No active crafter"
		_crafter_lbl.add_theme_color_override("font_color", C_CRIMSON)

	_res_scrap_lbl.text = "Scrap %d" % scrap
	_res_alloy_lbl.text = "Alloys %d" % alloys
	_res_essence_lbl.text = "Essence %d" % essence
	_res_core_lbl.text = "Rift Cores %d" % cores

	# Left column recipes
	_sync_recipes(sim, scrap, alloys, essence)

	# Center configurator & rarity odds
	_sync_configurator(sim, crafter, scrap, alloys, essence, cores)

	# Right column unit switch & equipped slots & inspected item & inventory
	_sync_equipped_strip(world, crafter)
	_sync_inventory_list(world, crafter)
	_sync_inspected_item(sim, world, crafter, essence)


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
	panel.custom_minimum_size = Vector2(1020, 590)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _make_style(C_BG, C_BORDER, 1, 10, 18, 14))
	center.add_child(panel)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 10)
	panel.add_child(root_vb)

	# Header
	var hdr_hb := HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 12)
	root_vb.add_child(hdr_hb)

	var title_lbl := Label.new()
	title_lbl.text = "ARC-FORGE [F]"
	title_lbl.add_theme_font_size_override("font_size", 20)
	title_lbl.add_theme_color_override("font_color", C_AMBER)
	hdr_hb.add_child(title_lbl)

	_crafter_lbl = Label.new()
	_crafter_lbl.text = "Crafter: --  ·  Smithing 5.0"
	_crafter_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_crafter_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_crafter_lbl.add_theme_font_size_override("font_size", 13)
	_crafter_lbl.add_theme_color_override("font_color", C_CYAN)
	_crafter_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hdr_hb.add_child(_crafter_lbl)

	var res_box := HBoxContainer.new()
	res_box.add_theme_constant_override("separation", 10)
	hdr_hb.add_child(res_box)

	_res_scrap_lbl = _make_resource_pill(res_box, "Scrap 0", C_AMBER)
	_res_alloy_lbl = _make_resource_pill(res_box, "Alloys 0", C_TEXT)
	_res_essence_lbl = _make_resource_pill(res_box, "Essence 0", C_CYAN)
	_res_core_lbl = _make_resource_pill(res_box, "Rift Cores 0", C_VIOLET)

	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.tooltip_text = "Close Arc-Forge [F / Esc]"
	close_btn.custom_minimum_size = Vector2(32, 30)
	close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_apply_button_style(close_btn, C_CARD, C_BORDER, C_TEXT)
	close_btn.pressed.connect(_on_close_pressed)
	hdr_hb.add_child(close_btn)

	root_vb.add_child(_make_divider())

	# 3-Column Body
	var cols_hb := HBoxContainer.new()
	cols_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols_hb.add_theme_constant_override("separation", 12)
	root_vb.add_child(cols_hb)

	# --- Column 1: Recipes ---
	var col_recipes := PanelContainer.new()
	col_recipes.custom_minimum_size = Vector2(276, 0)
	col_recipes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col_recipes.add_theme_stylebox_override("panel", _make_style(C_CARD, C_BORDER, 1, 8, 12, 10))
	cols_hb.add_child(col_recipes)

	var rec_vb := VBoxContainer.new()
	rec_vb.add_theme_constant_override("separation", 8)
	col_recipes.add_child(rec_vb)

	var rec_hdr := Label.new()
	rec_hdr.text = "SCHEMATICS & RECIPES"
	rec_hdr.add_theme_font_size_override("font_size", 11)
	rec_hdr.add_theme_color_override("font_color", C_MUTED)
	rec_vb.add_child(rec_hdr)

	var rec_scroll := ScrollContainer.new()
	rec_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rec_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rec_vb.add_child(rec_scroll)

	_recipe_list_vb = VBoxContainer.new()
	_recipe_list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_recipe_list_vb.add_theme_constant_override("separation", 6)
	rec_scroll.add_child(_recipe_list_vb)

	# --- Column 2: Forge Configurator ---
	var col_cfg := PanelContainer.new()
	col_cfg.custom_minimum_size = Vector2(310, 0)
	col_cfg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col_cfg.add_theme_stylebox_override("panel", _make_style(C_CARD, C_BORDER, 1, 8, 14, 12))
	cols_hb.add_child(col_cfg)

	var cfg_vb := VBoxContainer.new()
	cfg_vb.add_theme_constant_override("separation", 8)
	col_cfg.add_child(cfg_vb)

	var cfg_hdr := Label.new()
	cfg_hdr.text = "FORGE CONFIGURATOR"
	cfg_hdr.add_theme_font_size_override("font_size", 11)
	cfg_hdr.add_theme_color_override("font_color", C_MUTED)
	cfg_vb.add_child(cfg_hdr)

	var title_slot_hb := HBoxContainer.new()
	title_slot_hb.add_theme_constant_override("separation", 8)
	cfg_vb.add_child(title_slot_hb)

	_cfg_title_lbl = Label.new()
	_cfg_title_lbl.text = "Forge Monoblade"
	_cfg_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cfg_title_lbl.add_theme_font_size_override("font_size", 16)
	_cfg_title_lbl.add_theme_color_override("font_color", C_TEXT)
	_cfg_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_slot_hb.add_child(_cfg_title_lbl)

	_cfg_slot_lbl = Label.new()
	_cfg_slot_lbl.text = "WEAPON"
	_cfg_slot_lbl.add_theme_font_size_override("font_size", 11)
	_cfg_slot_lbl.add_theme_color_override("font_color", C_AMBER)
	title_slot_hb.add_child(_cfg_slot_lbl)

	_cfg_desc_lbl = Label.new()
	_cfg_desc_lbl.text = "Select a schematic to configure forging parameters."
	_cfg_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cfg_desc_lbl.custom_minimum_size = Vector2(0, 38)
	_cfg_desc_lbl.add_theme_font_size_override("font_size", 12)
	_cfg_desc_lbl.add_theme_color_override("font_color", C_MUTED)
	cfg_vb.add_child(_cfg_desc_lbl)

	_cfg_cost_lbl = Label.new()
	_cfg_cost_lbl.text = "Cost: 25 Scrap · 3 Alloys"
	_cfg_cost_lbl.add_theme_font_size_override("font_size", 12)
	_cfg_cost_lbl.add_theme_color_override("font_color", C_AMBER)
	cfg_vb.add_child(_cfg_cost_lbl)

	cfg_vb.add_child(_make_divider())

	var odds_hdr := Label.new()
	odds_hdr.text = "LIVE RARITY PROBABILITY"
	odds_hdr.add_theme_font_size_override("font_size", 11)
	odds_hdr.add_theme_color_override("font_color", C_CYAN)
	cfg_vb.add_child(odds_hdr)

	var odds_vb := VBoxContainer.new()
	odds_vb.add_theme_constant_override("separation", 5)
	cfg_vb.add_child(odds_vb)

	for r_name in SimTypes.RARITIES:
		var r_col: Color = _rarity_color(r_name)
		var row_hb := HBoxContainer.new()
		row_hb.add_theme_constant_override("separation", 8)
		odds_vb.add_child(row_hb)

		var r_lbl := Label.new()
		r_lbl.text = r_name
		r_lbl.custom_minimum_size = Vector2(76, 0)
		r_lbl.add_theme_font_size_override("font_size", 11)
		r_lbl.add_theme_color_override("font_color", r_col)
		row_hb.add_child(r_lbl)

		var bar := ProgressBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size = Vector2(0, 10)
		bar.min_value = 0.0
		bar.max_value = 100.0
		bar.value = 0.0
		bar.show_percentage = false
		bar.add_theme_stylebox_override("background", _make_style(C_BG, C_BORDER, 1, 3, 0, 0))
		bar.add_theme_stylebox_override("fill", _make_style(r_col, r_col, 0, 3, 0, 0))
		row_hb.add_child(bar)
		_odds_bars[r_name] = bar

		var pct_lbl := Label.new()
		pct_lbl.text = "0.0%"
		pct_lbl.custom_minimum_size = Vector2(46, 0)
		pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pct_lbl.add_theme_font_size_override("font_size", 11)
		pct_lbl.add_theme_color_override("font_color", C_TEXT)
		row_hb.add_child(pct_lbl)
		_odds_pcts[r_name] = pct_lbl

	cfg_vb.add_child(_make_divider())

	_rift_core_cb = CheckBox.new()
	_rift_core_cb.text = "Infuse Rift Core (Epic+ / Mythic & Ego Chase)"
	_rift_core_cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rift_core_cb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_rift_core_cb.add_theme_font_size_override("font_size", 11)
	_apply_checkbox_style(_rift_core_cb)
	_rift_core_cb.toggled.connect(func(_pressed: bool) -> void:
		if _cached_sim != null:
			sync_state(_cached_sim, _active_unit_id)
	)
	cfg_vb.add_child(_rift_core_cb)

	_cores_avail_lbl = Label.new()
	_cores_avail_lbl.text = "Available Rift Cores: 0"
	_cores_avail_lbl.add_theme_font_size_override("font_size", 11)
	_cores_avail_lbl.add_theme_color_override("font_color", C_VIOLET)
	cfg_vb.add_child(_cores_avail_lbl)

	var cname_lbl := Label.new()
	cname_lbl.text = "Custom Name (Rare+)"
	cname_lbl.add_theme_font_size_override("font_size", 11)
	cname_lbl.add_theme_color_override("font_color", C_MUTED)
	cfg_vb.add_child(cname_lbl)

	_custom_name_edit = LineEdit.new()
	_custom_name_edit.placeholder_text = "Optional heirloom name..."
	_custom_name_edit.max_length = 32
	_custom_name_edit.custom_minimum_size = Vector2(0, 32)
	_apply_line_edit_style(_custom_name_edit)
	_custom_name_edit.text_submitted.connect(func(_t: String) -> void:
		if _custom_name_edit.is_inside_tree():
			_custom_name_edit.release_focus()
	)
	cfg_vb.add_child(_custom_name_edit)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cfg_vb.add_child(spacer)

	_forge_hint_lbl = Label.new()
	_forge_hint_lbl.text = ""
	_forge_hint_lbl.add_theme_font_size_override("font_size", 11)
	_forge_hint_lbl.add_theme_color_override("font_color", C_CRIMSON)
	_forge_hint_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	cfg_vb.add_child(_forge_hint_lbl)

	_forge_btn = Button.new()
	_forge_btn.text = "FORGE ITEM"
	_forge_btn.custom_minimum_size = Vector2(0, 40)
	_forge_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_forge_btn.add_theme_font_size_override("font_size", 13)
	_apply_cta_style(_forge_btn, C_AMBER)
	_forge_btn.pressed.connect(_on_forge_pressed)
	cfg_vb.add_child(_forge_btn)

	# --- Column 3: Forged Item & Inventory ---
	var col_inv := PanelContainer.new()
	col_inv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_inv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col_inv.add_theme_stylebox_override("panel", _make_style(C_CARD, C_BORDER, 1, 8, 12, 10))
	cols_hb.add_child(col_inv)

	var right_vb := VBoxContainer.new()
	right_vb.add_theme_constant_override("separation", 6)
	col_inv.add_child(right_vb)

	# Squad Crafter/Equip Target & Equipped Slot Summary
	_unit_switch_hb = HBoxContainer.new()
	_unit_switch_hb.add_theme_constant_override("separation", 6)
	right_vb.add_child(_unit_switch_hb)

	_equipped_hb = HBoxContainer.new()
	_equipped_hb.add_theme_constant_override("separation", 6)
	right_vb.add_child(_equipped_hb)

	# Active / Inspected Item Card
	var item_card := PanelContainer.new()
	item_card.add_theme_stylebox_override("panel", _make_style(C_BG, C_BORDER, 1, 6, 10, 8))
	right_vb.add_child(item_card)

	var item_card_vb := VBoxContainer.new()
	item_card_vb.add_theme_constant_override("separation", 5)
	item_card.add_child(item_card_vb)

	_item_empty_lbl = Label.new()
	_item_empty_lbl.text = "Forge an item or select gear to inspect, socket runes, and equip."
	_item_empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_item_empty_lbl.add_theme_font_size_override("font_size", 12)
	_item_empty_lbl.add_theme_color_override("font_color", C_MUTED)
	item_card_vb.add_child(_item_empty_lbl)

	_item_content_vb = VBoxContainer.new()
	_item_content_vb.add_theme_constant_override("separation", 5)
	item_card_vb.add_child(_item_content_vb)

	var it_hdr_hb := HBoxContainer.new()
	it_hdr_hb.add_theme_constant_override("separation", 6)
	_item_content_vb.add_child(it_hdr_hb)

	_item_name_lbl = Label.new()
	_item_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_item_name_lbl.add_theme_font_size_override("font_size", 14)
	_item_name_lbl.add_theme_color_override("font_color", C_TEXT)
	_item_name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	it_hdr_hb.add_child(_item_name_lbl)

	_item_rarity_panel = PanelContainer.new()
	_item_rarity_panel.add_theme_stylebox_override("panel", _make_style(C_CARD, C_MUTED, 1, 4, 7, 2))
	it_hdr_hb.add_child(_item_rarity_panel)

	_item_rarity_badge = Label.new()
	_item_rarity_badge.text = "COMMON"
	_item_rarity_badge.add_theme_font_size_override("font_size", 10)
	_item_rarity_badge.add_theme_color_override("font_color", C_MUTED)
	_item_rarity_panel.add_child(_item_rarity_badge)

	_item_slot_lbl = Label.new()
	_item_slot_lbl.text = "WPN"
	_item_slot_lbl.add_theme_font_size_override("font_size", 10)
	_item_slot_lbl.add_theme_color_override("font_color", C_MUTED)
	it_hdr_hb.add_child(_item_slot_lbl)

	# Ego Awakening Banner
	_ego_banner = PanelContainer.new()
	_ego_banner.add_theme_stylebox_override("panel", _make_style(C_EGO_BG, C_GOLD, 1, 5, 8, 5))
	_ego_banner.visible = false
	_item_content_vb.add_child(_ego_banner)

	var ego_vb := VBoxContainer.new()
	ego_vb.add_theme_constant_override("separation", 2)
	_ego_banner.add_child(ego_vb)

	_ego_title_lbl = Label.new()
	_ego_title_lbl.add_theme_font_size_override("font_size", 11)
	_ego_title_lbl.add_theme_color_override("font_color", C_GOLD)
	ego_vb.add_child(_ego_title_lbl)

	_ego_desc_lbl = Label.new()
	_ego_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ego_desc_lbl.add_theme_font_size_override("font_size", 10)
	_ego_desc_lbl.add_theme_color_override("font_color", C_TEXT)
	ego_vb.add_child(_ego_desc_lbl)

	# Stats Grid (DMG, AP, ARM, SPELL, BLEED)
	var stats_hb := HBoxContainer.new()
	stats_hb.add_theme_constant_override("separation", 5)
	_item_content_vb.add_child(stats_hb)

	for sk in ["DMG", "AP", "ARM", "SPELL", "BLEED"]:
		var st_box := PanelContainer.new()
		st_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		st_box.add_theme_stylebox_override("panel", _make_style(C_CARD, C_BORDER, 1, 4, 4, 3))
		stats_hb.add_child(st_box)

		var st_lbl := Label.new()
		st_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st_lbl.add_theme_font_size_override("font_size", 10)
		st_lbl.add_theme_color_override("font_color", C_MUTED)
		st_box.add_child(st_lbl)
		_stat_pills[sk] = st_lbl

	_affix_lbl = Label.new()
	_affix_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_affix_lbl.add_theme_font_size_override("font_size", 11)
	_affix_lbl.add_theme_color_override("font_color", C_CYAN)
	_item_content_vb.add_child(_affix_lbl)

	# Inline Rename Row (Rare+)
	_rename_hb = HBoxContainer.new()
	_rename_hb.add_theme_constant_override("separation", 6)
	_item_content_vb.add_child(_rename_hb)

	_rename_edit = LineEdit.new()
	_rename_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rename_edit.placeholder_text = "Rename Rare+ item..."
	_rename_edit.max_length = 32
	_rename_edit.custom_minimum_size = Vector2(0, 26)
	_rename_edit.add_theme_font_size_override("font_size", 11)
	_apply_line_edit_style(_rename_edit)
	_rename_edit.text_submitted.connect(func(_t: String) -> void: _on_rename_pressed())
	_rename_hb.add_child(_rename_edit)

	_rename_btn = Button.new()
	_rename_btn.text = "Rename"
	_rename_btn.custom_minimum_size = Vector2(68, 26)
	_rename_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_rename_btn.add_theme_font_size_override("font_size", 11)
	_apply_button_style(_rename_btn, C_CARD, C_BORDER, C_TEXT)
	_rename_btn.pressed.connect(_on_rename_pressed)
	_rename_hb.add_child(_rename_btn)

	# Socketed Runes & Socket Rune Buttons
	_rune_status_lbl = Label.new()
	_rune_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rune_status_lbl.add_theme_font_size_override("font_size", 11)
	_rune_status_lbl.add_theme_color_override("font_color", C_MUTED)
	_item_content_vb.add_child(_rune_status_lbl)

	var rune_hb := HBoxContainer.new()
	rune_hb.add_theme_constant_override("separation", 5)
	_item_content_vb.add_child(rune_hb)

	for rid in RUNE_ORDER:
		var r_btn := Button.new()
		r_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r_btn.custom_minimum_size = Vector2(0, 26)
		r_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		r_btn.add_theme_font_size_override("font_size", 10)
		_apply_button_style(r_btn, C_CARD, C_CYAN, C_CYAN)
		r_btn.pressed.connect(func() -> void:
			if not _inspected_item_id.is_empty():
				socket_requested.emit(_inspected_item_id, rid)
		)
		rune_hb.add_child(r_btn)
		_rune_btns[rid] = r_btn

	_equip_btn = Button.new()
	_equip_btn.text = "EQUIP ITEM"
	_equip_btn.custom_minimum_size = Vector2(0, 28)
	_equip_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_equip_btn.add_theme_font_size_override("font_size", 11)
	_apply_button_style(_equip_btn, C_CARD_ACTIVE, C_EMERALD, C_EMERALD)
	_equip_btn.pressed.connect(_on_equip_inspected_pressed)
	_item_content_vb.add_child(_equip_btn)

	# Inventory Section
	var inv_hdr := Label.new()
	inv_hdr.text = "UNEQUIPPED INVENTORY"
	inv_hdr.add_theme_font_size_override("font_size", 11)
	inv_hdr.add_theme_color_override("font_color", C_MUTED)
	right_vb.add_child(inv_hdr)

	var inv_scroll := ScrollContainer.new()
	inv_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inv_scroll.custom_minimum_size = Vector2(0, 110)
	inv_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_vb.add_child(inv_scroll)

	_inv_list_vb = VBoxContainer.new()
	_inv_list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inv_list_vb.add_theme_constant_override("separation", 4)
	inv_scroll.add_child(_inv_list_vb)


func _sync_recipes(sim: Simulation, scrap: int, alloys: int, essence: int) -> void:
	var recipes: Array[SimTypes.RecipeDef] = sim.data.get_all_recipes() if sim.data != null else []
	if recipes.is_empty():
		return

	var valid_selected: bool = false
	for r in recipes:
		if r.id == _selected_recipe_id:
			valid_selected = true
			break
	if not valid_selected:
		_selected_recipe_id = recipes[0].id

	# Build rows once if count/keys don't match
	var need_rebuild: bool = (_recipe_rows.size() != recipes.size())
	if not need_rebuild:
		for r in recipes:
			if not _recipe_rows.has(r.id):
				need_rebuild = true
				break

	if need_rebuild:
		for child in _recipe_list_vb.get_children():
			_recipe_list_vb.remove_child(child)
			child.queue_free()
		_recipe_rows.clear()

		for r in recipes:
			var row_panel := PanelContainer.new()
			row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row_panel.custom_minimum_size = Vector2(0, 58)
			row_panel.add_theme_stylebox_override("panel", _make_style(C_BG, C_BORDER, 1, 6, 0, 0))

			var hit_btn := Button.new()
			hit_btn.flat = true
			hit_btn.text = ""
			hit_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			hit_btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			_apply_overlay_button_style(hit_btn)
			var rid: String = r.id
			hit_btn.pressed.connect(func() -> void:
				_selected_recipe_id = rid
				if _cached_sim != null:
					sync_state(_cached_sim, _active_unit_id)
			)
			row_panel.add_child(hit_btn)

			var pad := MarginContainer.new()
			pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pad.add_theme_constant_override("margin_left", 10)
			pad.add_theme_constant_override("margin_right", 10)
			pad.add_theme_constant_override("margin_top", 7)
			pad.add_theme_constant_override("margin_bottom", 7)
			row_panel.add_child(pad)

			var vb := VBoxContainer.new()
			vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_theme_constant_override("separation", 3)
			pad.add_child(vb)

			var top_hb := HBoxContainer.new()
			top_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(top_hb)

			var name_lbl := Label.new()
			name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_lbl.text = r.name
			name_lbl.add_theme_font_size_override("font_size", 12)
			name_lbl.add_theme_color_override("font_color", C_TEXT)
			name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			top_hb.add_child(name_lbl)

			var slot_lbl := Label.new()
			slot_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot_lbl.text = r.slot.to_upper()
			slot_lbl.add_theme_font_size_override("font_size", 10)
			slot_lbl.add_theme_color_override("font_color", C_MUTED)
			top_hb.add_child(slot_lbl)

			var cost_lbl := Label.new()
			cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cost_lbl.add_theme_font_size_override("font_size", 11)
			vb.add_child(cost_lbl)

			_recipe_list_vb.add_child(row_panel)
			_recipe_rows[r.id] = {
				"panel": row_panel,
				"name_lbl": name_lbl,
				"slot_lbl": slot_lbl,
				"cost_lbl": cost_lbl,
			}

	for r in recipes:
		var row: Dictionary = _recipe_rows[r.id]
		var is_sel: bool = (r.id == _selected_recipe_id)
		var affordable: bool = (scrap >= r.scrap_cost and alloys >= r.alloy_cost and essence >= r.essence_cost)
		var rp: PanelContainer = row["panel"]
		var nl: Label = row["name_lbl"]
		var cl: Label = row["cost_lbl"]
		if is_sel:
			rp.add_theme_stylebox_override("panel", _make_style(C_CARD_ACTIVE, C_AMBER, 2, 6, 0, 0))
			nl.add_theme_color_override("font_color", C_TEXT)
		else:
			rp.add_theme_stylebox_override("panel", _make_style(C_BG, C_BORDER, 1, 6, 0, 0))
			nl.add_theme_color_override("font_color", C_TEXT if affordable else C_MUTED)

		cl.text = _format_recipe_cost(r)
		cl.add_theme_color_override("font_color", C_AMBER if affordable else C_CRIMSON)


func _sync_configurator(sim: Simulation, crafter: SimTypes.Unit, scrap: int, alloys: int, essence: int, cores: int) -> void:
	var recipe: SimTypes.RecipeDef = sim.data.get_recipe_def(_selected_recipe_id) if sim.data != null else null
	var smithing: float = float(crafter.stats.get("smithing", 5.0)) if crafter != null else 5.0

	if recipe != null:
		_cfg_title_lbl.text = recipe.name
		_cfg_slot_lbl.text = recipe.slot.to_upper()
		_cfg_desc_lbl.text = recipe.description
		_cfg_cost_lbl.text = "Cost: %s" % _format_recipe_cost(recipe)

		var allow_core: bool = recipe.allow_rift_core and cores > 0
		_rift_core_cb.disabled = not allow_core
		if not allow_core and _rift_core_cb.button_pressed:
			_rift_core_cb.button_pressed = false
	else:
		_cfg_title_lbl.text = "No Schematic"
		_cfg_slot_lbl.text = "--"
		_cfg_desc_lbl.text = ""
		_cfg_cost_lbl.text = ""
		_rift_core_cb.disabled = true
		_rift_core_cb.button_pressed = false

	_cores_avail_lbl.text = "Available Rift Cores: %d" % cores
	_cores_avail_lbl.add_theme_color_override("font_color", C_VIOLET if cores > 0 else C_MUTED)

	var use_core: bool = _rift_core_cb.button_pressed and not _rift_core_cb.disabled
	var odds: Dictionary = ForgeSystem.compute_rarity_odds(smithing, use_core)
	for r_name in SimTypes.RARITIES:
		var pct: float = float(odds.get(r_name, 0.0)) * 100.0
		if _odds_bars.has(r_name):
			(_odds_bars[r_name] as ProgressBar).value = pct
		if _odds_pcts.has(r_name):
			var pl: Label = _odds_pcts[r_name]
			pl.text = "%.1f%%" % pct
			pl.add_theme_color_override("font_color", _rarity_color(r_name) if pct > 0.05 else C_MUTED)

	var can_craft: bool = false
	var hint_msg: String = ""
	if crafter == null or crafter.status != "ACTIVE":
		hint_msg = "Crafter must be ACTIVE to forge."
	elif recipe == null:
		hint_msg = "Select a schematic."
	elif scrap < recipe.scrap_cost or alloys < recipe.alloy_cost or essence < recipe.essence_cost:
		hint_msg = "Insufficient materials (%d/%d Scrap · %d/%d Alloy · %d/%d Ess)." % [
			scrap, recipe.scrap_cost, alloys, recipe.alloy_cost, essence, recipe.essence_cost
		]
	elif use_core and cores < 1:
		hint_msg = "Requires at least 1 Rift Core."
	else:
		can_craft = true

	_forge_btn.disabled = not can_craft
	_forge_hint_lbl.text = hint_msg


func _sync_equipped_strip(world: SimTypes.WorldState, crafter: SimTypes.Unit) -> void:
	var sig_parts: Array[String] = [_active_unit_id]
	for sid in world.squad_ids:
		var u: SimTypes.Unit = world.units.get(sid, null)
		if u != null:
			sig_parts.append("%s:%s:%s:%s" % [
				u.id,
				u.weapon.id if u.weapon != null else "-",
				u.armor.id if u.armor != null else "-",
				u.relic.id if u.relic != null else "-",
			])
	sig_parts.append(_inspected_item_id)
	var sig: String = "|".join(sig_parts)
	if sig == _last_equipped_sig:
		return
	_last_equipped_sig = sig

	for c in _unit_switch_hb.get_children():
		_unit_switch_hb.remove_child(c)
		c.queue_free()

	var sq_lbl := Label.new()
	sq_lbl.text = "SQUAD GEAR:"
	sq_lbl.add_theme_font_size_override("font_size", 10)
	sq_lbl.add_theme_color_override("font_color", C_MUTED)
	sq_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_unit_switch_hb.add_child(sq_lbl)

	for sid in world.squad_ids:
		var su: SimTypes.Unit = world.units.get(sid, null)
		if su == null:
			continue
		var u_btn := Button.new()
		u_btn.text = su.name.split(",")[0]
		u_btn.custom_minimum_size = Vector2(0, 22)
		u_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		u_btn.add_theme_font_size_override("font_size", 10)
		var is_cur: bool = (su.id == _active_unit_id)
		_apply_button_style(u_btn, C_CARD_ACTIVE if is_cur else C_BG, C_CYAN if is_cur else C_BORDER, C_CYAN if is_cur else C_MUTED)
		var target_uid: String = su.id
		u_btn.pressed.connect(func() -> void:
			_active_unit_id = target_uid
			if _cached_sim != null:
				sync_state(_cached_sim, target_uid)
		)
		_unit_switch_hb.add_child(u_btn)

	for c in _equipped_hb.get_children():
		_equipped_hb.remove_child(c)
		c.queue_free()

	var slots: Array[Dictionary] = [
		{"tag": "WPN", "item": crafter.weapon if crafter != null else null},
		{"tag": "ARM", "item": crafter.armor if crafter != null else null},
		{"tag": "REL", "item": crafter.relic if crafter != null else null},
	]
	for sl in slots:
		var it: SimTypes.ItemInstance = sl["item"]
		var tag: String = str(sl["tag"])
		var sbtn := Button.new()
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sbtn.custom_minimum_size = Vector2(0, 26)
		sbtn.clip_text = true
		sbtn.add_theme_font_size_override("font_size", 10)
		if it != null:
			var rcol: Color = _rarity_color(it.rarity)
			var is_insp: bool = (it.id == _inspected_item_id)
			sbtn.text = "%s: %s" % [tag, it.name]
			sbtn.tooltip_text = "%s (%s)" % [it.name, it.rarity]
			sbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			_apply_button_style(sbtn, C_CARD_ACTIVE if is_insp else C_BG, rcol if is_insp else C_BORDER, rcol)
			var item_id_cap: String = it.id
			sbtn.pressed.connect(func() -> void:
				_inspected_item_id = item_id_cap
				if _cached_sim != null:
					sync_state(_cached_sim, _active_unit_id)
			)
		else:
			sbtn.text = "%s: Empty" % tag
			sbtn.disabled = true
			_apply_button_style(sbtn, C_BG, C_BORDER, C_MUTED)
		_equipped_hb.add_child(sbtn)


func _sync_inventory_list(world: SimTypes.WorldState, crafter: SimTypes.Unit) -> void:
	var sig_items: Array[String] = [_inspected_item_id, _active_unit_id]
	for it in world.inventory:
		if it != null:
			sig_items.append("%s:%s:%s:%d:%s" % [it.id, it.name, it.rarity, it.runes.size(), it.ego_id])
	var sig: String = "|".join(sig_items)
	if sig == _last_inv_sig:
		return
	_last_inv_sig = sig

	for c in _inv_list_vb.get_children():
		_inv_list_vb.remove_child(c)
		c.queue_free()

	if world.inventory.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No unequipped items in stash."
		empty_lbl.add_theme_font_size_override("font_size", 11)
		empty_lbl.add_theme_color_override("font_color", C_MUTED)
		_inv_list_vb.add_child(empty_lbl)
		return

	# Show newest items first
	for i in range(world.inventory.size() - 1, -1, -1):
		var it: SimTypes.ItemInstance = world.inventory[i]
		if it == null:
			continue
		var rcol: Color = _rarity_color(it.rarity)
		var is_sel: bool = (it.id == _inspected_item_id)

		var row := PanelContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_stylebox_override("panel", _make_style(C_CARD_ACTIVE if is_sel else C_BG, rcol if is_sel else C_BORDER, 1, 5, 8, 4))
		_inv_list_vb.add_child(row)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		row.add_child(hb)

		var insp_btn := Button.new()
		insp_btn.flat = true
		insp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		insp_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		insp_btn.clip_text = true
		insp_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var ego_mark: String = "★ " if not it.ego_id.is_empty() else ""
		insp_btn.text = "%s[%s] %s (%s)" % [ego_mark, it.rarity.left(3).to_upper(), it.name, it.slot.left(3).to_upper()]
		insp_btn.add_theme_font_size_override("font_size", 11)
		_apply_button_style(insp_btn, Color(0, 0, 0, 0), Color(0, 0, 0, 0), rcol)
		var iid: String = it.id
		insp_btn.pressed.connect(func() -> void:
			_inspected_item_id = iid
			if _cached_sim != null:
				sync_state(_cached_sim, _active_unit_id)
		)
		hb.add_child(insp_btn)

		var eq_btn := Button.new()
		eq_btn.text = "Equip"
		eq_btn.custom_minimum_size = Vector2(52, 22)
		eq_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		eq_btn.disabled = (crafter == null or crafter.status == "DEAD")
		eq_btn.add_theme_font_size_override("font_size", 10)
		_apply_button_style(eq_btn, C_CARD, C_EMERALD, C_EMERALD)
		eq_btn.pressed.connect(func() -> void:
			if crafter != null:
				_inspected_item_id = iid
				equip_requested.emit(crafter.id, iid)
		)
		hb.add_child(eq_btn)


func _sync_inspected_item(sim: Simulation, world: SimTypes.WorldState, crafter: SimTypes.Unit, essence: int) -> void:
	var item: SimTypes.ItemInstance = _find_item(world, _inspected_item_id)
	if item == null:
		if not world.inventory.is_empty():
			item = world.inventory[world.inventory.size() - 1]
		elif crafter != null and crafter.weapon != null:
			item = crafter.weapon
		elif crafter != null and crafter.armor != null:
			item = crafter.armor
		elif crafter != null and crafter.relic != null:
			item = crafter.relic
		if item != null:
			_inspected_item_id = item.id

	if item == null:
		_item_empty_lbl.visible = true
		_item_content_vb.visible = false
		return

	_item_empty_lbl.visible = false
	_item_content_vb.visible = true

	var rcol: Color = _rarity_color(item.rarity)
	_item_name_lbl.text = item.name
	_item_name_lbl.add_theme_color_override("font_color", rcol if item.rarity != "Common" else C_TEXT)

	_item_rarity_badge.text = item.rarity.to_upper()
	_item_rarity_badge.add_theme_color_override("font_color", rcol)
	_item_rarity_panel.add_theme_stylebox_override("panel", _make_style(Color(rcol.r, rcol.g, rcol.b, 0.14), rcol, 1, 4, 7, 2))
	_item_slot_lbl.text = item.slot.to_upper()

	# Ego Awakening Banner
	if not item.ego_id.is_empty() or not item.ego_name.is_empty():
		_ego_banner.visible = true
		_ego_title_lbl.text = "✦ EGO AWAKENED: %s" % item.ego_name.to_upper()
		_ego_desc_lbl.text = item.ego_desc if not item.ego_desc.is_empty() else "Sentient resonance bound into this vessel."
	else:
		_ego_banner.visible = false

	# Stats
	_set_stat_pill("DMG", "%.1f" % item.damage, item.damage > 0.0, C_AMBER)
	_set_stat_pill("AP", "%d%%" % int(round(item.armor_pen * 100.0)), item.armor_pen > 0.0, C_CYAN)
	_set_stat_pill("ARM", "+%.1f" % item.armor_bonus, item.armor_bonus > 0.0, C_EMERALD)
	_set_stat_pill("SPELL", "+%d%%" % int(round(item.spell_power_bonus * 100.0)), item.spell_power_bonus > 0.0, C_VIOLET)
	_set_stat_pill("BLEED", "%.1f" % item.bleed_on_hit, item.bleed_on_hit > 0.0, C_CRIMSON)

	# Rolled Affixes
	if item.affixes.is_empty():
		_affix_lbl.text = "Affixes: None (Uncommon+ adds rolled affixes)"
		_affix_lbl.add_theme_color_override("font_color", C_MUTED)
	else:
		var af_parts: Array[String] = []
		for a_var in item.affixes:
			if typeof(a_var) == TYPE_DICTIONARY:
				var ad: Dictionary = a_var
				var aname: String = str(ad.get("name", "Affix"))
				var astat: String = str(ad.get("stat", ""))
				var aval: float = float(ad.get("value", 0.0))
				af_parts.append("%s (%s %+.2f)" % [aname, astat, aval])
		_affix_lbl.text = "Affixes: " + " · ".join(af_parts)
		_affix_lbl.add_theme_color_override("font_color", C_CYAN)

	# Rename control (Rare+)
	var can_rename: bool = SimTypes.rarity_index(item.rarity) >= 2
	_rename_hb.visible = can_rename
	if can_rename and _last_rename_item_id != item.id:
		_last_rename_item_id = item.id
		_rename_edit.text = item.name

	# Socketed Runes + Socket Buttons
	var rune_names: Array[String] = []
	for r_id in item.runes:
		var rname: String = str(r_id)
		if sim.data != null:
			var rdef: Dictionary = sim.data.get_rune_def(str(r_id))
			if not rdef.is_empty():
				rname = str(rdef.get("name", r_id))
		rune_names.append(rname)

	if item.rune_slots <= 0:
		_rune_status_lbl.text = "Runes: 0/0 slots (Uncommon+ required)"
		_rune_status_lbl.add_theme_color_override("font_color", C_MUTED)
	else:
		var filled_txt: String = ", ".join(rune_names) if not rune_names.is_empty() else "Empty"
		_rune_status_lbl.text = "Runes (%d/%d): %s" % [item.runes.size(), item.rune_slots, filled_txt]
		_rune_status_lbl.add_theme_color_override("font_color", C_CYAN if item.runes.size() < item.rune_slots else C_EMERALD)

	var can_socket: bool = (item.runes.size() < item.rune_slots) and (essence >= 10)
	for rid in RUNE_ORDER:
		var r_btn: Button = _rune_btns[rid]
		var short_name: String = str(FALLBACK_RUNES.get(rid, {}).get("name", rid)).replace("-Weave", "")
		var tip: String = str(FALLBACK_RUNES.get(rid, {}).get("desc", ""))
		if sim.data != null:
			var rd: Dictionary = sim.data.get_rune_def(rid)
			if not rd.is_empty():
				short_name = str(rd.get("name", short_name)).replace(" Rune", "").replace("-Weave", "")
				tip = str(rd.get("description", tip)) + " (Cost: 10 Essence)"
		r_btn.text = "+%s (10E)" % short_name
		r_btn.tooltip_text = tip
		r_btn.disabled = not can_socket

	# Equip Button
	var in_inv: bool = _is_in_inventory(world, item.id)
	if in_inv:
		var uname: String = crafter.name.split(",")[0] if crafter != null else "Unit"
		_equip_btn.text = "EQUIP ON %s" % uname.to_upper()
		_equip_btn.disabled = (crafter == null or crafter.status == "DEAD")
	else:
		var holder: String = _find_holder_name(world, item.id)
		_equip_btn.text = "EQUIPPED (%s)" % holder.to_upper() if not holder.is_empty() else "EQUIPPED"
		_equip_btn.disabled = true


func _set_stat_pill(key: String, val_str: String, active: bool, accent: Color) -> void:
	if not _stat_pills.has(key):
		return
	var lbl: Label = _stat_pills[key]
	lbl.text = "%s\n%s" % [key, val_str]
	lbl.add_theme_color_override("font_color", accent if active else C_MUTED)


func _find_item(world: SimTypes.WorldState, item_id: String) -> SimTypes.ItemInstance:
	if item_id.is_empty():
		return null
	for it in world.inventory:
		if it != null and it.id == item_id:
			return it
	for sid in world.squad_ids:
		var u: SimTypes.Unit = world.units.get(sid, null)
		if u == null:
			continue
		if u.weapon != null and u.weapon.id == item_id:
			return u.weapon
		if u.armor != null and u.armor.id == item_id:
			return u.armor
		if u.relic != null and u.relic.id == item_id:
			return u.relic
	return null


func _is_in_inventory(world: SimTypes.WorldState, item_id: String) -> bool:
	for it in world.inventory:
		if it != null and it.id == item_id:
			return true
	return false


func _find_holder_name(world: SimTypes.WorldState, item_id: String) -> String:
	for sid in world.squad_ids:
		var u: SimTypes.Unit = world.units.get(sid, null)
		if u == null:
			continue
		if (u.weapon != null and u.weapon.id == item_id) or (u.armor != null and u.armor.id == item_id) or (u.relic != null and u.relic.id == item_id):
			return u.name.split(",")[0]
	return ""


func _format_recipe_cost(r: SimTypes.RecipeDef) -> String:
	var parts: Array[String] = []
	if r.scrap_cost > 0:
		parts.append("%d Scrap" % r.scrap_cost)
	if r.alloy_cost > 0:
		parts.append("%d Alloys" % r.alloy_cost)
	if r.essence_cost > 0:
		parts.append("%d Ess" % r.essence_cost)
	return " · ".join(parts) if not parts.is_empty() else "Free"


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


func _on_forge_pressed() -> void:
	var cid: String = _active_unit_id if not _active_unit_id.is_empty() else "hero_1"
	var use_core: bool = _rift_core_cb.button_pressed and not _rift_core_cb.disabled
	var cname: String = _custom_name_edit.text.strip_edges()
	craft_requested.emit(cid, _selected_recipe_id, use_core, cname)


func _on_equip_inspected_pressed() -> void:
	if _inspected_item_id.is_empty():
		return
	var uid: String = _active_unit_id if not _active_unit_id.is_empty() else "hero_1"
	equip_requested.emit(uid, _inspected_item_id)


func _on_rename_pressed() -> void:
	if _inspected_item_id.is_empty():
		return
	var new_name: String = _rename_edit.text.strip_edges()
	if not new_name.is_empty():
		rename_requested.emit(_inspected_item_id, new_name)
	_rename_edit.release_focus()


func _on_close_pressed() -> void:
	visible = false
	closed.emit()


func _make_resource_pill(parent: HBoxContainer, text: String, col: Color) -> Label:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _make_style(C_CARD, C_BORDER, 1, 5, 8, 4))
	parent.add_child(p)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", col)
	p.add_child(l)
	return l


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
	le.add_theme_stylebox_override("normal", _make_style(C_BG, C_BORDER, 1, 5, 8, 4))
	le.add_theme_stylebox_override("focus", _make_style(C_CARD_ACTIVE, C_CYAN, 2, 5, 8, 4))
	le.add_theme_stylebox_override("read_only", _make_style(C_BG, C_BORDER, 1, 5, 8, 4))
	le.add_theme_color_override("font_color", C_TEXT)
	le.add_theme_color_override("font_placeholder_color", C_MUTED)
	le.add_theme_color_override("caret_color", C_CYAN)


func _apply_checkbox_style(cb: CheckBox) -> void:
	var blank := _make_style(C_BG, C_BORDER, 1, 5, 8, 5)
	var hov := _make_style(C_CARD_ACTIVE, C_VIOLET, 1, 5, 8, 5)
	cb.add_theme_stylebox_override("normal", blank)
	cb.add_theme_stylebox_override("hover", hov)
	cb.add_theme_stylebox_override("pressed", hov)
	cb.add_theme_stylebox_override("hover_pressed", hov)
	cb.add_theme_stylebox_override("disabled", _make_style(C_BG, C_BORDER, 1, 5, 8, 5))
	cb.add_theme_stylebox_override("focus", hov)
	cb.add_theme_color_override("font_color", C_TEXT)
	cb.add_theme_color_override("font_hover_color", C_TEXT)
	cb.add_theme_color_override("font_pressed_color", C_VIOLET)
	cb.add_theme_color_override("font_hover_pressed_color", C_VIOLET)
	cb.add_theme_color_override("font_disabled_color", C_MUTED)


func _apply_overlay_button_style(btn: Button) -> void:
	var normal := _make_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 6, 0, 0)
	var hover := _make_style(Color(1, 1, 1, 0.04), C_MUTED, 1, 6, 0, 0)
	var pressed := _make_style(Color(0.90, 0.54, 0.24, 0.12), C_AMBER, 2, 6, 0, 0)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", normal)
	btn.add_theme_stylebox_override("focus", hover)


func _apply_button_style(btn: Button, bg: Color, border: Color, font_col: Color) -> void:
	var hov_bg := Color(minf(1.0, bg.r + 0.05), minf(1.0, bg.g + 0.05), minf(1.0, bg.b + 0.05), bg.a)
	var dis_bg := Color(C_BG.r, C_BG.g, C_BG.b, 0.7)
	btn.add_theme_stylebox_override("normal", _make_style(bg, border, 1, 5, 8, 4))
	btn.add_theme_stylebox_override("hover", _make_style(hov_bg, border, 1, 5, 8, 4))
	btn.add_theme_stylebox_override("pressed", _make_style(hov_bg, C_TEXT, 1, 5, 8, 4))
	btn.add_theme_stylebox_override("disabled", _make_style(dis_bg, C_BORDER, 1, 5, 8, 4))
	btn.add_theme_stylebox_override("focus", _make_style(hov_bg, border, 1, 5, 8, 4))
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", C_TEXT)
	btn.add_theme_color_override("font_pressed_color", C_TEXT)
	btn.add_theme_color_override("font_disabled_color", C_MUTED)


func _apply_cta_style(btn: Button, accent: Color) -> void:
	var hov := Color(minf(1.0, accent.r + 0.08), minf(1.0, accent.g + 0.08), minf(1.0, accent.b + 0.08), 1.0)
	var prs := Color(maxf(0.0, accent.r - 0.08), maxf(0.0, accent.g - 0.08), maxf(0.0, accent.b - 0.08), 1.0)
	btn.add_theme_stylebox_override("normal", _make_style(accent, accent, 1, 6, 12, 8))
	btn.add_theme_stylebox_override("hover", _make_style(hov, hov, 1, 6, 12, 8))
	btn.add_theme_stylebox_override("pressed", _make_style(prs, prs, 1, 6, 12, 8))
	btn.add_theme_stylebox_override("disabled", _make_style(C_BG, C_BORDER, 1, 6, 12, 8))
	btn.add_theme_stylebox_override("focus", _make_style(hov, C_TEXT, 1, 6, 12, 8))
	btn.add_theme_color_override("font_color", C_BG)
	btn.add_theme_color_override("font_hover_color", C_BG)
	btn.add_theme_color_override("font_pressed_color", C_BG)
	btn.add_theme_color_override("font_disabled_color", C_MUTED)
