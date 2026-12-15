class_name AspectFlawSystem
extends RefCounted

## Deterministic Aspect & Flaw rule enforcement: environment zones, sight, regen,
## spell power, mitigation, ambush multipliers, glass recoil, and Iron Oath retreat lock.

const IRON_OATH_ALLY_KO_RADIUS: float = 650.0
const IRON_OATH_RETREAT_SCAN_RADIUS: float = 900.0
const IRON_OATH_VITAL_THRESHOLD: float = 0.40


static func _has_flaw(unit: SimTypes.Unit, data: DataRegistry, tag: String) -> bool:
	if unit == null:
		return false
	if unit.flaw_id == tag:
		return true
	if unit.flaw_id == "" or data == null:
		return false
	if data.flaws.has(unit.flaw_id):
		var fdef: SimTypes.FlawDef = data.flaws[unit.flaw_id]
		if fdef != null and fdef.rule_tag == tag:
			return true
	return false


static func update_unit_environment(
	world: SimTypes.WorldState,
	unit: SimTypes.Unit,
	data: DataRegistry
) -> void:
	if unit == null:
		return

	unit.in_outpost = false
	unit.in_shadow = false
	unit.flee_locked = false

	if world == null:
		return

	if not world.outpost.is_empty():
		var op_rad: float = float(world.outpost.get("radius", 0.0))
		if SimTypes.is_finite_float(op_rad) and op_rad > 0.0:
			var op_pos: Vector2 = SimTypes.arr_to_vec2(world.outpost.get("pos", [0.0, 0.0]), Vector2.ZERO)
			if SimTypes.is_finite_vec2(op_pos) and unit.pos.distance_to(op_pos) <= op_rad:
				unit.in_outpost = true

	for sz_var in world.shadow_zones:
		if typeof(sz_var) != TYPE_DICTIONARY:
			continue
		var sz: Dictionary = sz_var
		var sz_rad: float = float(sz.get("radius", 0.0))
		if not SimTypes.is_finite_float(sz_rad) or sz_rad <= 0.0:
			continue
		var fallback := Vector2(float(sz.get("x", 0.0)), float(sz.get("y", 0.0)))
		var sz_pos: Vector2 = SimTypes.arr_to_vec2(sz.get("pos", fallback), fallback)
		if SimTypes.is_finite_vec2(sz_pos) and unit.pos.distance_to(sz_pos) <= sz_rad:
			unit.in_shadow = true
			break

	if _has_flaw(unit, data, "iron_oath") and unit.status == "ACTIVE" and unit.min_vital_ratio() < IRON_OATH_VITAL_THRESHOLD:
		var keys: Array = world.units.keys()
		keys.sort()
		for uid in keys:
			if str(uid) == unit.id:
				continue
			var other: SimTypes.Unit = world.units[uid]
			if other != null and other.faction == unit.faction and other.status == "KO":
				if unit.pos.distance_to(other.pos) <= IRON_OATH_ALLY_KO_RADIUS:
					unit.flee_locked = true
					break


static func get_sight_range(unit: SimTypes.Unit, data: DataRegistry) -> float:
	if unit == null:
		return 420.0
	var base: float = unit.base_sight if SimTypes.is_finite_float(unit.base_sight) else 420.0
	base = maxf(10.0, base)
	if _has_flaw(unit, data, "ash_blind") and not unit.in_shadow:
		return base * 0.70
	return base


static func get_regen_multiplier(unit: SimTypes.Unit, data: DataRegistry) -> float:
	if unit == null:
		return 1.0
	var mult: float = 1.0
	if _has_flaw(unit, data, "ash_blind") and unit.in_shadow:
		mult = 1.60
	if unit.in_outpost:
		mult *= 4.0
	return mult


static func get_spell_power_mult(unit: SimTypes.Unit, data: DataRegistry) -> float:
	if unit == null:
		return 1.0
	var arcana: float = float(unit.stats.get("arcana", 0.0))
	if not SimTypes.is_finite_float(arcana):
		arcana = 0.0
	var mult: float = 1.0 + arcana * 0.025
	if _has_flaw(unit, data, "glass_pulse"):
		mult += 0.35
	if unit.weapon != null and SimTypes.is_finite_float(unit.weapon.spell_power_bonus):
		mult += unit.weapon.spell_power_bonus
	if unit.armor != null and SimTypes.is_finite_float(unit.armor.spell_power_bonus):
		mult += unit.armor.spell_power_bonus
	if unit.relic != null and SimTypes.is_finite_float(unit.relic.spell_power_bonus):
		mult += unit.relic.spell_power_bonus
	if unit.rank == "Awakened":
		mult += 0.20
	elif unit.rank == "Ascended":
		mult += 0.40
	return maxf(0.1, mult)


static func get_damage_taken_mult(unit: SimTypes.Unit, data: DataRegistry) -> float:
	if unit == null:
		return 1.0
	if _has_flaw(unit, data, "iron_oath"):
		return 0.75
	return 1.0


static func get_attack_damage_mult(unit: SimTypes.Unit, _data: DataRegistry) -> float:
	if unit == null:
		return 1.0
	var mult: float = 1.0
	if unit.aspect_id == "umbral_veil" and (unit.in_shadow or unit.ambush_timer > 0.0):
		mult += 0.25
	if unit.ambush_timer > 0.0:
		mult += 0.30
	return mult


static func get_cooldown_mult(unit: SimTypes.Unit, spell_id: String) -> float:
	if unit == null:
		return 1.0
	if unit.aspect_id == "umbral_veil" and spell_id == "shadow_step":
		return 0.75
	return 1.0


static func on_spell_cast_flaw(
	world: SimTypes.WorldState,
	unit: SimTypes.Unit,
	data: DataRegistry,
	events: Array
) -> void:
	if unit == null or not _has_flaw(unit, data, "glass_pulse"):
		return
	LimbSystem.apply_damage(
		world,
		unit,
		3.0,
		0.95,
		1.2,
		"chest",
		null,
		data,
		events,
		true,
		unit.id
	)
	if events != null:
		events.append({
			"type": "callout",
			"pos": [unit.pos.x, unit.pos.y],
			"text": "GLASS PULSE",
			"color": "crimson",
		})


static func is_retreat_blocked(
	world: SimTypes.WorldState,
	unit: SimTypes.Unit,
	target_pos: Vector2
) -> bool:
	if world == null or unit == null or not unit.flee_locked:
		return false
	if not SimTypes.is_finite_vec2(target_pos) or not SimTypes.is_finite_vec2(unit.pos):
		return false

	var nearest_hostile: SimTypes.Unit = null
	var best_dist: float = IRON_OATH_RETREAT_SCAN_RADIUS + 0.0001
	var keys: Array = world.units.keys()
	keys.sort()
	for uid in keys:
		var other: SimTypes.Unit = world.units[uid]
		if other == null or other.id == unit.id or other.status != "ACTIVE":
			continue
		if not CombatSystem.is_hostile(world, unit, other):
			continue
		var d: float = unit.pos.distance_to(other.pos)
		if d <= IRON_OATH_RETREAT_SCAN_RADIUS and d < best_dist:
			best_dist = d
			nearest_hostile = other

	if nearest_hostile == null:
		return false

	var cur_dist: float = unit.pos.distance_to(nearest_hostile.pos)
	var dst_dist: float = target_pos.distance_to(nearest_hostile.pos)
	return dst_dist > cur_dist + 10.0
