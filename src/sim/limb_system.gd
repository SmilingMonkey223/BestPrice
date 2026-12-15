class_name LimbSystem
extends RefCounted

## Headless 7-limb health, armor mitigation, bleeding, crippling impairment, KO, and recovery system.
## Strictly deterministic: zero scene tree, rendering, or global RNG references.

const LIMB_PICK_KEYS: Array[String] = [
	"chest",
	"stomach",
	"left_arm",
	"right_arm",
	"left_leg",
	"right_leg",
	"head",
]
const LIMB_PICK_WEIGHTS: Array = [28, 22, 14, 14, 11, 11, 10]
const MAX_BLEED_RATE: float = 12.0
const KO_RECOVERY_DURATION: float = 14.0
const FATAL_VITAL_RATIO: float = -0.75


static func _q4(v: float) -> float:
	return roundf(v * 10000.0) / 10000.0


static func compute_armor(unit: SimTypes.Unit) -> float:
	if unit == null:
		return 0.0
	var toughness: float = float(unit.stats.get("toughness", 0.0))
	if not SimTypes.is_finite_float(toughness):
		toughness = 0.0
	var total: float = toughness * 0.35
	if unit.armor != null and SimTypes.is_finite_float(unit.armor.armor_bonus):
		total += unit.armor.armor_bonus
	if unit.relic != null and SimTypes.is_finite_float(unit.relic.armor_bonus):
		total += unit.relic.armor_bonus
	return maxf(0.0, total)


static func apply_damage(
	world: SimTypes.WorldState,
	unit: SimTypes.Unit,
	raw_dmg: float,
	armor_pen: float,
	bleed_add: float,
	target_limb: String,
	rng: SimRng,
	data: DataRegistry,
	events: Array,
	bypass_shield: bool = false,
	attacker_id: String = ""
) -> Dictionary:
	if unit == null or unit.status == "DEAD":
		return {
			"applied": false,
			"limb": "",
			"dmg": 0.0,
			"shield_absorbed": 0.0,
			"crippled": false,
			"prev_status": "DEAD",
			"new_status": "DEAD",
		}

	if unit.limbs.is_empty():
		unit.init_default_limbs(1.0)

	var clean_raw: float = raw_dmg if SimTypes.is_finite_float(raw_dmg) else 0.0
	clean_raw = maxf(0.0, clean_raw)
	var clean_pen: float = armor_pen if SimTypes.is_finite_float(armor_pen) else 0.0
	clean_pen = clampf(clean_pen, 0.0, 0.95)
	var clean_bleed: float = bleed_add if SimTypes.is_finite_float(bleed_add) else 0.0
	clean_bleed = maxf(0.0, clean_bleed)

	var dmg: float = 0.0
	if clean_raw > 0.0:
		var taken_mult: float = AspectFlawSystem.get_damage_taken_mult(unit, data)
		if not SimTypes.is_finite_float(taken_mult) or taken_mult < 0.0:
			taken_mult = 1.0
		var scaled_dmg: float = clean_raw * taken_mult
		var eff_armor: float = compute_armor(unit) * (1.0 - clean_pen)
		var mitigation: float = 100.0 / (100.0 + maxf(0.0, eff_armor) * 4.5)
		dmg = _q4(maxf(1.0, scaled_dmg * mitigation))

	var shield_absorbed: float = 0.0
	var full_block: bool = false
	if not bypass_shield and unit.ward_shield > 0.0 and dmg > 0.0:
		if not SimTypes.is_finite_float(unit.ward_shield):
			unit.ward_shield = 0.0
		shield_absorbed = _q4(minf(unit.ward_shield, dmg))
		unit.ward_shield = _q4(maxf(0.0, unit.ward_shield - shield_absorbed))
		dmg = _q4(maxf(0.0, dmg - shield_absorbed))
		if dmg <= 0.0005:
			dmg = 0.0
			full_block = true
			if events != null:
				events.append({
					"type": "callout",
					"pos": [unit.pos.x, unit.pos.y],
					"text": "WARD BLOCK",
					"color": "cyan",
				})

	var chosen_key: String = ""
	if target_limb != "" and unit.limbs.has(target_limb):
		chosen_key = target_limb
	else:
		if rng != null:
			var idx: int = rng.pick_weighted(LIMB_PICK_WEIGHTS)
			if idx >= 0 and idx < LIMB_PICK_KEYS.size():
				chosen_key = LIMB_PICK_KEYS[idx]
		if chosen_key == "" or not unit.limbs.has(chosen_key):
			if unit.limbs.has("chest"):
				chosen_key = "chest"
			else:
				var avail: Array = unit.limbs.keys()
				avail.sort()
				chosen_key = str(avail[0])

	var ls: SimTypes.LimbState = unit.limbs[chosen_key]
	if dmg > 0.0:
		ls.hp = clampf(_q4(ls.hp - dmg), -ls.max_hp, ls.max_hp)
	var applied_bleed: float = 0.0
	if clean_bleed > 0.0 and not full_block:
		var before_bleed: float = ls.bleed_rate
		ls.bleed_rate = clampf(_q4(ls.bleed_rate + clean_bleed), 0.0, MAX_BLEED_RATE)
		applied_bleed = _q4(maxf(0.0, ls.bleed_rate - before_bleed))
	ls.crippled = (ls.hp <= 0.0)

	var prev_status: String = unit.status
	var fatal: bool = false
	var vital_ko: bool = false
	for vk in SimTypes.VITAL_LIMBS:
		if unit.limbs.has(vk):
			var vls: SimTypes.LimbState = unit.limbs[vk]
			if vls.hp <= vls.max_hp * FATAL_VITAL_RATIO:
				fatal = true
				break
			elif vls.hp <= 0.0:
				vital_ko = true

	if fatal:
		unit.status = "DEAD"
		unit.vel = Vector2.ZERO
		unit.orders.clear()
		unit.flee_locked = false
	elif vital_ko and unit.status == "ACTIVE":
		unit.status = "KO"
		unit.ko_timer = KO_RECOVERY_DURATION
		unit.vel = Vector2.ZERO
		unit.orders.clear()
		unit.flee_locked = false

	if events != null:
		events.append({
			"type": "damage",
			"target_id": unit.id,
			"attacker_id": attacker_id,
			"limb": chosen_key,
			"amount": dmg,
			"shield_absorbed": shield_absorbed,
			"bleed_added": applied_bleed,
			"crippled": ls.crippled,
			"pos": [unit.pos.x, unit.pos.y],
		})
		if prev_status != unit.status and (unit.status == "KO" or unit.status == "DEAD"):
			events.append({
				"type": "unit_downed",
				"unit_id": unit.id,
				"attacker_id": attacker_id,
				"prev_status": prev_status,
				"new_status": unit.status,
				"status": unit.status,
				"pos": [unit.pos.x, unit.pos.y],
				"faction": unit.faction,
				"is_elite": unit.is_elite,
				"is_rival": unit.is_rival,
				"is_echo": unit.is_echo,
			})

	return {
		"applied": true,
		"limb": chosen_key,
		"dmg": dmg,
		"shield_absorbed": shield_absorbed,
		"bleed_added": applied_bleed,
		"crippled": ls.crippled,
		"prev_status": prev_status,
		"new_status": unit.status,
		"blocked": full_block,
	}


static func step_unit_limbs(
	_world: SimTypes.WorldState,
	unit: SimTypes.Unit,
	dt: float,
	regen_mult: float,
	events: Array
) -> void:
	if unit == null or unit.status == "DEAD":
		return
	if unit.limbs.is_empty():
		unit.init_default_limbs(1.0)

	var safe_dt: float = maxf(0.0, dt) if SimTypes.is_finite_float(dt) else 0.0
	var safe_regen: float = maxf(0.0, regen_mult) if SimTypes.is_finite_float(regen_mult) else 1.0
	if safe_dt <= 0.0:
		return

	# Tick bleeding / clotting first across all limbs in fixed order.
	var total_bleed: float = 0.0
	for k in SimTypes.LIMB_KEYS:
		if not unit.limbs.has(k):
			continue
		var ls: SimTypes.LimbState = unit.limbs[k]
		if not SimTypes.is_finite_float(ls.hp):
			ls.hp = ls.max_hp
		if not SimTypes.is_finite_float(ls.bleed_rate):
			ls.bleed_rate = 0.0
		if unit.in_outpost:
			ls.bleed_rate = 0.0
		elif ls.bleed_rate > 0.0:
			ls.hp = clampf(_q4(ls.hp - ls.bleed_rate * safe_dt), -ls.max_hp, ls.max_hp)
			var next_bleed: float = _q4(maxf(0.0, ls.bleed_rate - 0.15 * safe_dt))
			ls.bleed_rate = 0.0 if next_bleed <= 0.0005 else next_bleed
		total_bleed += ls.bleed_rate

	# Apply outpost healing, active natural regen, or KO stabilization when bleed == 0.
	for k in SimTypes.LIMB_KEYS:
		if not unit.limbs.has(k):
			continue
		var ls: SimTypes.LimbState = unit.limbs[k]
		if unit.in_outpost:
			ls.hp = clampf(_q4(ls.hp + 7.5 * safe_regen * safe_dt), -ls.max_hp, ls.max_hp)
		elif unit.status == "ACTIVE":
			ls.hp = clampf(_q4(ls.hp + 0.35 * safe_regen * safe_dt), -ls.max_hp, ls.max_hp)
		elif unit.status == "KO" and total_bleed <= 0.0005:
			ls.hp = clampf(_q4(ls.hp + 2.2 * safe_dt), -ls.max_hp, ls.max_hp)
		ls.crippled = (ls.hp <= 0.0)

	var prev_status: String = unit.status
	var fatal: bool = false
	var any_vital_down: bool = false
	for vk in SimTypes.VITAL_LIMBS:
		if unit.limbs.has(vk):
			var vls: SimTypes.LimbState = unit.limbs[vk]
			if vls.hp <= vls.max_hp * FATAL_VITAL_RATIO:
				fatal = true
				break
			elif vls.hp <= 0.0:
				any_vital_down = true

	if fatal:
		unit.status = "DEAD"
		unit.vel = Vector2.ZERO
		unit.orders.clear()
		unit.flee_locked = false
		if events != null and prev_status != "DEAD":
			events.append({
				"type": "unit_downed",
				"unit_id": unit.id,
				"attacker_id": "",
				"prev_status": prev_status,
				"new_status": "DEAD",
				"status": "DEAD",
				"pos": [unit.pos.x, unit.pos.y],
				"faction": unit.faction,
				"is_elite": unit.is_elite,
				"is_rival": unit.is_rival,
				"is_echo": unit.is_echo,
			})
		return

	if any_vital_down and unit.status == "ACTIVE":
		unit.status = "KO"
		unit.ko_timer = KO_RECOVERY_DURATION
		unit.vel = Vector2.ZERO
		unit.orders.clear()
		unit.flee_locked = false
		if events != null:
			events.append({
				"type": "unit_downed",
				"unit_id": unit.id,
				"attacker_id": "",
				"prev_status": prev_status,
				"new_status": "KO",
				"status": "KO",
				"pos": [unit.pos.x, unit.pos.y],
				"faction": unit.faction,
				"is_elite": unit.is_elite,
				"is_rival": unit.is_rival,
				"is_echo": unit.is_echo,
			})
		return

	if unit.status == "KO":
		var next_ko: float = _q4(maxf(0.0, unit.ko_timer - safe_dt))
		unit.ko_timer = 0.0 if next_ko <= 0.0005 else next_ko
		if unit.ko_timer <= 0.0 and not any_vital_down:
			unit.status = "ACTIVE"
			unit.ko_timer = 0.0
			if events != null:
				events.append({
					"type": "callout",
					"pos": [unit.pos.x, unit.pos.y],
					"text": "RECOVERED",
					"color": "emerald",
				})


static func effective_move_speed(unit: SimTypes.Unit) -> float:
	if unit == null or unit.status != "ACTIVE":
		return 0.0
	var crippled_legs: int = 0
	for lk in ["left_leg", "right_leg"]:
		if unit.limbs.has(lk):
			var ls: SimTypes.LimbState = unit.limbs[lk]
			if ls.crippled or ls.hp <= 0.0:
				crippled_legs += 1
	var mult: float = maxf(0.25, 1.0 - 0.35 * float(crippled_legs))
	var base: float = unit.base_speed if SimTypes.is_finite_float(unit.base_speed) else 155.0
	return maxf(0.0, base * mult)


static func effective_attack_mult(unit: SimTypes.Unit) -> float:
	if unit == null:
		return 1.0
	var crippled_arms: int = 0
	for ak in ["left_arm", "right_arm"]:
		if unit.limbs.has(ak):
			var ls: SimTypes.LimbState = unit.limbs[ak]
			if ls.crippled or ls.hp <= 0.0:
				crippled_arms += 1
	return maxf(0.40, 1.0 - 0.25 * float(crippled_arms))
