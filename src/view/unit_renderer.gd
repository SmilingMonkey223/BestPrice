class_name UnitRenderer
extends Node2D

## Stylized top-down unit and projectile renderer for ASH & FATE.
## Renders tracer bolts, y-sorted unit silhouettes, faction palettes, directional weapons,
## tactical selection/hover/rival/ward halos, and compact world-space unit plates.

const COL_RUST: Color = Color("#5A3628")
const COL_STEEL: Color = Color("#2B313D")
const COL_AMBER: Color = Color("#E58A3C")
const COL_CYAN: Color = Color("#4DC9D6")
const COL_VIOLET: Color = Color("#9B6BFF")
const COL_CRIMSON: Color = Color("#E05252")
const COL_GOLD: Color = Color("#E8B84A")
const COL_BONE: Color = Color("#ECE8DF")

var _sim: Simulation = null
var _selected_ids: Array = []
var _selected_set: Dictionary = {}
var _hovered_unit_id: String = ""
var _time: float = 0.0
var _font: Font = null


func _ready() -> void:
	_font = ThemeDB.fallback_font


func sync_world(p_sim: Simulation, p_selected_ids: Array, p_hovered_unit_id: String, p_time: float) -> void:
	_sim = p_sim
	_selected_ids = p_selected_ids.duplicate() if p_selected_ids != null else []
	_selected_set.clear()
	for uid_var in _selected_ids:
		_selected_set[str(uid_var)] = true
	_hovered_unit_id = p_hovered_unit_id
	_time = p_time
	queue_redraw()


func _draw() -> void:
	if _sim == null or _sim.world == null:
		return
	if _font == null:
		_font = ThemeDB.fallback_font

	var world: SimTypes.WorldState = _sim.world
	_draw_projectiles(world)
	_draw_units_sorted(world)


func _draw_projectiles(world: SimTypes.WorldState) -> void:
	for p_var in world.projectiles:
		if typeof(p_var) != TYPE_DICTIONARY:
			continue
		var p: Dictionary = p_var
		var pos: Vector2 = SimTypes.arr_to_vec2(p.get("pos", [0.0, 0.0]), Vector2.ZERO)
		var vel: Vector2 = SimTypes.arr_to_vec2(p.get("vel", [1.0, 0.0]), Vector2.RIGHT)
		var dir: Vector2 = vel.normalized() if vel.length_squared() > 0.001 else Vector2.RIGHT
		var nrm := Vector2(-dir.y, dir.x)

		var faction: String = str(p.get("faction", "enemy"))
		var wc: String = str(p.get("weapon_class", ""))
		var owner_id: String = str(p.get("owner_id", ""))

		var core_col: Color = COL_AMBER
		var tip_col: Color = Color("#FFF0C9")
		var tail_col: Color = Color(COL_CRIMSON.r, COL_CRIMSON.g, COL_CRIMSON.b, 0.45)

		if faction == "player" or wc == "conduit":
			core_col = COL_CYAN
			tip_col = Color("#E8FFFF")
			tail_col = Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.42)
		elif faction == "rival":
			core_col = COL_GOLD
			tip_col = Color("#FFF5CE")
			tail_col = Color(COL_CRIMSON.r, COL_CRIMSON.g, COL_CRIMSON.b, 0.48)
		elif owner_id.contains("rift"):
			core_col = COL_VIOLET
			tip_col = Color("#EFE2FF")
			tail_col = Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.45)

		var speed: float = vel.length()
		var tail_len: float = clampf(speed * 0.032, 18.0, 34.0)
		var tail_end: Vector2 = pos - dir * tail_len

		# Soft outer glow + tapered tracer tail + bright bolt head
		draw_line(tail_end, pos, Color(core_col.r, core_col.g, core_col.b, 0.25), 6.5, true)
		var tail_poly := PackedVector2Array([
			pos + dir * 4.5 + nrm * 1.4,
			pos - dir * 2.0 + nrm * 2.4,
			tail_end,
			pos - dir * 2.0 - nrm * 2.4,
			pos + dir * 4.5 - nrm * 1.4,
		])
		draw_colored_polygon(tail_poly, tail_col)
		draw_line(pos - dir * (tail_len * 0.55), pos + dir * 4.0, core_col, 2.4, true)
		draw_circle(pos + dir * 2.5, 2.6, tip_col)


func _draw_units_sorted(world: SimTypes.WorldState) -> void:
	var unit_list: Array[SimTypes.Unit] = []
	for uid in world.units.keys():
		var u: SimTypes.Unit = world.units[uid]
		if u != null:
			unit_list.append(u)

	unit_list.sort_custom(func(a: SimTypes.Unit, b: SimTypes.Unit) -> bool:
		if absf(a.pos.y - b.pos.y) > 0.01:
			return a.pos.y < b.pos.y
		return a.id < b.id
	)

	for u in unit_list:
		_draw_single_unit(u)


func _draw_single_unit(u: SimTypes.Unit) -> void:
	var vis_r: float = maxf(10.0, u.radius) * (1.20 if u.is_elite else 1.0)
	var is_selected: bool = _selected_set.has(u.id)
	var is_hovered: bool = (u.id == _hovered_unit_id and not _hovered_unit_id.is_empty())
	var is_downed: bool = (u.status == "KO" or u.status == "DEAD")

	# 1. Soft elliptical ground shadow
	var sh_pos: Vector2 = u.pos + Vector2(0.0, vis_r * 0.34)
	_draw_ellipse(sh_pos, vis_r * 1.08, vis_r * 0.64, Color(0.016, 0.024, 0.040, 0.44))
	_draw_ellipse(sh_pos, vis_r * 0.78, vis_r * 0.45, Color(0.010, 0.014, 0.025, 0.52))

	# 2. Selection / Hover / Rival Foresight rings
	if is_selected:
		draw_circle(u.pos, vis_r + 6.0, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.09))
		draw_arc(u.pos, vis_r + 6.5, 0.0, TAU, 32, COL_CYAN, 2.0, true)
		for k in range(4):
			var ta: float = PI * 0.25 + float(k) * (PI * 0.5)
			var td := Vector2(cos(ta), sin(ta))
			draw_line(u.pos + td * (vis_r + 4.5), u.pos + td * (vis_r + 10.5), COL_CYAN, 2.0, true)

	if is_hovered:
		var hover_r: float = vis_r + (10.0 if is_selected else 6.0)
		draw_arc(u.pos, hover_r, 0.0, TAU, 32, Color(0.84, 0.96, 1.0, 0.68), 1.5, true)

	if u.is_rival and u.status == "ACTIVE":
		var halo_r: float = vis_r + 9.0
		var spin: float = _time * 1.65
		draw_arc(u.pos, halo_r, spin, spin + PI * 0.72, 18, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.88), 2.2, true)
		draw_arc(u.pos, halo_r, spin + PI, spin + PI * 1.72, 18, Color(COL_CRIMSON.r, COL_CRIMSON.g, COL_CRIMSON.b, 0.88), 2.2, true)
		for p_i in range(2):
			var pa: float = spin + float(p_i) * PI - 0.12
			draw_circle(u.pos + Vector2(cos(pa), sin(pa)) * halo_r, 2.8, COL_GOLD)

	# 3. Ward shield bubble ring
	if u.ward_shield > 0.0 and u.status != "DEAD":
		var ward_pulse: float = 0.78 + 0.22 * sin(_time * 4.4)
		var ward_r: float = vis_r + 4.5
		draw_circle(u.pos, ward_r, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.11 * ward_pulse))
		draw_arc(u.pos, ward_r, 0.0, TAU, 28, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.85 * ward_pulse), 1.8, true)
		draw_arc(u.pos, ward_r - 2.0, _time * 1.8, _time * 1.8 + PI * 1.15, 16, Color(COL_VIOLET.r, COL_VIOLET.g, COL_VIOLET.b, 0.62), 1.4, true)

	# 4. Stylized top-down body silhouette + directional weapon
	var palette: Dictionary = _get_unit_palette(u)
	if is_downed:
		_draw_downed_silhouette(u, vis_r, palette)
	else:
		_draw_active_silhouette(u, vis_r, palette)
		_draw_unit_weapon(u, vis_r, palette)

	# 5. Compact world-space unit plate (HP, Ward overlay, bleed pulse, KO/DEAD badge, Name + Rank pip)
	_draw_unit_plate(u, vis_r, palette)


func _get_unit_palette(u: SimTypes.Unit) -> Dictionary:
	if u.is_rival or u.faction == "rival":
		return {
			"body": Color("#19141F"),
			"trim": COL_GOLD,
			"mantle": Color("#8A1F2D"),
			"visor": Color("#FFE89E"),
			"bar": COL_GOLD,
			"name": Color("#FFE49E"),
			"alpha": 1.0,
		}
	if u.is_echo or u.archetype_id == "warden_echo":
		return {
			"body": Color("#322256"),
			"trim": COL_VIOLET,
			"mantle": Color("#4B2E83"),
			"visor": Color("#E4D2FF"),
			"bar": COL_VIOLET,
			"name": Color("#DEC9FF"),
			"alpha": 0.86,
		}
	if u.archetype_id == "kaelen_recruit" or u.id.begins_with("kaelen"):
		return {
			"body": Color("#44362A"),
			"trim": COL_AMBER,
			"mantle": Color("#5C6673"),
			"visor": Color("#F2C96B"),
			"bar": Color("#55C8AE"),
			"name": Color("#F0D9B5"),
			"alpha": 1.0,
		}
	if u.faction == "player":
		return {
			"body": Color("#253545"),
			"trim": COL_CYAN,
			"mantle": Color("#1A232E"),
			"visor": Color("#94F2FC"),
			"bar": COL_CYAN,
			"name": COL_BONE,
			"alpha": 1.0,
		}
	# Enemy rusted iron / crimson (with subtle Rift tint for Rift enemies)
	var is_rift_foe: bool = u.archetype_id.begins_with("rift_") or u.archetype_id == "hollow_warden_boss"
	return {
		"body": Color("#2A2E37") if not is_rift_foe else Color("#231F31"),
		"trim": COL_CRIMSON if not is_rift_foe else COL_VIOLET,
		"mantle": COL_RUST if not is_rift_foe else Color("#4E2B4A"),
		"visor": Color("#FF6A6A") if not is_rift_foe else Color("#D5A6FF"),
		"bar": COL_CRIMSON,
		"name": Color("#E6C5C5"),
		"alpha": 1.0,
	}


func _draw_active_silhouette(u: SimTypes.Unit, vis_r: float, pal: Dictionary) -> void:
	var a: float = float(pal["alpha"])
	var body_col: Color = pal["body"]
	var trim_col: Color = pal["trim"]
	var mantle_col: Color = pal["mantle"]
	var visor_col: Color = pal["visor"]
	body_col.a *= a
	trim_col.a *= a
	mantle_col.a *= a

	if u.in_shadow:
		body_col = body_col.darkened(0.22)
		mantle_col = mantle_col.darkened(0.20)

	# Quadrupedal beast silhouette for Cinder Hounds
	if u.archetype_id == "cinder_hound":
		var torso := _xform_pts(u.pos, u.facing, PackedVector2Array([
			Vector2(vis_r * 0.95, 0.0),
			Vector2(vis_r * 0.45, vis_r * 0.44),
			Vector2(-vis_r * 0.85, vis_r * 0.34),
			Vector2(-vis_r * 1.12, 0.0),
			Vector2(-vis_r * 0.85, -vis_r * 0.34),
			Vector2(vis_r * 0.45, -vis_r * 0.44),
		]))
		draw_colored_polygon(torso, mantle_col)
		draw_polyline(_closed_poly(torso), trim_col, 1.5, true)
		var spine_a: Vector2 = _xform_pt(u.pos, u.facing, Vector2(-vis_r * 0.6, 0.0))
		var spine_b: Vector2 = _xform_pt(u.pos, u.facing, Vector2(vis_r * 0.45, 0.0))
		draw_line(spine_a, spine_b, Color(COL_AMBER.r, COL_AMBER.g, COL_AMBER.b, 0.85), 2.5, true)
		var eye_l: Vector2 = _xform_pt(u.pos, u.facing, Vector2(vis_r * 0.65, -vis_r * 0.16))
		var eye_r: Vector2 = _xform_pt(u.pos, u.facing, Vector2(vis_r * 0.65, vis_r * 0.16))
		draw_circle(eye_l, 1.8, visor_col)
		draw_circle(eye_r, 1.8, visor_col)
		return

	# Echo spectral outer aura
	if u.is_echo:
		draw_circle(u.pos, vis_r * 1.15, Color(COL_VIOLET.r, COL_VIOLET.g, COL_VIOLET.b, 0.16))

	# Rear cloak / pack / mantle
	var cloak := _xform_pts(u.pos, u.facing, PackedVector2Array([
		Vector2(-vis_r * 0.10, -vis_r * 0.72),
		Vector2(-vis_r * 0.92, -vis_r * 0.56),
		Vector2(-vis_r * 1.05, 0.0),
		Vector2(-vis_r * 0.92, vis_r * 0.56),
		Vector2(-vis_r * 0.10, vis_r * 0.72),
	]))
	draw_colored_polygon(cloak, mantle_col)
	draw_polyline(_closed_poly(cloak), Color(trim_col.r, trim_col.g, trim_col.b, 0.45), 1.2, true)

	# Armored shoulders & chest carapace
	var shoulder_w: float = vis_r * (0.94 if u.is_elite else 0.82)
	var torso_poly := _xform_pts(u.pos, u.facing, PackedVector2Array([
		Vector2(vis_r * 0.48, -shoulder_w * 0.52),
		Vector2(vis_r * 0.60, 0.0),
		Vector2(vis_r * 0.48, shoulder_w * 0.52),
		Vector2(-vis_r * 0.32, shoulder_w),
		Vector2(-vis_r * 0.54, shoulder_w * 0.48),
		Vector2(-vis_r * 0.54, -shoulder_w * 0.48),
		Vector2(-vis_r * 0.32, -shoulder_w),
	]))
	draw_colored_polygon(torso_poly, body_col)
	draw_polyline(_closed_poly(torso_poly), trim_col, 1.8 if u.is_elite else 1.4, true)

	# Left & Right pauldron ridges (accented for Elites / Rival)
	for side in [-1.0, 1.0]:
		var p_center: Vector2 = _xform_pt(u.pos, u.facing, Vector2(0.0, side * vis_r * 0.62))
		var pauldron := _xform_pts(p_center, u.facing, PackedVector2Array([
			Vector2(vis_r * 0.34, side * vis_r * 0.18),
			Vector2(-vis_r * 0.30, side * vis_r * 0.28),
			Vector2(-vis_r * 0.34, -side * vis_r * 0.10),
			Vector2(vis_r * 0.28, -side * vis_r * 0.12),
		]))
		draw_colored_polygon(pauldron, mantle_col if u.is_rival or u.is_elite else body_col.lightened(0.14))
		draw_polyline(_closed_poly(pauldron), trim_col, 1.3, true)

	# Head / Helm + directional visor
	var head_pos: Vector2 = _xform_pt(u.pos, u.facing, Vector2(vis_r * 0.14, 0.0))
	var head_r: float = vis_r * 0.38
	draw_circle(head_pos, head_r, body_col.lightened(0.18))
	draw_arc(head_pos, head_r, 0.0, TAU, 18, trim_col, 1.4, true)
	var visor_l: Vector2 = _xform_pt(head_pos, u.facing, Vector2(head_r * 0.58, -head_r * 0.46))
	var visor_r: Vector2 = _xform_pt(head_pos, u.facing, Vector2(head_r * 0.58, head_r * 0.46))
	var visor_tip: Vector2 = _xform_pt(head_pos, u.facing, Vector2(head_r * 0.88, 0.0))
	draw_line(visor_l, visor_tip, visor_col, 2.0, true)
	draw_line(visor_tip, visor_r, visor_col, 2.0, true)


func _draw_downed_silhouette(u: SimTypes.Unit, vis_r: float, pal: Dictionary) -> void:
	var is_dead: bool = (u.status == "DEAD")
	if is_dead:
		_draw_ellipse(u.pos + Vector2(2.0, 2.0), vis_r * 0.92, vis_r * 0.68, Color(0.45, 0.07, 0.09, 0.46))

	var body_col: Color = pal["body"].darkened(0.48 if is_dead else 0.30)
	var trim_col: Color = Color("#3D424D") if is_dead else pal["trim"].darkened(0.40)
	var prone_angle: float = u.facing + 0.45
	var prone := _xform_pts(u.pos, prone_angle, PackedVector2Array([
		Vector2(vis_r * 0.85, -vis_r * 0.36),
		Vector2(vis_r * 0.95, vis_r * 0.28),
		Vector2(-vis_r * 0.78, vis_r * 0.46),
		Vector2(-vis_r * 0.92, -vis_r * 0.32),
	]))
	draw_colored_polygon(prone, body_col)
	draw_polyline(_closed_poly(prone), trim_col, 1.4, true)


func _draw_unit_weapon(u: SimTypes.Unit, vis_r: float, pal: Dictionary) -> void:
	if u.weapon == null:
		return
	var w_id: String = u.weapon.def_id
	var w_cls: String = u.weapon.weapon_class
	var hand_pos: Vector2 = _xform_pt(u.pos, u.facing, Vector2(vis_r * 0.28, vis_r * 0.54))

	# 1. Ranged twin-rail carbines (rail_carbine, rust_carbine, rift_carbine)
	if w_id in ["rail_carbine", "rust_carbine", "rift_carbine"] or w_cls == "ranged":
		var rail_col := Color("#4C586B")
		var coil_col: Color = COL_CYAN
		if w_id == "rust_carbine":
			rail_col = COL_RUST
			coil_col = COL_AMBER
		elif w_id == "rift_carbine":
			rail_col = Color("#342A54")
			coil_col = COL_VIOLET

		var stock_back: Vector2 = _xform_pt(hand_pos, u.facing, Vector2(-vis_r * 0.32, 0.0))
		var muzzle_base: Vector2 = _xform_pt(hand_pos, u.facing, Vector2(vis_r * 1.12, 0.0))
		var r_top_a: Vector2 = _xform_pt(hand_pos, u.facing, Vector2(vis_r * 0.10, -2.5))
		var r_top_b: Vector2 = _xform_pt(hand_pos, u.facing, Vector2(vis_r * 1.18, -2.2))
		var r_bot_a: Vector2 = _xform_pt(hand_pos, u.facing, Vector2(vis_r * 0.10, 2.5))
		var r_bot_b: Vector2 = _xform_pt(hand_pos, u.facing, Vector2(vis_r * 1.18, 2.2))

		draw_line(stock_back, _xform_pt(hand_pos, u.facing, Vector2(vis_r * 0.28, 0.0)), COL_STEEL, 4.2, true)
		draw_line(r_top_a, r_top_b, rail_col, 2.1, true)
		draw_line(r_bot_a, r_bot_b, rail_col, 2.1, true)
		draw_line(_xform_pt(hand_pos, u.facing, Vector2(vis_r * 0.25, 0.0)), muzzle_base, Color(coil_col.r, coil_col.g, coil_col.b, 0.85), 1.6, true)
		draw_circle(_xform_pt(hand_pos, u.facing, Vector2(vis_r * 1.20, 0.0)), 3.0, coil_col)
		draw_circle(_xform_pt(hand_pos, u.facing, Vector2(vis_r * 1.20, 0.0)), 1.4, Color.WHITE)
		return

	# 2. Essence Conduit arc-staff with floating core
	if w_id == "essence_conduit" or w_cls == "conduit":
		var staff_ang: float = u.facing - 0.18
		var butt: Vector2 = _xform_pt(hand_pos, staff_ang, Vector2(-vis_r * 0.72, 0.0))
		var head: Vector2 = _xform_pt(hand_pos, staff_ang, Vector2(vis_r * 0.96, 0.0))
		draw_line(butt, head, Color("#6C4834"), 2.6, true)
		# Tuning prongs at tip
		var p1: Vector2 = _xform_pt(head, staff_ang, Vector2(vis_r * 0.28, -4.5))
		var p2: Vector2 = _xform_pt(head, staff_ang, Vector2(vis_r * 0.28, 4.5))
		draw_line(head, p1, COL_STEEL, 2.0, true)
		draw_line(head, p2, COL_STEEL, 2.0, true)
		# Floating pulsing core
		var bob: float = sin(_time * 4.2) * 2.2
		var core_pos: Vector2 = _xform_pt(head, staff_ang, Vector2(vis_r * 0.38 + bob, 0.0))
		var orb_col: Color = pal["trim"] if u.aspect_id != "crimson_conduit" else COL_CRIMSON
		draw_circle(core_pos, 6.0, Color(orb_col.r, orb_col.g, orb_col.b, 0.28))
		draw_circle(core_pos, 3.6, orb_col)
		draw_circle(core_pos, 1.7, Color("#EEFCFF"))
		return

	# 3. Twin wrist-blades (stalker_blades / rift_talons)
	if w_id in ["stalker_blades", "rift_talons"]:
		var claw_col: Color = COL_VIOLET if w_id == "rift_talons" else COL_CRIMSON
		for side in [-1.0, 1.0]:
			var wrist: Vector2 = _xform_pt(u.pos, u.facing, Vector2(vis_r * 0.30, side * vis_r * 0.65))
			var tip_a: Vector2 = _xform_pt(wrist, u.facing, Vector2(vis_r * 0.78, side * 2.0))
			var tip_b: Vector2 = _xform_pt(wrist, u.facing, Vector2(vis_r * 0.62, side * 5.2))
			draw_line(wrist, tip_a, claw_col, 2.2, true)
			draw_line(wrist, tip_b, Color("#B6C0CE"), 1.6, true)
		return

	# 4. Polearms / Greatspears (sentinel_pike, warden_halberd, hollow_greatspear)
	if w_id in ["sentinel_pike", "warden_halberd", "hollow_greatspear"]:
		var spear_ang: float = u.facing - 0.12
		var tail: Vector2 = _xform_pt(hand_pos, spear_ang, Vector2(-vis_r * 0.85, 0.0))
		var tip_base: Vector2 = _xform_pt(hand_pos, spear_ang, Vector2(vis_r * 1.10, 0.0))
		var tip_end: Vector2 = _xform_pt(hand_pos, spear_ang, Vector2(vis_r * 1.62, 0.0))
		draw_line(tail, tip_base, COL_STEEL, 2.6, true)
		var blade_col: Color = COL_VIOLET if w_id == "hollow_greatspear" else (COL_AMBER if w_id == "warden_halberd" else COL_CYAN)
		var spear_poly := _xform_pts(tip_base, spear_ang, PackedVector2Array([
			Vector2(0.0, -4.5),
			Vector2(vis_r * 0.55, 0.0),
			Vector2(0.0, 4.5),
		]))
		draw_colored_polygon(spear_poly, Color("#1D222D"))
		draw_line(tip_base, tip_end, blade_col, 2.0, true)
		draw_polyline(_closed_poly(spear_poly), blade_col, 1.4, true)
		return

	# 5. Monoblades / Solar Cleaver / Scrap Shiv (angled glowing blade edge)
	var blade_ang: float = u.facing - 0.56
	var blade_len: float = vis_r * (1.28 if w_id in ["rift_monoblade", "solar_cleaver"] else (0.78 if w_id == "scrap_shiv" else 1.12))
	var edge_col: Color = COL_CYAN
	if w_id == "rift_monoblade":
		edge_col = COL_VIOLET
	elif w_id == "solar_cleaver":
		edge_col = COL_GOLD
	elif w_id == "scrap_shiv":
		edge_col = Color("#A8B2C2")

	var hilt: Vector2 = _xform_pt(hand_pos, blade_ang, Vector2(-vis_r * 0.18, 0.0))
	var blade_tip: Vector2 = _xform_pt(hand_pos, blade_ang, Vector2(blade_len, 0.0))
	var blade_poly := _xform_pts(hand_pos, blade_ang, PackedVector2Array([
		Vector2(0.0, -2.2),
		Vector2(blade_len * 0.85, -2.5),
		Vector2(blade_len, 0.4),
		Vector2(0.0, 1.8),
	]))
	draw_colored_polygon(blade_poly, COL_STEEL if w_id != "scrap_shiv" else COL_RUST)
	# Glowing monomolecular blade edge
	draw_line(_xform_pt(hand_pos, blade_ang, Vector2(0.0, 1.8)), blade_tip, edge_col, 2.2, true)
	draw_line(hilt, _xform_pt(hand_pos, blade_ang, Vector2(vis_r * 0.06, 0.0)), COL_RUST, 3.0, true)


func _draw_unit_plate(u: SimTypes.Unit, vis_r: float, pal: Dictionary) -> void:
	var bar_w: float = 62.0 if (u.is_elite or u.is_rival) else 52.0
	var bar_h: float = 5.5
	var anchor := Vector2(u.pos.x, u.pos.y - vis_r - 20.0)
	var bar_pos := Vector2(anchor.x - bar_w * 0.5, anchor.y)

	# HP bar background & fill (total_hp() / total_max_hp())
	var max_hp: float = maxf(1.0, u.total_max_hp())
	var cur_hp: float = clampf(u.total_hp(), 0.0, max_hp)
	var hp_ratio: float = cur_hp / max_hp

	draw_rect(Rect2(bar_pos - Vector2(1.0, 1.0), Vector2(bar_w + 2.0, bar_h + 2.0)), Color(0.03, 0.04, 0.06, 0.88), true)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color(0.11, 0.13, 0.17, 0.92), true)

	if hp_ratio > 0.001 and u.status != "DEAD":
		var fill_col: Color = pal["bar"] if u.status == "ACTIVE" else Color("#7A3A3A")
		draw_rect(Rect2(bar_pos, Vector2(bar_w * hp_ratio, bar_h)), fill_col, true)

	# Ward overlay bar across top edge of HP bar
	if u.ward_shield > 0.0 and u.status != "DEAD":
		var ward_scale: float = maxf(60.0, max_hp * 0.16)
		var ward_ratio: float = clampf(u.ward_shield / ward_scale, 0.08, 1.0)
		draw_rect(Rect2(bar_pos + Vector2(0.0, -2.5), Vector2(bar_w * ward_ratio, 2.5)), Color("#9BF3FF"), true)

	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color(0.24, 0.29, 0.38, 0.90), false, 1.0)

	# Bleeding pulse dot if any limb has bleed_rate > 0
	var is_bleeding: bool = false
	for ls_var in u.limbs.values():
		if ls_var != null and ls_var.bleed_rate > 0.0:
			is_bleeding = true
			break
	if is_bleeding and u.status != "DEAD":
		var bleed_pulse: float = 0.55 + 0.45 * sin(_time * 7.2)
		var dot_pos := Vector2(bar_pos.x + bar_w + 6.5, bar_pos.y + bar_h * 0.5)
		draw_circle(dot_pos, 4.8 * (0.85 + 0.30 * bleed_pulse), Color(COL_CRIMSON.r, COL_CRIMSON.g, COL_CRIMSON.b, 0.35 * bleed_pulse))
		draw_circle(dot_pos, 2.8, COL_CRIMSON)

	# "KO" / "DEAD" badge when downed
	var badge_offset_y: float = 0.0
	if u.status == "KO" or u.status == "DEAD":
		var badge_txt: String = u.status
		var badge_col: Color = COL_AMBER if u.status == "KO" else COL_CRIMSON
		var badge_bg: Color = Color(0.16, 0.09, 0.05, 0.92) if u.status == "KO" else Color(0.14, 0.04, 0.05, 0.94)
		var b_w: float = 34.0 if u.status == "DEAD" else 24.0
		var b_h: float = 13.0
		var b_rect := Rect2(Vector2(anchor.x - b_w * 0.5, bar_pos.y - b_h - 3.0), Vector2(b_w, b_h))
		draw_rect(b_rect, badge_bg, true)
		draw_rect(b_rect, badge_col, false, 1.0)
		if _font != null:
			var b_sz: Vector2 = _font.get_string_size(badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
			var b_asc: float = _font.get_ascent(10)
			draw_string(_font, Vector2(anchor.x - b_sz.x * 0.5, b_rect.position.y + 1.5 + b_asc), badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, badge_col)
		badge_offset_y = b_h + 3.0

	# Clean unit name + Rank pip (Awakened / Ascended)
	if _font == null or u.name.is_empty():
		return
	var font_size: int = 11
	var name_sz: Vector2 = _font.get_string_size(u.name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var ascent: float = _font.get_ascent(font_size)
	var has_pip: bool = (u.rank == "Awakened" or u.rank == "Ascended")
	var pip_pad: float = 11.0 if has_pip else 0.0
	var total_w: float = name_sz.x + pip_pad
	var start_x: float = anchor.x - total_w * 0.5
	var text_y: float = bar_pos.y - 4.0 - badge_offset_y

	# Subtle shadow backing behind name for legibility
	draw_rect(Rect2(Vector2(start_x - 3.0, text_y - ascent - 1.0), Vector2(total_w + 6.0, ascent + 4.0)), Color(0.035, 0.045, 0.065, 0.62), true)

	if has_pip:
		var pip_center := Vector2(start_x + 4.0, text_y - ascent * 0.42)
		var pip_col: Color = COL_GOLD if u.rank == "Ascended" else (COL_GOLD if u.is_rival else COL_CYAN)
		var pip_pts := PackedVector2Array([
			pip_center + Vector2(0.0, -4.0),
			pip_center + Vector2(4.0, 0.0),
			pip_center + Vector2(0.0, 4.0),
			pip_center + Vector2(-4.0, 0.0),
		])
		draw_colored_polygon(pip_pts, pip_col)
		if u.rank == "Ascended":
			draw_polyline(_closed_poly(pip_pts), COL_VIOLET, 1.2, true)
			draw_circle(pip_center, 1.5, Color.WHITE)

	var name_col: Color = pal["name"] if u.status == "ACTIVE" else Color("#88909C")
	draw_string(_font, Vector2(start_x + pip_pad, text_y), u.name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, name_col)


func _draw_ellipse(center: Vector2, rx: float, ry: float, col: Color, segments: int = 18) -> void:
	var pts := PackedVector2Array()
	var count: int = maxi(8, segments)
	for i in range(count):
		var ang: float = float(i) * (TAU / float(count))
		pts.append(center + Vector2(cos(ang) * rx, sin(ang) * ry))
	draw_colored_polygon(pts, col)


static func _xform_pt(origin: Vector2, angle: float, local_pt: Vector2) -> Vector2:
	var c: float = cos(angle)
	var s: float = sin(angle)
	return origin + Vector2(local_pt.x * c - local_pt.y * s, local_pt.x * s + local_pt.y * c)


static func _xform_pts(origin: Vector2, angle: float, local_pts: PackedVector2Array) -> PackedVector2Array:
	var c: float = cos(angle)
	var s: float = sin(angle)
	var out := PackedVector2Array()
	for p in local_pts:
		out.append(origin + Vector2(p.x * c - p.y * s, p.x * s + p.y * c))
	return out


static func _closed_poly(pts: PackedVector2Array) -> PackedVector2Array:
	var closed := PackedVector2Array()
	closed.append_array(pts)
	if not pts.is_empty():
		closed.append(pts[0])
	return closed
