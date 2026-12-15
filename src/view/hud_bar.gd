class_name HudBar
extends Control

## Linear-grade tactical HUD for ASH & FATE (1280x720 clean layout, zero world-click blocking).

signal speed_selected(speed: int)
signal pause_toggled()
signal open_forge()
signal open_rumors()
signal open_outpost()
signal open_pause_menu()
signal unit_card_clicked(unit_id: String)
signal spell_clicked(spell_id: String)
signal bind_echo_clicked(echo_id: String)
signal minimap_clicked(world_pos: Vector2)

const TOP_BAR_HEIGHT: float = 44.0
const MAX_SQUAD_CARDS: int = 3
const MAX_TOASTS: int = 3
const TOAST_DURATION: float = 4.5
const TOAST_FADE_TIME: float = 0.8
const ECHO_BIND_RANGE: float = 140.0

const SPELL_SLOTS: Array = [
	{"id": "shadow_step", "key": "Q", "fallback_name": "Shadow Step", "fallback_cost": 14.0},
	{"id": "arc_lance", "key": "E", "fallback_name": "Arc Lance", "fallback_cost": 20.0},
	{"id": "siphon_ward", "key": "R", "fallback_name": "Siphon Ward", "fallback_cost": 22.0},
]

const LIMB_SHORT_CODES: Array = [
	{"key": "head", "code": "HD"},
	{"key": "chest", "code": "CH"},
	{"key": "stomach", "code": "ST"},
	{"key": "left_arm", "code": "LA"},
	{"key": "right_arm", "code": "RA"},
	{"key": "left_leg", "code": "LL"},
	{"key": "right_leg", "code": "RL"},
]


class EssenceBar extends Control:
	var ratio: float = 1.0
	var fill_color: Color = UiTheme.CYAN

	func _init() -> void:
		custom_minimum_size = Vector2(0.0, 10.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, UiTheme.BG_DEEP, true)
		var fill_w: float = clampf(ratio, 0.0, 1.0) * maxf(0.0, size.x - 2.0)
		if fill_w > 0.5:
			draw_rect(Rect2(1.0, 1.0, fill_w, maxf(1.0, size.y - 2.0)), fill_color, true)
		draw_rect(Rect2(0.5, 0.5, maxf(1.0, size.x - 1.0), maxf(1.0, size.y - 1.0)), UiTheme.BORDER, false, 1.0)


class LimbMiniPill extends Control:
	var code: String = "HD"
	var hp_ratio: float = 1.0
	var bleeding: bool = false
	var crippled: bool = false
	var unit_dead: bool = false

	func _init(p_code: String = "HD") -> void:
		code = p_code
		custom_minimum_size = Vector2(35.0, 34.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_limb_data(p_ratio: float, p_bleeding: bool, p_crippled: bool, p_dead: bool) -> void:
		var clamped: float = clampf(p_ratio, 0.0, 1.0)
		if not is_equal_approx(hp_ratio, clamped) or bleeding != p_bleeding or crippled != p_crippled or unit_dead != p_dead:
			hp_ratio = clamped
			bleeding = p_bleeding
			crippled = p_crippled
			unit_dead = p_dead
			queue_redraw()

	func _draw() -> void:
		var bg_col := Color(0x0E / 255.0, 0x12 / 255.0, 0x18 / 255.0, 1.0)
		if crippled:
			bg_col = Color(0.22, 0.07, 0.08, 0.95)
		draw_rect(Rect2(Vector2.ZERO, size), bg_col, true)

		var border_col: Color = UiTheme.CRIMSON if (bleeding or crippled) else UiTheme.BORDER
		draw_rect(Rect2(0.5, 0.5, size.x - 1.0, size.y - 1.0), border_col, false, 1.0)

		var font: Font = ThemeDB.fallback_font
		if font == null:
			return

		var code_col: Color = UiTheme.CRIMSON if crippled else (UiTheme.TEXT_MUTED if unit_dead else UiTheme.TEXT_PRIMARY)
		draw_string(font, Vector2(0.0, 11.5), code, HORIZONTAL_ALIGNMENT_CENTER, size.x, 10, code_col)

		# Progress bar track
		var track_rect := Rect2(3.0, 15.0, size.x - 6.0, 5.0)
		draw_rect(track_rect, Color(0x1B / 255.0, 0x21 / 255.0, 0x2C / 255.0, 1.0), true)

		if not crippled and hp_ratio > 0.001:
			var bar_col: Color
			if hp_ratio >= 0.70:
				bar_col = UiTheme.GREEN
			elif hp_ratio >= 0.35:
				bar_col = UiTheme.GREEN.lerp(UiTheme.AMBER, (0.70 - hp_ratio) / 0.35)
			else:
				bar_col = UiTheme.AMBER.lerp(UiTheme.CRIMSON, (0.35 - hp_ratio) / 0.35)
			var fill_w: float = clampf(hp_ratio, 0.0, 1.0) * track_rect.size.x
			draw_rect(Rect2(track_rect.position, Vector2(fill_w, track_rect.size.y)), bar_col, true)

		# Bottom status tag: crippled X, bleeding BLD, or percentage
		var sub_text: String
		var sub_col: Color
		if crippled and bleeding:
			sub_text = "X·B"
			sub_col = UiTheme.CRIMSON
		elif crippled:
			sub_text = "X"
			sub_col = UiTheme.CRIMSON
		elif bleeding:
			sub_text = "BLD"
			sub_col = UiTheme.CRIMSON
		else:
			sub_text = "%d%%" % int(round(hp_ratio * 100.0))
			sub_col = UiTheme.TEXT_PRIMARY if hp_ratio < 0.70 else UiTheme.TEXT_MUTED
		draw_string(font, Vector2(0.0, 30.5), sub_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 8, sub_col)


class TacticalMinimap extends Control:
	signal map_clicked(world_pos: Vector2)

	var world: SimTypes.WorldState = null
	var selected_lookup: Dictionary = {}
	var pulse_time: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(172.0, 172.0)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _gui_input(event: InputEvent) -> void:
		var emit_click: bool = false
		var local_pos: Vector2 = Vector2.ZERO
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				emit_click = true
				local_pos = mb.position
		elif event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
				emit_click = true
				local_pos = mm.position

		if emit_click:
			var w: float = maxf(1.0, size.x)
			var h: float = maxf(1.0, size.y)
			var nx: float = clampf(local_pos.x / w, 0.0, 1.0)
			var ny: float = clampf(local_pos.y / h, 0.0, 1.0)
			map_clicked.emit(Vector2(nx * SimTypes.MAP_W, ny * SimTypes.MAP_H))
			accept_event()

	func _w2m(wp: Vector2) -> Vector2:
		return Vector2(
			clampf(wp.x / SimTypes.MAP_W, 0.0, 1.0) * size.x,
			clampf(wp.y / SimTypes.MAP_H, 0.0, 1.0) * size.y
		)

	func _draw() -> void:
		# Deep slate backdrop + subtle 4x4 grid
		draw_rect(Rect2(Vector2.ZERO, size), Color(0x0B / 255.0, 0x0E / 255.0, 0x13 / 255.0, 1.0), true)
		var grid_col := Color(0.17, 0.21, 0.27, 0.38)
		for i in range(1, 4):
			var gx: float = size.x * (float(i) / 4.0)
			var gy: float = size.y * (float(i) / 4.0)
			draw_line(Vector2(gx, 0.0), Vector2(gx, size.y), grid_col, 1.0)
			draw_line(Vector2(0.0, gy), Vector2(size.x, gy), grid_col, 1.0)

		if world == null:
			draw_rect(Rect2(0.5, 0.5, size.x - 1.0, size.y - 1.0), UiTheme.BORDER, false, 1.0)
			return

		var scale_px: float = size.x / SimTypes.MAP_W

		# 1. Shadow Cover Patches (6)
		for sz_var in world.shadow_zones:
			if typeof(sz_var) != TYPE_DICTIONARY:
				continue
			var sz: Dictionary = sz_var
			var zpos: Vector2 = _w2m(SimTypes.arr_to_vec2(sz.get("pos", [0.0, 0.0])))
			var zrad: float = maxf(4.0, float(sz.get("radius", 170.0)) * scale_px)
			draw_circle(zpos, zrad, Color(0.18, 0.22, 0.33, 0.44))
			draw_arc(zpos, zrad, 0.0, TAU, 24, Color(0.36, 0.43, 0.58, 0.45), 1.0, true)

		# 2. Outpost Safe Zone Circle
		if not world.outpost.is_empty():
			var op_pos: Vector2 = _w2m(SimTypes.arr_to_vec2(world.outpost.get("pos", [720.0, 2000.0])))
			var op_rad: float = maxf(6.5, float(world.outpost.get("radius", 270.0)) * scale_px)
			draw_circle(op_pos, op_rad, Color(UiTheme.GREEN.r, UiTheme.GREEN.g, UiTheme.GREEN.b, 0.16))
			draw_arc(op_pos, op_rad, 0.0, TAU, 28, UiTheme.GREEN, 1.4, true)
			draw_circle(op_pos, 2.0, UiTheme.GREEN)

		# 3. Salvage Pips
		for sn_var in world.salvage_nodes:
			if typeof(sn_var) != TYPE_DICTIONARY:
				continue
			var sn: Dictionary = sn_var
			if bool(sn.get("looted", false)) or bool(sn.get("claimed", false)) or bool(sn.get("depleted", false)):
				continue
			var sp: Vector2 = _w2m(SimTypes.arr_to_vec2(sn.get("pos", [0.0, 0.0])))
			draw_circle(sp, 2.5, UiTheme.AMBER)

		# 4. Relic Cache Diamond
		if not world.relic_cache.is_empty():
			var cp: Vector2 = _w2m(SimTypes.arr_to_vec2(world.relic_cache.get("pos", [3150.0, 980.0])))
			var claimed: bool = bool(world.relic_cache.get("claimed", false))
			var d_rad: float = 5.2
			var pts := PackedVector2Array([
				cp + Vector2(0.0, -d_rad),
				cp + Vector2(d_rad, 0.0),
				cp + Vector2(0.0, d_rad),
				cp + Vector2(-d_rad, 0.0),
			])
			if claimed:
				var ring := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
				draw_polyline(ring, Color(UiTheme.TEXT_MUTED, 0.55), 1.2, true)
			else:
				draw_colored_polygon(pts, UiTheme.GOLD)
				var outline := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
				draw_polyline(outline, Color(1.0, 0.96, 0.82, 0.9), 1.0, true)

		# 5. Rift Gate Violet Ring
		if not world.rift_gate.is_empty():
			var rp: Vector2 = _w2m(SimTypes.arr_to_vec2(world.rift_gate.get("pos", [3220.0, 3050.0])))
			var cleared: bool = bool(world.rift_gate.get("cleared", false))
			var active: bool = bool(world.rift_gate.get("active", false))
			var r_col: Color = Color(UiTheme.VIOLET, 0.50) if cleared else UiTheme.VIOLET
			var r_rad: float = 6.5 + (1.2 * sin(pulse_time * 4.0) if active else 0.0)
			draw_arc(rp, r_rad, 0.0, TAU, 24, r_col, 1.8, true)
			draw_circle(rp, 2.3, r_col)

		# 6. Unbound Echo Drops
		for ed_var in world.echo_drops:
			if typeof(ed_var) != TYPE_DICTIONARY:
				continue
			var ed: Dictionary = ed_var
			if bool(ed.get("bound", false)):
				continue
			var ep: Vector2 = _w2m(SimTypes.arr_to_vec2(ed.get("pos", [0.0, 0.0])))
			draw_arc(ep, 3.6, 0.0, TAU, 16, UiTheme.VIOLET, 1.4, true)
			draw_circle(ep, 1.5, UiTheme.CYAN)

		# 7. Enemy Units (Crimson dots)
		var unit_keys: Array = world.units.keys()
		for uk in unit_keys:
			var u: SimTypes.Unit = world.units[uk]
			if u == null or u.faction != "enemy" or u.status != "ACTIVE":
				continue
			var up: Vector2 = _w2m(u.pos)
			if u.is_elite:
				draw_circle(up, 3.4, UiTheme.CRIMSON)
				draw_arc(up, 3.8, 0.0, TAU, 14, Color(1.0, 0.72, 0.72, 0.85), 1.0, true)
			else:
				draw_circle(up, 2.3, UiTheme.CRIMSON)

		# 8. Player Squad Units (Cyan dots)
		for sid in world.squad_ids:
			var u: SimTypes.Unit = world.units.get(str(sid), null)
			if u == null or u.status == "DEAD":
				continue
			var up: Vector2 = _w2m(u.pos)
			var u_col: Color = UiTheme.CYAN if u.status == "ACTIVE" else UiTheme.AMBER
			draw_circle(up, 3.5, u_col)
			if selected_lookup.has(u.id):
				draw_arc(up, 5.2, 0.0, TAU, 16, Color.WHITE, 1.1, true)

		# 9. Veylan Pulsing Golden-Red Foresight Ping
		if world.rival != null and world.rival.stage != "DEFEATED" and not world.fate_usurped:
			var veylan: SimTypes.Unit = world.units.get(world.rival.unit_id, null)
			var v_alive: bool = (veylan == null) or (veylan.status == "ACTIVE")
			if v_alive:
				var vp_world: Vector2 = veylan.pos if veylan != null else world.rival.next_target_pos
				var vp: Vector2 = _w2m(vp_world)
				if world.rival.next_target_pos != Vector2.ZERO and vp_world.distance_to(world.rival.next_target_pos) > 50.0:
					var tp: Vector2 = _w2m(world.rival.next_target_pos)
					draw_line(vp, tp, Color(UiTheme.GOLD.r, UiTheme.GOLD.g, UiTheme.GOLD.b, 0.30), 1.0)
				var wave: float = 0.5 + 0.5 * sin(pulse_time * 5.2)
				var ping_col: Color = UiTheme.GOLD.lerp(UiTheme.CRIMSON, wave)
				var ring_r: float = 5.5 + wave * 6.5
				var ring_a: float = lerpf(0.90, 0.20, wave)
				draw_arc(vp, ring_r, 0.0, TAU, 24, Color(ping_col.r, ping_col.g, ping_col.b, ring_a), 1.6, true)
				draw_circle(vp, 4.0, UiTheme.CRIMSON)
				draw_circle(vp, 2.2, UiTheme.GOLD)

		# Crisp outer border
		draw_rect(Rect2(0.5, 0.5, size.x - 1.0, size.y - 1.0), UiTheme.BORDER, false, 1.0)


var _ui_built: bool = false
var _pulse_time: float = 0.0

# Top bar refs
var _top_bar: PanelContainer
var _fate_label: Label
var _title_panel: PanelContainer
var _title_label: Label
var _threat_label: Label
var _res_value_labels: Dictionary = {}
var _btn_pause: Button
var _btn_spd_1: Button
var _btn_spd_2: Button
var _btn_spd_4: Button
var _clock_label: Label
var _btn_forge: Button
var _btn_rumors: Button
var _btn_outpost: Button
var _btn_menu: Button

# Cached top bar visual states
var _cached_paused: int = -1
var _cached_speed: int = -1
var _cached_title_gold: int = -1
var _cached_bounty_red: int = -1

# Bottom-left squad roster refs
var _roster_box: VBoxContainer
var _squad_cards: Array = []

# Bottom-center spell & command strip refs
var _center_box: VBoxContainer
var _bind_echo_btn: Button
var _pending_echo_id: String = ""
var _spell_panel: PanelContainer
var _spell_widgets: Array = []
var _hint_label: Label

# Bottom-right minimap & foresight ticker refs
var _minimap_panel: PanelContainer
var _minimap: TacticalMinimap
var _ticker_label: Label

# Top-center toast banner stack refs
var _toast_box: VBoxContainer
var _toasts: Array = []


func _ready() -> void:
	_ensure_ui_built()


func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.build_theme()

	_build_top_bar()
	_build_squad_roster()
	_build_spell_strip()
	_build_minimap_panel()
	_build_toast_stack()


func _build_top_bar() -> void:
	_top_bar = PanelContainer.new()
	_top_bar.anchor_left = 0.0
	_top_bar.anchor_top = 0.0
	_top_bar.anchor_right = 1.0
	_top_bar.anchor_bottom = 0.0
	_top_bar.offset_left = 0.0
	_top_bar.offset_top = 0.0
	_top_bar.offset_right = 0.0
	_top_bar.offset_bottom = TOP_BAR_HEIGHT
	_top_bar.mouse_filter = Control.MOUSE_FILTER_STOP

	var top_sb := StyleBoxFlat.new()
	top_sb.bg_color = UiTheme.BG_PANEL
	top_sb.border_color = UiTheme.BORDER
	top_sb.border_width_bottom = 1
	top_sb.content_margin_left = 10.0
	top_sb.content_margin_right = 10.0
	top_sb.content_margin_top = 4.0
	top_sb.content_margin_bottom = 4.0
	_top_bar.add_theme_stylebox_override("panel", top_sb)
	add_child(_top_bar)

	var root_hb := HBoxContainer.new()
	root_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_hb.add_theme_constant_override("separation", 8)
	root_hb.alignment = BoxContainer.ALIGNMENT_BEGIN
	_top_bar.add_child(root_hb)

	# Left: Fate, Active Title Badge, World Threat
	var left_hb := HBoxContainer.new()
	left_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_hb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left_hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left_hb.add_theme_constant_override("separation", 8)
	root_hb.add_child(left_hb)

	_fate_label = Label.new()
	_fate_label.text = "FATE 0"
	_fate_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fate_label.add_theme_font_size_override("font_size", 12)
	_fate_label.add_theme_color_override("font_color", UiTheme.GOLD)
	left_hb.add_child(_fate_label)

	_title_panel = PanelContainer.new()
	_title_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_title_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(UiTheme.BG_CARD, UiTheme.BORDER, 4, 8, 2))
	left_hb.add_child(_title_panel)

	_title_label = Label.new()
	_title_label.text = "Ash-Born Nobody"
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.add_theme_font_size_override("font_size", 11)
	_title_label.add_theme_color_override("font_color", UiTheme.TEXT_PRIMARY)
	_title_panel.add_child(_title_label)

	_threat_label = Label.new()
	_threat_label.text = "THREAT 0"
	_threat_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_threat_label.add_theme_font_size_override("font_size", 12)
	_threat_label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	left_hb.add_child(_threat_label)

	# Spacer 1
	var sp1 := Control.new()
	sp1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_hb.add_child(sp1)

	# Center: Resources (Scrap, Alloys, Essence, Rift Cores)
	var center_hb := HBoxContainer.new()
	center_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_hb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center_hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	center_hb.add_theme_constant_override("separation", 12)
	root_hb.add_child(center_hb)

	var res_specs: Array = [
		{"key": "scrap", "label": "Scrap", "color": UiTheme.AMBER},
		{"key": "alloys", "label": "Alloys", "color": UiTheme.GREEN},
		{"key": "essence_shards", "label": "Essence", "color": UiTheme.CYAN},
		{"key": "rift_cores", "label": "Rift Cores", "color": UiTheme.VIOLET},
	]
	for spec in res_specs:
		var item_hb := HBoxContainer.new()
		item_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item_hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		item_hb.add_theme_constant_override("separation", 4)
		center_hb.add_child(item_hb)

		var dot := Panel.new()
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.custom_minimum_size = Vector2(8.0, 8.0)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var dot_sb := StyleBoxFlat.new()
		dot_sb.bg_color = spec["color"]
		dot_sb.set_corner_radius_all(4)
		dot.add_theme_stylebox_override("panel", dot_sb)
		item_hb.add_child(dot)

		var name_lbl := Label.new()
		name_lbl.text = spec["label"]
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.add_theme_font_size_override("font_size", 11)
		name_lbl.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
		item_hb.add_child(name_lbl)

		var val_lbl := Label.new()
		val_lbl.text = "0"
		val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		val_lbl.add_theme_font_size_override("font_size", 12)
		val_lbl.add_theme_color_override("font_color", UiTheme.TEXT_PRIMARY)
		item_hb.add_child(val_lbl)
		_res_value_labels[spec["key"]] = val_lbl

	# Spacer 2
	var sp2 := Control.new()
	sp2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_hb.add_child(sp2)

	# Right: Speed Pills, Clock, Divider, Action Buttons
	var right_hb := HBoxContainer.new()
	right_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_hb.size_flags_horizontal = Control.SIZE_SHRINK_END
	right_hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right_hb.add_theme_constant_override("separation", 6)
	root_hb.add_child(right_hb)

	var spd_hb := HBoxContainer.new()
	spd_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spd_hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	spd_hb.add_theme_constant_override("separation", 3)
	right_hb.add_child(spd_hb)

	_btn_pause = _make_top_button("||", Vector2(28.0, 26.0), 4)
	_btn_pause.pressed.connect(func() -> void: pause_toggled.emit())
	spd_hb.add_child(_btn_pause)

	_btn_spd_1 = _make_top_button("1x", Vector2(28.0, 26.0), 4)
	_btn_spd_1.pressed.connect(func() -> void: speed_selected.emit(1))
	spd_hb.add_child(_btn_spd_1)

	_btn_spd_2 = _make_top_button("2x", Vector2(28.0, 26.0), 4)
	_btn_spd_2.pressed.connect(func() -> void: speed_selected.emit(2))
	spd_hb.add_child(_btn_spd_2)

	_btn_spd_4 = _make_top_button("4x", Vector2(28.0, 26.0), 4)
	_btn_spd_4.pressed.connect(func() -> void: speed_selected.emit(4))
	spd_hb.add_child(_btn_spd_4)

	_clock_label = Label.new()
	_clock_label.text = "00:00"
	_clock_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_label.custom_minimum_size = Vector2(40.0, 0.0)
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock_label.add_theme_font_size_override("font_size", 12)
	_clock_label.add_theme_color_override("font_color", UiTheme.TEXT_PRIMARY)
	right_hb.add_child(_clock_label)

	var div := ColorRect.new()
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	div.color = UiTheme.BORDER
	div.custom_minimum_size = Vector2(1.0, 20.0)
	div.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right_hb.add_child(div)

	var act_hb := HBoxContainer.new()
	act_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	act_hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	act_hb.add_theme_constant_override("separation", 4)
	right_hb.add_child(act_hb)

	_btn_forge = _make_top_button("Forge [F]", Vector2(0.0, 26.0), 7)
	_btn_forge.pressed.connect(func() -> void: open_forge.emit())
	act_hb.add_child(_btn_forge)

	_btn_rumors = _make_top_button("Foresight [B]", Vector2(0.0, 26.0), 7)
	_btn_rumors.pressed.connect(func() -> void: open_rumors.emit())
	act_hb.add_child(_btn_rumors)

	_btn_outpost = _make_top_button("Outpost [T]", Vector2(0.0, 26.0), 7)
	_btn_outpost.pressed.connect(func() -> void: open_outpost.emit())
	act_hb.add_child(_btn_outpost)

	_btn_menu = _make_top_button("Menu [Esc]", Vector2(0.0, 26.0), 7)
	_btn_menu.pressed.connect(func() -> void: open_pause_menu.emit())
	act_hb.add_child(_btn_menu)

	_apply_speed_pill_styles(false, 1)


func _make_top_button(label_text: String, min_sz: Vector2, pad_x: int) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = min_sz
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 11)
	_style_compact_button(btn, UiTheme.BORDER, UiTheme.BG_CARD, pad_x, 3, UiTheme.TEXT_PRIMARY)
	return btn


func _style_compact_button(btn: Button, accent: Color, bg: Color, pad_x: int, pad_y: int, text_col: Color) -> void:
	UiTheme.apply_button_style(btn, accent, bg)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := btn.get_theme_stylebox(st) as StyleBoxFlat
		if sb != null:
			sb.content_margin_left = float(pad_x)
			sb.content_margin_right = float(pad_x)
			sb.content_margin_top = float(pad_y)
			sb.content_margin_bottom = float(pad_y)
	btn.add_theme_color_override("font_color", text_col)


func _build_squad_roster() -> void:
	_roster_box = VBoxContainer.new()
	_roster_box.anchor_left = 0.0
	_roster_box.anchor_top = 1.0
	_roster_box.anchor_right = 0.0
	_roster_box.anchor_bottom = 1.0
	_roster_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_roster_box.offset_left = 12.0
	_roster_box.offset_right = 280.0
	_roster_box.offset_top = -12.0
	_roster_box.offset_bottom = -12.0
	_roster_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roster_box.add_theme_constant_override("separation", 8)
	add_child(_roster_box)

	for i in range(MAX_SQUAD_CARDS):
		var card := _create_squad_card(i)
		_squad_cards.append(card)
		_roster_box.add_child(card["root"])
		card["root"].visible = false


func _create_squad_card(slot_idx: int) -> Dictionary:
	var root := PanelContainer.new()
	root.custom_minimum_size = Vector2(268.0, 0.0)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	root.add_theme_stylebox_override("panel", UiTheme.make_panel_style(UiTheme.BG_PANEL, UiTheme.BORDER, 6, 8, 7))

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 4)
	root.add_child(vb)

	# Header Row: Name + Rank pill + Status tag
	var hdr := HBoxContainer.new()
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_theme_constant_override("separation", 5)
	vb.add_child(hdr)

	var name_lbl := Label.new()
	name_lbl.text = "Unit"
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.add_theme_color_override("font_color", UiTheme.TEXT_PRIMARY)
	hdr.add_child(name_lbl)

	var rank_pill := PanelContainer.new()
	rank_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rank_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rank_pill.add_theme_stylebox_override("panel", UiTheme.make_panel_style(UiTheme.BG_CARD, UiTheme.BORDER, 3, 5, 1))
	hdr.add_child(rank_pill)

	var rank_lbl := Label.new()
	rank_lbl.text = "Dormant"
	rank_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rank_lbl.add_theme_font_size_override("font_size", 10)
	rank_lbl.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	rank_pill.add_child(rank_lbl)

	var status_pill := PanelContainer.new()
	status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_pill.add_theme_stylebox_override("panel", UiTheme.make_panel_style(UiTheme.BG_CARD, UiTheme.GREEN, 3, 5, 1))
	hdr.add_child(status_pill)

	var status_lbl := Label.new()
	status_lbl.text = "ACTIVE"
	status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_lbl.add_theme_font_size_override("font_size", 10)
	status_lbl.add_theme_color_override("font_color", UiTheme.GREEN)
	status_pill.add_child(status_lbl)

	# Sub-row: Aspect/Flaw pill + Weapon name colored by rarity
	var sub := HBoxContainer.new()
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub.add_theme_constant_override("separation", 6)
	vb.add_child(sub)

	var aspect_pill := PanelContainer.new()
	aspect_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aspect_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	aspect_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	aspect_pill.add_theme_stylebox_override("panel", UiTheme.make_panel_style(UiTheme.BG_DEEP, UiTheme.BORDER, 3, 5, 1))
	sub.add_child(aspect_pill)

	var aspect_lbl := Label.new()
	aspect_lbl.text = "Umbral Veil · Ash-Blind"
	aspect_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aspect_lbl.add_theme_font_size_override("font_size", 10)
	aspect_lbl.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	aspect_pill.add_child(aspect_lbl)

	var weapon_lbl := Label.new()
	weapon_lbl.text = "Monoblade"
	weapon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weapon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_lbl.clip_text = true
	weapon_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	weapon_lbl.add_theme_font_size_override("font_size", 10)
	weapon_lbl.add_theme_color_override("font_color", UiTheme.RARITY_COMMON)
	sub.add_child(weapon_lbl)

	# Essence Bar + Shield Indicator
	var ess_row := HBoxContainer.new()
	ess_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ess_row.add_theme_constant_override("separation", 5)
	vb.add_child(ess_row)

	var ess_tag := Label.new()
	ess_tag.text = "ESS"
	ess_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ess_tag.add_theme_font_size_override("font_size", 10)
	ess_tag.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	ess_row.add_child(ess_tag)

	var ess_bar := EssenceBar.new()
	ess_row.add_child(ess_bar)

	var ess_val := Label.new()
	ess_val.text = "60/60"
	ess_val.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ess_val.custom_minimum_size = Vector2(38.0, 0.0)
	ess_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ess_val.add_theme_font_size_override("font_size", 10)
	ess_val.add_theme_color_override("font_color", UiTheme.CYAN)
	ess_row.add_child(ess_val)

	var shield_pill := PanelContainer.new()
	shield_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shield_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shield_pill.visible = false
	shield_pill.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color(UiTheme.CYAN.r, UiTheme.CYAN.g, UiTheme.CYAN.b, 0.14), UiTheme.CYAN, 3, 5, 0))
	ess_row.add_child(shield_pill)

	var shield_lbl := Label.new()
	shield_lbl.text = "SHD 0"
	shield_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shield_lbl.add_theme_font_size_override("font_size", 10)
	shield_lbl.add_theme_color_override("font_color", UiTheme.CYAN)
	shield_pill.add_child(shield_lbl)

	# 7-Limb Readout Row (HD, CH, ST, LA, RA, LL, RL)
	var limb_hb := HBoxContainer.new()
	limb_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	limb_hb.add_theme_constant_override("separation", 3)
	vb.add_child(limb_hb)

	var limb_pills: Dictionary = {}
	for spec in LIMB_SHORT_CODES:
		var pill := LimbMiniPill.new(spec["code"])
		limb_hb.add_child(pill)
		limb_pills[spec["key"]] = pill

	var card := {
		"root": root,
		"name_lbl": name_lbl,
		"rank_pill": rank_pill,
		"rank_lbl": rank_lbl,
		"status_pill": status_pill,
		"status_lbl": status_lbl,
		"aspect_lbl": aspect_lbl,
		"weapon_lbl": weapon_lbl,
		"ess_bar": ess_bar,
		"ess_val": ess_val,
		"shield_pill": shield_pill,
		"shield_lbl": shield_lbl,
		"limb_pills": limb_pills,
		"unit_id": "",
		"cached_selected": -1,
		"cached_status": "",
		"cached_rank": "",
		"hovered": false,
	}

	root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				var uid: String = str(_squad_cards[slot_idx]["unit_id"])
				if uid != "":
					unit_card_clicked.emit(uid)
					root.accept_event()
	)
	root.mouse_entered.connect(func() -> void:
		_squad_cards[slot_idx]["hovered"] = true
		_refresh_card_border(_squad_cards[slot_idx])
	)
	root.mouse_exited.connect(func() -> void:
		_squad_cards[slot_idx]["hovered"] = false
		_refresh_card_border(_squad_cards[slot_idx])
	)

	return card


func _build_spell_strip() -> void:
	_center_box = VBoxContainer.new()
	_center_box.anchor_left = 0.5
	_center_box.anchor_top = 1.0
	_center_box.anchor_right = 0.5
	_center_box.anchor_bottom = 1.0
	_center_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_center_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_center_box.offset_left = -225.0
	_center_box.offset_right = 225.0
	_center_box.offset_top = -10.0
	_center_box.offset_bottom = -10.0
	_center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_box.add_theme_constant_override("separation", 5)
	add_child(_center_box)

	# Contextual Bind Echo Pill
	var echo_wrap := CenterContainer.new()
	echo_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_box.add_child(echo_wrap)

	_bind_echo_btn = Button.new()
	_bind_echo_btn.text = "Bind Echo [RMB/Click]"
	_bind_echo_btn.visible = false
	_bind_echo_btn.focus_mode = Control.FOCUS_NONE
	_bind_echo_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_bind_echo_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_bind_echo_btn.custom_minimum_size = Vector2(180.0, 26.0)
	_bind_echo_btn.add_theme_font_size_override("font_size", 11)
	_style_compact_button(_bind_echo_btn, UiTheme.VIOLET, UiTheme.BG_CARD.lerp(UiTheme.VIOLET, 0.22), 12, 4, Color(0.95, 0.92, 1.0, 1.0))
	_bind_echo_btn.pressed.connect(func() -> void:
		if _pending_echo_id != "":
			bind_echo_clicked.emit(_pending_echo_id)
	)
	echo_wrap.add_child(_bind_echo_btn)

	# Main Spell Bar Panel
	_spell_panel = PanelContainer.new()
	_spell_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_spell_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_spell_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(UiTheme.BG_PANEL, UiTheme.BORDER, 6, 8, 6))
	_center_box.add_child(_spell_panel)

	var spell_hb := HBoxContainer.new()
	spell_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spell_hb.add_theme_constant_override("separation", 8)
	_spell_panel.add_child(spell_hb)

	for spec in SPELL_SLOTS:
		var sp_id: String = spec["id"]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(140.0, 44.0)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		UiTheme.apply_button_style(btn, UiTheme.BORDER, UiTheme.BG_CARD)

		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 8)
		margin.add_theme_constant_override("margin_right", 8)
		margin.add_theme_constant_override("margin_top", 5)
		margin.add_theme_constant_override("margin_bottom", 5)
		btn.add_child(margin)

		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 3)
		margin.add_child(vb)

		var top_row := HBoxContainer.new()
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_theme_constant_override("separation", 5)
		vb.add_child(top_row)

		var key_lbl := Label.new()
		key_lbl.text = "[%s]" % spec["key"]
		key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key_lbl.add_theme_font_size_override("font_size", 11)
		key_lbl.add_theme_color_override("font_color", UiTheme.CYAN)
		top_row.add_child(key_lbl)

		var name_lbl := Label.new()
		name_lbl.text = spec["fallback_name"]
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.add_theme_font_size_override("font_size", 11)
		name_lbl.add_theme_color_override("font_color", UiTheme.TEXT_PRIMARY)
		top_row.add_child(name_lbl)

		var bot_row := HBoxContainer.new()
		bot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bot_row.add_theme_constant_override("separation", 4)
		vb.add_child(bot_row)

		var cost_lbl := Label.new()
		cost_lbl.text = "%d ESS" % int(spec["fallback_cost"])
		cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost_lbl.add_theme_font_size_override("font_size", 10)
		cost_lbl.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
		bot_row.add_child(cost_lbl)

		var cd_lbl := Label.new()
		cd_lbl.text = "READY"
		cd_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cd_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cd_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cd_lbl.add_theme_font_size_override("font_size", 10)
		cd_lbl.add_theme_color_override("font_color", UiTheme.GREEN)
		bot_row.add_child(cd_lbl)

		btn.pressed.connect(func() -> void: spell_clicked.emit(sp_id))
		spell_hb.add_child(btn)

		_spell_widgets.append({
			"id": sp_id,
			"key": spec["key"],
			"fallback_name": spec["fallback_name"],
			"fallback_cost": spec["fallback_cost"],
			"btn": btn,
			"key_lbl": key_lbl,
			"name_lbl": name_lbl,
			"cost_lbl": cost_lbl,
			"cd_lbl": cd_lbl,
			"cached_primed": -1,
			"cached_usable": -1,
		})

	# Subtle 1-line tactical controls hint
	_hint_label = Label.new()
	_hint_label.text = "LMB Select · RMB Order · Shift+RMB Queue · Space Pause · F5/F9 Save/Load"
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override("font_size", 11)
	_hint_label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	_center_box.add_child(_hint_label)


func _build_minimap_panel() -> void:
	_minimap_panel = PanelContainer.new()
	_minimap_panel.anchor_left = 1.0
	_minimap_panel.anchor_top = 1.0
	_minimap_panel.anchor_right = 1.0
	_minimap_panel.anchor_bottom = 1.0
	_minimap_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_minimap_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_minimap_panel.offset_left = -200.0
	_minimap_panel.offset_right = -12.0
	_minimap_panel.offset_top = -12.0
	_minimap_panel.offset_bottom = -12.0
	_minimap_panel.custom_minimum_size = Vector2(188.0, 0.0)
	_minimap_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_minimap_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(UiTheme.BG_PANEL, UiTheme.BORDER, 6, 8, 8))
	add_child(_minimap_panel)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 6)
	_minimap_panel.add_child(vb)

	_minimap = TacticalMinimap.new()
	_minimap.map_clicked.connect(func(wp: Vector2) -> void: minimap_clicked.emit(wp))
	vb.add_child(_minimap)

	_ticker_label = Label.new()
	_ticker_label.text = "Veylan: OUTPOST PREP"
	_ticker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ticker_label.custom_minimum_size = Vector2(172.0, 16.0)
	_ticker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ticker_label.clip_text = true
	_ticker_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_ticker_label.add_theme_font_size_override("font_size", 10)
	_ticker_label.add_theme_color_override("font_color", UiTheme.GOLD)
	vb.add_child(_ticker_label)


func _build_toast_stack() -> void:
	_toast_box = VBoxContainer.new()
	_toast_box.anchor_left = 0.5
	_toast_box.anchor_top = 0.0
	_toast_box.anchor_right = 0.5
	_toast_box.anchor_bottom = 0.0
	_toast_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_box.offset_left = -230.0
	_toast_box.offset_right = 230.0
	_toast_box.offset_top = 54.0
	_toast_box.offset_bottom = 54.0
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_box.add_theme_constant_override("separation", 6)
	add_child(_toast_box)


func sync_state(sim: Simulation, selected_ids: Array, primed_spell_id: String) -> void:
	_ensure_ui_built()

	var selected_set: Dictionary = {}
	for sid in selected_ids:
		selected_set[str(sid)] = true

	if sim == null or sim.world == null:
		_sync_empty_state()
		return

	var w: SimTypes.WorldState = sim.world
	var data: DataRegistry = sim.data

	# 1. Top Bar
	_fate_label.text = "FATE %d" % w.player_fate
	_title_label.text = w.active_title if w.active_title != "" else "Ash-Born Nobody"
	var title_gold: int = 1 if (w.fate_usurped or w.titles.size() > 1) else 0
	if title_gold != _cached_title_gold:
		_cached_title_gold = title_gold
		var border_col: Color = UiTheme.GOLD if title_gold == 1 else UiTheme.BORDER
		_title_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(UiTheme.BG_CARD, border_col, 4, 8, 2))
		_title_label.add_theme_color_override("font_color", UiTheme.GOLD if title_gold == 1 else UiTheme.TEXT_PRIMARY)

	_threat_label.text = "THREAT %d" % w.world_threat
	if w.world_threat >= 40:
		_threat_label.add_theme_color_override("font_color", UiTheme.CRIMSON)
	elif w.world_threat > 0:
		_threat_label.add_theme_color_override("font_color", UiTheme.AMBER)
	else:
		_threat_label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)

	for rk in _res_value_labels.keys():
		var lbl: Label = _res_value_labels[rk]
		lbl.text = str(int(w.resources.get(rk, 0)))

	_apply_speed_pill_styles(w.paused, w.speed_mult)

	var total_sec: int = maxi(0, int(floor(w.sim_time)))
	_clock_label.text = "%02d:%02d" % [total_sec / 60, total_sec % 60]
	_clock_label.add_theme_color_override("font_color", UiTheme.AMBER if w.paused else UiTheme.TEXT_PRIMARY)

	var bounty_flag: int = 1 if (w.rival != null and w.rival.bounty_active and not w.fate_usurped) else 0
	if bounty_flag != _cached_bounty_red:
		_cached_bounty_red = bounty_flag
		if bounty_flag == 1:
			_style_compact_button(_btn_rumors, UiTheme.CRIMSON, UiTheme.BG_CARD.lerp(UiTheme.CRIMSON, 0.14), 7, 3, UiTheme.TEXT_PRIMARY)
		else:
			_style_compact_button(_btn_rumors, UiTheme.BORDER, UiTheme.BG_CARD, 7, 3, UiTheme.TEXT_PRIMARY)

	# 2. Bottom-Left Squad Roster (up to 3 cards)
	var shown_count: int = mini(w.squad_ids.size(), MAX_SQUAD_CARDS)
	for i in range(MAX_SQUAD_CARDS):
		var card: Dictionary = _squad_cards[i]
		var card_root: PanelContainer = card["root"]
		if i >= shown_count:
			card_root.visible = false
			card["unit_id"] = ""
			continue

		var uid: String = str(w.squad_ids[i])
		var u: SimTypes.Unit = w.units.get(uid, null)
		if u == null:
			card_root.visible = false
			card["unit_id"] = ""
			continue

		card_root.visible = true
		card["unit_id"] = u.id
		_sync_squad_card(card, u, data, selected_set.has(u.id))

	# 3. Primary Selected Unit (for Spells & Bind Echo)
	var primary_unit: SimTypes.Unit = _resolve_selected_unit(w, selected_ids)
	var spell_unit: SimTypes.Unit = primary_unit
	if spell_unit == null and w.units.has("hero_1"):
		spell_unit = w.units["hero_1"]

	_sync_spell_buttons(spell_unit, data, primed_spell_id)
	_sync_bind_echo_button(w, primary_unit)

	# 4. Bottom-Right Minimap & Foresight Ticker
	_minimap.world = w
	_minimap.selected_lookup = selected_set
	_minimap.queue_redraw()
	_sync_foresight_ticker(w)


func _sync_empty_state() -> void:
	_fate_label.text = "FATE 0"
	_title_label.text = "Ash-Born Nobody"
	_threat_label.text = "THREAT 0"
	_threat_label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	for rk in _res_value_labels.keys():
		(_res_value_labels[rk] as Label).text = "0"
	_apply_speed_pill_styles(false, 1)
	_clock_label.text = "00:00"
	_clock_label.add_theme_color_override("font_color", UiTheme.TEXT_PRIMARY)
	for card in _squad_cards:
		(card["root"] as PanelContainer).visible = false
		card["unit_id"] = ""
	_sync_spell_buttons(null, null, "")
	_pending_echo_id = ""
	_bind_echo_btn.visible = false
	_minimap.world = null
	_minimap.selected_lookup = {}
	_minimap.queue_redraw()
	_ticker_label.text = "Awaiting Deployment"
	_ticker_label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)


func _apply_speed_pill_styles(is_paused: bool, spd: int) -> void:
	var p_int: int = 1 if is_paused else 0
	if p_int == _cached_paused and spd == _cached_speed:
		return
	_cached_paused = p_int
	_cached_speed = spd

	if is_paused:
		_style_compact_button(_btn_pause, UiTheme.AMBER, UiTheme.BG_CARD.lerp(UiTheme.AMBER, 0.24), 4, 3, UiTheme.AMBER)
	else:
		_style_compact_button(_btn_pause, UiTheme.BORDER, UiTheme.BG_CARD, 4, 3, UiTheme.TEXT_MUTED)

	var pills: Array = [
		{"btn": _btn_spd_1, "spd": 1},
		{"btn": _btn_spd_2, "spd": 2},
		{"btn": _btn_spd_4, "spd": 4},
	]
	for p in pills:
		var btn: Button = p["btn"]
		var active: bool = (not is_paused) and (spd == int(p["spd"]))
		if active:
			_style_compact_button(btn, UiTheme.CYAN, UiTheme.BG_CARD.lerp(UiTheme.CYAN, 0.22), 4, 3, UiTheme.CYAN)
		else:
			_style_compact_button(btn, UiTheme.BORDER, UiTheme.BG_CARD, 4, 3, UiTheme.TEXT_MUTED)


func _sync_squad_card(card: Dictionary, u: SimTypes.Unit, data: DataRegistry, is_selected: bool) -> void:
	var root: PanelContainer = card["root"]
	(card["name_lbl"] as Label).text = u.name

	# Rank Pill
	if card["cached_rank"] != u.rank:
		card["cached_rank"] = u.rank
		var r_lbl: Label = card["rank_lbl"]
		var r_pill: PanelContainer = card["rank_pill"]
		r_lbl.text = u.rank
		var r_col: Color = UiTheme.TEXT_MUTED
		if u.rank == "Awakened":
			r_col = UiTheme.CYAN
		elif u.rank == "Ascended":
			r_col = UiTheme.GOLD
		r_lbl.add_theme_color_override("font_color", r_col)
		r_pill.add_theme_stylebox_override("panel", UiTheme.make_panel_style(UiTheme.BG_CARD, r_col if u.rank != "Dormant" else UiTheme.BORDER, 3, 5, 1))

	# Status Tag
	if card["cached_status"] != u.status:
		card["cached_status"] = u.status
		var s_lbl: Label = card["status_lbl"]
		var s_pill: PanelContainer = card["status_pill"]
		s_lbl.text = u.status
		var s_col: Color = UiTheme.GREEN
		if u.status == "KO":
			s_col = UiTheme.AMBER
		elif u.status == "DEAD":
			s_col = UiTheme.CRIMSON
		s_lbl.add_theme_color_override("font_color", s_col)
		s_pill.add_theme_stylebox_override("panel", UiTheme.make_panel_style(UiTheme.BG_CARD, s_col, 3, 5, 1))
		root.modulate = Color(0.78, 0.70, 0.70, 0.88) if u.status == "DEAD" else Color.WHITE

	# Card border & selected highlight
	var sel_int: int = 1 if is_selected else 0
	if card["cached_selected"] != sel_int:
		card["cached_selected"] = sel_int
		_refresh_card_border(card)

	# Aspect / Flaw Pill
	var asp_name: String = _resolve_aspect_name(u, data)
	var flaw_name: String = _resolve_flaw_name(u, data)
	var af_lbl: Label = card["aspect_lbl"]
	if asp_name != "" and flaw_name != "":
		af_lbl.text = "%s · %s" % [asp_name, flaw_name]
	elif asp_name != "":
		af_lbl.text = asp_name
	elif u.is_echo:
		af_lbl.text = "Bound Echo"
	else:
		af_lbl.text = "Unaligned"

	# Weapon Label colored by rarity
	var w_lbl: Label = card["weapon_lbl"]
	var weapon_tooltip: String = "Unarmed"
	if u.weapon != null:
		var r_col: Color = UiTheme.rarity_color(u.weapon.rarity)
		w_lbl.add_theme_color_override("font_color", r_col)
		if u.weapon.ego_name != "":
			if u.weapon.custom_named:
				w_lbl.text = "[%s] %s" % [u.weapon.rarity, u.weapon.name]
			else:
				w_lbl.text = "[%s] %s" % [u.weapon.rarity, u.weapon.ego_name]
			weapon_tooltip = "[%s] %s — Ego: %s\n%s" % [u.weapon.rarity, u.weapon.name, u.weapon.ego_name, u.weapon.ego_desc]
		elif u.weapon.rarity != "Common":
			w_lbl.text = "[%s] %s" % [u.weapon.rarity, u.weapon.name]
			weapon_tooltip = "[%s] %s (DMG %.0f, AP %.0f%%)" % [u.weapon.rarity, u.weapon.name, u.weapon.damage, u.weapon.armor_pen * 100.0]
		else:
			w_lbl.text = u.weapon.name
			weapon_tooltip = "%s (DMG %.0f)" % [u.weapon.name, u.weapon.damage]
	else:
		w_lbl.text = "Unarmed"
		w_lbl.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)

	# Essence Bar & Ward Shield
	var ess_bar: EssenceBar = card["ess_bar"]
	var max_e: float = maxf(1.0, u.max_essence)
	var e_ratio: float = clampf(u.essence / max_e, 0.0, 1.0)
	var e_col: Color = UiTheme.CYAN if u.status == "ACTIVE" else UiTheme.TEXT_MUTED
	if not is_equal_approx(ess_bar.ratio, e_ratio) or not ess_bar.fill_color.is_equal_approx(e_col):
		ess_bar.ratio = e_ratio
		ess_bar.fill_color = e_col
		ess_bar.queue_redraw()
	(card["ess_val"] as Label).text = "%d/%d" % [int(floor(u.essence)), int(round(max_e))]

	var sh_pill: PanelContainer = card["shield_pill"]
	if u.ward_shield > 0.5:
		sh_pill.visible = true
		(card["shield_lbl"] as Label).text = "SHD %d" % int(ceil(u.ward_shield))
	else:
		sh_pill.visible = false

	# 7-Limb Compact Readout
	var limb_pills: Dictionary = card["limb_pills"]
	for lk in limb_pills.keys():
		var pill: LimbMiniPill = limb_pills[lk]
		var ls: SimTypes.LimbState = u.limbs.get(lk, null)
		if ls != null:
			var ratio: float = ls.hp / maxf(1.0, ls.max_hp)
			var is_bld: bool = ls.bleed_rate > 0.01
			var is_crip: bool = ls.crippled or ls.hp <= 0.0
			pill.set_limb_data(ratio, is_bld, is_crip, u.status == "DEAD")
		else:
			pill.set_limb_data(1.0, false, false, u.status == "DEAD")

	root.tooltip_text = "%s (%s · %s)\nWeapon: %s" % [u.name, u.rank, u.status, weapon_tooltip]


func _refresh_card_border(card: Dictionary) -> void:
	var root: PanelContainer = card["root"]
	var is_selected: bool = int(card["cached_selected"]) == 1
	var hovered: bool = bool(card["hovered"])
	var bg: Color = UiTheme.BG_PANEL
	var border: Color = UiTheme.BORDER
	var border_w: int = 1
	if is_selected:
		bg = UiTheme.BG_CARD.lerp(UiTheme.CYAN, 0.10)
		bg.a = 0.96
		border = UiTheme.CYAN
		border_w = 2
	elif hovered:
		bg = UiTheme.BG_CARD_ALT
		bg.a = 0.95
		border = UiTheme.BORDER_HOVER

	var sb := UiTheme.make_panel_style(bg, border, 6, 8, 7)
	sb.set_border_width_all(border_w)
	root.add_theme_stylebox_override("panel", sb)


func _sync_spell_buttons(unit: SimTypes.Unit, data: DataRegistry, primed_spell_id: String) -> void:
	for sw in _spell_widgets:
		var sp_id: String = sw["id"]
		var btn: Button = sw["btn"]
		var key_lbl: Label = sw["key_lbl"]
		var name_lbl: Label = sw["name_lbl"]
		var cost_lbl: Label = sw["cost_lbl"]
		var cd_lbl: Label = sw["cd_lbl"]

		var sp_name: String = sw["fallback_name"]
		var sp_cost: float = float(sw["fallback_cost"])
		var sp_desc: String = ""
		if data != null:
			var sdef: SimTypes.SpellDef = data.get_spell_def(sp_id)
			if sdef != null:
				sp_name = sdef.name
				sp_cost = sdef.essence_cost
				sp_desc = sdef.description

		name_lbl.text = sp_name
		cost_lbl.text = "%d ESS" % int(round(sp_cost))
		btn.tooltip_text = "[%s] %s (%d ESS)\n%s" % [sw["key"], sp_name, int(round(sp_cost)), sp_desc]

		var cd_rem: float = 0.0
		var active_unit: bool = unit != null and unit.status == "ACTIVE"
		var enough_ess: bool = active_unit and unit.essence >= sp_cost
		if unit != null:
			cd_rem = maxf(0.0, float(unit.spell_cooldowns.get(sp_id, 0.0)))

		var is_primed: bool = (primed_spell_id == sp_id)
		var is_usable: bool = active_unit and enough_ess and cd_rem <= 0.01

		if cd_rem > 0.01:
			cd_lbl.text = "%.1fs" % cd_rem
			cd_lbl.add_theme_color_override("font_color", UiTheme.AMBER)
			cost_lbl.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
		elif not active_unit:
			cd_lbl.text = unit.status if unit != null else "IDLE"
			cd_lbl.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
			cost_lbl.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
		elif not enough_ess:
			cd_lbl.text = "LOW ESS"
			cd_lbl.add_theme_color_override("font_color", UiTheme.CRIMSON)
			cost_lbl.add_theme_color_override("font_color", UiTheme.CRIMSON)
		else:
			cd_lbl.text = "PRIMED" if is_primed else "READY"
			cd_lbl.add_theme_color_override("font_color", UiTheme.CYAN if is_primed else UiTheme.GREEN)
			cost_lbl.add_theme_color_override("font_color", UiTheme.CYAN)

		var primed_i: int = 1 if is_primed else 0
		var usable_i: int = 1 if is_usable else 0
		if sw["cached_primed"] != primed_i or sw["cached_usable"] != usable_i:
			sw["cached_primed"] = primed_i
			sw["cached_usable"] = usable_i
			if is_primed:
				UiTheme.apply_button_style(btn, UiTheme.CYAN, UiTheme.BG_CARD.lerp(UiTheme.CYAN, 0.22))
				for st in ["normal", "hover", "pressed"]:
					var sb := btn.get_theme_stylebox(st) as StyleBoxFlat
					if sb != null:
						sb.set_border_width_all(2)
				key_lbl.add_theme_color_override("font_color", UiTheme.GOLD)
			elif is_usable:
				UiTheme.apply_button_style(btn, UiTheme.BORDER, UiTheme.BG_CARD)
				key_lbl.add_theme_color_override("font_color", UiTheme.CYAN)
			else:
				UiTheme.apply_button_style(btn, UiTheme.BORDER, UiTheme.BG_DEEP)
				key_lbl.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)


func _sync_bind_echo_button(w: SimTypes.WorldState, selected_unit: SimTypes.Unit) -> void:
	if selected_unit == null or selected_unit.status != "ACTIVE" or w.echo_drops.is_empty():
		_pending_echo_id = ""
		_bind_echo_btn.visible = false
		return

	var best_id: String = ""
	var best_name: String = ""
	var best_dist: float = ECHO_BIND_RANGE + 0.001

	for ed_var in w.echo_drops:
		if typeof(ed_var) != TYPE_DICTIONARY:
			continue
		var ed: Dictionary = ed_var
		if bool(ed.get("bound", false)):
			continue
		var ep: Vector2 = SimTypes.arr_to_vec2(ed.get("pos", [0.0, 0.0]), Vector2(INF, INF))
		if not SimTypes.is_finite_vec2(ep):
			continue
		var d: float = selected_unit.pos.distance_to(ep)
		if d <= ECHO_BIND_RANGE and d < best_dist:
			best_dist = d
			best_id = str(ed.get("id", ""))
			best_name = str(ed.get("name", "Echo"))

	if best_id != "":
		_pending_echo_id = best_id
		_bind_echo_btn.visible = true
		_bind_echo_btn.text = "Bind Echo [RMB/Click]"
		_bind_echo_btn.tooltip_text = "Bind %s to your squad (%.0fpx away)" % [best_name, best_dist]
	else:
		_pending_echo_id = ""
		_bind_echo_btn.visible = false


func _sync_foresight_ticker(w: SimTypes.WorldState) -> void:
	if w.fate_usurped or (w.rival != null and w.rival.stage == "DEFEATED"):
		_ticker_label.text = "FATE USURPED"
		_ticker_label.add_theme_color_override("font_color", UiTheme.GOLD)
		return
	if w.rival == null:
		_ticker_label.text = "Foresight Quiet"
		_ticker_label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
		return

	var stage_raw: String = w.rival.stage
	if stage_raw == "ATTEMPT_RIFT" and w.rival.last_rumor_stage == "RIFT_PATROL":
		stage_raw = "RIFT_PATROL"
	var stage_label: String = stage_raw.replace("_", " ")
	var eta: int = maxi(0, int(ceil(w.rival.eta_seconds)))
	if eta > 0:
		_ticker_label.text = "Veylan: %s (ETA %ds)" % [stage_label, eta]
	else:
		_ticker_label.text = "Veylan: %s" % stage_label

	if w.rival.stage == "HOSTILE_PURSUIT" or w.rival.bounty_active:
		_ticker_label.add_theme_color_override("font_color", UiTheme.CRIMSON)
	elif w.rival.stage in ["MARCH_CACHE", "CLAIM_CACHE", "MARCH_RIFT", "ATTEMPT_RIFT"]:
		_ticker_label.add_theme_color_override("font_color", UiTheme.AMBER)
	else:
		_ticker_label.add_theme_color_override("font_color", UiTheme.GOLD)


func _resolve_selected_unit(w: SimTypes.WorldState, selected_ids: Array) -> SimTypes.Unit:
	var fallback: SimTypes.Unit = null
	for sid in selected_ids:
		var u: SimTypes.Unit = w.units.get(str(sid), null)
		if u != null and u.faction == "player":
			if u.status == "ACTIVE":
				return u
			if fallback == null:
				fallback = u
	return fallback


func _resolve_aspect_name(u: SimTypes.Unit, data: DataRegistry) -> String:
	if u.aspect_id == "":
		return ""
	if data != null:
		var adef: SimTypes.AspectDef = data.get_aspect_def(u.aspect_id)
		if adef != null and adef.name != "":
			return adef.name
	return _humanize_id(u.aspect_id)


func _resolve_flaw_name(u: SimTypes.Unit, data: DataRegistry) -> String:
	if u.flaw_id == "":
		return ""
	if data != null:
		var fdef: SimTypes.FlawDef = data.get_flaw_def(u.flaw_id)
		if fdef != null and fdef.name != "":
			return fdef.name
	return _humanize_id(u.flaw_id)


func _humanize_id(raw_id: String) -> String:
	var parts: PackedStringArray = raw_id.split("_", false)
	var out: PackedStringArray = []
	for p in parts:
		if p.length() > 0:
			out.append(p.capitalize())
	return " ".join(out)


func step_ui(dt: float) -> void:
	_ensure_ui_built()
	if dt > 0.0:
		_pulse_time += dt

	if _minimap != null:
		_minimap.pulse_time = _pulse_time
		if _minimap.visible:
			_minimap.queue_redraw()

	if _toasts.is_empty():
		return

	var safe_dt: float = maxf(0.0, dt)
	var survivors: Array = []
	for entry in _toasts:
		var panel: PanelContainer = entry["node"]
		if not is_instance_valid(panel):
			continue
		var ttl: float = float(entry["ttl"]) - safe_dt
		if ttl <= 0.0:
			if panel.get_parent() == _toast_box:
				_toast_box.remove_child(panel)
			panel.queue_free()
			continue
		entry["ttl"] = ttl
		if ttl < TOAST_FADE_TIME:
			panel.modulate.a = clampf(ttl / TOAST_FADE_TIME, 0.0, 1.0)
		else:
			panel.modulate.a = 1.0
		survivors.append(entry)
	_toasts = survivors


func push_toast(text: String, color_name: String = "cyan") -> void:
	_ensure_ui_built()
	var clean_text: String = text.strip_edges()
	if clean_text == "":
		return

	while _toasts.size() >= MAX_TOASTS:
		var oldest: Dictionary = _toasts.pop_front()
		var old_node: Node = oldest.get("node", null)
		if is_instance_valid(old_node):
			if old_node.get_parent() == _toast_box:
				_toast_box.remove_child(old_node)
			old_node.queue_free()

	var accent: Color = UiTheme.named_color(color_name)
	var toast_panel := PanelContainer.new()
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.custom_minimum_size = Vector2(260.0, 0.0)
	toast_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(UiTheme.BG_PANEL, Color(accent, 0.78), 5, 10, 6))

	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 8)
	toast_panel.add_child(hb)

	var bar := ColorRect.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.color = accent
	bar.custom_minimum_size = Vector2(3.0, 16.0)
	bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hb.add_child(bar)

	var lbl := Label.new()
	lbl.text = clean_text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", UiTheme.TEXT_PRIMARY)
	hb.add_child(lbl)

	_toast_box.add_child(toast_panel)
	_toasts.append({
		"node": toast_panel,
		"ttl": TOAST_DURATION,
	})
