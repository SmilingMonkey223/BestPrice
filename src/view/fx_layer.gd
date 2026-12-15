class_name FxLayer
extends Node2D

## World-space tactical combat VFX, floating limb damage callouts,
## marquee selection box overlay, hitstop/shake timers, and ambient ash motes.

const ASH_MOTE_COUNT: int = 36
const ASH_HALF_EXTENT: Vector2 = Vector2(1420.0, 920.0)
const MAX_ACTIVE_FX: int = 420

const COL_CYAN := Color(0.302, 0.788, 0.839, 1.0)      # #4DC9D6
const COL_VIOLET := Color(0.608, 0.420, 1.0, 1.0)      # #9B6BFF
const COL_VIOLET_LT := Color(0.824, 0.659, 1.0, 1.0)   # #D2A8FF
const COL_GOLD := Color(1.0, 0.839, 0.400, 1.0)        # #FFD666
const COL_AMBER := Color(1.0, 0.678, 0.235, 1.0)       # #FFAD3C
const COL_CRIMSON := Color(1.0, 0.231, 0.306, 1.0)     # #FF3B4E
const COL_EMERALD := Color(0.282, 0.867, 0.569, 1.0)   # #48DD91
const COL_WHITE := Color(0.965, 0.985, 1.0, 1.0)
const COL_SHADOW := Color(0.03, 0.04, 0.06, 0.92)
const COL_MARQUEE_FILL := Color(0.302, 0.788, 0.839, 0.14)
const COL_MARQUEE_BORDER := Color(0.302, 0.788, 0.839, 0.92)

var hitstop_remaining: float = 0.0
var shake_intensity: float = 0.0
var marquee_active: bool = false
var marquee_world_rect: Rect2 = Rect2()

var _fx_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _effects: Array[Dictionary] = []
var _texts: Array[Dictionary] = []
var _ash_motes: Array[Dictionary] = []
var _ash_initialized: bool = false
var _slash_flip: bool = false
var _elapsed: float = 0.0
var _recent_attack_dirs: Dictionary = {}


func _ready() -> void:
	_fx_rng.randomize()
	z_index = 20


func clear() -> void:
	_effects.clear()
	_texts.clear()
	_recent_attack_dirs.clear()
	hitstop_remaining = 0.0
	shake_intensity = 0.0
	marquee_active = false
	marquee_world_rect = Rect2()
	queue_redraw()


func ingest_sim_events(events: Array) -> void:
	if events == null or events.is_empty():
		return

	for ev_var in events:
		if typeof(ev_var) != TYPE_DICTIONARY:
			continue
		var ev: Dictionary = ev_var
		var etype: String = str(ev.get("type", ""))
		match etype:
			"slash":
				_spawn_slash(ev)
			"shot":
				_spawn_shot(ev)
			"hit_spark":
				_spawn_hit_spark(ev)
			"damage":
				_spawn_damage(ev)
			"unit_downed":
				_spawn_unit_downed(ev)
			"spell_dash":
				_spawn_spell_dash(ev)
			"spell_beam":
				_spawn_spell_beam(ev)
			"spell_ward":
				_spawn_spell_ward(ev)
			"callout":
				_spawn_callout(ev)
			"fate_gain":
				_spawn_fate_gain(ev)
			"echo_drop":
				_spawn_echo_ring(ev, false)
			"echo_bound":
				_spawn_echo_ring(ev, true)
			"reload_start":
				var rpos: Vector2 = _vec2(ev.get("pos", [0.0, 0.0]))
				_push_text(rpos + Vector2(0.0, -24.0), "RELOAD", Color(0.58, 0.72, 0.80, 1.0), 11, 0.75, Vector2(0.0, -24.0))
			"rift_wave":
				var wpos: Vector2 = _vec2(ev.get("pos", [0.0, 0.0]))
				_push_effect({
					"kind": "ring",
					"pos": wpos,
					"max_r": 165.0,
					"color": COL_VIOLET,
					"color2": COL_CYAN,
					"life": 0.65,
					"max_life": 0.65,
					"ticks": 12,
				})
				var wnum: int = int(ev.get("wave", 1))
				var wmax: int = int(ev.get("max_waves", 2))
				_push_text(wpos + Vector2(0.0, -34.0), "RIFT WAVE %d/%d" % [wnum, wmax], COL_VIOLET_LT, 16, 1.25, Vector2(0.0, -34.0))
			"rift_cleared":
				var cpos: Vector2 = _vec2(ev.get("pos", [0.0, 0.0]))
				_push_effect({
					"kind": "ring",
					"pos": cpos,
					"max_r": 240.0,
					"color": COL_GOLD,
					"color2": COL_VIOLET_LT,
					"life": 0.85,
					"max_life": 0.85,
					"ticks": 16,
				})
				_push_text(cpos + Vector2(0.0, -38.0), "RIFT CLEARED!", COL_GOLD, 18, 1.55, Vector2(0.0, -38.0))
				_add_trauma(0.04, 6.0)
			"forge_craft":
				var fpos: Vector2 = _vec2(ev.get("pos", [0.0, 0.0]))
				_spawn_radial_sparks(fpos, 10, COL_AMBER, 130.0, 0.35)


func step_fx(dt: float, camera_center: Vector2) -> void:
	var safe_dt: float = clampf(dt, 0.0, 0.1)
	var safe_center: Vector2 = camera_center if SimTypes.is_finite_vec2(camera_center) else Vector2(720.0, 2000.0)
	_elapsed += safe_dt

	if hitstop_remaining > 0.0:
		hitstop_remaining = maxf(0.0, hitstop_remaining - safe_dt)

	if shake_intensity > 0.0:
		shake_intensity = maxf(0.0, shake_intensity * exp(-10.5 * safe_dt) - 2.5 * safe_dt)
		if shake_intensity < 0.05:
			shake_intensity = 0.0

	var next_fx: Array[Dictionary] = []
	for fx in _effects:
		var life: float = float(fx.get("life", 0.0)) - safe_dt
		if life <= 0.0:
			continue
		fx["life"] = life
		if str(fx.get("kind", "")) == "spark":
			var pts: Array = fx["particles"]
			var drag: float = exp(-7.5 * safe_dt)
			for p in pts:
				p["pos"] = p["pos"] + p["vel"] * safe_dt
				p["vel"] = p["vel"] * drag
		next_fx.append(fx)
	_effects = next_fx

	var next_texts: Array[Dictionary] = []
	for tx in _texts:
		var life: float = float(tx.get("life", 0.0)) - safe_dt
		if life <= 0.0:
			continue
		tx["life"] = life
		tx["pos"] = tx["pos"] + tx["vel"] * safe_dt
		tx["vel"] = tx["vel"] * exp(-1.6 * safe_dt)
		next_texts.append(tx)
	_texts = next_texts

	_step_ash_motes(safe_dt, safe_center)
	queue_redraw()


func _draw() -> void:
	_draw_ash_motes()

	for fx in _effects:
		var kind: String = str(fx.get("kind", ""))
		match kind:
			"ward":
				_draw_ward(fx)
			"ring":
				_draw_ring(fx)
			"dash":
				_draw_dash(fx)
			"beam":
				_draw_beam(fx)
			"slash":
				_draw_slash(fx)
			"shot":
				_draw_shot(fx)
			"spark":
				_draw_sparks(fx)

	var font: Font = ThemeDB.fallback_font
	if font != null:
		for tx in _texts:
			_draw_floating_text(font, tx)

	if marquee_active:
		var r: Rect2 = marquee_world_rect.abs()
		if r.size.x >= 1.0 and r.size.y >= 1.0:
			draw_rect(r, COL_MARQUEE_FILL, true)
			draw_rect(r, COL_MARQUEE_BORDER, false, 1.5)


func _spawn_slash(ev: Dictionary) -> void:
	var from_p: Vector2 = _vec2(ev.get("from", [0.0, 0.0]))
	var to_p: Vector2 = _vec2(ev.get("to", [from_p.x + 40.0, from_p.y]))
	var delta: Vector2 = to_p - from_p
	var dist: float = delta.length()
	var dir: Vector2 = delta / dist if dist > 0.01 else Vector2.RIGHT
	var wc: String = str(ev.get("weapon_class", "melee")).to_lower()
	_slash_flip = not _slash_flip

	var aid: String = str(ev.get("attacker_id", ""))
	var tid: String = str(ev.get("target_id", ""))
	if aid != "" and tid != "":
		_remember_attack_dir(aid, tid, dir)

	var outer_col: Color = COL_VIOLET if wc == "conduit" else COL_CYAN
	var edge_col: Color = COL_VIOLET_LT if wc == "conduit" else COL_WHITE

	_push_effect({
		"kind": "slash",
		"center": from_p + dir * clampf(dist * 0.25, 4.0, 18.0),
		"angle": dir.angle(),
		"radius": clampf(dist * 0.80, 32.0, 66.0),
		"flip": -1.0 if _slash_flip else 1.0,
		"outer_col": outer_col,
		"edge_col": edge_col,
		"life": 0.22,
		"max_life": 0.22,
	})


func _spawn_shot(ev: Dictionary) -> void:
	var from_p: Vector2 = _vec2(ev.get("from", [0.0, 0.0]))
	var to_p: Vector2 = _vec2(ev.get("to", [from_p.x + 120.0, from_p.y]))
	var delta: Vector2 = to_p - from_p
	var dist: float = delta.length()
	var dir: Vector2 = delta / dist if dist > 0.01 else Vector2.RIGHT
	var muzzle: Vector2 = from_p + dir * minf(18.0, dist * 0.35)
	var wc: String = str(ev.get("weapon_class", "ranged")).to_lower()
	var tracer_col: Color = COL_VIOLET_LT if wc == "conduit" else COL_CYAN

	var aid: String = str(ev.get("attacker_id", ""))
	var tid: String = str(ev.get("target_id", ""))
	if aid != "" and tid != "":
		_remember_attack_dir(aid, tid, dir)

	_push_effect({
		"kind": "shot",
		"muzzle": muzzle,
		"to": to_p,
		"dir": dir,
		"color": tracer_col,
		"life": 0.16,
		"max_life": 0.16,
	})


func _spawn_hit_spark(ev: Dictionary) -> void:
	var pos: Vector2 = _vec2(ev.get("pos", [0.0, 0.0]))
	var wc: String = str(ev.get("weapon_class", "ranged")).to_lower()
	var col: Color = COL_VIOLET_LT if wc == "conduit" else COL_AMBER

	var base_ang: float = _fx_rng.randf_range(0.0, TAU)
	if ev.has("dir"):
		var dv: Vector2 = _vec2(ev["dir"])
		if dv.length_squared() > 0.001:
			base_ang = (-dv).angle()
	else:
		var owner_id: String = str(ev.get("owner_id", ev.get("attacker_id", "")))
		var target_id: String = str(ev.get("target_id", ""))
		var key: String = owner_id + ":" + target_id
		if _recent_attack_dirs.has(key):
			base_ang = (-Vector2(_recent_attack_dirs[key])).angle()
		elif owner_id != "" and _recent_attack_dirs.has(owner_id):
			base_ang = (-Vector2(_recent_attack_dirs[owner_id])).angle()

	_spawn_directional_sparks(pos, base_ang, 0.65, 9, col, 220.0, 0.20)


func _spawn_damage(ev: Dictionary) -> void:
	var pos: Vector2 = _vec2(ev.get("pos", [0.0, 0.0]))
	var amount: float = float(ev.get("amount", 0.0))
	var crippled: bool = bool(ev.get("crippled", false))
	var bleed_added: float = float(ev.get("bleed_added", 0.0))
	var shield_absorbed: float = float(ev.get("shield_absorbed", 0.0))
	var limb: String = _format_limb(str(ev.get("limb", "chest")))

	if crippled or amount >= 28.0:
		_add_trauma(0.04, 5.0)

	if bleed_added > 0.0:
		_spawn_radial_sparks(pos + Vector2(0.0, -4.0), 5, COL_CRIMSON, 110.0, 0.22)

	if amount <= 0.001 and shield_absorbed > 0.0:
		return

	var dmg_int: int = maxi(1, roundi(amount))
	var label: String = "-%d %s" % [dmg_int, limb]
	var col: Color = Color(0.95, 0.96, 0.98, 1.0)
	var fsize: int = 14
	if crippled:
		col = COL_CRIMSON
		fsize = 16
	elif amount >= 28.0:
		col = COL_AMBER
		fsize = 16
	elif amount >= 16.0:
		col = Color(1.0, 0.87, 0.56, 1.0)

	var jitter := Vector2(_fx_rng.randf_range(-14.0, 14.0), _fx_rng.randf_range(-6.0, 2.0))
	var drift := Vector2(_fx_rng.randf_range(-10.0, 10.0), -44.0)
	_push_text(pos + Vector2(0.0, -24.0) + jitter, label, col, fsize, 0.92, drift)


func _spawn_unit_downed(ev: Dictionary) -> void:
	var pos: Vector2 = _vec2(ev.get("pos", [0.0, 0.0]))
	var st: String = str(ev.get("new_status", ev.get("status", "KO"))).to_upper()
	var is_dead: bool = (st == "DEAD")
	var label: String = "SLAIN!" if is_dead else "KO!"
	var col: Color = COL_CRIMSON if is_dead else COL_AMBER

	_push_effect({
		"kind": "ring",
		"pos": pos,
		"max_r": 76.0 if is_dead else 62.0,
		"color": col,
		"color2": COL_WHITE,
		"life": 0.45,
		"max_life": 0.45,
		"ticks": 10,
	})
	_spawn_radial_sparks(pos, 12 if is_dead else 8, col, 210.0, 0.30)
	_push_text(pos + Vector2(0.0, -32.0), label, col, 18, 1.25, Vector2(0.0, -38.0))
	_add_trauma(0.05, 9.0)


func _spawn_spell_dash(ev: Dictionary) -> void:
	var from_p: Vector2 = _vec2(ev.get("from", [0.0, 0.0]))
	var to_p: Vector2 = _vec2(ev.get("to", [from_p.x + 120.0, from_p.y]))
	_push_effect({
		"kind": "dash",
		"from": from_p,
		"to": to_p,
		"life": 0.42,
		"max_life": 0.42,
	})
	_spawn_radial_sparks(to_p, 8, COL_CYAN, 140.0, 0.24)


func _spawn_spell_beam(ev: Dictionary) -> void:
	var from_p: Vector2 = _vec2(ev.get("from", [0.0, 0.0]))
	var to_p: Vector2 = _vec2(ev.get("to", [from_p.x + 300.0, from_p.y]))
	var radius: float = maxf(12.0, float(ev.get("radius", 28.0)))

	var delta: Vector2 = to_p - from_p
	var dist: float = delta.length()
	var dir: Vector2 = delta / dist if dist > 0.01 else Vector2.RIGHT
	var perp: Vector2 = Vector2(-dir.y, dir.x)

	var arc_pts: PackedVector2Array = PackedVector2Array()
	var segs: int = clampi(int(dist / 26.0), 8, 22)
	for i in range(segs + 1):
		var frac: float = float(i) / float(segs)
		var base: Vector2 = from_p.lerp(to_p, frac)
		var jitter_amp: float = 0.0 if (i == 0 or i == segs) else radius * 0.55
		arc_pts.append(base + perp * _fx_rng.randf_range(-jitter_amp, jitter_amp))

	_push_effect({
		"kind": "beam",
		"from": from_p,
		"to": to_p,
		"dir": dir,
		"radius": radius,
		"arc_pts": arc_pts,
		"life": 0.42,
		"max_life": 0.42,
	})
	_spawn_radial_sparks(from_p + dir * 16.0, 8, COL_CYAN, 175.0, 0.25)
	_add_trauma(0.0, 4.5)


func _spawn_spell_ward(ev: Dictionary) -> void:
	var pos: Vector2 = _vec2(ev.get("pos", [0.0, 0.0]))
	var radius: float = maxf(60.0, float(ev.get("radius", 200.0)))
	_push_effect({
		"kind": "ward",
		"pos": pos,
		"radius": radius,
		"life": 0.48,
		"max_life": 0.48,
	})
	_spawn_radial_sparks(pos, 10, COL_CYAN, 160.0, 0.30)


func _spawn_callout(ev: Dictionary) -> void:
	var pos: Vector2 = _vec2(ev.get("pos", [0.0, 0.0]))
	var text: String = str(ev.get("text", ""))
	if text.is_empty():
		return
	var col: Color = _resolve_color(str(ev.get("color", "amber")))
	_push_text(pos + Vector2(0.0, -30.0), text, col, 14, 1.15, Vector2(0.0, -36.0))


func _spawn_fate_gain(ev: Dictionary) -> void:
	var pos: Vector2 = _vec2(ev.get("pos", [0.0, 0.0]))
	var amount: int = int(ev.get("amount", 0))
	var raw_txt: String = str(ev.get("text", "+%d FATE" % amount)).to_upper()
	_push_effect({
		"kind": "ring",
		"pos": pos,
		"max_r": 90.0,
		"color": COL_GOLD,
		"color2": COL_WHITE,
		"life": 0.55,
		"max_life": 0.55,
		"ticks": 12,
	})
	_push_text(pos + Vector2(0.0, -34.0), raw_txt, COL_GOLD, 18, 1.45, Vector2(0.0, -40.0))


func _spawn_echo_ring(ev: Dictionary, is_bound: bool) -> void:
	var pos: Vector2 = _vec2(ev.get("pos", [0.0, 0.0]))
	_push_effect({
		"kind": "ring",
		"pos": pos,
		"max_r": 120.0 if is_bound else 96.0,
		"color": COL_VIOLET,
		"color2": COL_VIOLET_LT,
		"life": 0.60,
		"max_life": 0.60,
		"ticks": 12,
	})
	_spawn_radial_sparks(pos, 12, COL_VIOLET_LT, 165.0, 0.36)
	var label: String = "ECHO BOUND" if is_bound else "ECHO MANIFESTED"
	_push_text(pos + Vector2(0.0, -32.0), label, COL_VIOLET_LT, 15, 1.25, Vector2(0.0, -34.0))


func _spawn_radial_sparks(pos: Vector2, count: int, col: Color, max_speed: float, life: float) -> void:
	var pts: Array = []
	for _i in range(count):
		var ang: float = _fx_rng.randf_range(0.0, TAU)
		var spd: float = _fx_rng.randf_range(max_speed * 0.35, max_speed)
		pts.append({
			"pos": pos,
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"size": _fx_rng.randf_range(1.4, 2.6),
		})
	_push_effect({
		"kind": "spark",
		"pos": pos,
		"particles": pts,
		"color": col,
		"life": life,
		"max_life": life,
	})


func _spawn_directional_sparks(
	pos: Vector2,
	base_angle: float,
	half_spread: float,
	count: int,
	col: Color,
	max_speed: float,
	life: float
) -> void:
	var pts: Array = []
	for i in range(count):
		var use_exit: bool = (i >= count - 2 and count >= 5)
		var ang_center: float = (base_angle + PI) if use_exit else base_angle
		var spread: float = half_spread * (0.55 if use_exit else 1.0)
		var ang: float = ang_center + _fx_rng.randf_range(-spread, spread)
		var spd: float = _fx_rng.randf_range(max_speed * 0.40, max_speed)
		pts.append({
			"pos": pos,
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"size": _fx_rng.randf_range(1.5, 2.8),
		})
	_push_effect({
		"kind": "spark",
		"pos": pos,
		"particles": pts,
		"color": col,
		"life": life,
		"max_life": life,
	})


func _remember_attack_dir(attacker_id: String, target_id: String, dir: Vector2) -> void:
	if _recent_attack_dirs.size() > 128:
		_recent_attack_dirs.clear()
	_recent_attack_dirs[attacker_id + ":" + target_id] = dir
	_recent_attack_dirs[attacker_id] = dir


func _step_ash_motes(dt: float, camera_center: Vector2) -> void:
	var half_w: float = ASH_HALF_EXTENT.x
	var half_h: float = ASH_HALF_EXTENT.y
	var full_w: float = half_w * 2.0
	var full_h: float = half_h * 2.0

	if not _ash_initialized:
		_ash_motes.clear()
		for _i in range(ASH_MOTE_COUNT):
			_ash_motes.append({
				"pos": camera_center + Vector2(
					_fx_rng.randf_range(-half_w, half_w),
					_fx_rng.randf_range(-half_h, half_h)
				),
				"vel": Vector2(_fx_rng.randf_range(16.0, 38.0), _fx_rng.randf_range(-12.0, 10.0)),
				"size": _fx_rng.randf_range(1.2, 2.7),
				"alpha": _fx_rng.randf_range(0.14, 0.36),
				"phase": _fx_rng.randf_range(0.0, TAU),
				"freq": _fx_rng.randf_range(0.8, 2.1),
				"warm": _fx_rng.randf() < 0.25,
			})
		_ash_initialized = true
		return

	var min_x: float = camera_center.x - half_w
	var min_y: float = camera_center.y - half_h
	for mote in _ash_motes:
		var p: Vector2 = mote["pos"]
		var v: Vector2 = mote["vel"]
		var sway: float = sin(_elapsed * float(mote["freq"]) + float(mote["phase"])) * 10.0
		p += Vector2(v.x, v.y + sway) * dt
		p.x = min_x + fposmod(p.x - min_x, full_w)
		p.y = min_y + fposmod(p.y - min_y, full_h)
		mote["pos"] = p


func _draw_ash_motes() -> void:
	for mote in _ash_motes:
		var p: Vector2 = mote["pos"]
		var sz: float = float(mote["size"])
		var a: float = float(mote["alpha"])
		var is_warm: bool = bool(mote["warm"])
		var col: Color = Color(0.92, 0.49, 0.24, a) if is_warm else Color(0.68, 0.72, 0.78, a * 0.85)
		draw_circle(p, sz, col)
		if is_warm:
			draw_line(p, p - Vector2(4.5, -1.5), Color(0.92, 0.49, 0.24, a * 0.45), 1.0)


func _draw_slash(fx: Dictionary) -> void:
	var life: float = float(fx["life"])
	var max_life: float = maxf(0.001, float(fx["max_life"]))
	var t: float = clampf(1.0 - life / max_life, 0.0, 1.0)
	var fade: float = pow(1.0 - t, 1.4)

	var center: Vector2 = fx["center"]
	var base_ang: float = float(fx["angle"])
	var radius: float = float(fx["radius"])
	var flip: float = float(fx["flip"])

	var head_prog: float = clampf(t * 1.45, 0.0, 1.0)
	var tail_prog: float = clampf((t - 0.18) * 1.25, 0.0, 1.0)
	var sweep_span: float = 1.18
	var tail_ang: float = base_ang + flip * lerpf(-sweep_span, sweep_span * 0.65, tail_prog)
	var head_ang: float = base_ang + flip * lerpf(-sweep_span * 0.35, sweep_span, head_prog)
	if absf(head_ang - tail_ang) < 0.08:
		return

	var steps: int = 14
	var outer_pts: PackedVector2Array = PackedVector2Array()
	var inner_pts: PackedVector2Array = PackedVector2Array()
	var max_w: float = 11.0 * (0.45 + 0.55 * fade)

	for i in range(steps + 1):
		var f: float = float(i) / float(steps)
		var ang: float = lerpf(tail_ang, head_ang, f)
		var dir: Vector2 = Vector2(cos(ang), sin(ang))
		var half_w: float = sin(f * PI) * max_w * (0.35 + 0.65 * f)
		outer_pts.append(center + dir * (radius + half_w))
		inner_pts.append(center + dir * maxf(6.0, radius - half_w * 0.55))

	var poly: PackedVector2Array = PackedVector2Array()
	poly.append_array(outer_pts)
	for j in range(steps, -1, -1):
		poly.append(inner_pts[j])

	var outer_col: Color = fx["outer_col"]
	outer_col.a *= 0.72 * fade
	draw_colored_polygon(poly, outer_col)

	var edge_col: Color = fx["edge_col"]
	edge_col.a *= 0.95 * fade
	draw_polyline(outer_pts, edge_col, 2.2 * fade + 0.6, true)


func _draw_shot(fx: Dictionary) -> void:
	var life: float = float(fx["life"])
	var max_life: float = maxf(0.001, float(fx["max_life"]))
	var t: float = clampf(1.0 - life / max_life, 0.0, 1.0)
	var fade: float = 1.0 - t

	var muzzle: Vector2 = fx["muzzle"]
	var to_p: Vector2 = fx["to"]
	var dir: Vector2 = fx["dir"]
	var col: Color = fx["color"]

	draw_line(muzzle, to_p, Color(col.r, col.g, col.b, 0.36 * fade), 3.0 * fade + 0.8)

	var bolt_t: float = clampf(t / 0.65, 0.0, 1.0)
	var head_f: float = lerpf(0.12, 1.0, bolt_t)
	var tail_f: float = maxf(0.0, head_f - 0.42)
	var p0: Vector2 = muzzle.lerp(to_p, tail_f)
	var p1: Vector2 = muzzle.lerp(to_p, head_f)
	draw_line(p0, p1, Color(col.r, col.g, col.b, 0.92 * fade), 5.2)
	draw_line(p0, p1, Color(1.0, 1.0, 1.0, 0.98 * fade), 2.0)

	if t < 0.70:
		var m_fade: float = 1.0 - (t / 0.70)
		var perp: Vector2 = Vector2(-dir.y, dir.x)
		var flare_len: float = 14.0 * m_fade
		draw_circle(muzzle, 5.5 * m_fade, Color(1.0, 0.95, 0.78, 0.95 * m_fade))
		draw_line(muzzle - perp * flare_len * 0.7, muzzle + perp * flare_len * 0.7, Color(col.r, col.g, col.b, 0.9 * m_fade), 2.0)
		draw_line(muzzle, muzzle + dir * flare_len * 1.4, Color(1.0, 1.0, 1.0, 0.95 * m_fade), 2.4)


func _draw_sparks(fx: Dictionary) -> void:
	var life: float = float(fx["life"])
	var max_life: float = maxf(0.001, float(fx["max_life"]))
	var t: float = clampf(1.0 - life / max_life, 0.0, 1.0)
	var fade: float = 1.0 - t
	var col: Color = fx["color"]

	if t < 0.35:
		var flash_f: float = 1.0 - (t / 0.35)
		draw_circle(fx["pos"], 10.0 * flash_f, Color(1.0, 0.96, 0.84, 0.75 * flash_f))

	for p in fx["particles"]:
		var pos: Vector2 = p["pos"]
		var vel: Vector2 = p["vel"]
		var tail: Vector2 = pos - vel * 0.032
		var sz: float = float(p["size"])
		draw_line(tail, pos, Color(col.r, col.g, col.b, 0.90 * fade), sz)
		draw_circle(pos, sz * 0.65, Color(1.0, 0.98, 0.92, 0.95 * fade))


func _draw_dash(fx: Dictionary) -> void:
	var life: float = float(fx["life"])
	var max_life: float = maxf(0.001, float(fx["max_life"]))
	var t: float = clampf(1.0 - life / max_life, 0.0, 1.0)
	var fade: float = pow(1.0 - t, 1.25)

	var from_p: Vector2 = fx["from"]
	var to_p: Vector2 = fx["to"]
	var dir: Vector2 = (to_p - from_p).normalized()
	if dir.length_squared() < 0.001:
		dir = Vector2.RIGHT
	var perp: Vector2 = Vector2(-dir.y, dir.x)

	draw_line(from_p, to_p, Color(COL_VIOLET.r, COL_VIOLET.g, COL_VIOLET.b, 0.38 * fade), 10.0 * fade + 1.5)
	draw_line(from_p, to_p, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.85 * fade), 3.0 * fade + 1.0)
	draw_line(from_p, to_p, Color(1.0, 1.0, 1.0, 0.75 * fade), 1.2)

	var ghost_count: int = 5
	for i in range(ghost_count):
		var u: float = float(i) / float(ghost_count - 1) if ghost_count > 1 else 1.0
		var gp: Vector2 = from_p.lerp(to_p, u * 0.92)
		var g_fade: float = clampf((1.15 - t * (1.45 - 0.45 * u)), 0.0, 1.0) * (0.30 + 0.55 * u)
		if g_fade <= 0.02:
			continue
		var aura_c := Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.22 * g_fade)
		var body_c := Color(COL_VIOLET.r, COL_VIOLET.g, COL_VIOLET.b, 0.48 * g_fade)
		var rim_c := Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.82 * g_fade)
		draw_circle(gp, 15.0, aura_c)
		draw_circle(gp, 10.5, body_c)
		var cloak := PackedVector2Array([
			gp + dir * 13.0,
			gp - dir * 10.0 + perp * 11.0,
			gp - dir * 6.0,
			gp - dir * 10.0 - perp * 11.0,
		])
		draw_colored_polygon(cloak, rim_c)


func _draw_beam(fx: Dictionary) -> void:
	var life: float = float(fx["life"])
	var max_life: float = maxf(0.001, float(fx["max_life"]))
	var t: float = clampf(1.0 - life / max_life, 0.0, 1.0)
	var fade: float = pow(1.0 - t, 1.35)

	var from_p: Vector2 = fx["from"]
	var to_p: Vector2 = fx["to"]
	var radius: float = float(fx["radius"])
	var arc_pts: PackedVector2Array = fx["arc_pts"]

	var w_outer: float = maxf(28.0, radius * 1.45) * (0.45 + 0.55 * fade)
	var w_mid: float = maxf(14.0, radius * 0.72) * (0.35 + 0.65 * fade)
	var w_core: float = 6.5 * (0.20 + 0.80 * fade)

	draw_line(from_p, to_p, Color(COL_VIOLET.r, COL_VIOLET.g, COL_VIOLET.b, 0.34 * fade), w_outer)
	draw_line(from_p, to_p, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.86 * fade), w_mid)
	draw_line(from_p, to_p, Color(1.0, 1.0, 1.0, 0.98 * fade), w_core)

	if arc_pts.size() >= 2:
		draw_polyline(arc_pts, Color(0.75, 0.96, 1.0, 0.85 * fade), 2.0, true)

	draw_circle(from_p, 18.0 * (0.5 + 0.5 * fade), Color(COL_VIOLET.r, COL_VIOLET.g, COL_VIOLET.b, 0.42 * fade))
	draw_circle(from_p, 10.0 * fade, Color(1.0, 1.0, 1.0, 0.95 * fade))
	draw_arc(from_p, lerpf(10.0, 38.0, t), 0.0, TAU, 24, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.78 * fade), 2.0)
	draw_circle(to_p, 14.0 * fade, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.65 * fade))


func _draw_ward(fx: Dictionary) -> void:
	var life: float = float(fx["life"])
	var max_life: float = maxf(0.001, float(fx["max_life"]))
	var t: float = clampf(1.0 - life / max_life, 0.0, 1.0)
	var ease_out: float = 1.0 - pow(1.0 - t, 3.0)
	var fade: float = pow(1.0 - t, 1.25)

	var pos: Vector2 = fx["pos"]
	var target_r: float = float(fx["radius"])
	var r: float = lerpf(target_r * 0.16, target_r * 1.04, ease_out)

	var hex_outer: PackedVector2Array = PackedVector2Array()
	var hex_inner: PackedVector2Array = PackedVector2Array()
	for i in range(6):
		var a1: float = (TAU / 6.0) * float(i) + t * 0.35
		hex_outer.append(pos + Vector2(cos(a1), sin(a1)) * r)
		var a2: float = a1 + (TAU / 12.0) - t * 0.65
		hex_inner.append(pos + Vector2(cos(a2), sin(a2)) * (r * 0.74))

	draw_colored_polygon(hex_outer, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.10 * fade))

	var hex_ring: PackedVector2Array = hex_outer.duplicate()
	hex_ring.append(hex_outer[0])
	draw_polyline(hex_ring, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.92 * fade), 2.6 * fade + 0.8, true)

	var hex_ring2: PackedVector2Array = hex_inner.duplicate()
	hex_ring2.append(hex_inner[0])
	draw_polyline(hex_ring2, Color(COL_VIOLET.r, COL_VIOLET.g, COL_VIOLET.b, 0.72 * fade), 1.8 * fade + 0.6, true)

	draw_arc(pos, r * 0.90, 0.0, TAU, 42, Color(1.0, 1.0, 1.0, 0.55 * fade), 1.5)
	draw_arc(pos, lerpf(24.0, 42.0, t), 0.0, TAU, 24, Color(COL_CYAN.r, COL_CYAN.g, COL_CYAN.b, 0.85 * fade), 3.0 * fade)


func _draw_ring(fx: Dictionary) -> void:
	var life: float = float(fx["life"])
	var max_life: float = maxf(0.001, float(fx["max_life"]))
	var t: float = clampf(1.0 - life / max_life, 0.0, 1.0)
	var ease_out: float = 1.0 - pow(1.0 - t, 2.5)
	var fade: float = 1.0 - t

	var pos: Vector2 = fx["pos"]
	var r: float = lerpf(10.0, float(fx["max_r"]), ease_out)
	var c1: Color = fx["color"]
	var c2: Color = fx["color2"]

	draw_arc(pos, r, 0.0, TAU, 36, Color(c1.r, c1.g, c1.b, 0.92 * fade), 3.2 * fade + 0.8)
	draw_arc(pos, r * 0.72, 0.0, TAU, 28, Color(c2.r, c2.g, c2.b, 0.58 * fade), 1.8 * fade + 0.5)

	var ticks: int = int(fx.get("ticks", 8))
	for i in range(ticks):
		var ang: float = (TAU / float(ticks)) * float(i)
		var d: Vector2 = Vector2(cos(ang), sin(ang))
		draw_line(pos + d * (r * 0.86), pos + d * (r * 1.12), Color(c1.r, c1.g, c1.b, 0.75 * fade), 1.5)


func _draw_floating_text(font: Font, tx: Dictionary) -> void:
	var life: float = float(tx["life"])
	var max_life: float = maxf(0.001, float(tx["max_life"]))
	var t: float = clampf(1.0 - life / max_life, 0.0, 1.0)
	var alpha: float = clampf((1.0 - t) / 0.36, 0.0, 1.0)
	if alpha <= 0.01:
		return

	var text: String = str(tx["text"])
	var base_size: int = int(tx["font_size"])
	var pop_bonus: int = 2 if t < 0.12 else 0
	var fsize: int = base_size + pop_bonus

	var str_sz: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
	var draw_pos: Vector2 = Vector2(tx["pos"]) + Vector2(-str_sz.x * 0.5, 0.0)

	var sh_col := Color(COL_SHADOW.r, COL_SHADOW.g, COL_SHADOW.b, COL_SHADOW.a * alpha)
	draw_string(font, draw_pos + Vector2(1.5, 1.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, sh_col)
	draw_string(font, draw_pos + Vector2(-1.0, 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(sh_col.r, sh_col.g, sh_col.b, sh_col.a * 0.65))

	var fg: Color = tx["color"]
	fg.a *= alpha
	draw_string(font, draw_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, fg)


func _push_effect(fx: Dictionary) -> void:
	if _effects.size() >= MAX_ACTIVE_FX:
		_effects.pop_front()
	_effects.append(fx)


func _push_text(pos: Vector2, text: String, col: Color, font_size: int, life: float, vel: Vector2) -> void:
	if _texts.size() >= 120:
		_texts.pop_front()
	var placed: Vector2 = pos
	for attempt in range(6):
		var collided: bool = false
		for existing in _texts:
			var epos: Vector2 = existing["pos"]
			if absf(epos.x - placed.x) < 76.0 and absf(epos.y - placed.y) < 18.0:
				collided = true
				break
		if not collided:
			break
		placed.y -= 19.0
		placed.x += 16.0 if (attempt % 2 == 0) else -16.0
	_texts.append({
		"pos": placed,
		"text": text,
		"color": col,
		"font_size": font_size,
		"life": life,
		"max_life": life,
		"vel": vel,
	})


func _add_trauma(hitstop: float, shake: float) -> void:
	if hitstop > 0.0:
		hitstop_remaining = minf(0.12, maxf(hitstop_remaining, hitstop))
	if shake > 0.0:
		shake_intensity = minf(16.0, maxf(shake_intensity, shake))


func _vec2(v: Variant) -> Vector2:
	return SimTypes.arr_to_vec2(v, Vector2.ZERO)


func _format_limb(raw_limb: String) -> String:
	match raw_limb:
		"head":
			return "HEAD"
		"chest":
			return "CHEST"
		"stomach":
			return "STOMACH"
		"left_arm":
			return "L.ARM"
		"right_arm":
			return "R.ARM"
		"left_leg":
			return "L.LEG"
		"right_leg":
			return "R.LEG"
		_:
			return raw_limb.to_upper()


func _resolve_color(name: String) -> Color:
	match name.to_lower():
		"crimson", "red":
			return COL_CRIMSON
		"amber", "orange":
			return COL_AMBER
		"gold", "yellow":
			return COL_GOLD
		"cyan", "teal":
			return COL_CYAN
		"violet", "purple", "magenta":
			return COL_VIOLET_LT
		"emerald", "green":
			return COL_EMERALD
		"white":
			return COL_WHITE
		_:
			if name.begins_with("#"):
				return Color.from_string(name, COL_AMBER)
			return COL_AMBER
