class_name RivalAI
extends RefCounted

## Live Rival Protagonist AI (Veylan, The Chosen) and Foresight Board rumor manager.
## Strictly headless: uses only SimTypes, SimRng, and DataRegistry.

const MAX_RUMORS: int = 20
const HUNT_PATROL_TIMEOUT: float = 55.0
const CLAIM_CACHE_DURATION: float = 4.0
const ATTEMPT_RIFT_DURATION: float = 20.0
const CACHE_ARRIVAL_RADIUS: float = 85.0
const RIFT_ARRIVAL_RADIUS: float = 95.0
const PURSUIT_RUMOR_INTERVAL: float = 18.0
const TIMER_EPS: float = 0.0001


static func _q4(v: float) -> float:
	return roundf(v * 10000.0) / 10000.0


static func _qv(v: Vector2) -> Vector2:
	return Vector2(_q4(v.x), _q4(v.y))


static func add_rumor(
	world: SimTypes.WorldState,
	title: String,
	detail: String,
	category: String,
	target_pos: Vector2,
	eta_sec: float,
	urgent: bool
) -> void:
	var r := SimTypes.RumorEvent.new()
	r.id = world.alloc_id("rumor")
	r.tick = world.tick
	r.time_sec = _q4(world.sim_time)
	r.title = title
	r.detail = detail
	r.category = category
	r.target_pos = _qv(target_pos)
	r.eta_seconds = _q4(maxf(0.0, eta_sec))
	r.urgent = urgent
	world.rumors.append(r)
	while world.rumors.size() > MAX_RUMORS:
		world.rumors.pop_front()


static func step_rival(
	world: SimTypes.WorldState,
	rng: SimRng,
	data: DataRegistry,
	events: Array
) -> void:
	if not world.started:
		return

	var rival: SimTypes.RivalState = world.rival
	if rival == null or rival.stage == "DEFEATED":
		return

	var veylan: SimTypes.Unit = world.units.get(rival.unit_id, null)
	if veylan == null:
		return

	if veylan.status == "KO" or veylan.status == "DEAD":
		if rival.bounty_active:
			on_rival_defeated(world, data, events)
		return

	match rival.stage:
		"OUTPOST_PREP":
			_step_outpost_prep(world, rival, veylan)
		"HUNT_PATROL":
			_step_hunt_patrol(world, rival, veylan)
		"MARCH_CACHE":
			_step_march_cache(world, rival, veylan)
		"CLAIM_CACHE":
			_step_claim_cache(world, rival, veylan, data, events)
		"MARCH_RIFT":
			_step_march_rift(world, rival, veylan)
		"ATTEMPT_RIFT":
			_step_attempt_rift(world, rival, veylan, rng, events)
		"HOSTILE_PURSUIT":
			_step_hostile_pursuit(world, rival, veylan)
		_:
			if bool(world.relic_cache.get("claimed", false)) and not rival.cache_claimed:
				_enter_hostile_pursuit(world, rival, veylan, true)
			else:
				_enter_march_cache(world, rival, veylan, false)


static func on_player_claimed_cache(
	world: SimTypes.WorldState,
	data: DataRegistry,
	events: Array
) -> void:
	if data == null:
		pass

	if not bool(world.relic_cache.get("claimed", false)):
		world.relic_cache["claimed"] = true
		world.relic_cache["claimed_by"] = "player"

	world.player_fate += 35
	world.world_threat += 25
	if not world.titles.has("Thief of Tomorrow"):
		world.titles.append("Thief of Tomorrow")
	world.active_title = "Thief of Tomorrow"
	world.resources["rift_cores"] = int(world.resources.get("rift_cores", 0)) + 1
	world.resources["alloys"] = int(world.resources.get("alloys", 0)) + 6
	world.resources["essence_shards"] = int(world.resources.get("essence_shards", 0)) + 25

	var cache_pos: Vector2 = SimTypes.arr_to_vec2(world.relic_cache.get("pos", [3150.0, 980.0]), Vector2(3150.0, 980.0))

	if world.rival != null and world.rival.stage != "DEFEATED" and not world.fate_usurped:
		world.rival.stage = "HOSTILE_PURSUIT"
		world.rival.bounty_active = true
		world.rival.stage_timer = PURSUIT_RUMOR_INTERVAL
		world.rival.next_target_id = "hero_1"
		world.rival.last_rumor_stage = "HOSTILE_PURSUIT"

		var hero: SimTypes.Unit = world.units.get("hero_1", null)
		var veylan: SimTypes.Unit = world.units.get(world.rival.unit_id, null)
		if hero != null:
			world.rival.next_target_pos = _qv(hero.pos)
			if veylan != null:
				world.rival.eta_seconds = _q4(veylan.pos.distance_to(hero.pos) / maxf(80.0, veylan.base_speed))
				_issue_pursuit_orders(veylan, hero)
		elif veylan != null:
			world.rival.next_target_pos = _qv(cache_pos)
			world.rival.eta_seconds = _q4(veylan.pos.distance_to(cache_pos) / maxf(80.0, veylan.base_speed))

	add_rumor(
		world,
		"Foresight Breach: Veylan Hunts You!",
		"You seized the Hidden Relic Cache before Veylan! The Chosen has declared a blood bounty and is hunting you relentlessly.",
		"rival",
		cache_pos,
		world.rival.eta_seconds if world.rival != null else 0.0,
		true
	)
	var cache_toast: String = "Relic Cache Claimed! Title unlocked: Thief of Tomorrow. Veylan Hunts You!"
	events.append({
		"type": "toast",
		"text": cache_toast,
		"message": cache_toast,
		"color": "red",
		"urgent": true,
	})
	events.append({
		"type": "fate_gain",
		"amount": 35,
		"pos": SimTypes.vec2_to_arr(cache_pos),
		"text": "+35 Fate",
	})


static func on_rival_defeated(
	world: SimTypes.WorldState,
	data: DataRegistry,
	events: Array
) -> void:
	if world.rival == null:
		return
	if world.rival.stage == "DEFEATED" or world.fate_usurped:
		return

	world.rival.stage = "DEFEATED"
	world.rival.bounty_active = false
	world.rival.eta_seconds = 0.0
	world.rival.next_target_id = ""
	world.fate_usurped = true

	world.player_fate += 75
	world.world_threat += 40
	if not world.titles.has("Usurper of the Chosen"):
		world.titles.append("Usurper of the Chosen")
	world.active_title = "Usurper of the Chosen"
	world.resources["rift_cores"] = int(world.resources.get("rift_cores", 0)) + 1

	if data != null:
		var trophy: SimTypes.ItemInstance = data.make_item(world, "solar_crest_relic", "Epic")
		if trophy != null:
			world.inventory.append(trophy)

	var veylan: SimTypes.Unit = world.units.get(world.rival.unit_id, null)
	var pos: Vector2 = world.rival.next_target_pos
	if veylan != null:
		pos = veylan.pos
		veylan.orders.clear()
		veylan.vel = Vector2.ZERO

	add_rumor(
		world,
		"FATE USURPED — Veylan Dethroned",
		"Veylan, The Chosen has fallen! You claimed his Epic Solar Crest Relic and usurped his destiny (+75 Fate).",
		"rival",
		pos,
		0.0,
		true
	)
	var defeat_toast: String = "FATE USURPED — Veylan Dethroned! Claimed Solar Crest Relic (Epic) & title: Usurper of the Chosen."
	events.append({
		"type": "toast",
		"text": defeat_toast,
		"message": defeat_toast,
		"color": "gold",
		"urgent": true,
	})
	events.append({
		"type": "fate_gain",
		"amount": 75,
		"pos": SimTypes.vec2_to_arr(pos),
		"text": "+75 Fate",
	})


static func _step_outpost_prep(world: SimTypes.WorldState, rival: SimTypes.RivalState, veylan: SimTypes.Unit) -> void:
	rival.stage_timer = _q4(maxf(0.0, rival.stage_timer - SimTypes.DT))
	if rival.stage_timer <= TIMER_EPS:
		rival.stage_timer = 0.0
	rival.eta_seconds = rival.stage_timer
	if not veylan.orders.is_empty():
		veylan.orders.clear()

	if rival.stage_timer <= TIMER_EPS:
		var patrol_target: SimTypes.Unit = _find_nearest_patrol(world, veylan.pos)
		if patrol_target != null:
			rival.stage = "HUNT_PATROL"
			rival.stage_timer = HUNT_PATROL_TIMEOUT
			rival.next_target_id = patrol_target.id
			rival.next_target_pos = _qv(patrol_target.pos)
			rival.eta_seconds = _q4(veylan.pos.distance_to(patrol_target.pos) / maxf(80.0, veylan.base_speed))
			_issue_pursuit_orders(veylan, patrol_target)
			add_rumor(
				world,
				"Veylan Departs Cinderwatch",
				"Veylan, The Chosen has departed Cinderwatch perimeter to hunt %s in the Scrap Wastes." % patrol_target.name,
				"foresight",
				patrol_target.pos,
				rival.eta_seconds,
				false
			)
			rival.last_rumor_stage = "HUNT_PATROL"
		else:
			if bool(world.relic_cache.get("claimed", false)) and not rival.cache_claimed:
				_enter_hostile_pursuit(world, rival, veylan, true)
			else:
				_enter_march_cache(world, rival, veylan, true)


static func _step_hunt_patrol(world: SimTypes.WorldState, rival: SimTypes.RivalState, veylan: SimTypes.Unit) -> void:
	rival.stage_timer = _q4(maxf(0.0, rival.stage_timer - SimTypes.DT))
	if rival.stage_timer <= TIMER_EPS:
		rival.stage_timer = 0.0
	var target: SimTypes.Unit = world.units.get(rival.next_target_id, null)
	var target_defeated: bool = (target == null or target.status != "ACTIVE")

	if target_defeated or rival.stage_timer <= TIMER_EPS:
		if target_defeated and target != null:
			rival.kills += 1
		rival.fate_power += 15
		veylan.stats["melee"] = _q4(float(veylan.stats.get("melee", 5.0)) + 2.0)
		veylan.stats["toughness"] = _q4(float(veylan.stats.get("toughness", 5.0)) + 2.0)
		# Patch wounds between hunts so Veylan reaches the Cache ready to fight guards.
		for lk in veylan.limbs.keys():
			var ls: SimTypes.LimbState = veylan.limbs[lk]
			ls.bleed_rate = 0.0
			ls.hp = minf(ls.max_hp, _q4(ls.hp + ls.max_hp * 0.30))
			ls.crippled = ls.hp <= 0.0

		if bool(world.relic_cache.get("claimed", false)) and not rival.cache_claimed:
			_enter_hostile_pursuit(world, rival, veylan, true)
		else:
			_enter_march_cache(world, rival, veylan, true)
		return

	rival.next_target_pos = _qv(target.pos)
	rival.eta_seconds = _q4(veylan.pos.distance_to(target.pos) / maxf(80.0, veylan.base_speed))

	var already_engaging_hostile: bool = false
	if not veylan.orders.is_empty():
		var top: Dictionary = veylan.orders[0]
		if str(top.get("type", "")) == "attack":
			var tid: String = str(top.get("target_id", ""))
			var cur_t: SimTypes.Unit = world.units.get(tid, null)
			if cur_t != null and cur_t.status == "ACTIVE" and cur_t.faction == "enemy":
				already_engaging_hostile = true
	if not already_engaging_hostile:
		_issue_pursuit_orders(veylan, target)


static func _step_march_cache(world: SimTypes.WorldState, rival: SimTypes.RivalState, veylan: SimTypes.Unit) -> void:
	if bool(world.relic_cache.get("claimed", false)):
		if not rival.cache_claimed:
			_enter_hostile_pursuit(world, rival, veylan, true)
		else:
			_enter_march_rift(world, rival, veylan)
		return

	var cache_pos: Vector2 = SimTypes.arr_to_vec2(world.relic_cache.get("pos", [3150.0, 980.0]), Vector2(3150.0, 980.0))
	rival.next_target_id = str(world.relic_cache.get("id", "hidden_relic_cache"))
	rival.next_target_pos = _qv(cache_pos)
	var dist: float = veylan.pos.distance_to(cache_pos)
	rival.eta_seconds = _q4(dist / maxf(80.0, veylan.base_speed))

	# Engage any enemy guards near Veylan or guarding the cache before attempting to channel
	var nearby_guard: SimTypes.Unit = _find_nearest_enemy_within(world, veylan.pos, 260.0)
	if nearby_guard == null and dist <= 260.0:
		nearby_guard = _find_nearest_enemy_within(world, cache_pos, 240.0)
	if nearby_guard != null:
		_issue_pursuit_orders(veylan, nearby_guard)
		return

	if dist <= CACHE_ARRIVAL_RADIUS:
		rival.stage = "CLAIM_CACHE"
		rival.stage_timer = CLAIM_CACHE_DURATION
		rival.eta_seconds = CLAIM_CACHE_DURATION
		veylan.orders.clear()
		veylan.vel = Vector2.ZERO
		return

	if veylan.orders.is_empty() or not _is_moving_near(veylan.orders[0], cache_pos, 32.0):
		veylan.orders = [_make_move_order(cache_pos)]


static func _step_claim_cache(
	world: SimTypes.WorldState,
	rival: SimTypes.RivalState,
	veylan: SimTypes.Unit,
	data: DataRegistry,
	events: Array
) -> void:
	if bool(world.relic_cache.get("claimed", false)) and not rival.cache_claimed:
		_enter_hostile_pursuit(world, rival, veylan, true)
		return

	var threat: SimTypes.Unit = _find_nearest_enemy_within(world, veylan.pos, 180.0)
	if threat != null:
		_issue_pursuit_orders(veylan, threat)
		return

	rival.stage_timer = _q4(maxf(0.0, rival.stage_timer - SimTypes.DT))
	if rival.stage_timer <= TIMER_EPS:
		rival.stage_timer = 0.0
	rival.eta_seconds = rival.stage_timer
	if not veylan.orders.is_empty():
		veylan.orders.clear()

	if rival.stage_timer <= TIMER_EPS:
		var cache_pos: Vector2 = SimTypes.arr_to_vec2(world.relic_cache.get("pos", [3150.0, 980.0]), Vector2(3150.0, 980.0))
		world.relic_cache["claimed"] = true
		world.relic_cache["claimed_by"] = "veylan"
		rival.cache_claimed = true
		rival.fate_power += 40

		if data != null:
			var new_weapon: SimTypes.ItemInstance = data.make_item(world, "rift_monoblade", "Rare")
			if new_weapon != null:
				veylan.weapon = new_weapon
				veylan.ammo = new_weapon.mag_size
			var new_armor: SimTypes.ItemInstance = data.make_item(world, "ash_plate_armor", "Rare")
			if new_armor != null:
				veylan.armor = new_armor

		for lk in veylan.limbs.keys():
			var ls: SimTypes.LimbState = veylan.limbs[lk]
			ls.bleed_rate = 0.0
			ls.hp = minf(ls.max_hp, _q4(ls.hp + ls.max_hp * 0.40))
			ls.crippled = ls.hp <= 0.0

		add_rumor(
			world,
			"Setback: Veylan Claimed the Relic Cache!",
			"Veylan, The Chosen seized the Hidden Relic Cache, equipping a Rift Monoblade and Ash-Plate Armor (+40 Fate Power).",
			"foresight",
			cache_pos,
			0.0,
			true
		)
		var setback_toast: String = "Setback: Veylan Claimed the Relic Cache!"
		events.append({
			"type": "toast",
			"text": setback_toast,
			"message": setback_toast,
			"color": "red",
			"urgent": true,
		})
		rival.last_rumor_stage = "CLAIM_CACHE"
		_enter_march_rift(world, rival, veylan)


static func _step_march_rift(world: SimTypes.WorldState, rival: SimTypes.RivalState, veylan: SimTypes.Unit) -> void:
	var rift_pos: Vector2 = SimTypes.arr_to_vec2(world.rift_gate.get("pos", [3220.0, 3050.0]), Vector2(3220.0, 3050.0))
	rival.next_target_id = str(world.rift_gate.get("id", "minor_rift_gate"))
	rival.next_target_pos = _qv(rift_pos)
	var dist: float = veylan.pos.distance_to(rift_pos)
	rival.eta_seconds = _q4(dist / maxf(80.0, veylan.base_speed))

	if dist <= RIFT_ARRIVAL_RADIUS:
		rival.stage = "ATTEMPT_RIFT"
		rival.stage_timer = ATTEMPT_RIFT_DURATION
		rival.eta_seconds = ATTEMPT_RIFT_DURATION
		veylan.orders.clear()
		veylan.vel = Vector2.ZERO
		add_rumor(
			world,
			"Rival Entering Minor Rift",
			"Veylan, The Chosen has arrived at the Minor Rift Gate and begun the Ascendance Trial.",
			"foresight",
			rift_pos,
			ATTEMPT_RIFT_DURATION,
			true
		)
		rival.last_rumor_stage = "ATTEMPT_RIFT"
		return

	if veylan.orders.is_empty() or not _is_moving_near(veylan.orders[0], rift_pos, 32.0):
		veylan.orders = [_make_move_order(rift_pos)]


static func _step_attempt_rift(
	world: SimTypes.WorldState,
	rival: SimTypes.RivalState,
	veylan: SimTypes.Unit,
	rng: SimRng,
	events: Array
) -> void:
	var rift_pos: Vector2 = SimTypes.arr_to_vec2(world.rift_gate.get("pos", [3220.0, 3050.0]), Vector2(3220.0, 3050.0))

	if rival.last_rumor_stage != "RIFT_PATROL":
		rival.stage_timer = _q4(maxf(0.0, rival.stage_timer - SimTypes.DT))
		if rival.stage_timer <= TIMER_EPS:
			rival.stage_timer = 0.0
		rival.eta_seconds = rival.stage_timer
		if not veylan.orders.is_empty():
			veylan.orders.clear()

		if rival.stage_timer <= TIMER_EPS:
			var rift_already_cleared: bool = bool(world.rift_gate.get("cleared", false)) or str(world.rift_gate.get("state", "IDLE")) == "CLEARED"
			if not rift_already_cleared:
				rival.rift_cleared = true
				rival.fate_power += 50
				if veylan.rank == "Awakened":
					veylan.rank = "Ascended"
				elif veylan.rank == "Dormant":
					veylan.rank = "Awakened"
				add_rumor(
					world,
					"Veylan Ascended in the Minor Rift!",
					"Veylan, The Chosen cleared the Minor Rift (+50 Fate Power) and now patrols the Wastes awaiting challengers.",
					"foresight",
					veylan.pos,
					0.0,
					true
				)
				var asc_toast: String = "Veylan Ascended in the Minor Rift!"
				events.append({
					"type": "toast",
					"text": asc_toast,
					"message": asc_toast,
					"color": "red",
					"urgent": true,
				})
			else:
				add_rumor(
					world,
					"Veylan Stalks the Wastes",
					"Finding the Minor Rift already cleared, Veylan patrols near the Rift awaiting challengers.",
					"foresight",
					veylan.pos,
					0.0,
					false
				)
			rival.last_rumor_stage = "RIFT_PATROL"
		return

	if veylan.orders.is_empty():
		var offset := Vector2(rng.range_float(-260.0, 260.0), rng.range_float(-260.0, 260.0))
		var patrol_pt: Vector2 = _qv(SimTypes.clamp_to_map(rift_pos + offset, 80.0))
		rival.next_target_pos = patrol_pt
		rival.eta_seconds = _q4(veylan.pos.distance_to(patrol_pt) / maxf(80.0, veylan.base_speed))
		veylan.orders = [_make_move_order(patrol_pt)]
	else:
		rival.eta_seconds = _q4(veylan.pos.distance_to(rival.next_target_pos) / maxf(80.0, veylan.base_speed))


static func _step_hostile_pursuit(world: SimTypes.WorldState, rival: SimTypes.RivalState, veylan: SimTypes.Unit) -> void:
	rival.bounty_active = true
	if rival.last_rumor_stage != "HOSTILE_PURSUIT":
		var cache_pos: Vector2 = SimTypes.arr_to_vec2(world.relic_cache.get("pos", [3150.0, 980.0]), Vector2(3150.0, 980.0))
		add_rumor(
			world,
			"Foresight Breach: Veylan Hunts You!",
			"You seized the Hidden Relic Cache before Veylan! The Chosen is hunting your squad relentlessly.",
			"rival",
			cache_pos,
			rival.eta_seconds,
			true
		)
		rival.last_rumor_stage = "HOSTILE_PURSUIT"
		rival.stage_timer = PURSUIT_RUMOR_INTERVAL

	var target: SimTypes.Unit = _find_nearest_player_unit(world, veylan.pos)
	if target == null:
		rival.eta_seconds = 0.0
		if not veylan.orders.is_empty():
			veylan.orders.clear()
		return

	rival.next_target_id = target.id
	rival.next_target_pos = _qv(target.pos)
	rival.eta_seconds = _q4(veylan.pos.distance_to(target.pos) / maxf(80.0, veylan.base_speed))
	_issue_pursuit_orders(veylan, target)

	rival.stage_timer = _q4(rival.stage_timer - SimTypes.DT)
	if rival.stage_timer <= TIMER_EPS:
		rival.stage_timer = PURSUIT_RUMOR_INTERVAL
		var emit_update: bool = true
		if not world.rumors.is_empty():
			var last_rm: SimTypes.RumorEvent = world.rumors[world.rumors.size() - 1]
			if last_rm.title == "Pursuit Update: Veylan Closing In" and (world.sim_time - last_rm.time_sec) < 10.0:
				emit_update = false
		if emit_update:
			add_rumor(
				world,
				"Pursuit Update: Veylan Closing In",
				"Veylan, The Chosen is tracking %s across the Wastes (ETA %.0fs)." % [target.name, rival.eta_seconds],
				"rival",
				veylan.pos,
				rival.eta_seconds,
				true
			)


static func _enter_march_cache(
	world: SimTypes.WorldState,
	rival: SimTypes.RivalState,
	veylan: SimTypes.Unit,
	emit_clue: bool
) -> void:
	var cache_pos: Vector2 = SimTypes.arr_to_vec2(world.relic_cache.get("pos", [3150.0, 980.0]), Vector2(3150.0, 980.0))
	rival.stage = "MARCH_CACHE"
	rival.stage_timer = 0.0
	rival.next_target_id = str(world.relic_cache.get("id", "hidden_relic_cache"))
	rival.next_target_pos = _qv(cache_pos)
	rival.eta_seconds = _q4(veylan.pos.distance_to(cache_pos) / maxf(80.0, veylan.base_speed))
	veylan.orders = [_make_move_order(cache_pos)]
	if emit_clue:
		add_rumor(
			world,
			"Foresight Spike: Chosen Marching on Relic Cache",
			"Veylan's Fate Power rises (+15 Fate). He is marching directly toward the Hidden Relic Cache!",
			"foresight",
			cache_pos,
			rival.eta_seconds,
			false
		)
	rival.last_rumor_stage = "MARCH_CACHE"


static func _enter_march_rift(world: SimTypes.WorldState, rival: SimTypes.RivalState, veylan: SimTypes.Unit) -> void:
	var rift_pos: Vector2 = SimTypes.arr_to_vec2(world.rift_gate.get("pos", [3220.0, 3050.0]), Vector2(3220.0, 3050.0))
	rival.stage = "MARCH_RIFT"
	rival.stage_timer = 0.0
	rival.next_target_id = str(world.rift_gate.get("id", "minor_rift_gate"))
	rival.next_target_pos = _qv(rift_pos)
	rival.eta_seconds = _q4(veylan.pos.distance_to(rift_pos) / maxf(80.0, veylan.base_speed))
	veylan.orders = [_make_move_order(rift_pos)]
	rival.last_rumor_stage = "MARCH_RIFT"


static func _enter_hostile_pursuit(
	world: SimTypes.WorldState,
	rival: SimTypes.RivalState,
	veylan: SimTypes.Unit,
	emit_breach: bool
) -> void:
	rival.stage = "HOSTILE_PURSUIT"
	rival.bounty_active = true
	rival.stage_timer = PURSUIT_RUMOR_INTERVAL
	var target: SimTypes.Unit = _find_nearest_player_unit(world, veylan.pos)
	if target != null:
		rival.next_target_id = target.id
		rival.next_target_pos = _qv(target.pos)
		rival.eta_seconds = _q4(veylan.pos.distance_to(target.pos) / maxf(80.0, veylan.base_speed))
		_issue_pursuit_orders(veylan, target)
	else:
		rival.next_target_id = "hero_1"
		rival.eta_seconds = 0.0

	if emit_breach and rival.last_rumor_stage != "HOSTILE_PURSUIT":
		var cache_pos: Vector2 = SimTypes.arr_to_vec2(world.relic_cache.get("pos", [3150.0, 980.0]), Vector2(3150.0, 980.0))
		add_rumor(
			world,
			"Foresight Breach: Veylan Hunts You!",
			"You seized the Hidden Relic Cache before Veylan! The Chosen is hunting your squad relentlessly.",
			"rival",
			cache_pos,
			rival.eta_seconds,
			true
		)
	rival.last_rumor_stage = "HOSTILE_PURSUIT"


static func _find_nearest_enemy_within(world: SimTypes.WorldState, origin: Vector2, max_dist: float) -> SimTypes.Unit:
	var best: SimTypes.Unit = null
	var best_d2: float = max_dist * max_dist
	var keys: Array = world.units.keys()
	keys.sort()
	for k in keys:
		var u: SimTypes.Unit = world.units[k]
		if u == null or u.status != "ACTIVE" or u.faction != "enemy":
			continue
		var d2: float = origin.distance_squared_to(u.pos)
		if d2 <= best_d2:
			best_d2 = d2
			best = u
	return best


static func _find_nearest_patrol(world: SimTypes.WorldState, origin: Vector2) -> SimTypes.Unit:
	var best: SimTypes.Unit = null
	var best_d2: float = INF
	var keys: Array = world.units.keys()
	keys.sort()

	for k in keys:
		var uid: String = str(k)
		if not uid.begins_with("wastes_patrol_"):
			continue
		var u: SimTypes.Unit = world.units[k]
		if u == null or u.status != "ACTIVE" or u.faction != "enemy":
			continue
		var d2: float = origin.distance_squared_to(u.pos)
		if d2 < best_d2:
			best_d2 = d2
			best = u

	if best != null:
		return best

	# Fallback to any non-cache living enemy if all numbered patrols are down
	for k in keys:
		var uid: String = str(k)
		if uid.begins_with("cache_"):
			continue
		var u: SimTypes.Unit = world.units[k]
		if u == null or u.status != "ACTIVE" or u.faction != "enemy":
			continue
		var d2: float = origin.distance_squared_to(u.pos)
		if d2 < best_d2:
			best_d2 = d2
			best = u

	return best


static func _find_nearest_player_unit(world: SimTypes.WorldState, origin: Vector2) -> SimTypes.Unit:
	var best: SimTypes.Unit = null
	var best_d2: float = INF

	for sid in world.squad_ids:
		var u: SimTypes.Unit = world.units.get(sid, null)
		if u == null or u.status != "ACTIVE":
			continue
		var d2: float = origin.distance_squared_to(u.pos)
		if d2 < best_d2:
			best_d2 = d2
			best = u

	if best != null:
		return best

	var keys: Array = world.units.keys()
	keys.sort()
	for k in keys:
		var u: SimTypes.Unit = world.units[k]
		if u == null or u.status != "ACTIVE" or u.faction != "player":
			continue
		var d2: float = origin.distance_squared_to(u.pos)
		if d2 < best_d2:
			best_d2 = d2
			best = u

	return best


static func _issue_pursuit_orders(veylan: SimTypes.Unit, target: SimTypes.Unit) -> void:
	var dist: float = veylan.pos.distance_to(target.pos)
	if dist > 320.0:
		var need_move: bool = veylan.orders.is_empty()
		if not need_move:
			var top: Dictionary = veylan.orders[0]
			if str(top.get("type", "")) != "move":
				need_move = true
			else:
				var opos: Vector2 = SimTypes.arr_to_vec2(top.get("target_pos", top.get("pos", [0.0, 0.0])), Vector2.ZERO)
				if opos.distance_to(target.pos) > 110.0:
					need_move = true
		if need_move:
			veylan.orders = [_make_move_order(target.pos)]
	else:
		var need_attack: bool = veylan.orders.is_empty()
		if not need_attack:
			var top: Dictionary = veylan.orders[0]
			if str(top.get("type", "")) != "attack" or str(top.get("target_id", "")) != target.id:
				need_attack = true
		if need_attack:
			veylan.orders = [_make_attack_order(target.id)]


static func _is_moving_near(order: Variant, dest: Vector2, tolerance: float) -> bool:
	if typeof(order) != TYPE_DICTIONARY:
		return false
	if str(order.get("type", "")) != "move":
		return false
	var opos: Vector2 = SimTypes.arr_to_vec2(order.get("target_pos", order.get("pos", [0.0, 0.0])), Vector2(-99999.0, -99999.0))
	return opos.distance_to(dest) <= tolerance


static func _make_move_order(pos: Vector2) -> Dictionary:
	var clamped: Vector2 = SimTypes.clamp_to_map(pos, 24.0)
	var arr: Array = SimTypes.vec2_to_arr(clamped)
	return {
		"type": "move",
		"target_pos": arr,
		"pos": arr.duplicate(),
	}


static func _make_attack_order(target_id: String) -> Dictionary:
	return {
		"type": "attack",
		"target_id": target_id,
	}
