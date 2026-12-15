class_name CameraController
extends Camera2D

## Smooth tactical camera controller with WASD, MMB drag, edge pan, scroll zoom,
## screen shake decay, marquee box unit selection, and Shift-queued RMB orders.

signal selection_changed(unit_ids: Array)
signal rmb_order_requested(world_pos: Vector2, queued: bool)

const MIN_POS: float = 0.0
const MAX_POS: float = 4000.0
const MIN_ZOOM: float = 0.55
const MAX_ZOOM: float = 1.80
const DEFAULT_ZOOM: float = 1.0
const MARQUEE_DRAG_THRESHOLD_PX: float = 8.0

var edge_pan_enabled: bool = true
var pan_speed: float = 840.0
var edge_pan_speed: float = 520.0
var edge_pan_margin: float = 20.0
var zoom_factor: float = 1.12

var _target_pos: Vector2 = Vector2(720.0, 2000.0)
var _last_applied_pos: Vector2 = Vector2(720.0, 2000.0)
var _target_zoom: float = DEFAULT_ZOOM
var _shake_rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _mouse_inside_window: bool = false
var _mmb_dragging: bool = false
var _mmb_last_screen_pos: Vector2 = Vector2.ZERO

var _lmb_pressed: bool = false
var _lmb_dragging: bool = false
var _lmb_start_screen: Vector2 = Vector2.ZERO
var _lmb_start_world: Vector2 = Vector2.ZERO
var _selected_ids: Array = []
var _has_explicit_target: bool = false


func _ready() -> void:
	_shake_rng.randomize()
	enabled = true
	anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	zoom = Vector2(DEFAULT_ZOOM, DEFAULT_ZOOM)
	_target_zoom = DEFAULT_ZOOM
	if not _has_explicit_target and position.length_squared() <= 1.0:
		_target_pos = Vector2(720.0, 2000.0)
	else:
		_target_pos = _clamp_world_pos(position)
	position = _target_pos
	_last_applied_pos = position
	if is_inside_tree():
		make_current()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_MOUSE_ENTER:
			_mouse_inside_window = true
		NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_mouse_inside_window = false
			_mmb_dragging = false


func pan_to(world_pos: Vector2) -> void:
	var clamped: Vector2 = _clamp_world_pos(world_pos)
	_has_explicit_target = true
	_target_pos = clamped
	position = clamped
	_last_applied_pos = clamped


func update_camera(dt: float, fx: FxLayer, ui_blocks_input: bool) -> void:
	var safe_dt: float = clampf(dt, 0.0, 0.1)

	if position.distance_squared_to(_last_applied_pos) > 1.0:
		_target_pos = _clamp_world_pos(position)

	if ui_blocks_input:
		_mmb_dragging = false
		if _lmb_pressed:
			_lmb_pressed = false
			_lmb_dragging = false
			if fx != null:
				fx.marquee_active = false
				fx.marquee_world_rect = Rect2()
	else:
		if _mmb_dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			_mmb_dragging = false

		var move_dir: Vector2 = Vector2.ZERO
		if not _is_text_input_focused():
			if _is_cam_action("cam_up", KEY_W):
				move_dir.y -= 1.0
			if _is_cam_action("cam_down", KEY_S):
				move_dir.y += 1.0
			if _is_cam_action("cam_left", KEY_A):
				move_dir.x -= 1.0
			if _is_cam_action("cam_right", KEY_D):
				move_dir.x += 1.0

		if move_dir.length_squared() > 0.001:
			var speed_scaled: float = pan_speed / clampf(zoom.x, 0.60, 1.40)
			_target_pos += move_dir.normalized() * speed_scaled * safe_dt
		elif edge_pan_enabled and _mouse_inside_window and not _mmb_dragging and not _lmb_dragging:
			var edge_vec: Vector2 = _compute_edge_pan_vector()
			if edge_vec.length_squared() > 0.001:
				var edge_scaled: float = edge_pan_speed / clampf(zoom.x, 0.65, 1.35)
				_target_pos += edge_vec * edge_scaled * safe_dt

	_target_pos = _clamp_world_pos(_target_pos)

	var pos_alpha: float = clampf(safe_dt * 14.0, 0.0, 1.0)
	position = _clamp_world_pos(position.lerp(_target_pos, pos_alpha))
	_last_applied_pos = position

	var zoom_alpha: float = clampf(safe_dt * 14.0, 0.0, 1.0)
	var next_z: float = clampf(lerpf(zoom.x, _target_zoom, zoom_alpha), MIN_ZOOM, MAX_ZOOM)
	zoom = Vector2(next_z, next_z)

	if fx != null and fx.shake_intensity > 0.01:
		var ang: float = _shake_rng.randf_range(0.0, TAU)
		var mag: float = _shake_rng.randf_range(0.35, 1.0) * fx.shake_intensity
		offset = Vector2(cos(ang), sin(ang)) * mag
	else:
		offset = offset.lerp(Vector2.ZERO, clampf(safe_dt * 24.0, 0.0, 1.0))
		if offset.length_squared() < 0.01:
			offset = Vector2.ZERO


func handle_world_input(event: InputEvent, sim: Simulation, fx: FxLayer, ui_blocks_input: bool) -> void:
	if event == null:
		return

	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		var vp: Viewport = get_viewport()
		if vp != null and vp.get_visible_rect().has_point(mm.position):
			if mm.position.length_squared() > 2.0:
				_mouse_inside_window = true

		if _mmb_dragging:
			if ui_blocks_input:
				_mmb_dragging = false
			else:
				var delta_scr: Vector2 = mm.position - _mmb_last_screen_pos
				_mmb_last_screen_pos = mm.position
				var delta_world: Vector2 = delta_scr / maxf(0.1, zoom.x)
				_target_pos = _clamp_world_pos(_target_pos - delta_world)
				position = _clamp_world_pos(position - delta_world)
				_last_applied_pos = position

		if _lmb_pressed:
			if ui_blocks_input and not _lmb_dragging:
				_lmb_pressed = false
				if fx != null:
					fx.marquee_active = false
					fx.marquee_world_rect = Rect2()
			else:
				if not _lmb_dragging and mm.position.distance_to(_lmb_start_screen) >= MARQUEE_DRAG_THRESHOLD_PX:
					_lmb_dragging = true
				if _lmb_dragging and fx != null:
					var cur_w: Vector2 = _screen_to_world(mm.position)
					fx.marquee_active = true
					fx.marquee_world_rect = _make_rect(_lmb_start_world, cur_w)
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed and not ui_blocks_input:
					_target_zoom = clampf(_target_zoom * zoom_factor, MIN_ZOOM, MAX_ZOOM)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed and not ui_blocks_input:
					_target_zoom = clampf(_target_zoom / zoom_factor, MIN_ZOOM, MAX_ZOOM)
			MOUSE_BUTTON_MIDDLE:
				if mb.pressed:
					if not ui_blocks_input:
						_mmb_dragging = true
						_mmb_last_screen_pos = mb.position
				else:
					_mmb_dragging = false
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					if ui_blocks_input:
						return
					_lmb_pressed = true
					_lmb_dragging = false
					_lmb_start_screen = mb.position
					_lmb_start_world = _screen_to_world(mb.position)
					if fx != null:
						fx.marquee_active = false
						fx.marquee_world_rect = Rect2()
				else:
					if _lmb_pressed:
						var end_w: Vector2 = _screen_to_world(mb.position)
						if _lmb_dragging:
							var box: Rect2 = _make_rect(_lmb_start_world, end_w)
							_apply_box_selection(box, sim, mb.shift_pressed)
						elif not ui_blocks_input:
							_apply_click_selection(end_w, sim, mb.shift_pressed)
						_lmb_pressed = false
						_lmb_dragging = false
						if fx != null:
							fx.marquee_active = false
							fx.marquee_world_rect = Rect2()
			MOUSE_BUTTON_RIGHT:
				if mb.pressed and not ui_blocks_input:
					var rmb_w: Vector2 = _screen_to_world(mb.position)
					var queued: bool = mb.shift_pressed or Input.is_key_pressed(KEY_SHIFT)
					rmb_order_requested.emit(rmb_w, queued)


func find_hovered_unit(world_pos: Vector2, sim: Simulation) -> String:
	if sim == null or sim.world == null:
		return ""

	var best_id: String = ""
	var best_score: float = INF
	var keys: Array = sim.world.units.keys()
	keys.sort()

	for k in keys:
		var u: SimTypes.Unit = sim.world.units[k]
		if u == null or u.status == "DEAD":
			continue
		var hit_r: float = maxf(u.radius + 10.0, 26.0)
		var dist: float = world_pos.distance_to(u.pos)
		if dist <= hit_r:
			var status_bias: float = 0.0 if u.status == "ACTIVE" else 8.0
			var score: float = dist + status_bias
			if score < best_score:
				best_score = score
				best_id = u.id

	return best_id


func _apply_box_selection(world_rect: Rect2, sim: Simulation, shift_held: bool) -> void:
	var picked: Array = []
	if sim != null and sim.world != null:
		var keys: Array = _ordered_player_keys(sim.world)
		for k in keys:
			var u: SimTypes.Unit = sim.world.units[k]
			if u == null or u.faction != "player" or u.status == "DEAD":
				continue
			if world_rect.grow(u.radius).has_point(u.pos):
				picked.append(u.id)

	if shift_held:
		var merged: Array = _selected_ids.duplicate()
		for pid in picked:
			if not merged.has(pid):
				merged.append(pid)
		_selected_ids = merged
	else:
		_selected_ids = picked

	selection_changed.emit(_selected_ids.duplicate())


func _apply_click_selection(world_pos: Vector2, sim: Simulation, shift_held: bool) -> void:
	var hit_id: String = ""
	if sim != null and sim.world != null:
		var best_d: float = INF
		var keys: Array = _ordered_player_keys(sim.world)
		for k in keys:
			var u: SimTypes.Unit = sim.world.units[k]
			if u == null or u.faction != "player" or u.status == "DEAD":
				continue
			var hit_r: float = maxf(u.radius + 10.0, 26.0)
			var d: float = world_pos.distance_to(u.pos)
			if d <= hit_r and d < best_d:
				best_d = d
				hit_id = u.id

	if hit_id != "":
		if shift_held:
			if _selected_ids.has(hit_id):
				_selected_ids.erase(hit_id)
			else:
				_selected_ids.append(hit_id)
		else:
			_selected_ids = [hit_id]
	elif not shift_held:
		_selected_ids = []

	selection_changed.emit(_selected_ids.duplicate())


func _ordered_player_keys(world: SimTypes.WorldState) -> Array:
	var out: Array = []
	for sid in world.squad_ids:
		if world.units.has(sid):
			out.append(sid)
	var rest: Array = world.units.keys()
	rest.sort()
	for k in rest:
		if not out.has(k):
			out.append(k)
	return out


func _compute_edge_pan_vector() -> Vector2:
	var vp: Viewport = get_viewport()
	if vp == null:
		return Vector2.ZERO
	var rect: Rect2 = vp.get_visible_rect()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return Vector2.ZERO
	var mpos: Vector2 = vp.get_mouse_position()
	if not rect.has_point(mpos):
		return Vector2.ZERO

	var v := Vector2.ZERO
	if mpos.x <= edge_pan_margin:
		v.x = -clampf(1.0 - mpos.x / edge_pan_margin, 0.15, 1.0)
	elif mpos.x >= rect.size.x - edge_pan_margin:
		v.x = clampf(1.0 - (rect.size.x - mpos.x) / edge_pan_margin, 0.15, 1.0)

	if mpos.y <= edge_pan_margin:
		v.y = -clampf(1.0 - mpos.y / edge_pan_margin, 0.15, 1.0)
	elif mpos.y >= rect.size.y - edge_pan_margin:
		v.y = clampf(1.0 - (rect.size.y - mpos.y) / edge_pan_margin, 0.15, 1.0)

	return v


func _is_cam_action(action_name: String, fallback_key: Key) -> bool:
	if InputMap.has_action(action_name) and Input.is_action_pressed(action_name):
		return true
	return Input.is_key_pressed(fallback_key)


func _is_text_input_focused() -> bool:
	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	var focus: Control = vp.gui_get_focus_owner()
	return (focus is LineEdit) or (focus is TextEdit)


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	if is_inside_tree():
		return get_canvas_transform().affine_inverse() * screen_pos
	return position + screen_pos


func _clamp_world_pos(p: Vector2) -> Vector2:
	if not SimTypes.is_finite_vec2(p):
		return Vector2(720.0, 2000.0)
	return Vector2(
		clampf(p.x, MIN_POS, MAX_POS),
		clampf(p.y, MIN_POS, MAX_POS)
	)


func _make_rect(a: Vector2, b: Vector2) -> Rect2:
	var tl := Vector2(minf(a.x, b.x), minf(a.y, b.y))
	var sz := Vector2(absf(b.x - a.x), absf(b.y - a.y))
	return Rect2(tl, sz)
