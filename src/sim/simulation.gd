class_name Simulation
extends RefCounted

## Top-level deterministic fixed-timestep simulation controller for ASH & FATE.
## Strictly headless: bridges DataRegistry, WorldGen, CombatSystem, LimbSystem,
## AspectFlawSystem, SpellSystem, ForgeSystem, EchoSystem, RiftSystem, and RivalAI.

var data: DataRegistry = DataRegistry.new()
var rng: SimRng = SimRng.new(1337)
var world: SimTypes.WorldState = null
var events_this_tick: Array = []
var _accum: float = 0.0


func _init() -> void:
	data.load_all("res://src/data")


func new_game(seed_val: int = 1337) -> void:
	if not data.loaded:
		data.load_all("res://src/data")
	rng = SimRng.new(seed_val)
	world = WorldGen.generate_world(seed_val, data)
	rng.set_state(world.rng_state)
	events_this_tick.clear()
	_accum = 0.0


func apply_command(cmd: Variant) -> Dictionary:
	if world == null:
		return {"ok": false, "reason": "No active world"}
	if typeof(cmd) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "Malformed command"}

	var ctype: String = str(cmd.get("type", ""))
	if ctype == "":
		return {"ok": false, "reason": "Missing command type"}

	var res: Dictionary = {"ok": true}

	match ctype:
		"create_character":
			var hero_name: String = str(cmd.get("name", "Cinder"))
			var aspect_id: String = str(cmd.get("aspect_id", "umbral_veil"))
			var weapon_id: String = str(cmd.get("weapon_id", "monoblade"))
			var hero: SimTypes.Unit = WorldGen.setup_player_hero(world, hero_name, aspect_id, weapon_id, data, events_this_tick)
			res = {"ok": hero != null, "unit_id": hero.id if hero != null else ""}

		"move_unit":
			var raw_pos: Variant = cmd.get("target_pos", cmd.get("pos", null))
			var tp: Vector2 = SimTypes.arr_to_vec2(raw_pos, Vector2(NAN, NAN))
			if not SimTypes.is_finite_vec2(tp):
				return {"ok": false, "reason": "Invalid target_pos"}
			tp = SimTypes.clamp_to_map(tp)
			var queue_mode: bool = bool(cmd.get("queue", false))
			var uids: Array = _extract_unit_ids(cmd)
			var moved: int = 0
			var blocked: int = 0
			for uid in uids:
				var u: SimTypes.Unit = world.units.get(str(uid), null)
				if u == null or u.faction != "player" or u.status != "ACTIVE":
					continue
				if AspectFlawSystem.is_retreat_blocked(world, u, tp):
					blocked += 1
					events_this_tick.append({
						"type": "callout",
						"pos": [u.pos.x, u.pos.y],
						"text": "IRON OATH: NO RETREAT",
						"color": "amber",
					})
					continue
				if not queue_mode:
					u.orders.clear()
				u.orders.append({
					"type": "move",
					"target_pos": [tp.x, tp.y],
				})
				moved += 1
			if blocked > 0 and moved == 0:
				return {"ok": false, "reason": "Iron Oath forbids retreating from threats"}
			res = {"ok": moved > 0, "moved": moved, "blocked": blocked}

		"attack_target":
			var tid: String = str(cmd.get("target_id", ""))
			var target: SimTypes.Unit = world.units.get(tid, null)
			if target == null or target.status != "ACTIVE":
				return {"ok": false, "reason": "Invalid or inactive target"}
			var queue_mode: bool = bool(cmd.get("queue", false))
			var uids: Array = _extract_unit_ids(cmd)
			var ordered: int = 0
			for uid in uids:
				var u: SimTypes.Unit = world.units.get(str(uid), null)
				if u == null or u.faction != "player" or u.status != "ACTIVE" or u.id == tid:
					continue
				if not queue_mode:
					u.orders.clear()
				u.orders.append({
					"type": "attack",
					"target_id": tid,
					"auto": false,
				})
				ordered += 1
			res = {"ok": ordered > 0, "ordered": ordered}

		"cast_spell":
			var uid: String = str(cmd.get("unit_id", "hero_1"))
			var caster: SimTypes.Unit = world.units.get(uid, null)
			if caster == null or caster.faction != "player":
				return {"ok": false, "reason": "Invalid caster"}
			var spell_id: String = str(cmd.get("spell_id", ""))
			var tp: Vector2 = SimTypes.arr_to_vec2(cmd.get("target_pos", [caster.pos.x + 120.0, caster.pos.y]), Vector2(NAN, NAN))
			if not SimTypes.is_finite_vec2(tp):
				return {"ok": false, "reason": "Invalid target_pos"}
			res = SpellSystem.cast_spell(world, caster, spell_id, tp, rng, data, events_this_tick)

		"interact_object":
			var uid: String = str(cmd.get("unit_id", "hero_1"))
			var unit: SimTypes.Unit = world.units.get(uid, null)
			if unit == null or unit.faction != "player" or unit.status != "ACTIVE":
				return {"ok": false, "reason": "Invalid active player unit"}
			var kind: String = str(cmd.get("kind", ""))
			var tid: String = str(cmd.get("target_id", ""))
			var queue_mode: bool = bool(cmd.get("queue", false))
			if kind == "recruit":
				res = WorldGen.recruit_kaelen(world, data, events_this_tick)
			elif kind in ["salvage", "claim_cache", "enter_rift", "bind_echo"]:
				if not queue_mode:
					unit.orders.clear()
				var order: Dictionary = {
					"type": kind,
					"target_id": tid,
				}
				if cmd.has("target_pos"):
					var itp: Vector2 = SimTypes.arr_to_vec2(cmd["target_pos"], Vector2(NAN, NAN))
					if SimTypes.is_finite_vec2(itp):
						order["target_pos"] = [itp.x, itp.y]
				unit.orders.append(order)
				res = {"ok": true, "queued": kind}
			else:
				res = {"ok": false, "reason": "Unknown interaction kind: " + kind}

		"forge_craft":
			var crafter_id: String = str(cmd.get("crafter_id", "hero_1"))
			var crafter: SimTypes.Unit = world.units.get(crafter_id, null)
			var recipe_id: String = str(cmd.get("recipe_id", ""))
			var use_core: bool = bool(cmd.get("use_rift_core", false))
			var custom_name: String = str(cmd.get("custom_name", ""))
			res = ForgeSystem.craft_item(world, crafter, recipe_id, use_core, custom_name, rng, data, events_this_tick)

		"equip_item":
			var uid: String = str(cmd.get("unit_id", "hero_1"))
			var unit: SimTypes.Unit = world.units.get(uid, null)
			var item_id: String = str(cmd.get("item_id", ""))
			res = ForgeSystem.equip_item(world, unit, item_id, events_this_tick)

		"rename_item":
			var item_id: String = str(cmd.get("item_id", ""))
			var new_name: String = str(cmd.get("new_name", ""))
			res = ForgeSystem.rename_item(world, item_id, new_name)

		"socket_rune":
			var item_id: String = str(cmd.get("item_id", ""))
			var rune_id: String = str(cmd.get("rune_id", ""))
			res = ForgeSystem.socket_rune(world, item_id, rune_id, data, events_this_tick)

		"trade_action":
			var action: String = str(cmd.get("action", ""))
			var item_id: String = str(cmd.get("item_id", ""))
			res = ForgeSystem.trade_action(world, action, item_id, events_this_tick)

		"recruit_unit":
			res = WorldGen.recruit_kaelen(world, data, events_this_tick)

		"bind_echo":
			var uid: String = str(cmd.get("unit_id", "hero_1"))
			var unit: SimTypes.Unit = world.units.get(uid, null)
			var echo_id: String = str(cmd.get("echo_id", ""))
			res = EchoSystem.bind_echo(world, unit, echo_id, data, events_this_tick)

		"start_rift":
			var uid: String = str(cmd.get("unit_id", "hero_1"))
			var unit: SimTypes.Unit = world.units.get(uid, null)
			res = RiftSystem.start_rift_trial(world, unit, rng, data, events_this_tick)

		"set_speed":
			var spd: int = int(cmd.get("speed", 1))
			if spd == 0:
				world.paused = true
			elif spd in [1, 2, 4]:
				world.paused = false
				world.speed_mult = spd
			else:
				return {"ok": false, "reason": "Unsupported speed: %d" % spd}
			res = {"ok": true, "paused": world.paused, "speed_mult": world.speed_mult}

		"toggle_pause":
			world.paused = not world.paused
			res = {"ok": true, "paused": world.paused}

		"select_title":
			var title: String = str(cmd.get("title", ""))
			if world.titles.has(title):
				world.active_title = title
				res = {"ok": true, "active_title": title}
			else:
				res = {"ok": false, "reason": "Title not unlocked"}

		_:
			res = {"ok": false, "reason": "Unknown command: " + ctype}

	world.rng_state = rng.get_state()
	return res


func step_frame(frame_dt: float) -> int:
	if world == null or not world.started or world.paused:
		return 0
	var clamped_dt: float = clampf(frame_dt, 0.0, 0.25)
	_accum += clamped_dt * float(world.speed_mult)
	var steps_run: int = 0
	var max_steps_per_frame: int = 16
	while _accum >= SimTypes.DT and steps_run < max_steps_per_frame:
		step_tick()
		_accum -= SimTypes.DT
		steps_run += 1
	return steps_run


func step_tick() -> void:
	if world == null:
		return
	events_this_tick.clear()
	if not world.started:
		return

	rng.set_state(world.rng_state)
	world.tick += 1
	world.sim_time = roundf((world.sim_time + SimTypes.DT) * 10000.0) / 10000.0

	# 1. Rival AI updates objectives & movement orders
	RivalAI.step_rival(world, rng, data, events_this_tick)

	# 2. Combat, movement, limbs, projectiles, and arrival checks
	CombatSystem.step_combat(world, rng, data, events_this_tick)

	# 3. Process generated events for interactions, aggro escalation, Echo drops, and Rival defeat
	_process_post_combat_events()

	# 4. Rift Trial wave advancement and completion rewards
	RiftSystem.step_rift_trial(world, rng, data, events_this_tick)

	world.rng_state = rng.get_state()


func _process_post_combat_events() -> void:
	var n_ev: int = events_this_tick.size()
	for i in range(n_ev):
		var ev: Variant = events_this_tick[i]
		if typeof(ev) != TYPE_DICTIONARY:
			continue
		var etype: String = str(ev.get("type", ""))
		match etype:
			"order_arrived":
				_handle_order_arrived(str(ev.get("unit_id", "")), ev.get("order", {}))
			"damage":
				var tid: String = str(ev.get("target_id", ""))
				var aid: String = str(ev.get("attacker_id", ""))
				if world.rival != null and tid == world.rival.unit_id and world.squad_ids.has(aid):
					if not world.rival.bounty_active and world.rival.stage != "DEFEATED":
						world.rival.bounty_active = true
						world.rival.stage = "HOSTILE_PURSUIT"
						var veylan: SimTypes.Unit = world.units.get(world.rival.unit_id, null)
						var vpos: Vector2 = veylan.pos if veylan != null else Vector2(1000.0, 2000.0)
						RivalAI.add_rumor(
							world,
							"Veylan Provoked!",
							"You struck Veylan, The Chosen! He has turned all solar blades upon your squad.",
							"rival",
							vpos,
							0.0,
							true
						)
						events_this_tick.append({
							"type": "toast",
							"text": "Veylan Provoked! Hostile Pursuit Engaged!",
							"message": "Veylan Provoked! Hostile Pursuit Engaged!",
							"color": "red",
							"urgent": true,
						})
			"unit_downed":
				var uid: String = str(ev.get("unit_id", ""))
				var aid: String = str(ev.get("attacker_id", ""))
				var u: SimTypes.Unit = world.units.get(uid, null)
				if u != null:
					if u.is_rival:
						if world.rival.bounty_active or world.squad_ids.has(aid):
							RivalAI.on_rival_defeated(world, data, events_this_tick)
					elif u.faction == "enemy" and u.is_elite:
						EchoSystem.try_spawn_echo_drop(world, u, false, rng, events_this_tick)


func _handle_order_arrived(unit_id: String, order_var: Variant) -> void:
	if typeof(order_var) != TYPE_DICTIONARY:
		return
	var order: Dictionary = order_var
	var unit: SimTypes.Unit = world.units.get(unit_id, null)
	if unit == null or unit.faction != "player" or unit.status != "ACTIVE":
		return
	var otype: String = str(order.get("type", ""))
	var tid: String = str(order.get("target_id", ""))

	match otype:
		"salvage":
			for sn_var in world.salvage_nodes:
				if typeof(sn_var) != TYPE_DICTIONARY:
					continue
				var sn: Dictionary = sn_var
				if tid != "" and str(sn.get("id", "")) != tid:
					continue
				if bool(sn.get("looted", false)) or bool(sn.get("claimed", false)) or bool(sn.get("depleted", false)):
					continue
				var sp: Vector2 = SimTypes.arr_to_vec2(sn.get("pos", [0.0, 0.0]))
				if unit.pos.distance_to(sp) <= 95.0:
					sn["looted"] = true
					sn["claimed"] = true
					sn["depleted"] = true
					var g_scrap: int = int(sn.get("scrap", 20))
					var g_alloy: int = int(sn.get("alloys", 2))
					var g_ess: int = int(sn.get("essence_shards", 4))
					world.resources["scrap"] = int(world.resources.get("scrap", 0)) + g_scrap
					world.resources["alloys"] = int(world.resources.get("alloys", 0)) + g_alloy
					world.resources["essence_shards"] = int(world.resources.get("essence_shards", 0)) + g_ess
					var msg: String = "Salvaged %s (+%d Scrap, +%d Alloys, +%d Essence)" % [str(sn.get("name", "Wreck")), g_scrap, g_alloy, g_ess]
					events_this_tick.append({
						"type": "callout",
						"pos": [sp.x, sp.y],
						"text": "+%d SCRAP +%d ALLOY" % [g_scrap, g_alloy],
						"color": "amber",
					})
					events_this_tick.append({
						"type": "toast",
						"text": msg,
						"message": msg,
						"color": "amber",
					})
					break

		"claim_cache":
			if not bool(world.relic_cache.get("claimed", false)):
				var cp: Vector2 = SimTypes.arr_to_vec2(world.relic_cache.get("pos", [3150.0, 980.0]))
				if unit.pos.distance_to(cp) <= 100.0:
					RivalAI.on_player_claimed_cache(world, data, events_this_tick)

		"enter_rift":
			RiftSystem.start_rift_trial(world, unit, rng, data, events_this_tick)

		"bind_echo":
			EchoSystem.bind_echo(world, unit, tid, data, events_this_tick)


func save_to_json() -> String:
	if world == null:
		return "{}"
	world.rng_state = rng.get_state()
	var d: Dictionary = world.to_dict()
	return JSON.stringify(d, "", true)


func load_from_json(json_str: String) -> bool:
	var parsed: Variant = JSON.parse_string(json_str)
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = parsed
	if not d.has("seed") or not d.has("units") or not d.has("rival"):
		return false
	world = SimTypes.WorldState.from_dict(d)
	rng = SimRng.new(world.seed)
	rng.set_state(world.rng_state)
	events_this_tick.clear()
	_accum = 0.0
	return true


func check_invariants() -> Array[String]:
	var errs: Array[String] = []
	if world == null:
		errs.append("world is null")
		return errs

	if not SimTypes.is_finite_float(world.sim_time) or world.sim_time < 0.0:
		errs.append("invalid sim_time: %s" % str(world.sim_time))
	if world.tick < 0:
		errs.append("negative tick: %d" % world.tick)
	if world.squad_ids.size() > SimTypes.MAX_SQUAD_M1:
		errs.append("squad exceeds Milestone 1 cap (%d > %d)" % [world.squad_ids.size(), SimTypes.MAX_SQUAD_M1])

	for rk in ["scrap", "alloys", "essence_shards", "rift_cores"]:
		if int(world.resources.get(rk, 0)) < 0:
			errs.append("negative resource %s: %d" % [rk, int(world.resources.get(rk, 0))])

	for uid in world.units.keys():
		var u: SimTypes.Unit = world.units[uid]
		if u == null:
			errs.append("null unit at key %s" % str(uid))
			continue
		if not SimTypes.is_finite_vec2(u.pos):
			errs.append("non-finite pos on unit %s" % u.id)
		elif u.pos.x < 0.0 or u.pos.x > SimTypes.MAP_W or u.pos.y < 0.0 or u.pos.y > SimTypes.MAP_H:
			errs.append("unit %s out of map bounds: %s" % [u.id, str(u.pos)])
		if not SimTypes.is_finite_vec2(u.vel):
			errs.append("non-finite vel on unit %s" % u.id)
		if not SimTypes.is_finite_float(u.facing):
			errs.append("non-finite facing on unit %s" % u.id)
		if not SimTypes.is_finite_float(u.essence) or u.essence < -0.001 or u.essence > u.max_essence + 0.001:
			errs.append("invalid essence on unit %s: %s/%s" % [u.id, str(u.essence), str(u.max_essence)])
		if not SimTypes.is_finite_float(u.ward_shield) or u.ward_shield < -0.001:
			errs.append("invalid ward_shield on unit %s: %s" % [u.id, str(u.ward_shield)])
		if not (u.status in ["ACTIVE", "KO", "DEAD"]):
			errs.append("invalid status on unit %s: %s" % [u.id, u.status])
		for lk in SimTypes.LIMB_KEYS:
			if not u.limbs.has(lk):
				errs.append("unit %s missing limb %s" % [u.id, lk])
				continue
			var ls: SimTypes.LimbState = u.limbs[lk]
			if not SimTypes.is_finite_float(ls.hp) or not SimTypes.is_finite_float(ls.max_hp) or ls.max_hp <= 0.0:
				errs.append("invalid limb hp/max_hp on %s.%s" % [u.id, lk])
			elif ls.hp < -ls.max_hp - 0.01 or ls.hp > ls.max_hp + 0.01:
				errs.append("limb %s.%s out of range: %s / %s" % [u.id, lk, str(ls.hp), str(ls.max_hp)])
			if not SimTypes.is_finite_float(ls.bleed_rate) or ls.bleed_rate < -0.001:
				errs.append("invalid bleed_rate on %s.%s: %s" % [u.id, lk, str(ls.bleed_rate)])

	if world.started and world.units.has("hero_1"):
		var hero: SimTypes.Unit = world.units["hero_1"]
		if hero.aspect_id == "" or hero.flaw_id == "":
			errs.append("hero_1 missing aspect_id or flaw_id")

	for p in world.projectiles:
		var ppos: Vector2 = SimTypes.arr_to_vec2(p.get("pos", [0.0, 0.0]), Vector2(NAN, NAN))
		var pvel: Vector2 = SimTypes.arr_to_vec2(p.get("vel", [0.0, 0.0]), Vector2(NAN, NAN))
		if not SimTypes.is_finite_vec2(ppos) or not SimTypes.is_finite_vec2(pvel):
			errs.append("non-finite projectile pos/vel")

	return errs


func _extract_unit_ids(cmd: Dictionary) -> Array:
	if cmd.has("unit_ids") and typeof(cmd["unit_ids"]) == TYPE_ARRAY:
		return cmd["unit_ids"]
	if cmd.has("unit_id"):
		return [str(cmd["unit_id"])]
	return ["hero_1"]
