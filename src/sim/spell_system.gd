class_name SpellSystem
extends RefCounted

## Headless Aspect spell execution: Shadow Step (dash), Arc Lance (line_beam), and Siphon Ward (ward_drain).
## Strictly deterministic and safe against zero-length vectors / NaN / INF.


static func _q4(v: float) -> float:
	return roundf(v * 10000.0) / 10000.0


static func _qv(v: Vector2) -> Vector2:
	return Vector2(_q4(v.x), _q4(v.y))


static func cast_spell(
	world: SimTypes.WorldState,
	caster: SimTypes.Unit,
	spell_id: String,
	target_pos: Vector2,
	rng: SimRng,
	data: DataRegistry,
	events: Array
) -> Dictionary:
	if world == null or caster == null:
		return {"ok": false, "reason": "invalid_context"}
	if caster.status != "ACTIVE":
		return {"ok": false, "reason": "unit_not_active"}
	if not SimTypes.is_finite_vec2(target_pos):
		return {"ok": false, "reason": "invalid_target"}

	if data == null or not data.spells.has(spell_id):
		return {"ok": false, "reason": "unknown_spell"}

	var spell: SimTypes.SpellDef = data.spells[spell_id]
	if spell == null:
		return {"ok": false, "reason": "unknown_spell"}

	var cd_rem: float = float(caster.spell_cooldowns.get(spell_id, 0.0))
	if cd_rem > 0.0:
		return {"ok": false, "reason": "on_cooldown"}

	if caster.essence < spell.essence_cost:
		return {"ok": false, "reason": "insufficient_essence"}

	caster.essence = clampf(_q4(caster.essence - spell.essence_cost), 0.0, caster.max_essence)
	var cd_mult: float = AspectFlawSystem.get_cooldown_mult(caster, spell_id)
	caster.spell_cooldowns[spell_id] = _q4(maxf(0.0, spell.cooldown * cd_mult))

	AspectFlawSystem.on_spell_cast_flaw(world, caster, data, events)
	caster.stats["arcana"] = _q4(float(caster.stats.get("arcana", 5.0)) + 0.35)

	var spell_mult: float = AspectFlawSystem.get_spell_power_mult(caster, data)
	var hit_ids: Array = []

	match spell.kind:
		"dash":
			var old_pos: Vector2 = caster.pos
			var delta: Vector2 = target_pos - old_pos
			var dist_sq: float = delta.length_squared()
			var dest: Vector2 = old_pos
			if dist_sq >= 0.0001:
				var dist: float = sqrt(dist_sq)
				var dir: Vector2 = delta / dist
				caster.facing = _q4(atan2(dir.y, dir.x))
				var step_dist: float = minf(dist, maxf(0.0, spell.range))
				dest = old_pos + dir * step_dist
			var new_pos: Vector2 = _qv(SimTypes.clamp_to_map(dest, 24.0))
			caster.pos = new_pos
			caster.ambush_timer = 3.5
			AspectFlawSystem.update_unit_environment(world, caster, data)
			if events != null:
				events.append({
					"type": "spell_dash",
					"unit_id": caster.id,
					"spell_id": spell_id,
					"from": [old_pos.x, old_pos.y],
					"to": [new_pos.x, new_pos.y],
				})

		"line_beam":
			var start: Vector2 = caster.pos
			var delta: Vector2 = target_pos - start
			var dir: Vector2
			if delta.length_squared() < 0.0001:
				dir = Vector2(cos(caster.facing), sin(caster.facing))
			else:
				dir = delta.normalized()
				caster.facing = _q4(atan2(dir.y, dir.x))
			var beam_range: float = maxf(10.0, spell.range)
			var end_pos: Vector2 = start + dir * beam_range
			var ab: Vector2 = end_pos - start
			var ab_len_sq: float = ab.length_squared()
			var beam_rad: float = maxf(0.0, spell.radius)

			var unit_ids: Array = world.units.keys()
			unit_ids.sort()
			for uid in unit_ids:
				var target: SimTypes.Unit = world.units[uid]
				if target == null or target.status != "ACTIVE":
					continue
				if not CombatSystem.is_hostile(world, caster, target):
					continue
				var t: float = 0.0
				if ab_len_sq > 0.0001:
					t = clampf((target.pos - start).dot(ab) / ab_len_sq, 0.0, 1.0)
				var closest: Vector2 = start + ab * t
				if target.pos.distance_to(closest) <= beam_rad + target.radius:
					LimbSystem.apply_damage(
						world,
						target,
						spell.power * spell_mult,
						spell.armor_pen,
						0.0,
						"",
						rng,
						data,
						events,
						false,
						caster.id
					)
					target.stats["toughness"] = _q4(float(target.stats.get("toughness", 5.0)) + 0.10)
					hit_ids.append(target.id)

			if events != null:
				events.append({
					"type": "spell_beam",
					"unit_id": caster.id,
					"spell_id": spell_id,
					"from": [start.x, start.y],
					"to": [_q4(end_pos.x), _q4(end_pos.y)],
					"radius": beam_rad,
					"hits": hit_ids,
				})

		"ward_drain":
			var shield_gain: float = _q4(maxf(0.0, spell.shield_amount * spell_mult))
			if not SimTypes.is_finite_float(caster.ward_shield):
				caster.ward_shield = 0.0
			caster.ward_shield = _q4(maxf(0.0, caster.ward_shield + shield_gain))

			var pulse_rad: float = maxf(0.0, spell.radius)
			var unit_ids: Array = world.units.keys()
			unit_ids.sort()
			for uid in unit_ids:
				var target: SimTypes.Unit = world.units[uid]
				if target == null or target.status != "ACTIVE":
					continue
				if not CombatSystem.is_hostile(world, caster, target):
					continue
				if caster.pos.distance_to(target.pos) <= pulse_rad:
					LimbSystem.apply_damage(
						world,
						target,
						spell.power * spell_mult,
						spell.armor_pen,
						0.0,
						"",
						rng,
						data,
						events,
						false,
						caster.id
					)
					target.stats["toughness"] = _q4(float(target.stats.get("toughness", 5.0)) + 0.10)
					hit_ids.append(target.id)

			var hits_count: int = hit_ids.size()
			if hits_count > 0:
				caster.essence = clampf(_q4(caster.essence + 6.0 * float(hits_count)), 0.0, caster.max_essence)
				for vk in SimTypes.VITAL_LIMBS:
					if caster.limbs.has(vk):
						var ls: SimTypes.LimbState = caster.limbs[vk]
						ls.hp = clampf(_q4(ls.hp + 5.0 * float(hits_count)), -ls.max_hp, ls.max_hp)
						ls.crippled = (ls.hp <= 0.0)

			if events != null:
				events.append({
					"type": "spell_ward",
					"unit_id": caster.id,
					"spell_id": spell_id,
					"pos": [caster.pos.x, caster.pos.y],
					"radius": pulse_rad,
					"shield_gained": shield_gain,
					"hits": hit_ids,
				})

		_:
			return {"ok": false, "reason": "unsupported_spell_kind"}

	return {
		"ok": true,
		"spell_id": spell_id,
		"kind": spell.kind,
		"hits": hit_ids.size(),
		"hit_ids": hit_ids,
	}
