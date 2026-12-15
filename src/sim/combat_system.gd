class_name CombatSystem
extends RefCounted

## Headless deterministic combat, order processing, melee/ranged execution, and projectile stepping.
## Strictly uses SimTypes.DT and SimRng with sorted unit key iteration.

const INTERACT_RADIUS_PX: float = 60.0
const MOVE_ARRIVE_PX: float = 8.0
const RANGED_THRESHOLD_PX: float = 95.0
const RAIL_PROJ_SPEED: float = 950.0
const DEFAULT_PROJ_SPEED: float = 680.0
const ENEMY_LEASH_HOME_DIST: float = 750.0


static func is_hostile(world: SimTypes.WorldState, a: SimTypes.Unit, b: SimTypes.Unit) -> bool:
	if a == null or b == null:
		return false
	if a.id == b.id or a.faction == b.faction:
		return false
	return _factions_hostile(world, a.faction, b.faction)


static func _factions_hostile(world: SimTypes.WorldState, fa: String, fb: String) -> bool:
	if fa == fb or fa == "" or fb == "":
		return false
	if (fa == "player" and fb == "enemy") or (fa == "enemy" and fb == "player"):
		return true
	if (fa == "enemy" and fb == "rival") or (fa == "rival" and fb == "enemy"):
		return true
	if (fa == "player" and fb == "rival") or (fa == "rival" and fb == "player"):
		return world != null and world.rival != null and world.rival.bounty_active
	return false


static func _q4(v: float) -> float:
	return roundf(v * 10000.0) / 10000.0


static func _qv(v: Vector2) -> Vector2:
	return Vector2(_q4(v.x), _q4(v.y))


static func _tick_timer(t: float, dt: float) -> float:
	var rem: float = _q4(maxf(0.0, t - dt))
	return 0.0 if rem <= 0.0005 else rem


static func step_combat(
	world: SimTypes.WorldState,
	rng: SimRng,
	data: DataRegistry,
	events: Array
) -> void:
	if world == null:
		return
	var dt: float = SimTypes.DT

	var unit_ids: Array = world.units.keys()
	unit_ids.sort()

	# Pass 1: refresh spatial/environmental flags for all units before any AI or targeting reads them.
	for uid in unit_ids:
		var unit: SimTypes.Unit = world.units[uid]
		if unit == null:
			continue
		if not SimTypes.is_finite_vec2(unit.pos):
			unit.pos = SimTypes.clamp_to_map(Vector2(720.0, 2000.0))
		else:
			unit.pos = SimTypes.clamp_to_map(unit.pos)
		AspectFlawSystem.update_unit_environment(world, unit, data)

	# Pass 2: limbs, essence/timers, auto-acquire, and orders.
	for uid in unit_ids:
		var unit: SimTypes.Unit = world.units[uid]
		if unit == null:
			continue

		var regen_mult: float = AspectFlawSystem.get_regen_multiplier(unit, data)
		LimbSystem.step_unit_limbs(world, unit, dt, regen_mult, events)

		if unit.status == "DEAD":
			unit.vel = Vector2.ZERO
			continue

		var ess_rate: float = 2.8 + (1.5 if unit.aspect_id == "crimson_conduit" else 0.0)
		if not SimTypes.is_finite_float(unit.essence):
			unit.essence = 0.0
		unit.essence = clampf(_q4(unit.essence + ess_rate * regen_mult * dt), 0.0, unit.max_essence)

		unit.attack_timer = _tick_timer(unit.attack_timer, dt)
		unit.ambush_timer = _tick_timer(unit.ambush_timer, dt)

		var just_reloaded: bool = false
		if unit.reload_timer > 0.0:
			unit.reload_timer = _tick_timer(unit.reload_timer, dt)
			if unit.reload_timer <= 0.0 and unit.weapon != null and unit.weapon.mag_size > 0:
				unit.ammo = unit.weapon.mag_size
				just_reloaded = true

		var cd_keys: Array = unit.spell_cooldowns.keys()
		for sid in cd_keys:
			var rem: float = _tick_timer(float(unit.spell_cooldowns[sid]), dt)
			if rem <= 0.0:
				unit.spell_cooldowns.erase(sid)
			else:
				unit.spell_cooldowns[sid] = rem

		if unit.status != "ACTIVE":
			unit.vel = Vector2.ZERO
			continue

		unit.vel = Vector2.ZERO
		if just_reloaded:
			unit.attack_timer = maxf(unit.attack_timer, dt)

		if unit.orders.is_empty():
			var acquired: SimTypes.Unit = _find_auto_target(world, unit, unit_ids, data)
			if acquired != null:
				unit.orders.append({
					"type": "attack",
					"target_id": acquired.id,
					"auto": true,
				})

		if not unit.orders.is_empty():
			_process_top_order(world, unit, dt, rng, data, events)
		elif unit.faction == "enemy" and unit.home_pos.length_squared() > 1.0:
			if unit.pos.distance_to(unit.home_pos) > 120.0:
				var return_spd: float = LimbSystem.effective_move_speed(unit) * 0.85
				_move_towards(unit, unit.home_pos, return_spd, dt)

	_step_projectiles(world, unit_ids, dt, rng, data, events)


static func _find_auto_target(
	world: SimTypes.WorldState,
	unit: SimTypes.Unit,
	sorted_ids: Array,
	data: DataRegistry
) -> SimTypes.Unit:
	if unit.faction == "enemy" and unit.in_outpost:
		return null

	var sight: float = AspectFlawSystem.get_sight_range(unit, data)
	var best: SimTypes.Unit = null
	var best_dist: float = sight + 0.0001

	for oid in sorted_ids:
		if str(oid) == unit.id:
			continue
		var other: SimTypes.Unit = world.units[oid]
		if other == null or other.status != "ACTIVE":
			continue
		if not is_hostile(world, unit, other):
			continue
		if unit.faction != "player" and other.in_outpost:
			continue
		var d: float = unit.pos.distance_to(other.pos)
		if d <= sight and d < best_dist:
			best_dist = d
			best = other
	return best


static func _process_top_order(
	world: SimTypes.WorldState,
	unit: SimTypes.Unit,
	dt: float,
	rng: SimRng,
	data: DataRegistry,
	events: Array
) -> void:
	if unit.orders.is_empty():
		return
	var raw_order: Variant = unit.orders[0]
	if typeof(raw_order) != TYPE_DICTIONARY:
		unit.orders.pop_front()
		return
	var order: Dictionary = raw_order
	var otype: String = str(order.get("type", ""))
	var move_spd: float = LimbSystem.effective_move_speed(unit)

	match otype:
		"move":
			var raw_dest: Variant = order.get("target_pos", order.get("pos", [unit.pos.x, unit.pos.y]))
			var dest: Vector2 = SimTypes.clamp_to_map(SimTypes.arr_to_vec2(raw_dest, unit.pos))
			if not SimTypes.is_finite_vec2(dest):
				unit.orders.pop_front()
				return
			if AspectFlawSystem.is_retreat_blocked(world, unit, dest):
				if events != null:
					events.append({
						"type": "callout",
						"pos": [unit.pos.x, unit.pos.y],
						"text": "IRON OATH: NO RETREAT",
						"color": "amber",
					})
				unit.orders.pop_front()
				return
			if unit.pos.distance_to(dest) <= MOVE_ARRIVE_PX:
				unit.pos = _qv(dest)
				unit.vel = Vector2.ZERO
				unit.orders.pop_front()
				return
			var arrived: bool = _move_towards(unit, dest, move_spd, dt)
			if arrived or unit.pos.distance_to(dest) <= MOVE_ARRIVE_PX:
				unit.vel = Vector2.ZERO
				unit.orders.pop_front()

		"attack":
			var target_id: String = str(order.get("target_id", ""))
			var is_auto: bool = bool(order.get("auto", false))
			var target: SimTypes.Unit = world.units.get(target_id, null)
			if target == null or target.status != "ACTIVE":
				unit.orders.pop_front()
				return
			var allowed_rival: bool = (not is_auto) and unit.faction == "player" and (target.is_rival or target.faction == "rival")
			if not is_hostile(world, unit, target) and not allowed_rival:
				unit.orders.pop_front()
				return
			if is_auto:
				if unit.faction != "player" and target.in_outpost:
					unit.orders.pop_front()
					return
				var sight: float = AspectFlawSystem.get_sight_range(unit, data)
				if unit.faction == "enemy" and unit.home_pos.length_squared() > 1.0:
					if unit.pos.distance_to(unit.home_pos) > ENEMY_LEASH_HOME_DIST and unit.pos.distance_to(target.pos) > sight * 1.25:
						unit.orders.pop_front()
						return
				elif unit.pos.distance_to(target.pos) > sight * 1.35:
					unit.orders.pop_front()
					return

			var atk_range: float = unit.weapon.attack_range if unit.weapon != null else 48.0
			var wc_chk: String = unit.weapon.weapon_class.to_lower() if unit.weapon != null else ""
			var is_ranged: bool = (unit.weapon != null) and (
				unit.weapon.mag_size > 0
				or atk_range > RANGED_THRESHOLD_PX
				or wc_chk in ["ranged", "rail_carbine", "carbine", "rifle", "pistol"]
			)
			var reach: float = atk_range + target.radius
			var dist: float = unit.pos.distance_to(target.pos)

			if dist > reach:
				_move_towards(unit, target.pos, move_spd, dt)
			else:
				var aim: Vector2 = target.pos - unit.pos
				if aim.length_squared() >= 0.0001:
					unit.facing = _q4(atan2(aim.y, aim.x))
				if is_ranged:
					_try_ranged_attack(world, unit, target, data, events)
				else:
					_try_melee_attack(world, unit, target, rng, data, events)

		"salvage", "claim_cache", "enter_rift", "bind_echo":
			var resolved: Dictionary = _resolve_interact_pos(world, unit, otype, order)
			if not bool(resolved.get("ok", false)):
				unit.orders.pop_front()
				return
			var dest: Vector2 = SimTypes.clamp_to_map(resolved["pos"])
			if unit.pos.distance_to(dest) <= INTERACT_RADIUS_PX:
				unit.vel = Vector2.ZERO
				if events != null:
					events.append({
						"type": "order_arrived",
						"unit_id": unit.id,
						"order": order.duplicate(true),
					})
				unit.orders.pop_front()
				return
			_move_towards(unit, dest, move_spd, dt)
			if unit.pos.distance_to(dest) <= INTERACT_RADIUS_PX:
				unit.vel = Vector2.ZERO
				if events != null:
					events.append({
						"type": "order_arrived",
						"unit_id": unit.id,
						"order": order.duplicate(true),
					})
				unit.orders.pop_front()

		_:
			unit.orders.pop_front()


static func _resolve_interact_pos(
	world: SimTypes.WorldState,
	unit: SimTypes.Unit,
	otype: String,
	order: Dictionary
) -> Dictionary:
	if order.has("target_pos"):
		var tp: Vector2 = SimTypes.arr_to_vec2(order["target_pos"], Vector2(NAN, NAN))
		if SimTypes.is_finite_vec2(tp):
			return {"ok": true, "pos": tp}
	if order.has("pos"):
		var p: Vector2 = SimTypes.arr_to_vec2(order["pos"], Vector2(NAN, NAN))
		if SimTypes.is_finite_vec2(p):
			return {"ok": true, "pos": p}

	var tid: String = str(order.get("target_id", ""))
	match otype:
		"salvage":
			for sn_var in world.salvage_nodes:
				if typeof(sn_var) == TYPE_DICTIONARY:
					var sn: Dictionary = sn_var
					if tid == "" or str(sn.get("id", "")) == tid:
						var sp: Vector2 = SimTypes.arr_to_vec2(sn.get("pos", [0.0, 0.0]), unit.pos)
						if SimTypes.is_finite_vec2(sp):
							return {"ok": true, "pos": sp}
		"claim_cache":
			if not world.relic_cache.is_empty() and world.relic_cache.has("pos"):
				var cp: Vector2 = SimTypes.arr_to_vec2(world.relic_cache["pos"], unit.pos)
				if SimTypes.is_finite_vec2(cp):
					return {"ok": true, "pos": cp}
		"enter_rift":
			if not world.rift_gate.is_empty() and world.rift_gate.has("pos"):
				var rp: Vector2 = SimTypes.arr_to_vec2(world.rift_gate["pos"], unit.pos)
				if SimTypes.is_finite_vec2(rp):
					return {"ok": true, "pos": rp}
		"bind_echo":
			for ed_var in world.echo_drops:
				if typeof(ed_var) == TYPE_DICTIONARY:
					var ed: Dictionary = ed_var
					if bool(ed.get("bound", false)):
						continue
					if tid == "" or str(ed.get("id", "")) == tid:
						var ep: Vector2 = SimTypes.arr_to_vec2(ed.get("pos", [0.0, 0.0]), unit.pos)
						if SimTypes.is_finite_vec2(ep):
							return {"ok": true, "pos": ep}
	return {"ok": false}


static func _move_towards(unit: SimTypes.Unit, dest: Vector2, speed: float, dt: float) -> bool:
	if speed <= 0.0 or dt <= 0.0:
		unit.vel = Vector2.ZERO
		return false
	var delta: Vector2 = dest - unit.pos
	var dist_sq: float = delta.length_squared()
	if dist_sq < 0.0001:
		unit.vel = Vector2.ZERO
		return true
	var dist: float = sqrt(dist_sq)
	var dir: Vector2 = delta / dist
	unit.facing = _q4(atan2(dir.y, dir.x))
	var step: float = speed * dt
	if dist <= step:
		unit.pos = _qv(SimTypes.clamp_to_map(dest))
		unit.vel = Vector2.ZERO
		return true
	unit.vel = _qv(dir * speed)
	unit.pos = _qv(SimTypes.clamp_to_map(unit.pos + unit.vel * dt))
	return false


static func _try_melee_attack(
	world: SimTypes.WorldState,
	unit: SimTypes.Unit,
	target: SimTypes.Unit,
	rng: SimRng,
	data: DataRegistry,
	events: Array
) -> void:
	if unit.attack_timer > 0.0:
		return

	var wc: String = unit.weapon.weapon_class if unit.weapon != null else "unarmed"
	var base_dmg: float = unit.weapon.damage if unit.weapon != null else 8.0
	var melee_stat: float = float(unit.stats.get("melee", 5.0))
	var str_stat: float = float(unit.stats.get("strength", 5.0))
	var arc_stat: float = float(unit.stats.get("arcana", 5.0))
	var stat_bonus: float = melee_stat * 0.8 + str_stat * 0.5
	if wc == "conduit":
		stat_bonus = maxf(melee_stat, arc_stat) * 0.75 + str_stat * 0.35

	var raw_dmg: float = _q4((base_dmg + stat_bonus) * AspectFlawSystem.get_attack_damage_mult(unit, data) * LimbSystem.effective_attack_mult(unit))
	var ap: float = unit.weapon.armor_pen if unit.weapon != null else 0.0
	var bleed: float = unit.weapon.bleed_on_hit if unit.weapon != null else 0.0
	var cd: float = unit.weapon.attack_cooldown if unit.weapon != null else 1.0

	unit.attack_timer = _q4(maxf(0.15, cd))
	LimbSystem.apply_damage(world, target, raw_dmg, ap, bleed, "", rng, data, events, false, unit.id)

	unit.stats["melee"] = _q4(melee_stat + 0.15)
	unit.stats["strength"] = _q4(str_stat + 0.08)
	target.stats["toughness"] = _q4(float(target.stats.get("toughness", 5.0)) + 0.10)

	if events != null:
		events.append({
			"type": "slash",
			"from": [unit.pos.x, unit.pos.y],
			"to": [target.pos.x, target.pos.y],
			"attacker_id": unit.id,
			"target_id": target.id,
			"weapon_class": wc,
		})


static func _try_ranged_attack(
	world: SimTypes.WorldState,
	unit: SimTypes.Unit,
	target: SimTypes.Unit,
	data: DataRegistry,
	events: Array
) -> void:
	if unit.weapon == null:
		return

	if unit.weapon.mag_size > 0 and unit.ammo <= 0:
		if unit.reload_timer <= 0.0:
			unit.reload_timer = _q4(maxf(0.25, unit.weapon.reload_time))
			if events != null:
				events.append({
					"type": "reload_start",
					"unit_id": unit.id,
					"pos": [unit.pos.x, unit.pos.y],
				})
		return

	if unit.attack_timer > 0.0 or unit.reload_timer > 0.0:
		return

	var delta: Vector2 = target.pos - unit.pos
	var dir: Vector2 = Vector2.RIGHT
	if delta.length_squared() >= 0.0001:
		dir = delta.normalized()
	else:
		dir = Vector2(cos(unit.facing), sin(unit.facing))
	unit.facing = _q4(atan2(dir.y, dir.x))

	var wc: String = unit.weapon.weapon_class
	var ranged_stat: float = float(unit.stats.get("ranged", 5.0))
	var arc_stat: float = float(unit.stats.get("arcana", 5.0))
	var stat_bonus: float = arc_stat * 0.9 if wc == "conduit" else ranged_stat * 0.9
	var proj_dmg: float = _q4((unit.weapon.damage + stat_bonus) * AspectFlawSystem.get_attack_damage_mult(unit, data) * LimbSystem.effective_attack_mult(unit))

	var proj_speed: float = DEFAULT_PROJ_SPEED if wc == "conduit" else RAIL_PROJ_SPEED
	var ttl: float = _q4(maxf(0.4, (unit.weapon.attack_range + 80.0) / proj_speed))
	var spawn_pos: Vector2 = _qv(SimTypes.clamp_to_map(unit.pos + dir * (unit.radius + 4.0), 4.0))
	var vel: Vector2 = _qv(dir * proj_speed)

	world.projectiles.append({
		"id": world.alloc_id("proj"),
		"owner_id": unit.id,
		"faction": unit.faction,
		"pos": [spawn_pos.x, spawn_pos.y],
		"vel": [vel.x, vel.y],
		"radius": 5.0,
		"damage": proj_dmg,
		"armor_pen": unit.weapon.armor_pen,
		"bleed": unit.weapon.bleed_on_hit,
		"ttl": ttl,
		"weapon_class": wc,
	})

	if unit.weapon.mag_size > 0:
		unit.ammo = maxi(0, unit.ammo - 1)
		if unit.ammo <= 0:
			unit.reload_timer = _q4(maxf(0.25, unit.weapon.reload_time))
			if events != null:
				events.append({
					"type": "reload_start",
					"unit_id": unit.id,
					"pos": [unit.pos.x, unit.pos.y],
				})

	unit.attack_timer = _q4(maxf(0.15, unit.weapon.attack_cooldown))

	if events != null:
		events.append({
			"type": "shot",
			"from": [unit.pos.x, unit.pos.y],
			"to": [target.pos.x, target.pos.y],
			"attacker_id": unit.id,
			"target_id": target.id,
			"weapon_class": wc,
		})


static func _step_projectiles(
	world: SimTypes.WorldState,
	sorted_ids: Array,
	dt: float,
	rng: SimRng,
	data: DataRegistry,
	events: Array
) -> void:
	if world.projectiles.is_empty():
		return

	var survivors: Array = []
	for p_var in world.projectiles:
		if typeof(p_var) != TYPE_DICTIONARY:
			continue
		var p: Dictionary = p_var
		var old_pos: Vector2 = SimTypes.arr_to_vec2(p.get("pos", [0.0, 0.0]), Vector2(NAN, NAN))
		var vel: Vector2 = SimTypes.arr_to_vec2(p.get("vel", [0.0, 0.0]), Vector2(NAN, NAN))
		if not SimTypes.is_finite_vec2(old_pos) or not SimTypes.is_finite_vec2(vel):
			continue

		var new_pos: Vector2 = _qv(old_pos + vel * dt)
		var ttl: float = _tick_timer(float(p.get("ttl", 0.0)), dt)
		var p_rad: float = maxf(1.0, float(p.get("radius", 5.0)))
		var owner_id: String = str(p.get("owner_id", ""))
		var owner_faction: String = str(p.get("faction", ""))
		var owner: SimTypes.Unit = world.units.get(owner_id, null)

		var seg: Vector2 = new_pos - old_pos
		var seg_len_sq: float = seg.length_squared()
		var best_hit: SimTypes.Unit = null
		var best_t: float = 2.0
		var hit_point: Vector2 = new_pos

		for uid in sorted_ids:
			var cand: SimTypes.Unit = world.units[uid]
			if cand == null or cand.id == owner_id or cand.status != "ACTIVE":
				continue
			var hostile: bool = false
			if owner != null:
				hostile = is_hostile(world, owner, cand)
				if not hostile and owner.faction == "player" and (cand.is_rival or cand.faction == "rival"):
					hostile = false
					for o_var in owner.orders:
						if typeof(o_var) == TYPE_DICTIONARY and str(o_var.get("type", "")) == "attack" and str(o_var.get("target_id", "")) == cand.id:
							hostile = true
							break
			else:
				hostile = _factions_hostile(world, owner_faction, cand.faction)
			if not hostile:
				continue

			var t: float = 0.0
			if seg_len_sq > 0.0001:
				t = clampf((cand.pos - old_pos).dot(seg) / seg_len_sq, 0.0, 1.0)
			var closest: Vector2 = old_pos + seg * t
			if cand.pos.distance_to(closest) <= p_rad + cand.radius:
				if t < best_t:
					best_t = t
					best_hit = cand
					hit_point = closest

		if best_hit != null:
			var dmg: float = float(p.get("damage", 10.0))
			var ap: float = float(p.get("armor_pen", 0.0))
			var bleed: float = float(p.get("bleed", 0.0))
			var wc: String = str(p.get("weapon_class", ""))
			LimbSystem.apply_damage(world, best_hit, dmg, ap, bleed, "", rng, data, events, false, owner_id)
			if owner != null and owner.status != "DEAD":
				if wc == "conduit":
					owner.stats["arcana"] = _q4(float(owner.stats.get("arcana", 5.0)) + 0.15)
				else:
					owner.stats["ranged"] = _q4(float(owner.stats.get("ranged", 5.0)) + 0.15)
			best_hit.stats["toughness"] = _q4(float(best_hit.stats.get("toughness", 5.0)) + 0.10)
			if events != null:
				events.append({
					"type": "hit_spark",
					"pos": [_q4(hit_point.x), _q4(hit_point.y)],
					"target_id": best_hit.id,
					"owner_id": owner_id,
					"weapon_class": wc,
				})
			continue

		if ttl > 0.0 and new_pos.x >= 0.0 and new_pos.x <= SimTypes.MAP_W and new_pos.y >= 0.0 and new_pos.y <= SimTypes.MAP_H:
			p["pos"] = [new_pos.x, new_pos.y]
			p["ttl"] = ttl
			survivors.append(p)

	world.projectiles = survivors
