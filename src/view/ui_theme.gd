class_name UiTheme
extends RefCounted

## Linear-grade Dark-Mode UI Theme & Color Tokens for ASH & FATE.
## Crisp 1px borders, high-contrast slate surfaces, and semantic accents readable at 1280x720.

# Core Surfaces & Borders
const BG_DEEP: Color = Color(0x0D / 255.0, 0x10 / 255.0, 0x15 / 255.0, 1.0)
const BG_PANEL: Color = Color(0x11 / 255.0, 0x14 / 255.0, 0x19 / 255.0, 0.94)
const BG_CARD: Color = Color(0x18 / 255.0, 0x1C / 255.0, 0x23 / 255.0, 1.0)
const BG_CARD_ALT: Color = Color(0x21 / 255.0, 0x27 / 255.0, 0x31 / 255.0, 1.0)
const BORDER: Color = Color(0x2B / 255.0, 0x31 / 255.0, 0x3D / 255.0, 1.0)
const BORDER_HOVER: Color = Color(0x3E / 255.0, 0x47 / 255.0, 0x58 / 255.0, 1.0)

# Typography
const TEXT_PRIMARY: Color = Color(0xE8 / 255.0, 0xEC / 255.0, 0xF2 / 255.0, 1.0)
const TEXT_MUTED: Color = Color(0x8B / 255.0, 0x94 / 255.0, 0xA6 / 255.0, 1.0)

# Semantic Accents
const AMBER: Color = Color(0xE5 / 255.0, 0x8A / 255.0, 0x3C / 255.0, 1.0)
const CYAN: Color = Color(0x4D / 255.0, 0xC9 / 255.0, 0xD6 / 255.0, 1.0)
const VIOLET: Color = Color(0x9B / 255.0, 0x6B / 255.0, 0xFF / 255.0, 1.0)
const CRIMSON: Color = Color(0xE0 / 255.0, 0x52 / 255.0, 0x52 / 255.0, 1.0)
const GOLD: Color = Color(0xE8 / 255.0, 0xB8 / 255.0, 0x4A / 255.0, 1.0)
const GREEN: Color = Color(0x46 / 255.0, 0xC9 / 255.0, 0x80 / 255.0, 1.0)

# Item Rarity Colors
const RARITY_COMMON: Color = Color(0x9C / 255.0, 0xA3 / 255.0, 0xAF / 255.0, 1.0)
const RARITY_UNCOMMON: Color = Color(0x46 / 255.0, 0xC9 / 255.0, 0x80 / 255.0, 1.0)
const RARITY_RARE: Color = Color(0x4D / 255.0, 0xC9 / 255.0, 0xD6 / 255.0, 1.0)
const RARITY_EPIC: Color = Color(0xA8 / 255.0, 0x55 / 255.0, 0xF7 / 255.0, 1.0)
const RARITY_LEGENDARY: Color = Color(0xF5 / 255.0, 0x9E / 255.0, 0x0B / 255.0, 1.0)
const RARITY_MYTHIC: Color = Color(0xF4 / 255.0, 0x3F / 255.0, 0x5E / 255.0, 1.0)


static func rarity_color(rarity: String) -> Color:
	match rarity.strip_edges().to_lower():
		"common":
			return RARITY_COMMON
		"uncommon":
			return RARITY_UNCOMMON
		"rare":
			return RARITY_RARE
		"epic":
			return RARITY_EPIC
		"legendary":
			return RARITY_LEGENDARY
		"mythic":
			return RARITY_MYTHIC
		_:
			return RARITY_COMMON


static func named_color(color_name: String) -> Color:
	match color_name.strip_edges().to_lower():
		"amber", "forge", "orange":
			return AMBER
		"cyan", "arcana", "blue":
			return CYAN
		"violet", "magenta", "purple", "rift":
			return VIOLET
		"crimson", "red", "bleed", "danger":
			return CRIMSON
		"gold", "fate", "yellow":
			return GOLD
		"green", "emerald", "safe":
			return GREEN
		"muted", "gray", "grey":
			return TEXT_MUTED
		_:
			return CYAN


static func make_panel_style(
	bg: Color = BG_PANEL,
	border: Color = BORDER,
	radius: int = 6,
	pad_x: int = 12,
	pad_y: int = 10
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1 if border.a > 0.001 else 0)
	sb.set_corner_radius_all(maxi(0, radius))
	sb.content_margin_left = float(pad_x)
	sb.content_margin_right = float(pad_x)
	sb.content_margin_top = float(pad_y)
	sb.content_margin_bottom = float(pad_y)
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.0
	return sb


static func make_button_style(bg: Color, border: Color, radius: int = 5) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1 if border.a > 0.001 else 0)
	sb.set_corner_radius_all(maxi(0, radius))
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.0
	return sb


static func apply_button_style(btn: Button, accent: Color = BORDER, bg: Color = BG_CARD) -> void:
	if btn == null:
		return
	var is_default_border: bool = accent.is_equal_approx(BORDER)
	var normal_sb: StyleBoxFlat = make_button_style(bg, accent, 5)
	var hover_bg: Color = BG_CARD_ALT if (is_default_border and bg.is_equal_approx(BG_CARD)) else (bg.lightened(0.08) if is_default_border else bg.lerp(accent, 0.14))
	var hover_border: Color = BORDER_HOVER if is_default_border else accent.lightened(0.16)
	var hover_sb: StyleBoxFlat = make_button_style(hover_bg, hover_border, 5)
	var pressed_bg: Color = bg.darkened(0.10) if is_default_border else bg.lerp(accent, 0.24)
	var pressed_border: Color = CYAN if is_default_border else accent
	var pressed_sb: StyleBoxFlat = make_button_style(pressed_bg, pressed_border, 5)
	var disabled_sb: StyleBoxFlat = make_button_style(Color(bg, 0.45), Color(BORDER if is_default_border else accent, 0.38), 5)

	btn.add_theme_stylebox_override("normal", normal_sb)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("pressed", pressed_sb)
	btn.add_theme_stylebox_override("disabled", disabled_sb)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", Color(0.97, 0.98, 1.0, 1.0))
	btn.add_theme_color_override("font_pressed_color", TEXT_PRIMARY)
	btn.add_theme_color_override("font_disabled_color", Color(TEXT_MUTED, 0.5))


static func build_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 13

	# Panels
	var panel_sb: StyleBoxFlat = make_panel_style(BG_PANEL, BORDER, 6, 12, 10)
	t.set_stylebox("panel", "Panel", panel_sb)
	t.set_stylebox("panel", "PanelContainer", panel_sb)

	# Buttons
	var btn_norm: StyleBoxFlat = make_button_style(BG_CARD, BORDER, 5)
	var btn_hover: StyleBoxFlat = make_button_style(BG_CARD_ALT, BORDER_HOVER, 5)
	var btn_press: StyleBoxFlat = make_button_style(BG_CARD.darkened(0.12), CYAN, 5)
	var btn_dis: StyleBoxFlat = make_button_style(Color(BG_CARD, 0.45), Color(BORDER, 0.40), 5)
	var btn_focus := StyleBoxEmpty.new()

	for btype in ["Button", "OptionButton", "MenuButton", "CheckBox", "CheckButton"]:
		t.set_stylebox("normal", btype, btn_norm)
		t.set_stylebox("hover", btype, btn_hover)
		t.set_stylebox("pressed", btype, btn_press)
		t.set_stylebox("disabled", btype, btn_dis)
		t.set_stylebox("focus", btype, btn_focus)
		t.set_color("font_color", btype, TEXT_PRIMARY)
		t.set_color("font_hover_color", btype, Color(0.97, 0.98, 1.0, 1.0))
		t.set_color("font_pressed_color", btype, TEXT_PRIMARY)
		t.set_color("font_disabled_color", btype, Color(TEXT_MUTED, 0.5))
		t.set_color("font_focus_color", btype, TEXT_PRIMARY)
		t.set_font_size("font_size", btype, 13)

	# PopupMenu (for OptionButton dropdowns)
	t.set_stylebox("panel", "PopupMenu", make_panel_style(BG_CARD, BORDER, 6, 6, 6))
	t.set_stylebox("hover", "PopupMenu", make_button_style(BG_CARD_ALT, BORDER_HOVER, 4))
	t.set_color("font_color", "PopupMenu", TEXT_PRIMARY)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_color("font_disabled_color", "PopupMenu", Color(TEXT_MUTED, 0.5))
	t.set_font_size("font_size", "PopupMenu", 13)

	# Labels & RichTextLabel
	t.set_color("font_color", "Label", TEXT_PRIMARY)
	t.set_font_size("font_size", "Label", 13)
	t.set_color("default_color", "RichTextLabel", TEXT_PRIMARY)
	t.set_font_size("normal_font_size", "RichTextLabel", 13)

	# LineEdit & TextEdit
	var le_norm: StyleBoxFlat = make_panel_style(BG_DEEP, BORDER, 5, 10, 6)
	var le_focus: StyleBoxFlat = make_panel_style(BG_DEEP, CYAN, 5, 10, 6)
	var le_ro: StyleBoxFlat = make_panel_style(Color(BG_CARD, 0.7), BORDER, 5, 10, 6)
	for etype in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", etype, le_norm)
		t.set_stylebox("focus", etype, le_focus)
		t.set_stylebox("read_only", etype, le_ro)
		t.set_color("font_color", etype, TEXT_PRIMARY)
		t.set_color("font_placeholder_color", etype, TEXT_MUTED)
		t.set_color("font_selected_color", etype, TEXT_PRIMARY)
		t.set_color("selection_color", etype, Color(CYAN, 0.28))
		t.set_color("caret_color", etype, CYAN)
		t.set_font_size("font_size", etype, 13)

	# ProgressBar
	var pb_bg: StyleBoxFlat = make_panel_style(BG_DEEP, BORDER, 4, 0, 0)
	var pb_fill: StyleBoxFlat = make_panel_style(CYAN, Color(0, 0, 0, 0), 3, 0, 0)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)
	t.set_color("font_color", "ProgressBar", TEXT_PRIMARY)
	t.set_font_size("font_size", "ProgressBar", 11)

	# TabContainer & TabBar
	var tab_sel: StyleBoxFlat = make_panel_style(BG_CARD_ALT, CYAN, 5, 12, 6)
	var tab_unsel: StyleBoxFlat = make_panel_style(BG_CARD, BORDER, 5, 12, 6)
	var tab_hov: StyleBoxFlat = make_panel_style(BG_CARD_ALT, BORDER_HOVER, 5, 12, 6)
	var tab_dis: StyleBoxFlat = make_panel_style(Color(BG_CARD, 0.45), Color(BORDER, 0.40), 5, 12, 6)
	t.set_stylebox("panel", "TabContainer", panel_sb)
	t.set_stylebox("tabbar_background", "TabContainer", StyleBoxEmpty.new())
	for ttype in ["TabContainer", "TabBar"]:
		t.set_stylebox("tab_selected", ttype, tab_sel)
		t.set_stylebox("tab_unselected", ttype, tab_unsel)
		t.set_stylebox("tab_hovered", ttype, tab_hov)
		t.set_stylebox("tab_disabled", ttype, tab_dis)
		t.set_stylebox("tab_focus", ttype, StyleBoxEmpty.new())
		t.set_color("font_selected_color", ttype, TEXT_PRIMARY)
		t.set_color("font_unselected_color", ttype, TEXT_MUTED)
		t.set_color("font_hovered_color", ttype, TEXT_PRIMARY)
		t.set_color("font_disabled_color", ttype, Color(TEXT_MUTED, 0.45))
		t.set_font_size("font_size", ttype, 13)

	# ScrollBars
	var sb_track: StyleBoxFlat = make_panel_style(BG_DEEP, Color(0, 0, 0, 0), 4, 3, 3)
	var sb_grab: StyleBoxFlat = make_panel_style(BG_CARD_ALT, BORDER, 4, 3, 3)
	var sb_grab_hl: StyleBoxFlat = make_panel_style(BORDER_HOVER, TEXT_MUTED, 4, 3, 3)
	var sb_grab_pr: StyleBoxFlat = make_panel_style(TEXT_MUTED, CYAN, 4, 3, 3)
	for stype in ["HScrollBar", "VScrollBar"]:
		t.set_stylebox("scroll", stype, sb_track)
		t.set_stylebox("scroll_focus", stype, sb_track)
		t.set_stylebox("grabber", stype, sb_grab)
		t.set_stylebox("grabber_highlight", stype, sb_grab_hl)
		t.set_stylebox("grabber_pressed", stype, sb_grab_pr)

	# Separators
	var hsep := StyleBoxLine.new()
	hsep.color = BORDER
	hsep.thickness = 1
	t.set_stylebox("separator", "HSeparator", hsep)
	var vsep := StyleBoxLine.new()
	vsep.color = BORDER
	vsep.thickness = 1
	vsep.vertical = true
	t.set_stylebox("separator", "VSeparator", vsep)

	# Tooltips
	t.set_stylebox("panel", "TooltipPanel", make_panel_style(BG_CARD, BORDER_HOVER, 5, 8, 5))
	t.set_color("font_color", "TooltipLabel", TEXT_PRIMARY)
	t.set_font_size("font_size", "TooltipLabel", 12)

	return t
