class_name WorldRenderer
extends Node2D

## Post-collapse arcanotech world renderer: procedural ash ground shader, swirling Rift shader,
## ruined roads, Cinderwatch Outpost, shadow cover zones, salvage wreckage, Hidden Relic Cache,
## Echo drops, Rival foresight trajectory, and selected unit queued order waypoints.

const ASH_GROUND_SHADER: Shader = preload("res://src/view/shaders/ash_ground.gdshader")
const RIFT_GLOW_SHADER: Shader = preload("res://src/view/shaders/rift_glow.gdshader")

const COL_RUST: Color = Color("#5A3628")
const COL_RUST_BRIGHT: Color = Color("#7A4935")
const COL_STEEL: Color = Color("#2B313D")
const COL_STEEL_LIGHT: Color = Color("#414B5C")
const COL_SHADOW: Color = Color("#070A12")
const COL_AMBER: Color = Color("#E58A3C")
const COL_CYAN: Color = Color("#4DC9D6")
const COL_VIOLET: Color = Color("#9B6BFF")
const COL_CRIMSON: Color = Color("#E05252")
const COL_GOLD: Color = Color("#E8B84A")
const COL_BONE: Color = Color("#E6E0D4")
const COL_MUTED: Color = Color("#7D8796")

var _sim: Simulation = null
var _selected_ids: Array = []
var _selected_set: Dictionary = {}
var _time: float = 0.0

var _ground_rect: ColorRect = null
var _ground_mat: ShaderMaterial = null
var _rift_rect: ColorRect = null
var _rift_mat: ShaderMaterial = null
var _font: Font = null


func _ready() -> void:
	_font = ThemeDB.fallback_font

	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = ASH_GROUND_SHADER
	_ground_mat.set_shader_parameter("map_size", Vector2(SimTypes.MAP_W, SimTypes.MAP_H))
	_ground_mat.set_shader_parameter("time_sec", _time)

	_ground_rect = ColorRect.new()
	_ground_rect.name = "AshGroundRect"
	_ground_rect.position = Vector2.ZERO
	_ground_rect.size = Vector2(SimTypes.MAP_W, SimTypes.MAP_H)
	_ground_rect.z_index = -10
	_ground_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ground_rect.material = _ground_mat
	add_child(_ground_rect)

	_rift_mat = ShaderMaterial.new()
	_rift_mat.shader = RIFT_GLOW_SHADER
	_rift_mat.set_shader_parameter("time_sec", _time)
	_rift_mat.set_shader_parameter("active_strength", 0.6)

	_rift_rect = ColorRect.new()
	_rift_rect.name = "RiftGlowRect"
	_rift_rect.size = Vector2(220.0, 220.0)
	_rift_rect.position = Vector2(3220.0, 3050.0) - Vector2(110.0, 110.0)
	_rift_rect.z_index = -2
	_rift_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rift_rect.material = _rift_mat
	add_child(_rift_rect)

	_update_shader_uniforms()


func sync_world(p_sim: Simulation, p_selected_ids: Array, p_time: float) -> void:
	_sim = p_sim
	_selected_ids = p_selected_ids.duplicate() if p_selected_ids != null else []
	_selected_set.clear()
	for uid_var in _selected_ids:
		_selected_set[str(uid_var)] = true
	_time = p_time
	_update_shader_uniforms()
	queue_redraw()


func _update_shader_uniforms() -> void:
	if _ground_mat != null:
		_ground_mat.set_shader_parameter("time_sec", _time)

	if _rift_mat != null:
		_rift_mat.set_shader_parameter("time_sec", _time)
		var strength: float = 0.6
		if _sim != null and _sim.world != null and not _sim.world.rift_gate.is_empty():
			var rg: Dictionary = _sim.world.rift_gate
			var rift_pos: Vector2 = SimTypes.arr_to_vec2(rg.get("pos", [3220.0, 3050.0]), Vector2(3220.0, 3050.0))
			if _rift_rect != null:
				_rift_rect.position = rift_pos - _rift_rect.size * 0.5
			var state: String = str(rg.get("state", "IDLE"))
			if state == "ACTIVE" or (not rg.has("state") and bool(rg.get("active", false))):
				strength = 1.15 + 0.14 * sin(_time * 4.2)
			elif state == "CLEARED" or bool(rg.get("cleared", false)):
				strength = 0.24
			else:
				strength = 0.60 + 0.06 * sin(_time * 1.8)
		_rift_mat.set_shader_parameter("active_strength", strength)


func _draw() -> void:
	if _sim == null or _sim.world == null:
		return
	if _font == null:
		_font = ThemeDB.fallback_font

	var world: SimTypes.WorldState = _sim.world
	_draw_ruined_roads(world)
	_draw_shadow_zones(world)
	_draw_outpost(world)
	_draw_salvage_nodes(world)
	_draw_relic_cache(world)
	_draw_rift_gate(world)
	_draw_echo_drops(world)
	_draw_rival_foresight(world)
	_draw_selected_orders(world)


func _draw_ruined_roads(world: SimTypes.WorldState) -> void:
	var op_pos: Vector2 = SimTypes.arr_to_vec2(world.outpost.get("pos", [720.0, 2000.0]), Vector2(720.0, 2000.0))
	var cache_pos: Vector2 = SimTypes.arr_to_vec2(world.relic_cache.get("pos", [3150.0, 980.0]), Vector2(3150.0, 980.0))
	var rift_pos: Vector2 = SimTypes.arr_to_vec2(world.rift_gate.get("pos", [3220.0, 3050.0]), Vector2(3220.0, 3050.0))

	var east_gate: Vector2 = op_pos + Vector2(215.0, 0.0)
	var wastes_fork: Vector2 = Vector2(2040.0, 1980.0)

	# Primary ruined convoy highway from Cinderwatch East Gate into Scrap Wastes crossroads
	_draw_trail_curve(east_gate, Vector2(1420.0, 1910.0), wastes_fork, 22, true)
	# North-East branch toward Hidden Relic Cache
	_draw_trail_curve(wastes_fork, Vector2(2590.0, 1420.0), cache_pos + Vector2(-95.0, 58.0), 22, true)
	# South-East branch toward Minor Rift Gate
	_draw_trail_curve(wastes_fork, Vector2(2620.0, 2550.0), rift_pos + Vector2(-115.0, -72.0), 22, true)
	# Secondary weathered survey spurs into northern/southern salvage basins
	_draw_trail_curve(Vector2(1420.0, 1910.0), Vector2(1540.0, 1610.0), Vector2(1650.0, 1360.0), 12, false)
	_draw_trail_curve(Vector2(1420.0, 1910.0), Vector2(1600.0, 2240.0), Vector2(1820.0, 2490.0), 12, false)


func _draw_trail_curve(p0: Vector2, p1: Vector2, p2: Vector2, steps: int, draw_slabs: bool) -> void:
	var pts := PackedVector2Array()
	var left_rut := PackedVector2Array()
	var right_rut := PackedVector2Array()
	var count: int = maxi(4, steps)

	for i in range(count + 1):
		var t: float = float(i) / float(count)
		var omt: float = 1.0 - t
		var pt: Vector2 = omt * omt * p0 + 2.0 * omt * t * p1 + t * t * p2
		var tangent: Vector2 = (2.0 * omt * (p1 - p0) + 2.0 * t * (p2 - p1))
		var normal: Vector2 = Vector2(-tangent.y, tangent.x).normalized() if tangent.length_squared() > 0.001 else Vector2.UP
		pts.append(pt)
		left_rut.append(pt + normal * 7.5)
		right_rut.append(pt - normal * 7.5)

	draw_polyline(pts, Color(0.055, 0.063, 0.082, 0.36), 40.0, true)
	draw_polyline(pts, Color(0.105, 0.118, 0.145, 0.40), 22.0, true)
	draw_polyline(left_rut, Color(0.038, 0.044, 0.058, 0.44), 2.4, true)
	draw_polyline(right_rut, Color(0.038, 0.044, 0.058, 0.44), 2.4, true)

	if draw_slabs:
		for i in range(1, count):
			if i % 2 == 0:
				var a: Vector2 = pts[i]
				var b: Vector2 = pts[mini(i + 1, count)]
				var dir: Vector2 = (b - a).normalized()
				var nrm: Vector2 = Vector2(-dir.y, dir.x)
				var mid: Vector2 = a.lerp(b, 0.35)
				var slab := PackedVector2Array([
					mid - dir * 11.0 - nrm * 11.0,
					mid + dir * 11.0 - nrm * 10.0,
					mid + dir * 10.0 + nrm * 11.0,
					mid - dir * 12.0 + nrm * 10.0,
				])
				draw_colored_polygon(slab, Color(COL_STEEL.r, COL_STEEL.g, COL_STEEL.b, 0.24))
				draw_line(mid - dir * 4.0, mid + dir * 5.0, Color(COL_RUST.r, COL_RUST.g, COL_RUST.b, 0.22), 1.6, true)


func _draw_shadow_zones(world: SimTypes.WorldState) -> void:
	for idx in range(world.shadow_zones.size()):
		var sz_var: Variant = world.shadow_zones[idx]
		if typeof(sz_var) != TYPE_DICTIONARY:
			continue
		var sz: Dictionary = sz_var
		var pos: Vector2 = SimTypes.arr_to_vec2(sz.get("pos", [0.0, 0.0]), Vector2.ZERO)
		var rad: float = maxf(40.0, float(sz.get("radius", 170.0)))
		var seed_hash: int = str(sz.get("id", "sz_%d" % idx)).hash()

		# Layered obsidian-indigo shadow pool (#070A12)
		draw_circle(pos, rad * 1.05, Color(COL_SHADOW.r, COL_SHADOW.g, COL_SHADOW.b, 0.34))
		draw_circle(pos, rad * 0.96, Color(COL_SHADOW.r, COL_SHADOW.g, COL_SHADOW.b, 0.56))
		draw_circle(pos, rad * 0.72, Color(0.020, 0.031, 0.063, 0.45))

		# Subtle diagonal shadow hatch clipped strictly inside the shadow circle
		var hatch_dir := Vector2(0.7071, 0.7071)
		var hatch_perp := Vector2(-0.7071, 0.7071)
		var hatch_r: float = rad * 0.90
		var spacing: float = 15.0
		var offset_d: float = -hatch_r + spacing * 0.5
		while offset_d < hatch_r:
			var half_chord: float = sqrt(maxf(0.0, hatch_r * hatch_r - offset_d * offset_d))
			if half_chord > 6.0:
				var c_mid: Vector2 = pos + hatch_perp * offset_d
				draw_line(
					c_mid - hatch_dir * half_chord,
					c_mid + hatch_dir * half_chord,
					Color(0.095, 0.130, 0.220, 0.20),
					1.3,
					true
				)
			offset_d += spacing

		# Faint tactical shadow boundary arc
		_draw_dashed_circle(pos, rad, Color(0.24, 0.32, 0.46, 0.34), 1.4, 42, 0.55, 0.0)

		# Overhead broken megastructure steel ribs casting shadow below
		var rib_angle: float = -0.52 + float(abs(seed_hash) % 7) * 0.16
		var r_dir := Vector2(cos(rib_angle), sin(rib_angle))
		var r_nrm := Vector2(-r_dir.y, r_dir.x)
		for b_i in range(-1, 2):
			var lane_offset: float = float(b_i) * (rad * 0.34)
			var half_len: float = rad * (0.92 if b_i == 0 else 0.72)
			var b_center: Vector2 = pos + r_nrm * lane_offset
			var p_start: Vector2 = b_center - r_dir * half_len
			var p_end: Vector2 = b_center + r_dir * (half_len * (0.76 if b_i == 1 else 0.95))

			# Cast shadow beneath the beam
			var sh_off := Vector2(10.0, 14.0)
			draw_line(p_start + sh_off, p_end + sh_off, Color(0.015, 0.020, 0.038, 0.62), 14.0, true)

			# Rusted steel megastructure girder
			draw_line(p_start, p_end, Color(COL_STEEL.r, COL_STEEL.g, COL_STEEL.b, 0.88), 10.0, true)
			draw_line(p_start, p_end, Color(COL_RUST.r, COL_RUST.g, COL_RUST.b, 0.62), 4.0, true)

			# Cross-ribs along the beam
			for k in range(3):
				var kt: float = 0.22 + float(k) * 0.28
				var kp: Vector2 = p_start.lerp(p_end, kt)
				draw_line(kp - r_nrm * 9.0, kp + r_nrm * 9.0, Color(COL_STEEL_LIGHT.r, COL_STEEL_LIGHT.g, COL_STEEL_LIGHT.b, 0.75), 2.5, true)

		_draw_world_label(pos + Vector2(0.0, -rad + 24.0), "SHADOW COVER", Color(0.56, 0.68, 0.84, 0.92), 11, 0.66, Color(0.18, 0.25, 0.36, 0.65))


func _draw_outpost(world: SimTypes.WorldState) -> void:
	if world.outpost.is_empty():
		return
	var op: Dictionary = world.outpost
	var op_pos: Vector2 = SimTypes.arr_to_vec2(op.get("pos", [720.0, 2000.0]), Vector2(720.0, 2000.0))
	var op_rad: float = maxf(120.0, float(op.get("radius", 270.0)))

	# Safe-zone sanctuary floor pad & dashed perimeter ring
	draw_circle(op_pos, op_rad * 0.86, Color(0.105, 0.122, 0.150, 0.55))
	draw_circle(op_pos, op_rad * 0.52, Color(0.125, 0.145, 0.175, 0.35))
	_draw_dashed_circle(op_pos, op_rad, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.44), 2.0, 48, 0.58, _time * 0.04)
	draw_arc(op_pos, op_rad - 6.0, 0.0, TAU, 56, Color(COL_AMBER.r, COL_AMBER.g, COL_AMBER.b, 0.16), 1.2, true)

	# Bastioned octagonal walls (leaving East gate open between vertex 7 and 0)
	var wall_r: float = op_rad * 0.80
	var corners: Array[Vector2] = []
	for i in range(8):
		var ang: float = PI / 8.0 + float(i) * (TAU / 8.0)
		corners.append(op_pos + Vector2(cos(ang), sin(ang)) * wall_r)

	for i in range(7):
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[i + 1]
		var seg_dir: Vector2 = (b - a).normalized()
		var seg_nrm: Vector2 = Vector2(-seg_dir.y, seg_dir.x)
		# Wall shadow, steel body, rust armor strip, inner walkway
		draw_line(a + Vector2(4.0, 6.0), b + Vector2(4.0, 6.0), Color(0.02, 0.025, 0.035, 0.65), 16.0, true)
		draw_line(a, b, COL_STEEL, 13.0, true)
		draw_line(a + seg_nrm * 2.0, b + seg_nrm * 2.0, COL_RUST, 5.0, true)
		draw_line(a - seg_nrm * 4.5, b - seg_nrm * 4.5, COL_STEEL_LIGHT, 2.0, true)

	# East gate reinforcement pylons at corners 0 and 7
	for gate_idx in [0, 7]:
		var gp: Vector2 = corners[gate_idx]
		draw_circle(gp, 16.0, Color(COL_AMBER.r, COL_AMBER.g, COL_AMBER.b, 0.20))

	# Corner bastion turrets
	for c in corners:
		var bastion_pts := PackedVector2Array()
		for k in range(6):
			var ka: float = float(k) * (TAU / 6.0)
			bastion_pts.append(c + Vector2(cos(ka), sin(ka)) * 15.0)
		draw_colored_polygon(bastion_pts, COL_STEEL)
		draw_polyline(_closed_poly(bastion_pts), COL_STEEL_LIGHT, 1.8, true)
		draw_circle(c, 7.5, COL_RUST)
		draw_circle(c, 3.0, Color(COL_AMBER.r, COL_AMBER.g, COL_AMBER.b, 0.72))

	# Outpost title banner
	_draw_world_label(op_pos + Vector2(0.0, -wall_r - 22.0), "CINDERWATCH OUTPOST", COL_GOLD, 13, 0.85, Color(COL_AMBER.r, COL_AMBER.g, COL_AMBER.b, 0.65))

	# 1. Arc-Forge station + glowing anvil icon
	var forge_pos: Vector2 = SimTypes.arr_to_vec2(op.get("forge_pos", [op_pos.x - 70.0, op_pos.y + 80.0]), op_pos + Vector2(-70.0, 80.0))
	var forge_pulse: float = 0.72 + 0.28 * sin(_time * 3.4)
	draw_circle(forge_pos, 28.0, Color(COL_STEEL.r, COL_STEEL.g, COL_STEEL.b, 0.92))
	draw_arc(forge_pos, 28.0, 0.0, TAU, 24, COL_RUST_BRIGHT, 2.0, true)
	draw_circle(forge_pos, 20.0, Color(COL_AMBER.r, COL_AMBER.g, COL_AMBER.b, 0.22 * forge_pulse))
	draw_circle(forge_pos, 11.0, Color(1.0, 0.65, 0.24, 0.34 * forge_pulse))
	# Stylized top-down/profile anvil icon
	var anvil_base := PackedVector2Array([
		forge_pos + Vector2(-10.0, 9.0),
		forge_pos + Vector2(10.0, 9.0),
		forge_pos + Vector2(7.0, 2.0),
		forge_pos + Vector2(13.0, -4.0),
		forge_pos + Vector2(-15.0, -4.0),
		forge_pos + Vector2(-9.0, 2.0),
	])
	draw_colored_polygon(anvil_base, Color("#1D222B"))
	draw_polyline(_closed_poly(anvil_base), COL_AMBER, 1.6, true)
	# Glowing hot forge ingot / strike face on anvil
	draw_line(forge_pos + Vector2(-8.0, -2.0), forge_pos + Vector2(8.0, -2.0), Color(1.0, 0.82, 0.42, 0.92 * forge_pulse), 2.8, true)
	_draw_world_label(forge_pos + Vector2(0.0, 35.0), "ARC-FORGE [F]", COL_AMBER, 11, 0.82, Color(COL_AMBER.r, COL_AMBER.g, COL_AMBER.b, 0.58))

	# 2. Trader Kiosk
	var trader_pos: Vector2 = SimTypes.arr_to_vec2(op.get("trader_pos", [op_pos.x + 80.0, op_pos.y + 70.0]), op_pos + Vector2(80.0, 70.0))
	draw_circle(trader_pos, 26.0, Color(0.08, 0.09, 0.12, 0.65))
	var kiosk_rect := Rect2(trader_pos - Vector2(18.0, 12.0), Vector2(36.0, 24.0))
	draw_rect(kiosk_rect, COL_STEEL, true)
	draw_rect(Rect2(trader_pos - Vector2(16.0, 10.0), Vector2(32.0, 11.0)), COL_RUST, true)
	draw_rect(kiosk_rect, COL_GOLD, false, 1.5)
	# Stacked scrap crates & lantern beacon
	draw_rect(Rect2(trader_pos + Vector2(-13.0, 3.0), Vector2(8.0, 7.0)), COL_RUST_BRIGHT, true)
	draw_rect(Rect2(trader_pos + Vector2(-3.0, 3.0), Vector2(8.0, 7.0)), COL_STEEL_LIGHT, true)
	draw_circle(trader_pos + Vector2(11.0, 5.0), 4.0, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.90))
	_draw_world_label(trader_pos + Vector2(0.0, 33.0), "TRADER [T]", COL_GOLD, 11, 0.82, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.55))

	# 3. Rumor Pylon / Foresight Board
	var board_pos: Vector2 = SimTypes.arr_to_vec2(op.get("board_pos", [op_pos.x + 10.0, op_pos.y - 110.0]), op_pos + Vector2(10.0, -110.0))
	var scan_pulse: float = 0.65 + 0.35 * sin(_time * 2.6)
	draw_circle(board_pos, 25.0, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.11 * scan_pulse))
	draw_arc(board_pos, 22.0, 0.0, TAU, 24, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.45), 1.4, true)
	var pylon := PackedVector2Array()
	for k in range(6):
		var ka: float = float(k) * (TAU / 6.0)
		pylon.append(board_pos + Vector2(cos(ka), sin(ka)) * 13.0)
	draw_colored_polygon(pylon, COL_STEEL)
	draw_polyline(_closed_poly(pylon), COL_CYAN, 1.6, true)
	for k in range(3):
		var aa: float = _time * 0.7 + float(k) * (TAU / 3.0)
		var tip: Vector2 = board_pos + Vector2(cos(aa), sin(aa)) * 18.0
		draw_line(board_pos, tip, COL_CYAN, 1.8, true)
		draw_circle(tip, 2.3, COL_VIOLET)
	draw_circle(board_pos, 5.0, Color(0.68, 0.96, 1.0, 0.90 * scan_pulse))
	_draw_world_label(board_pos + Vector2(0.0, 32.0), "FORESIGHT [B]", COL_CYAN, 11, 0.82, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.58))


func _draw_salvage_nodes(world: SimTypes.WorldState) -> void:
	for idx in range(world.salvage_nodes.size()):
		var sn_var: Variant = world.salvage_nodes[idx]
		if typeof(sn_var) != TYPE_DICTIONARY:
			continue
		var sn: Dictionary = sn_var
		var pos: Vector2 = SimTypes.arr_to_vec2(sn.get("pos", [0.0, 0.0]), Vector2.ZERO)
		var rad: float = maxf(24.0, float(sn.get("radius", 40.0)))
		var is_looted: bool = bool(sn.get("looted", false)) or bool(sn.get("claimed", false)) or bool(sn.get("depleted", false))
		var h: int = abs(str(sn.get("id", "sn_%d" % idx)).hash())

		# Deterministic irregular rusted hull polygon
		var hull := PackedVector2Array()
		var base_rot: float = float(h % 360) * (PI / 180.0)
		var num_pts: int = 7
		for i in range(num_pts):
			var ang: float = base_rot + float(i) * (TAU / float(num_pts))
			var scale_j: float = 0.56 + float((h >> (i * 3)) & 7) * 0.045
			hull.append(pos + Vector2(cos(ang), sin(ang)) * (rad * scale_j))

		var hull_fill: Color = Color("#1B1E24") if is_looted else Color("#462B22")
		var hull_rim: Color = Color("#2C313B") if is_looted else COL_RUST_BRIGHT
		draw_colored_polygon(hull, hull_fill)
		draw_polyline(_closed_poly(hull), hull_rim, 2.0, true)

		# Inner steel spar & bulkhead wreckage detail
		var spar_a: Vector2 = pos + Vector2(cos(base_rot + 0.4), sin(base_rot + 0.4)) * (rad * 0.45)
		var spar_b: Vector2 = pos - Vector2(cos(base_rot + 0.4), sin(base_rot + 0.4)) * (rad * 0.42)
		draw_line(spar_a, spar_b, Color(COL_STEEL.r, COL_STEEL.g, COL_STEEL.b, 0.72 if is_looted else 0.95), 5.0, true)

		if not is_looted:
			var pulse: float = 0.62 + 0.38 * sin(_time * 3.0 + float(idx) * 1.1)
			draw_arc(pos, rad, 0.0, TAU, 32, Color(COL_AMBER.r, COL_AMBER.g, COL_AMBER.b, 0.58 * pulse), 2.0, true)
			_draw_dashed_circle(pos, rad + 6.0, Color(COL_AMBER.r, COL_AMBER.g, COL_AMBER.b, 0.32 * pulse), 1.4, 24, 0.5, _time * 0.25)
			draw_circle(pos, 4.5, Color(COL_AMBER.r, COL_AMBER.g, COL_AMBER.b, 0.90))
			var label_name: String = str(sn.get("name", "Salvage Wreck"))
			_draw_world_label(pos + Vector2(0.0, -rad - 14.0), label_name, COL_AMBER, 11, 0.78, Color(COL_AMBER.r, COL_AMBER.g, COL_AMBER.b, 0.55))
		else:
			draw_circle(pos, 4.0, Color(0.10, 0.11, 0.14, 0.75))


func _draw_relic_cache(world: SimTypes.WorldState) -> void:
	if world.relic_cache.is_empty():
		return
	var rc: Dictionary = world.relic_cache
	var pos: Vector2 = SimTypes.arr_to_vec2(rc.get("pos", [3150.0, 980.0]), Vector2(3150.0, 980.0))
	var rad: float = maxf(36.0, float(rc.get("radius", 52.0)))
	var claimed: bool = bool(rc.get("claimed", false))

	# Armored octagonal vault pedestal
	var ped := PackedVector2Array()
	for i in range(8):
		var ang: float = PI / 8.0 + float(i) * (TAU / 8.0)
		ped.append(pos + Vector2(cos(ang), sin(ang)) * (rad * 0.78))
	draw_colored_polygon(ped, Color("#181D26"))
	draw_polyline(_closed_poly(ped), COL_STEEL_LIGHT if not claimed else Color("#282D36"), 2.5, true)

	for i in range(4):
		var ang: float = float(i) * (PI * 0.5) + PI * 0.25
		var p_in: Vector2 = pos + Vector2(cos(ang), sin(ang)) * (rad * 0.35)
		var p_out: Vector2 = pos + Vector2(cos(ang), sin(ang)) * (rad * 0.80)
		draw_line(p_in, p_out, COL_RUST if not claimed else Color("#252932"), 4.5, true)

	if not claimed:
		var pulse: float = 0.5 + 0.5 * sin(_time * 3.2)
		var ring_r: float = rad + 6.0 + 10.0 * fmod(_time * 0.7, 1.0)
		var ring_alpha: float = (1.0 - fmod(_time * 0.7, 1.0)) * 0.65

		draw_arc(pos, rad, 0.0, TAU, 36, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.68 + 0.25 * pulse), 2.2, true)
		draw_arc(pos, ring_r, 0.0, TAU, 36, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, ring_alpha), 1.8, true)
		_draw_diamond(pos, 14.0, Color("#242938"), COL_GOLD, 2.0)
		draw_circle(pos, 5.5, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.88))
		_draw_world_label(pos + Vector2(0.0, -rad - 20.0), "HIDDEN RELIC CACHE", COL_GOLD, 12, 0.84, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.72))
	else:
		# Cracked empty vault
		var hollow := PackedVector2Array()
		for i in range(6):
			var ang: float = float(i) * (TAU / 6.0)
			hollow.append(pos + Vector2(cos(ang), sin(ang)) * (rad * 0.38))
		draw_colored_polygon(hollow, Color("#080A0E"))
		draw_line(pos + Vector2(-18.0, -14.0), pos + Vector2(-4.0, -3.0), Color("#383E4A"), 1.6, true)
		draw_line(pos + Vector2(16.0, 12.0), pos + Vector2(5.0, 2.0), Color("#383E4A"), 1.6, true)
		draw_line(pos + Vector2(14.0, -16.0), pos + Vector2(2.0, -5.0), Color("#383E4A"), 1.5, true)
		_draw_world_label(pos + Vector2(0.0, -rad - 16.0), "CLAIMED", COL_MUTED, 11, 0.75, Color(0.22, 0.25, 0.30, 0.65))


func _draw_rift_gate(world: SimTypes.WorldState) -> void:
	if world.rift_gate.is_empty():
		return
	var rg: Dictionary = world.rift_gate
	var pos: Vector2 = SimTypes.arr_to_vec2(rg.get("pos", [3220.0, 3050.0]), Vector2(3220.0, 3050.0))
	var rad: float = maxf(64.0, float(rg.get("radius", 85.0)))
	var state: String = str(rg.get("state", "IDLE"))
	var is_cleared: bool = (state == "CLEARED") or bool(rg.get("cleared", false))
	var is_active: bool = (not is_cleared) and ((state == "ACTIVE") or bool(rg.get("active", false)))

	var ring_r: float = maxf(76.0, rad * 0.94)
	var rune_col: Color = COL_MUTED
	if is_active:
		rune_col = COL_VIOLET.lerp(COL_CYAN, 0.5 + 0.5 * sin(_time * 5.0))
	elif not is_cleared:
		rune_col = COL_VIOLET

	# Containment ring connecting monoliths
	_draw_dashed_circle(pos, ring_r, Color(rune_col.r, rune_col.g, rune_col.b, 0.25 if is_cleared else 0.55), 1.8, 36, 0.55, _time * (0.4 if is_active else 0.1))

	# 6 Obsidian monolith ring pillars around the swirling Rift shader portal
	for i in range(6):
		var ang: float = float(i) * (TAU / 6.0) + PI / 6.0
		var dir := Vector2(cos(ang), sin(ang))
		var nrm := Vector2(-dir.y, dir.x)
		var m_pos: Vector2 = pos + dir * ring_r

		var pillar := PackedVector2Array([
			m_pos - dir * 9.0 - nrm * 11.0,
			m_pos + dir * 11.0 - nrm * 7.0,
			m_pos + dir * 11.0 + nrm * 7.0,
			m_pos - dir * 9.0 + nrm * 11.0,
		])
		draw_colored_polygon(pillar, Color("#0A0D16"))
		draw_polyline(_closed_poly(pillar), COL_STEEL_LIGHT if not is_cleared else Color("#282D38"), 1.6, true)

		# Glowing rune conduit pointing inward toward Rift tear
		var rune_alpha: float = 0.25 if is_cleared else (0.95 if is_active else 0.72)
		draw_line(m_pos + dir * 2.0, m_pos - dir * 8.0, Color(rune_col.r, rune_col.g, rune_col.b, rune_alpha), 2.6, true)
		draw_circle(m_pos - dir * 6.0, 2.5, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, rune_alpha))

	var label_txt: String = "MINOR RIFT GATE — TRIAL"
	var label_col: Color = COL_VIOLET
	if is_cleared:
		label_txt = "RIFT CLEARED"
		label_col = COL_CYAN
	elif is_active:
		var wave: int = maxi(1, int(rg.get("wave", 1)))
		var max_waves: int = maxi(1, int(rg.get("max_waves", 2)))
		label_txt = "RIFT TRIAL WAVE %d/%d" % [wave, max_waves]
		label_col = Color("#D7B8FF")

	_draw_world_label(pos + Vector2(0.0, -ring_r - 24.0), label_txt, label_col, 12, 0.85, Color(label_col.r, label_col.g, label_col.b, 0.70))


func _draw_echo_drops(world: SimTypes.WorldState) -> void:
	for idx in range(world.echo_drops.size()):
		var ed_var: Variant = world.echo_drops[idx]
		if typeof(ed_var) != TYPE_DICTIONARY:
			continue
		var ed: Dictionary = ed_var
		if bool(ed.get("bound", false)):
			continue
		var ep: Vector2 = SimTypes.arr_to_vec2(ed.get("pos", [0.0, 0.0]), Vector2.ZERO)
		var pulse: float = 0.7 + 0.3 * sin(_time * 4.0 + float(idx))

		# Spirit mist & counter-rotating violet/cyan rings
		draw_circle(ep, 26.0, Color(COL_VIOLET.r, COL_VIOLET.g, COL_VIOLET.b, 0.16 * pulse))
		_draw_dashed_circle(ep, 22.0, Color(COL_VIOLET.r, COL_VIOLET.g, COL_VIOLET.b, 0.85), 2.0, 18, 0.55, _time * 1.4)
		_draw_dashed_circle(ep, 15.0, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.78), 1.6, 12, 0.50, -_time * 2.1)

		for m in range(3):
			var ma: float = _time * 2.4 + float(m) * (TAU / 3.0)
			var mp: Vector2 = ep + Vector2(cos(ma), sin(ma)) * 20.0
			draw_circle(mp, 2.6, Color("#DFCCFF"))

		_draw_diamond(ep, 8.0, Color("#4D2F8A"), Color("#E6D8FF"), 1.6)
		_draw_world_label(ep + Vector2(0.0, -34.0), "ECHO — [RMB] Bind", Color("#D2B8FF"), 11, 0.84, Color(COL_VIOLET.r, COL_VIOLET.g, COL_VIOLET.b, 0.75))


func _draw_rival_foresight(world: SimTypes.WorldState) -> void:
	if world.rival == null or world.rival.stage == "DEFEATED":
		return
	var veylan: SimTypes.Unit = world.units.get(world.rival.unit_id, null)
	if veylan == null or veylan.status != "ACTIVE":
		return
	var target_pos: Vector2 = world.rival.next_target_pos
	if not SimTypes.is_finite_vec2(target_pos) or target_pos.length_squared() <= 1.0:
		return

	var is_hostile: bool = world.rival.bounty_active or world.rival.stage == "HOSTILE_PURSUIT"
	var primary: Color = COL_CRIMSON if is_hostile else COL_GOLD
	var accent: Color = COL_GOLD if is_hostile else COL_CRIMSON

	# Dashed foresight trajectory line from Veylan toward next_target_pos
	if veylan.pos.distance_to(target_pos) > 12.0:
		var line_col := Color(primary.r, primary.g, primary.b, 0.62)
		_draw_dashed_line(veylan.pos, target_pos, line_col, 2.0, 14.0, 10.0, _time * 38.0)

	# Pulsing crimson/gold ring at next_target_pos
	var p_wave: float = fmod(_time * 1.15, 1.0)
	var pulse_r: float = 20.0 + 24.0 * p_wave
	var pulse_alpha: float = (1.0 - p_wave) * 0.78
	draw_arc(target_pos, pulse_r, 0.0, TAU, 32, Color(primary.r, primary.g, primary.b, pulse_alpha), 2.2, true)
	draw_arc(target_pos, 18.0, 0.0, TAU, 28, Color(accent.r, accent.g, accent.b, 0.72), 1.6, true)
	_draw_diamond(target_pos, 6.0, Color(primary.r, primary.g, primary.b, 0.85), accent, 1.4)


func _draw_selected_orders(world: SimTypes.WorldState) -> void:
	for uid_var in _selected_ids:
		var uid: String = str(uid_var)
		var u: SimTypes.Unit = world.units.get(uid, null)
		if u == null or u.status != "ACTIVE" or u.orders.is_empty():
			continue

		var prev_pos: Vector2 = u.pos
		for o_var in u.orders:
			if typeof(o_var) != TYPE_DICTIONARY:
				continue
			var order: Dictionary = o_var
			var otype: String = str(order.get("type", ""))
			var dest: Variant = _resolve_order_pos(world, order)
			if typeof(dest) != TYPE_VECTOR2:
				continue
			var target_pos: Vector2 = dest
			if not SimTypes.is_finite_vec2(target_pos):
				continue

			var is_auto: bool = bool(order.get("auto", false))
			var col: Color = COL_CYAN
			if otype == "attack":
				col = Color("#E87048") if not is_auto else Color(COL_CRIMSON.r, COL_CRIMSON.g, COL_CRIMSON.b, 0.42)
			elif otype != "move":
				col = COL_AMBER

			var line_alpha: float = 0.36 if is_auto else 0.76
			var line_col := Color(col.r, col.g, col.b, line_alpha)
			if otype == "move":
				draw_line(prev_pos, target_pos, Color(col.r, col.g, col.b, line_alpha * 0.32), 4.0, true)
				_draw_dashed_line(prev_pos, target_pos, line_col, 1.8, 10.0, 6.0, -_time * 24.0)
			else:
				_draw_dashed_line(prev_pos, target_pos, line_col, 1.8, 8.0, 6.0, -_time * 28.0)

			_draw_diamond(target_pos, 5.5 if not is_auto else 4.0, Color(0.06, 0.08, 0.12, 0.90), col, 1.8)
			prev_pos = target_pos


func _resolve_order_pos(world: SimTypes.WorldState, order: Dictionary) -> Variant:
	var otype: String = str(order.get("type", ""))
	if otype == "move":
		var raw: Variant = order.get("target_pos", order.get("pos", null))
		if raw != null:
			return SimTypes.arr_to_vec2(raw, Vector2(NAN, NAN))
		return null

	if otype == "attack":
		var tid: String = str(order.get("target_id", ""))
		var target: SimTypes.Unit = world.units.get(tid, null)
		if target != null and target.status == "ACTIVE":
			return target.pos
		return null

	if order.has("target_pos"):
		var tp: Vector2 = SimTypes.arr_to_vec2(order["target_pos"], Vector2(NAN, NAN))
		if SimTypes.is_finite_vec2(tp):
			return tp
	if order.has("pos"):
		var p: Vector2 = SimTypes.arr_to_vec2(order["pos"], Vector2(NAN, NAN))
		if SimTypes.is_finite_vec2(p):
			return p

	var tid: String = str(order.get("target_id", ""))
	match otype:
		"salvage":
			for sn_var in world.salvage_nodes:
				if typeof(sn_var) == TYPE_DICTIONARY:
					var sn: Dictionary = sn_var
					if tid == "" or str(sn.get("id", "")) == tid:
						return SimTypes.arr_to_vec2(sn.get("pos", [0.0, 0.0]), Vector2(NAN, NAN))
		"claim_cache":
			if world.relic_cache.has("pos"):
				return SimTypes.arr_to_vec2(world.relic_cache["pos"], Vector2(NAN, NAN))
		"enter_rift":
			if world.rift_gate.has("pos"):
				return SimTypes.arr_to_vec2(world.rift_gate["pos"], Vector2(NAN, NAN))
		"bind_echo":
			for ed_var in world.echo_drops:
				if typeof(ed_var) == TYPE_DICTIONARY:
					var ed: Dictionary = ed_var
					if bool(ed.get("bound", false)):
						continue
					if tid == "" or str(ed.get("id", "")) == tid:
						return SimTypes.arr_to_vec2(ed.get("pos", [0.0, 0.0]), Vector2(NAN, NAN))
	return null


func _draw_dashed_line(a: Vector2, b: Vector2, col: Color, width: float, dash_len: float = 12.0, gap_len: float = 8.0, phase_offset: float = 0.0) -> void:
	var delta: Vector2 = b - a
	var total_len: float = delta.length()
	if total_len < 0.5:
		return
	var dir: Vector2 = delta / total_len
	var period: float = maxf(1.0, dash_len + gap_len)
	var offset: float = fposmod(phase_offset, period)
	var d: float = -offset
	while d < total_len:
		var seg_start: float = maxf(0.0, d)
		var seg_end: float = minf(total_len, d + dash_len)
		if seg_end > seg_start + 0.5:
			draw_line(a + dir * seg_start, a + dir * seg_end, col, width, true)
		d += period


func _draw_dashed_circle(center: Vector2, radius: float, col: Color, width: float, segments: int = 36, dash_ratio: float = 0.6, rot_offset: float = 0.0) -> void:
	var count: int = maxi(4, segments)
	var step: float = TAU / float(count)
	var arc_span: float = step * clampf(dash_ratio, 0.1, 0.95)
	for i in range(count):
		var a0: float = rot_offset + float(i) * step
		var a1: float = a0 + arc_span
		var p0: Vector2 = center + Vector2(cos(a0), sin(a0)) * radius
		var p1: Vector2 = center + Vector2(cos(a1), sin(a1)) * radius
		draw_line(p0, p1, col, width, true)


func _draw_diamond(center: Vector2, r: float, fill_col: Color, border_col: Color, border_w: float = 1.5) -> void:
	var pts := PackedVector2Array([
		center + Vector2(0.0, -r),
		center + Vector2(r, 0.0),
		center + Vector2(0.0, r),
		center + Vector2(-r, 0.0),
	])
	draw_colored_polygon(pts, fill_col)
	draw_polyline(_closed_poly(pts), border_col, border_w, true)


func _draw_world_label(pos: Vector2, text: String, text_col: Color, font_size: int = 12, pill_alpha: float = 0.78, border_col: Color = Color(0.18, 0.22, 0.28, 0.85)) -> void:
	if _font == null or text.is_empty():
		return
	var sz: Vector2 = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var ascent: float = _font.get_ascent(font_size)
	var descent: float = _font.get_descent(font_size)
	var pad_x: float = 7.0
	var pad_y: float = 3.0
	var box_w: float = sz.x + pad_x * 2.0
	var box_h: float = ascent + descent + pad_y * 2.0
	var rect := Rect2(pos - Vector2(box_w * 0.5, box_h * 0.5), Vector2(box_w, box_h))

	draw_rect(rect, Color(0.047, 0.059, 0.082, pill_alpha), true)
	draw_rect(rect, border_col, false, 1.0)

	var text_pos := Vector2(rect.position.x + pad_x, rect.position.y + pad_y + ascent)
	draw_string(_font, text_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_col)


static func _closed_poly(pts: PackedVector2Array) -> PackedVector2Array:
	var closed := PackedVector2Array()
	closed.append_array(pts)
	if not pts.is_empty():
		closed.append(pts[0])
	return closed
