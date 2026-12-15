class_name PauseMenuModal
extends Control

signal resume_requested()
signal save_requested()
signal load_requested()
signal new_run_requested()
signal quit_requested()

const C_BACKDROP := Color(0.03, 0.04, 0.06, 0.80)
const C_BG := Color("#111419")
const C_CARD := Color("#181C23")
const C_CARD_ACTIVE := Color("#1C2430")
const C_BORDER := Color("#2B313D")
const C_TEXT := Color("#E8ECF2")
const C_MUTED := Color("#8B94A6")
const C_AMBER := Color("#E58A3C")
const C_CYAN := Color("#4DC9D6")
const C_CRIMSON := Color("#E05252")
const C_EMERALD := Color("#46C980")

const CONTROL_HINTS: Array[Array] = [
	["WASD / MMB / Wheel", "Camera Pan & Zoom"],
	["LMB / Drag", "Select Squad Units"],
	["RMB (Shift+RMB)", "Move / Attack / Interact (Queue)"],
	["Space / 1 · 2 · 3", "Pause / 1x · 2x · 4x Speed"],
	["Q / E / R", "Shadow Step / Arc Lance / Siphon Ward"],
	["F / B / T · F5 / F9", "Forge / Foresight / Outpost · Save / Load"],
]

var _built: bool = false
var _feedback_lbl: Label = null


func _ready() -> void:
	_ensure_ui()


func set_feedback(msg: String) -> void:
	_ensure_ui()
	_feedback_lbl.text = msg
	var low: String = msg.to_lower()
	if low.contains("fail") or low.contains("error") or low.contains("no save") or low.contains("missing"):
		_feedback_lbl.add_theme_color_override("font_color", C_CRIMSON)
	elif low.contains("saved") or low.contains("loaded") or low.contains("clean"):
		_feedback_lbl.add_theme_color_override("font_color", C_EMERALD)
	else:
		_feedback_lbl.add_theme_color_override("font_color", C_CYAN)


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
	panel.custom_minimum_size = Vector2(460, 470)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _make_style(C_BG, C_BORDER, 1, 10, 22, 16))
	center.add_child(panel)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 7)
	panel.add_child(root_vb)

	# Title Header
	var title_lbl := Label.new()
	title_lbl.text = "ASH & FATE — PAUSED"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 19)
	title_lbl.add_theme_color_override("font_color", C_TEXT)
	root_vb.add_child(title_lbl)

	root_vb.add_child(_make_divider())

	# Action Buttons
	var resume_btn := _make_menu_button("Resume", C_CYAN, true)
	resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	root_vb.add_child(resume_btn)

	var save_btn := _make_menu_button("Quicksave (F5)", C_AMBER, false)
	save_btn.pressed.connect(func() -> void: save_requested.emit())
	root_vb.add_child(save_btn)

	var load_btn := _make_menu_button("Quickload (F9)", C_CYAN, false)
	load_btn.pressed.connect(func() -> void: load_requested.emit())
	root_vb.add_child(load_btn)

	var new_run_btn := _make_menu_button("New Run", C_TEXT, false)
	new_run_btn.pressed.connect(func() -> void: new_run_requested.emit())
	root_vb.add_child(new_run_btn)

	var quit_btn := _make_menu_button("Quit", C_CRIMSON, false)
	quit_btn.pressed.connect(func() -> void: quit_requested.emit())
	root_vb.add_child(quit_btn)

	# Feedback Line
	_feedback_lbl = Label.new()
	_feedback_lbl.text = ""
	_feedback_lbl.custom_minimum_size = Vector2(0, 20)
	_feedback_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_feedback_lbl.add_theme_font_size_override("font_size", 12)
	_feedback_lbl.add_theme_color_override("font_color", C_CYAN)
	_feedback_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	root_vb.add_child(_feedback_lbl)

	# Compact Controls Reference Card
	var ctrl_panel := PanelContainer.new()
	ctrl_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ctrl_panel.add_theme_stylebox_override("panel", _make_style(C_CARD, C_BORDER, 1, 8, 12, 10))
	root_vb.add_child(ctrl_panel)

	var ctrl_vb := VBoxContainer.new()
	ctrl_vb.add_theme_constant_override("separation", 4)
	ctrl_panel.add_child(ctrl_vb)

	var ctrl_hdr := Label.new()
	ctrl_hdr.text = "CONTROLS REFERENCE"
	ctrl_hdr.add_theme_font_size_override("font_size", 10)
	ctrl_hdr.add_theme_color_override("font_color", C_MUTED)
	ctrl_vb.add_child(ctrl_hdr)

	for pair in CONTROL_HINTS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		ctrl_vb.add_child(row)

		var k_lbl := Label.new()
		k_lbl.text = str(pair[0])
		k_lbl.custom_minimum_size = Vector2(142, 0)
		k_lbl.add_theme_font_size_override("font_size", 11)
		k_lbl.add_theme_color_override("font_color", C_AMBER)
		row.add_child(k_lbl)

		var v_lbl := Label.new()
		v_lbl.text = str(pair[1])
		v_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v_lbl.add_theme_font_size_override("font_size", 11)
		v_lbl.add_theme_color_override("font_color", C_TEXT)
		v_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(v_lbl)


func _make_menu_button(label_txt: String, accent: Color, is_primary: bool) -> Button:
	var btn := Button.new()
	btn.text = label_txt
	btn.custom_minimum_size = Vector2(0, 32)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 13)
	if is_primary:
		var hov := Color(minf(1.0, accent.r + 0.08), minf(1.0, accent.g + 0.08), minf(1.0, accent.b + 0.08), 1.0)
		btn.add_theme_stylebox_override("normal", _make_style(accent, accent, 1, 6, 12, 5))
		btn.add_theme_stylebox_override("hover", _make_style(hov, hov, 1, 6, 12, 5))
		btn.add_theme_stylebox_override("pressed", _make_style(accent, C_TEXT, 1, 6, 12, 5))
		btn.add_theme_stylebox_override("focus", _make_style(hov, C_TEXT, 1, 6, 12, 5))
		btn.add_theme_color_override("font_color", C_BG)
		btn.add_theme_color_override("font_hover_color", C_BG)
		btn.add_theme_color_override("font_pressed_color", C_BG)
	else:
		btn.add_theme_stylebox_override("normal", _make_style(C_CARD, C_BORDER, 1, 6, 12, 5))
		btn.add_theme_stylebox_override("hover", _make_style(C_CARD_ACTIVE, accent, 1, 6, 12, 5))
		btn.add_theme_stylebox_override("pressed", _make_style(C_CARD_ACTIVE, C_TEXT, 1, 6, 12, 5))
		btn.add_theme_stylebox_override("focus", _make_style(C_CARD_ACTIVE, accent, 1, 6, 12, 5))
		btn.add_theme_color_override("font_color", C_TEXT if accent == C_TEXT else accent)
		btn.add_theme_color_override("font_hover_color", C_TEXT)
		btn.add_theme_color_override("font_pressed_color", C_TEXT)
	return btn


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
