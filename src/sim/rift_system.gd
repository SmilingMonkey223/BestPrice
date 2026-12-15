class_name RiftSystem
extends RefCounted

## Deterministic Minor Rift Gate 2-wave trial arena, squad Awakening promotion, and first-clear rewards.
## Strictly headless: zero rendering or global RNG dependencies.

const START_RANGE_PX: float = 160.0
const DEFAULT_GATE_POS: Vector2 = Vector2(3220.0, 3050.0)


static func _get_gate_state(gate: Dictionary) -> String:
	if gate.has("state"):
		return str(gate["state"])
	if bool(gate.get("cleared", false)):
		return "CLEARED"
	if bool(gate.get("active", false)):
		return "ACTIVE"
	return "IDLE"


static func start_rift_trial(
	world: SimTypes.WorldState,
	initiator: SimTypes.Unit,
	rng: SimRng,
	data: DataRegistry,
	events: Array
) -> Dictionary:
	if world == null or data == null:
		return {"ok": false, "reason": "Invalid state"}

	var gate_state: String = _get_gate_state(world.rift_gate)
	if gate_state == "ACTIVE":
		return {"ok": false, "reason": "Rift Trial is already active"}
	if gate_state == "CLEARED":
		return {"ok": false, "reason": "Minor Rift Gate has already been cleared"}
	if gate_state != "IDLE":
		return {"ok": false, "reason": "Rift Gate is not ready"}

	if initiator == null or initiator.status != "ACTIVE" or initiator.faction != "player":
		return {"ok": false, "reason": "Initiator must be an active player unit"}

	var gate_pos: Vector2 = SimTypes.arr_to_vec2(world.rift_gate.get("pos", [DEFAULT_GATE_POS.x, DEFAULT_GATE_POS.y]), DEFAULT_GATE_POS)
	if initiator.pos.distance_to(gate_pos) > START_RANGE_PX:
		return {"ok": false, "reason": "Move within 160px of the Minor Rift Gate"}

	world.rift_gate["state"] = "ACTIVE"
	world.rift_gate["active"] = true
	world.rift_gate["cleared"] = false
	world.rift_gate["wave"] = 1
	world.rift_gate["max_waves"] = 2
	world.rift_gate["boss_id"] = ""

	var wave_ids: Array = []
	for i in range(3):
		var jitter_ang: float = rng.range_float(-0.25, 0.25) if rng != null else 0.0
		var ang: float = (TAU / 3.0) * float(i) + jitter_ang
		var dist: float = rng.range_float(85.0, 125.0) if rng != null else 105.0
		var spawn_pos: Vector2 = SimTypes.clamp_to_map(gate_pos + Vector2(cos(ang), sin(ang)) * dist)
		var eid: String = world.alloc_id("rift_enemy")
		var shade: SimTypes.Unit = data.make_unit_from_template(world, "rift_shade", eid, spawn_pos)
		if shade != null:
			shade.faction = "enemy"
			shade.home_pos = gate_pos
			shade.status = "ACTIVE"
			shade.facing = (initiator.pos - spawn_pos).angle()
			world.units[shade.id] = shade
			wave_ids.append(shade.id)

	world.rift_gate["wave_enemy_ids"] = wave_ids

	events.append({
		"type": "rift_wave",
		"wave": 1,
		"max_waves": 2,
		"pos": [gate_pos.x, gate_pos.y],
		"enemy_ids": wave_ids.duplicate(),
	})
	var msg: String = "Rift Trial Started — Wave 1 / 2"
	events.append({
		"type": "toast",
		"text": msg,
		"message": msg,
		"color": "magenta",
	})

	return {"ok": true, "wave": 1, "enemy_ids": wave_ids}


static func step_rift_trial(
	world: SimTypes.WorldState,
	rng: SimRng,
	data: DataRegistry,
	events: Array
) -> void:
	if world == null or data == null:
		return
	if _get_gate_state(world.rift_gate) != "ACTIVE":
		return

	var wave_ids: Array = world.rift_gate.get("wave_enemy_ids", [])
	for eid in wave_ids:
		var uid: String = str(eid)
		if world.units.has(uid):
			var u: SimTypes.Unit = world.units[uid]
			if u != null and u.status == "ACTIVE":
				return

	var cur_wave: int = int(world.rift_gate.get("wave", 1))
	var max_waves: int = int(world.rift_gate.get("max_waves", 2))
	var gate_pos: Vector2 = SimTypes.arr_to_vec2(world.rift_gate.get("pos", [DEFAULT_GATE_POS.x, DEFAULT_GATE_POS.y]), DEFAULT_GATE_POS)

	if cur_wave < max_waves:
		var next_wave: int = cur_wave + 1
		world.rift_gate["wave"] = next_wave

		var next_ids: Array = []
		var boss_ang: float = rng.range_float(0.0, TAU) if rng != null else -PI * 0.5
		var boss_dist: float = rng.range_float(30.0, 55.0) if rng != null else 40.0
		var boss_pos: Vector2 = SimTypes.clamp_to_map(gate_pos + Vector2(cos(boss_ang), sin(boss_ang)) * boss_dist)
		var boss_eid: String = world.alloc_id("rift_boss")
		var boss: SimTypes.Unit = data.make_unit_from_template(world, "hollow_warden_boss", boss_eid, boss_pos)
		if boss != null:
			boss.faction = "enemy"
			boss.is_elite = true
			boss.home_pos = gate_pos
			boss.status = "ACTIVE"
			world.units[boss.id] = boss
			next_ids.append(boss.id)
			world.rift_gate["boss_id"] = boss.id

		for i in range(2):
			var jitter: float = rng.range_float(-0.35, 0.35) if rng != null else 0.0
			var sa: float = float(i) * PI + jitter
			var sdist: float = rng.range_float(95.0, 140.0) if rng != null else 115.0
			var spos: Vector2 = SimTypes.clamp_to_map(gate_pos + Vector2(cos(sa), sin(sa)) * sdist)
			var skid: String = world.alloc_id("rift_enemy")
			var sk: SimTypes.Unit = data.make_unit_from_template(world, "rift_skirmisher", skid, spos)
			if sk != null:
				sk.faction = "enemy"
				sk.home_pos = gate_pos
				sk.status = "ACTIVE"
				world.units[sk.id] = sk
				next_ids.append(sk.id)

		world.rift_gate["wave_enemy_ids"] = next_ids
		events.append({
			"type": "rift_wave",
			"wave": next_wave,
			"max_waves": max_waves,
			"pos": [gate_pos.x, gate_pos.y],
			"enemy_ids": next_ids.duplicate(),
		})
		var msg2: String = "Rift Surge — Wave %d / %d: Hollow Warden Arrives!" % [next_wave, max_waves]
		events.append({
			"type": "toast",
			"text": msg2,
			"message": msg2,
			"color": "magenta",
		})
		return

	# Final wave cleared: grant rewards, awaken Dormant squadmates, and drop guaranteed Echo.
	world.rift_gate["state"] = "CLEARED"
	world.rift_gate["active"] = false
	world.rift_gate["cleared"] = true
	world.rift_gate["cleared_by"] = "player"
	world.resources["rift_cores"] = int(world.resources.get("rift_cores", 0)) + 1
	world.resources["essence_shards"] = int(world.resources.get("essence_shards", 0)) + 40
	world.player_fate += 20
	world.world_threat += 15

	var promoted_ids: Array = []
	for sid in world.squad_ids:
		if not world.units.has(sid):
			continue
		var su: SimTypes.Unit = world.units[sid]
		if su == null or su.status == "DEAD":
			continue
		if su.rank == "Dormant":
			su.rank = "Awakened"
			for lk in su.limbs.keys():
				var ls: SimTypes.LimbState = su.limbs[lk]
				ls.max_hp = ls.max_hp * 1.25
				ls.hp = minf(ls.max_hp, ls.hp + ls.max_hp * 0.35)
				ls.crippled = (ls.hp <= 0.0)
			su.max_essence += 25.0
			su.essence = minf(su.max_essence, su.essence + 25.0)
			for sk_name in ["melee", "ranged", "arcana", "toughness"]:
				su.stats[sk_name] = float(su.stats.get(sk_name, 5.0)) + 4.0
			promoted_ids.append(su.id)

	if not bool(world.rift_gate.get("first_clear_done", false)):
		var boss_unit: SimTypes.Unit = null
		var stored_boss_id: String = str(world.rift_gate.get("boss_id", ""))
		if stored_boss_id != "" and world.units.has(stored_boss_id):
			boss_unit = world.units[stored_boss_id]
		if boss_unit == null:
			for eid in wave_ids:
				var uid: String = str(eid)
				if world.units.has(uid):
					var cand: SimTypes.Unit = world.units[uid]
					if cand != null and (cand.archetype_id == "hollow_warden_boss" or cand.is_elite):
						boss_unit = cand
						break
		if boss_unit != null:
			EchoSystem.try_spawn_echo_drop(world, boss_unit, true, rng, events)
		world.rift_gate["first_clear_done"] = true

	events.append({
		"type": "rift_cleared",
		"pos": [gate_pos.x, gate_pos.y],
		"promoted_ids": promoted_ids,
		"rift_cores": int(world.resources.get("rift_cores", 0)),
	})
	var clear_msg: String = "MINOR RIFT CLEARED! Squad Awakened (+1 Rift Core, +40 Essence Shards, +20 Fate)"
	events.append({
		"type": "toast",
		"text": clear_msg,
		"message": clear_msg,
		"color": "gold",
	})
