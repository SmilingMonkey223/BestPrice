class_name WorldGen
extends RefCounted

## Seeded deterministic world generator, hero setup, and outpost recruitment for ASH & FATE.
## Strictly headless: uses only SimTypes and SimRng.

const DEFAULT_OUTPOST := {
	"id": "cinderwatch",
	"name": "Cinderwatch Ash-Outpost",
	"pos": [720.0, 2000.0],
	"radius": 260.0,
	"recruit_cost": 45.0,
	"recruit_hired": false,
}

const DEFAULT_CACHE := {
	"id": "hidden_relic_cache",
	"name": "Hidden Relic Cache",
	"pos": [3150.0, 980.0],
	"radius": 65.0,
	"claimed": false,
	"claimed_by": "",
}

const DEFAULT_RIFT := {
	"id": "minor_rift_gate",
	"name": "Minor Rift Gate",
	"pos": [3220.0, 3050.0],
	"radius": 85.0,
	"active": false,
	"cleared": false,
	"wave": 0.0,
}

const DEFAULT_RIVAL_SPAWN := Vector2(920.0, 1840.0)

const DEFAULT_SHADOW_ZONES := [
	{"id": "shadow_0", "name": "Collapsed Overpass", "pos": [1260.0, 1680.0], "radius": 165.0},
	{"id": "shadow_1", "name": "Gantry Husk", "pos": [1720.0, 2240.0], "radius": 180.0},
	{"id": "shadow_2", "name": "Cinder Silo", "pos": [2160.0, 1520.0], "radius": 170.0},
	{"id": "shadow_3", "name": "Severed Spire", "pos": [2580.0, 1180.0], "radius": 175.0},
	{"id": "shadow_4", "name": "Slag Basin Shade", "pos": [2480.0, 2680.0], "radius": 185.0},
	{"id": "shadow_5", "name": "Rift Perimeter Arch", "pos": [2920.0, 2820.0], "radius": 165.0},
]

const DEFAULT_SALVAGE_NODES := [
	{"id": "salvage_0", "name": "Rusted Hauler", "pos": [1220.0, 2080.0], "radius": 42.0, "scrap": 25.0, "alloys": 2.0, "essence_shards": 4.0},
	{"id": "salvage_1", "name": "Broken Rail-Car", "pos": [1580.0, 1480.0], "radius": 42.0, "scrap": 30.0, "alloys": 3.0, "essence_shards": 5.0},
	{"id": "salvage_2", "name": "Arc Pylon Wreck", "pos": [1880.0, 2460.0], "radius": 42.0, "scrap": 24.0, "alloys": 2.0, "essence_shards": 8.0},
	{"id": "salvage_3", "name": "Ash Skiff", "pos": [2340.0, 1920.0], "radius": 42.0, "scrap": 28.0, "alloys": 4.0, "essence_shards": 6.0},
	{"id": "salvage_4", "name": "Foundry Crate", "pos": [2640.0, 1440.0], "radius": 42.0, "scrap": 32.0, "alloys": 4.0, "essence_shards": 6.0},
	{"id": "salvage_5", "name": "Burned Sentinel", "pos": [2740.0, 2480.0], "radius": 42.0, "scrap": 26.0, "alloys": 3.0, "essence_shards": 9.0},
	{"id": "salvage_6", "name": "Rift Survey Pod", "pos": [3040.0, 2120.0], "radius": 42.0, "scrap": 30.0, "alloys": 5.0, "essence_shards": 10.0},
]

const DEFAULT_PATROLS := [
	{"id": "patrol_0", "pos": [1460.0, 1840.0], "units": ["scavenger", "scavenger"]},
	{"id": "patrol_1", "pos": [2040.0, 1380.0], "units": ["rail_raider", "scavenger"]},
	{"id": "patrol_2", "pos": [2240.0, 2520.0], "units": ["cinder_hound", "cinder_hound"]},
	{"id": "patrol_3", "pos": [2760.0, 1940.0], "units": ["wastes_stalker_elite", "rail_raider"]},
]


static func generate_world(seed_val: int, data: DataRegistry) -> SimTypes.WorldState:
	var world := SimTypes.WorldState.new()
	world.seed = seed_val
	world.started = false
	var rng := SimRng.new(seed_val)
	world.rng_state = rng.get_state()

	var tpl: Dictionary = {}
	if data != null and typeof(data.world_template) == TYPE_DICTIONARY:
		tpl = data.world_template

	# 1. Outpost (fixed reliable coordinates)
	var outpost_dict: Dictionary = DEFAULT_OUTPOST.duplicate(true)
	var tpl_outpost: Variant = tpl.get("outpost", {})
	if typeof(tpl_outpost) == TYPE_DICTIONARY:
		for k in tpl_outpost.keys():
			outpost_dict[k] = tpl_outpost[k]
	var recruit_cfg: Variant = tpl.get("recruit_spawn", {})
	var default_recruit_cost: float = 45.0
	if typeof(recruit_cfg) == TYPE_DICTIONARY:
		default_recruit_cost = float(recruit_cfg.get("recruit_cost_scrap", 45.0))
	var outpost_pos: Vector2 = SimTypes.clamp_to_map(_to_vec2(outpost_dict.get("pos", DEFAULT_OUTPOST["pos"]), Vector2(720.0, 2000.0)), 80.0)
	outpost_dict["pos"] = SimTypes.vec2_to_arr(outpost_pos)
	outpost_dict["radius"] = float(outpost_dict.get("radius", 260.0))
	outpost_dict["recruit_cost"] = float(outpost_dict.get("recruit_cost", default_recruit_cost))
	outpost_dict["recruit_hired"] = bool(outpost_dict.get("recruit_hired", false))
	world.outpost = outpost_dict
	var outpost_radius: float = float(world.outpost["radius"])

	# 2. Hidden Relic Cache (fixed reliable coordinates)
	var cache_dict: Dictionary = DEFAULT_CACHE.duplicate(true)
	var tpl_cache: Variant = tpl.get("relic_cache", {})
	if typeof(tpl_cache) == TYPE_DICTIONARY:
		for k in tpl_cache.keys():
			cache_dict[k] = tpl_cache[k]
	var cache_pos: Vector2 = SimTypes.clamp_to_map(_to_vec2(cache_dict.get("pos", DEFAULT_CACHE["pos"]), Vector2(3150.0, 980.0)), 80.0)
	cache_dict["pos"] = SimTypes.vec2_to_arr(cache_pos)
	cache_dict["radius"] = float(cache_dict.get("radius", 65.0))
	cache_dict["claimed"] = false
	cache_dict["claimed_by"] = ""
	world.relic_cache = cache_dict

	# 3. Minor Rift Gate (fixed reliable coordinates)
	var rift_dict: Dictionary = DEFAULT_RIFT.duplicate(true)
	var tpl_rift: Variant = tpl.get("rift_gate", {})
	if typeof(tpl_rift) == TYPE_DICTIONARY:
		for k in tpl_rift.keys():
			rift_dict[k] = tpl_rift[k]
	var rift_pos: Vector2 = SimTypes.clamp_to_map(_to_vec2(rift_dict.get("pos", DEFAULT_RIFT["pos"]), Vector2(3220.0, 3050.0)), 80.0)
	rift_dict["pos"] = SimTypes.vec2_to_arr(rift_pos)
	rift_dict["radius"] = float(rift_dict.get("radius", 85.0))
	rift_dict["state"] = str(rift_dict.get("state", "IDLE"))
	rift_dict["active"] = bool(rift_dict.get("active", false))
	rift_dict["cleared"] = false
	rift_dict["wave"] = float(rift_dict.get("wave", 0.0))
	world.rift_gate = rift_dict

	# 4. Shadow Cover Zones
	world.shadow_zones.clear()
	var raw_zones: Variant = tpl.get("shadow_zones", [])
	var zones_src: Array = raw_zones if typeof(raw_zones) == TYPE_ARRAY and not raw_zones.is_empty() else DEFAULT_SHADOW_ZONES
	for idx in range(zones_src.size()):
		var rz: Variant = zones_src[idx]
		if typeof(rz) != TYPE_DICTIONARY:
			continue
		var sz: Dictionary = rz.duplicate(true)
		var zpos: Vector2 = SimTypes.clamp_to_map(_to_vec2(sz, Vector2(1600.0, 2000.0)), 80.0)
		sz["id"] = str(sz.get("id", "shadow_%d" % idx))
		sz["pos"] = SimTypes.vec2_to_arr(zpos)
		sz["radius"] = float(sz.get("radius", 165.0))
		world.shadow_zones.append(sz)

	# 5. Salvageable Wreckage Nodes (with deterministic [-35, +35] jitter on wastes nodes)
	world.salvage_nodes.clear()
	var raw_salvage: Variant = tpl.get("salvage_nodes", [])
	var salvage_src: Array = raw_salvage if typeof(raw_salvage) == TYPE_ARRAY and not raw_salvage.is_empty() else DEFAULT_SALVAGE_NODES
	for idx in range(salvage_src.size()):
		var rs: Variant = salvage_src[idx]
		if typeof(rs) != TYPE_DICTIONARY:
			continue
		var sn: Dictionary = rs.duplicate(true)
		var base_pos: Vector2 = _to_vec2(sn, Vector2(1800.0, 2000.0))
		var jitter := Vector2(rng.range_float(-35.0, 35.0), rng.range_float(-35.0, 35.0))
		var pos: Vector2 = SimTypes.clamp_to_map(base_pos + jitter, 80.0)
		pos = _push_outside(pos, outpost_pos, outpost_radius + 60.0)
		pos = _push_outside(pos, cache_pos, 110.0)
		pos = _push_outside(pos, rift_pos, 120.0)
		pos = SimTypes.clamp_to_map(pos, 80.0)

		sn["id"] = str(sn.get("id", "salvage_%d" % idx))
		sn["pos"] = SimTypes.vec2_to_arr(pos)
		sn["radius"] = float(sn.get("radius", 42.0))
		if not sn.has("claimed") and not sn.has("depleted") and not sn.has("looted"):
			sn["claimed"] = false
		world.salvage_nodes.append(sn)

	# 6. Patrolling Scrap Wastes Enemies (4 patrols with deterministic jitter + home_pos)
	var raw_patrols: Variant = tpl.get("patrols", tpl.get("enemy_patrols", tpl.get("wastes_patrols", [])))
	var patrols_src: Array = raw_patrols if typeof(raw_patrols) == TYPE_ARRAY and not raw_patrols.is_empty() else DEFAULT_PATROLS
	for p_idx in range(patrols_src.size()):
		var rp: Variant = patrols_src[p_idx]
		if typeof(rp) != TYPE_DICTIONARY:
			continue
		var p_dict: Dictionary = rp
		var fallback_p: Vector2 = _to_vec2(DEFAULT_PATROLS[p_idx % DEFAULT_PATROLS.size()], Vector2(1600.0, 1800.0))
		var patrol_pos: Vector2 = _to_vec2(p_dict, fallback_p)
		patrol_pos += Vector2(rng.range_float(-35.0, 35.0), rng.range_float(-35.0, 35.0))
		patrol_pos = _push_outside(patrol_pos, outpost_pos, outpost_radius + 140.0)
		patrol_pos = SimTypes.clamp_to_map(patrol_pos, 80.0)

		var arch_list: Array[String] = _extract_patrol_archetypes(p_dict)
		for m_idx in range(arch_list.size()):
			var arch_id: String = arch_list[m_idx]
			var uid: String = "wastes_patrol_%d" % p_idx if m_idx == 0 else "wastes_patrol_%d_%d" % [p_idx, m_idx]
			var u_pos: Vector2 = patrol_pos
			if m_idx > 0:
				var angle: float = rng.range_float(0.0, TAU)
				var spread: float = rng.range_float(32.0, 56.0)
				u_pos = SimTypes.clamp_to_map(patrol_pos + Vector2(cos(angle), sin(angle)) * spread, 60.0)
			world.rng_state = rng.get_state()
			var enemy: SimTypes.Unit = _spawn_unit(world, data, arch_id, uid, u_pos, "enemy")
			rng.set_state(world.rng_state)
			enemy.home_pos = u_pos
			enemy.status = "ACTIVE"
			if arch_id.contains("elite"):
				enemy.is_elite = true
			world.units[uid] = enemy

	# 7. Hidden Relic Cache Guards (relic_sentinel + relic_warden_elite)
	var cache_guards_raw: Variant = tpl.get("cache_guards", world.relic_cache.get("guards", []))
	if typeof(cache_guards_raw) == TYPE_ARRAY and not cache_guards_raw.is_empty():
		for g_idx in range(cache_guards_raw.size()):
			var rg: Variant = cache_guards_raw[g_idx]
			var g_arch: String = "relic_sentinel"
			var g_id: String = "cache_guard_%d" % g_idx
			var g_pos: Vector2 = cache_pos + Vector2(-64.0 + float(g_idx) * 124.0, 44.0 - float(g_idx % 2) * 88.0)
			if typeof(rg) == TYPE_STRING:
				g_arch = rg
				if g_arch == "relic_sentinel":
					g_id = "cache_sentinel"
				elif g_arch == "relic_warden_elite":
					g_id = "cache_warden_elite"
			elif typeof(rg) == TYPE_DICTIONARY:
				g_arch = str(rg.get("archetype_id", rg.get("archetype", rg.get("id", "relic_sentinel"))))
				g_id = str(rg.get("unit_id", rg.get("custom_id", "cache_guard_%d" % g_idx)))
				if rg.has("pos") or rg.has("center") or (rg.has("x") and rg.has("y")):
					g_pos = _to_vec2(rg, g_pos)
				elif rg.has("offset"):
					g_pos = cache_pos + _to_vec2(rg.get("offset"), Vector2.ZERO)
			if world.units.has(g_id):
				g_id = "%s_%d" % [g_id, g_idx]
			g_pos = SimTypes.clamp_to_map(g_pos, 60.0)
			world.rng_state = rng.get_state()
			var guard: SimTypes.Unit = _spawn_unit(world, data, g_arch, g_id, g_pos, "enemy")
			rng.set_state(world.rng_state)
			guard.home_pos = g_pos
			guard.status = "ACTIVE"
			if g_arch.contains("elite"):
				guard.is_elite = true
			world.units[guard.id] = guard
	else:
		var default_guards := [
			{"arch": "relic_sentinel", "id": "cache_sentinel", "offset": Vector2(-68.0, 44.0)},
			{"arch": "relic_warden_elite", "id": "cache_warden_elite", "offset": Vector2(62.0, -48.0)},
		]
		for dg in default_guards:
			var g_pos: Vector2 = SimTypes.clamp_to_map(cache_pos + dg["offset"], 60.0)
			world.rng_state = rng.get_state()
			var guard: SimTypes.Unit = _spawn_unit(world, data, dg["arch"], dg["id"], g_pos, "enemy")
			rng.set_state(world.rng_state)
			guard.home_pos = g_pos
			guard.status = "ACTIVE"
			if str(dg["arch"]).contains("elite"):
				guard.is_elite = true
			world.units[guard.id] = guard

	# 8. Rival Protagonist Veylan, The Chosen
	var rival_spawn: Vector2 = _resolve_rival_spawn(tpl, outpost_pos)
	var rival_arch: String = _resolve_rival_archetype(tpl, data)
	world.rng_state = rng.get_state()
	var veylan: SimTypes.Unit = _spawn_unit(world, data, rival_arch, "veylan", rival_spawn, "rival")
	rng.set_state(world.rng_state)
	veylan.id = "veylan"
	veylan.is_rival = true
	veylan.faction = "rival"
	if veylan.name.is_empty() or veylan.name == "Unit" or veylan.name == rival_arch:
		veylan.name = "Veylan, The Chosen"
	if veylan.rank.is_empty() or veylan.rank == "Dormant":
		veylan.rank = "Awakened"
	veylan.home_pos = rival_spawn
	veylan.status = "ACTIVE"
	if veylan.weapon == null and data != null:
		world.rng_state = rng.get_state()
		veylan.weapon = data.make_item(world, "monoblade", "Uncommon")
		rng.set_state(world.rng_state)
	if veylan.armor == null and data != null:
		world.rng_state = rng.get_state()
		veylan.armor = data.make_item(world, "scrap_vest", "Common")
		rng.set_state(world.rng_state)
	if veylan.weapon != null and veylan.weapon.mag_size > 0 and veylan.ammo <= 0:
		veylan.ammo = veylan.weapon.mag_size
	world.units["veylan"] = veylan

	# 9. Initialize RivalState
	world.rival.unit_id = "veylan"
	world.rival.stage = "OUTPOST_PREP"
	world.rival.stage_timer = 30.0
	world.rival.eta_seconds = 30.0
	world.rival.fate_power = 35
	world.rival.kills = 0
	world.rival.cache_claimed = false
	world.rival.rift_cleared = false
	world.rival.bounty_active = false
	var first_patrol: SimTypes.Unit = world.units.get("wastes_patrol_0", null)
	if first_patrol != null:
		world.rival.next_target_id = "wastes_patrol_0"
		world.rival.next_target_pos = first_patrol.pos
	else:
		world.rival.next_target_id = str(world.relic_cache.get("id", "hidden_relic_cache"))
		world.rival.next_target_pos = cache_pos
	world.rival.last_rumor_stage = "OUTPOST_PREP"

	# 10. Initial Foresight Board warning
	RivalAI.add_rumor(
		world,
		"Rival Sighting: Veylan Preparing",
		"Veylan, The Chosen is preparing at Cinderwatch perimeter to hunt the Scrap Wastes and seize the Hidden Relic Cache!",
		"foresight",
		rival_spawn,
		30.0,
		false
	)

	world.rng_state = rng.get_state()
	return world


static func setup_player_hero(
	world: SimTypes.WorldState,
	hero_name: String,
	aspect_id: String,
	weapon_id: String,
	data: DataRegistry,
	events: Array
) -> SimTypes.Unit:
	var clean_name: String = hero_name.strip_edges()
	if clean_name.is_empty():
		clean_name = "Cinder"

	var valid_aspect: String = aspect_id.strip_edges()
	if data != null and typeof(data.aspects) == TYPE_DICTIONARY and not data.aspects.is_empty():
		if not data.aspects.has(valid_aspect):
			if data.aspects.has("umbral_veil"):
				valid_aspect = "umbral_veil"
			else:
				var aspect_keys: Array = data.aspects.keys()
				aspect_keys.sort()
				valid_aspect = str(aspect_keys[0])
	elif valid_aspect not in ["umbral_veil", "crimson_conduit", "aegis_bulwark"]:
		valid_aspect = "umbral_veil"

	var valid_weapon: String = weapon_id.strip_edges()
	if valid_weapon not in ["monoblade", "rail_carbine", "essence_conduit"]:
		valid_weapon = "monoblade"

	var outpost_pos: Vector2 = SimTypes.arr_to_vec2(world.outpost.get("pos", [720.0, 2000.0]), Vector2(720.0, 2000.0))
	var spawn_pos: Vector2 = SimTypes.clamp_to_map(outpost_pos + Vector2(-40.0, 20.0), 48.0)

	var hero := SimTypes.Unit.new()
	hero.id = "hero_1"
	hero.name = clean_name
	hero.faction = "player"
	hero.archetype_id = "player_hero"
	hero.is_player_hero = true
	hero.is_elite = false
	hero.is_echo = false
	hero.is_rival = false
	hero.rank = "Dormant"
	hero.pos = spawn_pos
	hero.home_pos = spawn_pos
	hero.status = "ACTIVE"
	hero.in_outpost = true
	hero.init_default_limbs(1.0)
	hero.aspect_id = valid_aspect
	hero.flaw_id = _resolve_flaw_for_aspect(valid_aspect, data)

	# Aspect starting bonuses
	if valid_aspect == "crimson_conduit":
		hero.max_essence += 25.0
		hero.essence = hero.max_essence
	elif valid_aspect == "aegis_bulwark":
		for k in hero.limbs.keys():
			var ls: SimTypes.LimbState = hero.limbs[k]
			ls.max_hp = ls.max_hp * 1.15
			ls.hp = ls.max_hp
		hero.ward_shield = 15.0
		hero.essence = hero.max_essence
	else:
		hero.essence = hero.max_essence

	# Starting equipment
	if data != null:
		hero.weapon = data.make_item(world, valid_weapon, "Common")
		hero.armor = data.make_item(world, "scrap_vest", "Common")
		if hero.weapon != null:
			hero.ammo = hero.weapon.mag_size

	world.units["hero_1"] = hero
	world.squad_ids = ["hero_1"]
	world.started = true

	var welcome_msg: String = "Welcome to the Ash-Wastes, %s — a Fate-0 nobody. Outpace Veylan, The Chosen and seize your destiny." % clean_name
	events.append({
		"type": "toast",
		"text": welcome_msg,
		"message": welcome_msg,
		"color": "cyan",
		"urgent": false,
	})
	return hero


static func recruit_kaelen(world: SimTypes.WorldState, data: DataRegistry, events: Array) -> Dictionary:
	if bool(world.outpost.get("recruit_hired", false)):
		return {"ok": false, "reason": "Kaelen has already been recruited."}
	if world.squad_ids.size() >= SimTypes.MAX_SQUAD_M1:
		return {"ok": false, "reason": "Squad is already at capacity (%d)." % SimTypes.MAX_SQUAD_M1}

	var cost: int = int(world.outpost.get("recruit_cost", 45))
	var current_scrap: int = int(world.resources.get("scrap", 0))
	if current_scrap < cost:
		return {"ok": false, "reason": "Insufficient Scrap (%d/%d required)." % [current_scrap, cost]}

	world.resources["scrap"] = current_scrap - cost

	var outpost_pos: Vector2 = SimTypes.arr_to_vec2(world.outpost.get("pos", [720.0, 2000.0]), Vector2(720.0, 2000.0))
	var outpost_radius: float = float(world.outpost.get("radius", 260.0))
	var spawn_pos: Vector2 = SimTypes.clamp_to_map(outpost_pos + Vector2(20.0, 60.0), 48.0)
	if world.units.has("hero_1"):
		var hero: SimTypes.Unit = world.units["hero_1"]
		if hero.pos.distance_to(outpost_pos) <= outpost_radius:
			spawn_pos = SimTypes.clamp_to_map(hero.pos + Vector2(60.0, 40.0), 48.0)

	var uid: String = "kaelen" if not world.units.has("kaelen") else world.alloc_id("kaelen")
	var kaelen: SimTypes.Unit = _spawn_unit(world, data, "kaelen_recruit", uid, spawn_pos, "player")
	kaelen.id = uid
	kaelen.faction = "player"
	kaelen.is_player_hero = false
	kaelen.is_rival = false
	kaelen.home_pos = spawn_pos
	kaelen.status = "ACTIVE"
	kaelen.in_outpost = spawn_pos.distance_to(outpost_pos) <= outpost_radius
	if kaelen.name.is_empty() or kaelen.name == "Unit" or kaelen.name == "kaelen_recruit":
		kaelen.name = "Kaelen, Rust-Slinger"
	if kaelen.weapon != null and kaelen.weapon.mag_size > 0 and kaelen.ammo <= 0:
		kaelen.ammo = kaelen.weapon.mag_size

	world.units[uid] = kaelen
	world.squad_ids.append(uid)
	world.outpost["recruit_hired"] = true

	var recruit_msg: String = "%s joined your squad! (-%d Scrap)" % [kaelen.name, cost]
	events.append({
		"type": "toast",
		"text": recruit_msg,
		"message": recruit_msg,
		"color": "amber",
		"urgent": false,
	})
	return {"ok": true, "unit_id": uid}


static func _spawn_unit(
	world: SimTypes.WorldState,
	data: DataRegistry,
	archetype_id: String,
	custom_id: String,
	pos: Vector2,
	default_faction: String
) -> SimTypes.Unit:
	var u: SimTypes.Unit = null
	if data != null:
		u = data.make_unit_from_template(world, archetype_id, custom_id, pos)
	if u == null:
		u = SimTypes.Unit.new()
		u.id = custom_id
		u.name = archetype_id
		u.archetype_id = archetype_id
		u.faction = default_faction
		u.pos = pos
		u.home_pos = pos
		u.init_default_limbs(1.0)
	if u.id.is_empty():
		u.id = custom_id
	if u.faction.is_empty():
		u.faction = default_faction
	u.pos = SimTypes.clamp_to_map(pos, 24.0)
	return u


static func _to_vec2(val: Variant, fallback: Vector2) -> Vector2:
	if typeof(val) == TYPE_VECTOR2:
		return val
	if typeof(val) == TYPE_ARRAY:
		return SimTypes.arr_to_vec2(val, fallback)
	if typeof(val) == TYPE_DICTIONARY:
		if val.has("pos"):
			return SimTypes.arr_to_vec2(val["pos"], fallback)
		if val.has("center"):
			return SimTypes.arr_to_vec2(val["center"], fallback)
		if val.has("x") and val.has("y"):
			return Vector2(float(val["x"]), float(val["y"]))
	return fallback


static func _push_outside(pos: Vector2, center: Vector2, min_dist: float) -> Vector2:
	var delta: Vector2 = pos - center
	var dist: float = delta.length()
	if dist >= min_dist:
		return pos
	var dir: Vector2 = delta / dist if dist > 0.001 else Vector2(1.0, 0.0)
	return center + dir * min_dist


static func _extract_patrol_archetypes(p: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for key in ["units", "members", "archetypes", "enemies"]:
		if p.has(key) and typeof(p[key]) == TYPE_ARRAY:
			for entry in p[key]:
				if typeof(entry) == TYPE_STRING:
					out.append(entry)
				elif typeof(entry) == TYPE_DICTIONARY:
					var arch: String = str(entry.get("archetype_id", entry.get("archetype", entry.get("id", "scavenger"))))
					var cnt: int = maxi(1, int(entry.get("count", 1)))
					for _c in range(cnt):
						out.append(arch)
			if not out.is_empty():
				return out

	if p.has("leader") or p.has("escorts"):
		if p.has("leader"):
			out.append(str(p["leader"]))
		var esc: Variant = p.get("escorts", [])
		if typeof(esc) == TYPE_ARRAY:
			for e in esc:
				out.append(str(e))
		if not out.is_empty():
			return out

	if p.has("archetype_id") or p.has("archetype"):
		var arch: String = str(p.get("archetype_id", p.get("archetype", "scavenger")))
		var cnt: int = maxi(1, int(p.get("count", 1)))
		for _c in range(cnt):
			out.append(arch)
		return out

	out.append("scavenger")
	return out


static func _resolve_rival_spawn(tpl: Dictionary, outpost_pos: Vector2) -> Vector2:
	var fallback: Vector2 = outpost_pos + Vector2(200.0, -160.0)
	if tpl.has("rival_spawn"):
		return SimTypes.clamp_to_map(_to_vec2(tpl["rival_spawn"], fallback), 60.0)
	var rival_cfg: Variant = tpl.get("rival", {})
	if typeof(rival_cfg) == TYPE_DICTIONARY:
		if rival_cfg.has("spawn"):
			return SimTypes.clamp_to_map(_to_vec2(rival_cfg["spawn"], fallback), 60.0)
		if rival_cfg.has("pos"):
			return SimTypes.clamp_to_map(_to_vec2(rival_cfg["pos"], fallback), 60.0)
	return SimTypes.clamp_to_map(DEFAULT_RIVAL_SPAWN, 60.0)


static func _resolve_rival_archetype(tpl: Dictionary, data: DataRegistry) -> String:
	if tpl.has("rival_archetype"):
		return str(tpl["rival_archetype"])
	var rival_cfg: Variant = tpl.get("rival", {})
	if typeof(rival_cfg) == TYPE_DICTIONARY and rival_cfg.has("archetype_id"):
		return str(rival_cfg["archetype_id"])
	if data != null:
		for prop in ["unit_templates", "archetypes", "enemies", "units"]:
			var dict_val: Variant = data.get(prop)
			if typeof(dict_val) == TYPE_DICTIONARY:
				for candidate in ["veylan", "veylan_rival", "rival_veylan", "veylan_chosen"]:
					if dict_val.has(candidate):
						return candidate
	return "veylan"


static func _resolve_flaw_for_aspect(aspect_id: String, data: DataRegistry) -> String:
	var fallback: String = "ash_blind"
	match aspect_id:
		"umbral_veil":
			fallback = "ash_blind"
		"crimson_conduit":
			fallback = "glass_pulse"
		"aegis_bulwark":
			fallback = "iron_oath"
	if data != null and typeof(data.aspects) == TYPE_DICTIONARY and data.aspects.has(aspect_id):
		var adef: Variant = data.aspects[aspect_id]
		if typeof(adef) == TYPE_DICTIONARY:
			var f: String = str(adef.get("flaw_id", ""))
			if not f.is_empty():
				return f
		elif adef != null:
			var fval: Variant = adef.get("flaw_id")
			if fval != null and str(fval) != "":
				return str(fval)
	return fallback
