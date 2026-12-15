extends SceneTree

## Comprehensive Headless Simulation Test Suite for ASH & FATE (Milestone 1).
## Covers all 10 required behavioral, invariant, determinism, and 5,000-tick fuzz soak suites.

var _failures: Array[String] = []


func _initialize() -> void:
	_run_all()
	if not _failures.is_empty():
		for f in _failures:
			printerr("TEST FAIL: ", f)
		printerr("SIM TEST SUITE FAILED (%d failures)" % _failures.size())
		quit(1)
		return
	print("ALL 10 SIMULATION TEST SUITES PASSED!")
	quit(0)


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)


func _assert_invariants(sim: Simulation, label: String) -> void:
	var errs: Array[String] = sim.check_invariants()
	if not errs.is_empty():
		_failures.append("%s invariants: %s" % [label, "; ".join(errs)])


func _run_all() -> void:
	_test_01_fixed_seed_determinism()
	_test_02_limb_damage_impairment_ko_bleed_heal()
	_test_03_weapons_and_spells()
	_test_04_aspect_flaw_enforcement()
	_test_05_forge_mythic_ego_and_underdog_power()
	_test_06_echo_drop_and_binding_cap()
	_test_07_rival_interception_both_outcomes()
	_test_08_minor_rift_trial_and_awakening()
	_test_09_json_save_load_roundtrip()
	_test_10_fuzz_soak_5000_ticks()


func _test_01_fixed_seed_determinism() -> void:
	var s1 := Simulation.new()
	var s2 := Simulation.new()
	s1.new_game(4242)
	s2.new_game(4242)

	var create_cmd := {"type": "create_character", "name": "Kael", "aspect_id": "umbral_veil", "weapon_id": "monoblade"}
	s1.apply_command(create_cmd)
	s2.apply_command(create_cmd)

	for i in range(600):
		if i == 20:
			var move_cmd := {"type": "move_unit", "unit_ids": ["hero_1"], "target_pos": [1460.0, 1840.0], "queue": false}
			s1.apply_command(move_cmd)
			s2.apply_command(move_cmd)
		if i == 150:
			var sp_cmd := {"type": "cast_spell", "unit_id": "hero_1", "spell_id": "arc_lance", "target_pos": [1600.0, 1840.0]}
			s1.apply_command(sp_cmd)
			s2.apply_command(sp_cmd)
		s1.step_tick()
		s2.step_tick()

	var j1: String = s1.save_to_json()
	var j2: String = s2.save_to_json()
	_assert(j1 == j2, "Test 1: Fixed-seed 600-tick runs diverged")
	_assert_invariants(s1, "Test 1")
	print("[PASS] 01_fixed_seed_determinism (600 ticks byte-identical)")


func _test_02_limb_damage_impairment_ko_bleed_heal() -> void:
	var sim := Simulation.new()
	sim.new_game(101)
	sim.apply_command({"type": "create_character", "name": "Bryn", "aspect_id": "umbral_veil", "weapon_id": "monoblade"})
	var hero: SimTypes.Unit = sim.world.units["hero_1"]

	var base_spd: float = LimbSystem.effective_move_speed(hero)
	var base_atk: float = LimbSystem.effective_attack_mult(hero)

	# Cripple one leg -> speed drops
	var leg_res := LimbSystem.apply_damage(sim.world, hero, 200.0, 0.95, 0.0, "left_leg", sim.rng, sim.data, sim.events_this_tick)
	_assert(bool(leg_res.get("crippled", false)), "Test 2: left_leg should be crippled")
	_assert(hero.status == "ACTIVE", "Test 2: crippled leg must NOT KO or kill unit")
	var crippled_leg_spd: float = LimbSystem.effective_move_speed(hero)
	_assert(crippled_leg_spd < base_spd * 0.75, "Test 2: crippled leg must reduce move speed")

	# Cripple one arm -> attack multiplier drops
	var arm_res := LimbSystem.apply_damage(sim.world, hero, 200.0, 0.95, 0.0, "right_arm", sim.rng, sim.data, sim.events_this_tick)
	_assert(bool(arm_res.get("crippled", false)), "Test 2: right_arm should be crippled")
	_assert(LimbSystem.effective_attack_mult(hero) < base_atk * 0.85, "Test 2: crippled arm must reduce attack mult")

	# Vital damage just past 0 -> KO, NOT instant death!
	hero.limbs["chest"].hp = 12.0
	LimbSystem.apply_damage(sim.world, hero, 25.0, 0.95, 4.0, "chest", sim.rng, sim.data, sim.events_this_tick)
	_assert(hero.status == "KO", "Test 2: vital HP <= 0 should trigger KO, not instant death (got %s)" % hero.status)
	_assert(hero.limbs["chest"].bleed_rate > 0.0, "Test 2: chest should be bleeding")

	# Outpost medical heal stops bleed and restores hero to ACTIVE
	hero.pos = Vector2(720.0, 2000.0)
	for _t in range(400):
		sim.step_tick()
		if hero.status == "ACTIVE" and hero.limbs["chest"].bleed_rate == 0.0:
			break
	_assert(hero.status == "ACTIVE", "Test 2: Outpost should heal KO hero back to ACTIVE")
	_assert(hero.limbs["chest"].bleed_rate == 0.0, "Test 2: Outpost should clot all bleeding")

	# Bleedout outside Outpost -> fatal vital reaches <= -0.75 * max_hp -> DEAD
	var dummy := sim.data.make_unit_from_template(sim.world, "ash_scavenger", "test_bleed_dummy", Vector2(2200.0, 2200.0))
	sim.world.units[dummy.id] = dummy
	dummy.limbs["chest"].hp = -dummy.limbs["chest"].max_hp * 0.68
	dummy.limbs["chest"].bleed_rate = 10.0
	dummy.status = "KO"
	dummy.ko_timer = 14.0
	for _t in range(60):
		sim.step_tick()
		if dummy.status == "DEAD":
			break
	_assert(dummy.status == "DEAD", "Test 2: severe unhealed bleed past -75% vital should transition KO -> DEAD")
	_assert_invariants(sim, "Test 2")
	print("[PASS] 02_limb_damage_impairment_ko_bleed_heal")


func _test_03_weapons_and_spells() -> void:
	var sim := Simulation.new()
	sim.new_game(202)
	sim.apply_command({"type": "create_character", "name": "Sable", "aspect_id": "crimson_conduit", "weapon_id": "rail_carbine"})
	var hero: SimTypes.Unit = sim.world.units["hero_1"]
	hero.pos = Vector2(1800.0, 1800.0)
	hero.in_outpost = false

	# Spawn targets in range
	var e1 := sim.data.make_unit_from_template(sim.world, "ash_scavenger", "t3_e1", Vector2(1980.0, 1800.0))
	var e2 := sim.data.make_unit_from_template(sim.world, "rail_raider", "t3_e2", Vector2(2060.0, 1800.0))
	sim.world.units[e1.id] = e1
	sim.world.units[e2.id] = e2

	# 1. Rail-Carbine shots & reload
	var initial_ammo: int = hero.ammo
	_assert(initial_ammo == 6, "Test 3: Rail-Carbine should start with mag_size=6")
	sim.apply_command({"type": "attack_target", "unit_ids": ["hero_1"], "target_id": e1.id})
	var saw_projectile: bool = false
	for _i in range(40):
		sim.step_tick()
		if not sim.world.projectiles.is_empty():
			saw_projectile = true
	_assert(saw_projectile, "Test 3: Rail-Carbine should fire projectiles")
	_assert(hero.ammo < initial_ammo or hero.reload_timer > 0.0, "Test 3: Rail-Carbine should consume ammo")

	# Force ammo = 0 and verify reload restores mag
	hero.ammo = 0
	hero.attack_timer = 0.0
	for _i in range(50):
		sim.step_tick()
		if hero.ammo == 6:
			break
	_assert(hero.ammo == 6, "Test 3: Rail-Carbine should reload back to 6")

	# 2. Arc Lance piercing line beam hits both lined-up enemies
	e1.status = "ACTIVE"
	e1.limbs["chest"].hp = e1.limbs["chest"].max_hp
	e1.pos = Vector2(1920.0, 1800.0)
	e2.status = "ACTIVE"
	e2.limbs["chest"].hp = e2.limbs["chest"].max_hp
	e2.pos = Vector2(2040.0, 1800.0)
	var hp1_before: float = e1.total_hp()
	var hp2_before: float = e2.total_hp()
	var arc_res := sim.apply_command({"type": "cast_spell", "unit_id": "hero_1", "spell_id": "arc_lance", "target_pos": [2100.0, 1800.0]})
	_assert(bool(arc_res.get("ok", false)), "Test 3: Arc Lance cast failed: %s" % str(arc_res))
	_assert(int(arc_res.get("hits", 0)) >= 2, "Test 3: Arc Lance should pierce both targets (hits=%s)" % str(arc_res.get("hits", 0)))
	_assert(e1.total_hp() < hp1_before and e2.total_hp() < hp2_before, "Test 3: Arc Lance should damage both pierced enemies")

	# 3. Shadow Step dash + ambush
	var old_pos: Vector2 = hero.pos
	var dash_res := sim.apply_command({"type": "cast_spell", "unit_id": "hero_1", "spell_id": "shadow_step", "target_pos": [old_pos.x, old_pos.y - 260.0]})
	_assert(bool(dash_res.get("ok", false)), "Test 3: Shadow Step cast failed")
	_assert(hero.pos.distance_to(old_pos) > 200.0, "Test 3: Shadow Step should displace caster")
	_assert(hero.ambush_timer > 0.0, "Test 3: Shadow Step should set ambush_timer")

	# 4. Siphon Ward shield + AoE drain
	e1.pos = hero.pos + Vector2(80.0, 0.0)
	var ward_res := sim.apply_command({"type": "cast_spell", "unit_id": "hero_1", "spell_id": "siphon_ward", "target_pos": [hero.pos.x, hero.pos.y]})
	_assert(bool(ward_res.get("ok", false)), "Test 3: Siphon Ward cast failed")
	_assert(hero.ward_shield > 20.0, "Test 3: Siphon Ward should grant shield")

	# 5. Monoblade bleed & Conduit weapon test
	var mono := sim.data.make_item(sim.world, "monoblade", "Common")
	sim.world.inventory.append(mono)
	sim.apply_command({"type": "equip_item", "unit_id": "hero_1", "item_id": mono.id})
	e1.pos = hero.pos + Vector2(36.0, 0.0)
	e1.status = "ACTIVE"
	for lk in e1.limbs.keys():
		e1.limbs[lk].bleed_rate = 0.0
	hero.attack_timer = 0.0
	CombatSystem._try_melee_attack(sim.world, hero, e1, sim.rng, sim.data, sim.events_this_tick)
	var any_bleed: bool = false
	for lk in e1.limbs.keys():
		if e1.limbs[lk].bleed_rate > 0.0:
			any_bleed = true
	_assert(any_bleed, "Test 3: Monoblade melee hit should apply bleed")

	var cond := sim.data.make_item(sim.world, "essence_conduit", "Common")
	sim.world.inventory.append(cond)
	sim.apply_command({"type": "equip_item", "unit_id": "hero_1", "item_id": cond.id})
	_assert(AspectFlawSystem.get_spell_power_mult(hero, sim.data) > 1.35, "Test 3: Essence Conduit should amplify spell power")
	_assert_invariants(sim, "Test 3")
	print("[PASS] 03_weapons_and_spells")


func _test_04_aspect_flaw_enforcement() -> void:
	# 1. Ash-Blind (umbral_veil): shorter sight outside shadows, higher regen inside shadows
	var sim_a := Simulation.new()
	sim_a.new_game(303)
	sim_a.apply_command({"type": "create_character", "name": "Umbra", "aspect_id": "umbral_veil", "weapon_id": "monoblade"})
	var u_a: SimTypes.Unit = sim_a.world.units["hero_1"]
	u_a.pos = Vector2(1600.0, 1800.0) # open sun
	AspectFlawSystem.update_unit_environment(sim_a.world, u_a, sim_a.data)
	var sight_open: float = AspectFlawSystem.get_sight_range(u_a, sim_a.data)
	var regen_open: float = AspectFlawSystem.get_regen_multiplier(u_a, sim_a.data)
	var sz_pos: Vector2 = SimTypes.arr_to_vec2(sim_a.world.shadow_zones[0]["pos"])
	u_a.pos = sz_pos
	AspectFlawSystem.update_unit_environment(sim_a.world, u_a, sim_a.data)
	var sight_sh: float = AspectFlawSystem.get_sight_range(u_a, sim_a.data)
	var regen_sh: float = AspectFlawSystem.get_regen_multiplier(u_a, sim_a.data)
	_assert(sight_open < sight_sh * 0.75, "Test 4: Ash-Blind must reduce sight outside shadows")
	_assert(regen_sh >= regen_open * 1.5, "Test 4: Ash-Blind must boost regen inside shadows")

	# 2. Glass Pulse (crimson_conduit): +35% spell mult & chest self-dmg + bleed per cast
	var sim_g := Simulation.new()
	sim_g.new_game(304)
	sim_g.apply_command({"type": "create_character", "name": "Vesper", "aspect_id": "crimson_conduit", "weapon_id": "essence_conduit"})
	var u_g: SimTypes.Unit = sim_g.world.units["hero_1"]
	u_g.pos = Vector2(1800.0, 1800.0)
	u_g.in_outpost = false
	var chest_before: float = u_g.limbs["chest"].hp
	var sp_mult: float = AspectFlawSystem.get_spell_power_mult(u_g, sim_g.data)
	_assert(sp_mult >= 1.60, "Test 4: Glass Pulse + Conduit should boost spell power >= 1.60x (got %.2f)" % sp_mult)
	sim_g.apply_command({"type": "cast_spell", "unit_id": "hero_1", "spell_id": "siphon_ward", "target_pos": [1800.0, 1800.0]})
	_assert(u_g.limbs["chest"].hp < chest_before, "Test 4: Glass Pulse must damage chest on spell cast")
	_assert(u_g.limbs["chest"].bleed_rate > 0.5, "Test 4: Glass Pulse must inflict minor bleed on chest")

	# 3. Iron Oath (aegis_bulwark): +25% defense & blocks retreat below 40% vital HP while ally KO
	var sim_i := Simulation.new()
	sim_i.new_game(305)
	sim_i.apply_command({"type": "create_character", "name": "Bastion", "aspect_id": "aegis_bulwark", "weapon_id": "monoblade"})
	var u_i: SimTypes.Unit = sim_i.world.units["hero_1"]
	_assert(is_equal_approx(AspectFlawSystem.get_damage_taken_mult(u_i, sim_i.data), 0.75), "Test 4: Iron Oath must grant 0.75x damage taken")
	u_i.pos = Vector2(1800.0, 1800.0)
	var ally := sim_i.data.make_unit_from_template(sim_i.world, "kaelen_recruit", "kaelen_ko", Vector2(1840.0, 1800.0))
	ally.faction = "player"
	ally.status = "KO"
	sim_i.world.units[ally.id] = ally
	sim_i.world.squad_ids.append(ally.id)
	var hostile := sim_i.data.make_unit_from_template(sim_i.world, "ash_scavenger", "threat_1", Vector2(1940.0, 1800.0))
	sim_i.world.units[hostile.id] = hostile
	u_i.limbs["chest"].hp = u_i.limbs["chest"].max_hp * 0.30
	AspectFlawSystem.update_unit_environment(sim_i.world, u_i, sim_i.data)
	_assert(u_i.flee_locked, "Test 4: Iron Oath must set flee_locked below 40% vital HP with KO ally nearby")
	var retreat_res := sim_i.apply_command({"type": "move_unit", "unit_ids": ["hero_1"], "target_pos": [1200.0, 1800.0]})
	_assert(not bool(retreat_res.get("ok", true)), "Test 4: Iron Oath must reject retreat away from nearby threat")
	var advance_res := sim_i.apply_command({"type": "move_unit", "unit_ids": ["hero_1"], "target_pos": [1910.0, 1800.0]})
	_assert(bool(advance_res.get("ok", false)), "Test 4: Iron Oath should allow advancing toward threat")
	_assert_invariants(sim_i, "Test 4")
	print("[PASS] 04_aspect_flaw_enforcement")


func _test_05_forge_mythic_ego_and_underdog_power() -> void:
	var sim := Simulation.new()
	sim.new_game(404)
	sim.apply_command({"type": "create_character", "name": "Forger", "aspect_id": "aegis_bulwark", "weapon_id": "monoblade"})
	var hero: SimTypes.Unit = sim.world.units["hero_1"]

	# Give ample resources and test Smithing + Strength gains + Rare+ naming + Mythic Ego chase
	sim.world.resources["scrap"] = 500
	sim.world.resources["alloys"] = 100
	sim.world.resources["essence_shards"] = 200
	sim.world.resources["rift_cores"] = 5

	var smith_before: float = hero.stats["smithing"]
	var str_before: float = hero.stats["strength"]

	# Standard crafts raise smithing & strength
	for _i in range(6):
		var cr := sim.apply_command({
			"type": "forge_craft",
			"crafter_id": "hero_1",
			"recipe_id": "craft_monoblade",
			"use_rift_core": false,
			"custom_name": "Ashcleaver"
		})
		_assert(bool(cr.get("ok", false)), "Test 5: basic craft failed: %s" % str(cr))
	_assert(hero.stats["smithing"] > smith_before + 10.0, "Test 5: forging must raise Smithing XP")
	_assert(hero.stats["strength"] > str_before + 2.0, "Test 5: forging must raise Strength")

	# Raise Smithing to 30 to reflect veteran smith and craft with Rift Core until Mythic + Ego appears
	hero.stats["smithing"] = 30.0
	var mythic_blade: SimTypes.ItemInstance = null
	var ego_found: bool = false
	for idx in range(5):
		var mr := sim.apply_command({
			"type": "forge_craft",
			"crafter_id": "hero_1",
			"recipe_id": "craft_rift_monoblade",
			"use_rift_core": true,
			"custom_name": "Sun-Severer %d" % idx
		})
		_assert(bool(mr.get("ok", false)), "Test 5: Rift Core craft failed")
		var it: SimTypes.ItemInstance = mr["item"]
		_assert(SimTypes.rarity_index(it.rarity) >= 3, "Test 5: Rift Core craft must guarantee Epic+ rarity")
		_assert(it.custom_named and it.name == ("Sun-Severer %d" % idx), "Test 5: Rare+ custom name must apply")
		if it.rarity == "Mythic":
			mythic_blade = it
		if it.ego_id != "":
			ego_found = true
	_assert(mythic_blade != null, "Test 5: Rift Core + Smithing 30 should produce Mythic within 5 rolls")
	_assert(ego_found, "Test 5: Rift Core crafts should awaken an Ego")

	# Under-ranked (Dormant) hero in Mythic gear + Rift Carapace + Relic defeats Awakened enemy!
	sim.apply_command({"type": "equip_item", "unit_ids": [], "unit_id": "hero_1", "item_id": mythic_blade.id})
	var myth_armor_res := sim.apply_command({"type": "forge_craft", "crafter_id": "hero_1", "recipe_id": "craft_ash_plate", "use_rift_core": true, "custom_name": "Starforged Plate"})
	if bool(myth_armor_res.get("ok", false)):
		sim.apply_command({"type": "equip_item", "unit_id": "hero_1", "item_id": myth_armor_res["item"].id})
	if mythic_blade.rune_slots > 0:
		var sock := sim.apply_command({"type": "socket_rune", "item_id": mythic_blade.id, "rune_id": "ember_weave"})
		_assert(bool(sock.get("ok", false)), "Test 5: socketing rune should succeed")

	_assert(hero.rank == "Dormant", "Test 5: hero must still be Dormant")
	hero.pos = Vector2(2000.0, 2000.0)
	hero.in_outpost = false
	var boss := sim.data.make_unit_from_template(sim.world, "hollow_warden_boss", "test_awakened_boss", Vector2(2042.0, 2000.0))
	sim.world.units[boss.id] = boss
	sim.apply_command({"type": "attack_target", "unit_ids": ["hero_1"], "target_id": boss.id})
	for _t in range(250):
		sim.step_tick()
		if boss.status != "ACTIVE":
			break
	_assert(boss.status != "ACTIVE", "Test 5: Dormant underdog in Mythic gear must defeat Awakened Hollow Warden")
	_assert(hero.status == "ACTIVE", "Test 5: Dormant underdog in Mythic gear should survive the duel")
	_assert_invariants(sim, "Test 5")
	print("[PASS] 05_forge_mythic_ego_and_underdog_power")


func _test_06_echo_drop_and_binding_cap() -> void:
	var sim := Simulation.new()
	sim.new_game(505)
	sim.apply_command({"type": "create_character", "name": "Binder", "aspect_id": "umbral_veil", "weapon_id": "monoblade"})
	var hero: SimTypes.Unit = sim.world.units["hero_1"]

	# Spawn elite near hero and force Echo drop on defeat
	var elite := sim.data.make_unit_from_template(sim.world, "wastes_stalker_elite", "test_elite_echo", Vector2(1800.0, 1800.0))
	elite.echo_drop_chance = 1.0
	sim.world.units[elite.id] = elite
	hero.pos = Vector2(1760.0, 1800.0)
	LimbSystem.apply_damage(sim.world, elite, 600.0, 0.95, 0.0, "chest", sim.rng, sim.data, sim.events_this_tick)
	sim._process_post_combat_events()
	_assert(sim.world.echo_drops.size() == 1, "Test 6: Defeating 100%-chance elite should spawn 1 Echo drop")

	var echo_id: String = str(sim.world.echo_drops[0]["id"])
	var bind_res := sim.apply_command({"type": "bind_echo", "unit_id": "hero_1", "echo_id": echo_id})
	_assert(bool(bind_res.get("ok", false)), "Test 6: binding nearby Echo should succeed: %s" % str(bind_res))
	_assert(sim.world.squad_ids.size() == 2, "Test 6: squad size should become 2 after binding Echo")

	# Recruit Kaelen -> squad size 3 (MAX_SQUAD_M1)
	sim.world.resources["scrap"] = 100
	var rec_res := sim.apply_command({"type": "recruit_unit"})
	_assert(bool(rec_res.get("ok", false)), "Test 6: Kaelen recruitment should succeed")
	_assert(sim.world.squad_ids.size() == 3, "Test 6: squad size should be 3")

	# 2nd Echo cannot exceed MAX_SQUAD_M1 (3)
	var elite2 := sim.data.make_unit_from_template(sim.world, "relic_warden_elite", "test_elite_echo_2", Vector2(1790.0, 1800.0))
	elite2.echo_drop_chance = 1.0
	sim.world.units[elite2.id] = elite2
	EchoSystem.try_spawn_echo_drop(sim.world, elite2, true, sim.rng, sim.events_this_tick)
	var echo2_id: String = str(sim.world.echo_drops[1]["id"])
	var cap_res := sim.apply_command({"type": "bind_echo", "unit_id": "hero_1", "echo_id": echo2_id})
	_assert(not bool(cap_res.get("ok", true)), "Test 6: binding 4th squad member must fail due to MAX_SQUAD_M1=3")
	_assert_invariants(sim, "Test 6")
	print("[PASS] 06_echo_drop_and_binding_cap")


func _test_07_rival_interception_both_outcomes() -> void:
	# Outcome A: Player steals Hidden Relic Cache before Veylan -> Fate + Title + Hostile Pursuit -> Defeat Veylan
	var sim_p := Simulation.new()
	sim_p.new_game(606)
	sim_p.apply_command({"type": "create_character", "name": "Interceptor", "aspect_id": "umbral_veil", "weapon_id": "monoblade"})
	var hero_p: SimTypes.Unit = sim_p.world.units["hero_1"]
	var cache_pos: Vector2 = SimTypes.arr_to_vec2(sim_p.world.relic_cache["pos"])
	hero_p.pos = cache_pos + Vector2(-40.0, 0.0)
	sim_p.apply_command({"type": "interact_object", "unit_id": "hero_1", "kind": "claim_cache", "target_pos": [cache_pos.x, cache_pos.y]})
	for _t in range(10):
		sim_p.step_tick()
		if bool(sim_p.world.relic_cache.get("claimed", false)):
			break
	_assert(bool(sim_p.world.relic_cache.get("claimed", false)), "Test 7A: player should claim Hidden Relic Cache")
	_assert(str(sim_p.world.relic_cache.get("claimed_by", "")) == "player", "Test 7A: claimed_by must be player")
	_assert(sim_p.world.player_fate >= 35, "Test 7A: claiming cache must grant +35 Fate")
	_assert(sim_p.world.titles.has("Thief of Tomorrow"), "Test 7A: must unlock Thief of Tomorrow")
	_assert(sim_p.world.rival.stage == "HOSTILE_PURSUIT" and sim_p.world.rival.bounty_active, "Test 7A: Veylan must enter HOSTILE_PURSUIT")

	# Defeating Veylan usurps Fate
	var veylan_p: SimTypes.Unit = sim_p.world.units["veylan"]
	LimbSystem.apply_damage(sim_p.world, veylan_p, 1600.0, 0.95, 0.0, "chest", sim_p.rng, sim_p.data, sim_p.events_this_tick, false, "hero_1")
	sim_p.step_tick()
	_assert(sim_p.world.fate_usurped, "Test 7A: defeating Veylan must set fate_usurped = true")
	_assert(sim_p.world.titles.has("Usurper of the Chosen"), "Test 7A: must unlock Usurper of the Chosen")
	_assert_invariants(sim_p, "Test 7A")

	# Outcome B: Player stays idle at Outpost -> Veylan hunts patrol, claims cache, and marches to Rift
	var sim_r := Simulation.new()
	sim_r.new_game(606)
	sim_r.apply_command({"type": "create_character", "name": "Bystander", "aspect_id": "aegis_bulwark", "weapon_id": "monoblade"})
	var saw_hunt: bool = false
	var saw_march_cache: bool = false
	var saw_rival_claimed: bool = false
	var saw_march_rift: bool = false
	# Simulate up to 6,000 ticks (300s) for Veylan to complete Outpost -> Patrol -> Cache -> Rift march
	for _t in range(6000):
		sim_r.step_tick()
		match sim_r.world.rival.stage:
			"HUNT_PATROL":
				saw_hunt = true
			"MARCH_CACHE":
				saw_march_cache = true
			"MARCH_RIFT", "ATTEMPT_RIFT":
				if sim_r.world.rival.cache_claimed:
					saw_rival_claimed = true
				if sim_r.world.rival.stage == "MARCH_RIFT":
					saw_march_rift = true
		if saw_rival_claimed and saw_march_rift and sim_r.world.rival.rift_cleared:
			break
	_assert(saw_hunt, "Test 7B: Veylan should progress into HUNT_PATROL")
	_assert(saw_march_cache, "Test 7B: Veylan should progress into MARCH_CACHE")
	_assert(saw_rival_claimed and str(sim_r.world.relic_cache.get("claimed_by", "")) == "veylan", "Test 7B: Veylan must claim the Relic Cache when uncontested")
	_assert(saw_march_rift, "Test 7B: Veylan must march toward Minor Rift Gate after claiming cache")
	_assert_invariants(sim_r, "Test 7B")
	print("[PASS] 07_rival_interception_both_outcomes")


func _test_08_minor_rift_trial_and_awakening() -> void:
	var sim := Simulation.new()
	sim.new_game(707)
	sim.apply_command({"type": "create_character", "name": "Trialist", "aspect_id": "aegis_bulwark", "weapon_id": "monoblade"})
	var hero: SimTypes.Unit = sim.world.units["hero_1"]
	var gate_pos: Vector2 = SimTypes.arr_to_vec2(sim.world.rift_gate["pos"])
	hero.pos = gate_pos + Vector2(-45.0, 0.0)
	_assert(hero.rank == "Dormant", "Test 8: hero starts Dormant")

	var start_res := sim.apply_command({"type": "start_rift", "unit_id": "hero_1"})
	_assert(bool(start_res.get("ok", false)), "Test 8: start_rift failed: %s" % str(start_res))
	_assert(str(sim.world.rift_gate.get("state", "")) == "ACTIVE", "Test 8: Rift Gate should be ACTIVE")
	_assert(int(sim.world.rift_gate.get("wave", 0)) == 1, "Test 8: Rift Gate starts at Wave 1")

	# Clear Wave 1 enemies
	for eid in sim.world.rift_gate["wave_enemy_ids"]:
		var u: SimTypes.Unit = sim.world.units[str(eid)]
		LimbSystem.apply_damage(sim.world, u, 500.0, 0.95, 0.0, "chest", sim.rng, sim.data, sim.events_this_tick)
	sim.step_tick()
	_assert(int(sim.world.rift_gate.get("wave", 0)) == 2, "Test 8: Clearing Wave 1 must spawn Wave 2 (Hollow Warden)")

	# Clear Wave 2 enemies
	for eid in sim.world.rift_gate["wave_enemy_ids"]:
		var u: SimTypes.Unit = sim.world.units[str(eid)]
		LimbSystem.apply_damage(sim.world, u, 900.0, 0.95, 0.0, "chest", sim.rng, sim.data, sim.events_this_tick)
	sim.step_tick()

	_assert(str(sim.world.rift_gate.get("state", "")) == "CLEARED", "Test 8: Rift Gate must become CLEARED")
	_assert(hero.rank == "Awakened", "Test 8: Surviving squadmates must promote Dormant -> Awakened")
	_assert(int(sim.world.resources.get("rift_cores", 0)) >= 1, "Test 8: Clearing Rift must award a Rift Core")
	_assert(sim.world.echo_drops.size() >= 1, "Test 8: First Rift clear must spawn guaranteed Hollow Warden Echo drop")
	_assert_invariants(sim, "Test 8")
	print("[PASS] 08_minor_rift_trial_and_awakening")


func _test_09_json_save_load_roundtrip() -> void:
	var sim1 := Simulation.new()
	sim1.new_game(808)
	sim1.apply_command({"type": "create_character", "name": "Chronos", "aspect_id": "crimson_conduit", "weapon_id": "rail_carbine"})
	sim1.world.resources["scrap"] = 200
	sim1.world.resources["alloys"] = 40
	sim1.world.resources["essence_shards"] = 80
	sim1.world.resources["rift_cores"] = 1
	sim1.apply_command({"type": "forge_craft", "crafter_id": "hero_1", "recipe_id": "craft_monoblade", "use_rift_core": true, "custom_name": "SaveBlade"})
	sim1.apply_command({"type": "move_unit", "unit_ids": ["hero_1"], "target_pos": [1460.0, 1840.0]})
	for _t in range(180):
		sim1.step_tick()

	var saved_json: String = sim1.save_to_json()
	var sim2 := Simulation.new()
	var ok_load: bool = sim2.load_from_json(saved_json)
	_assert(ok_load, "Test 9: load_from_json must succeed")
	var reloaded_json: String = sim2.save_to_json()
	_assert(saved_json == reloaded_json, "Test 9: Immediate JSON round-trip differs")

	# Advance both 300 ticks post-load and compare byte-identical output
	for t in range(300):
		if t == 40:
			var sp := {"type": "cast_spell", "unit_id": "hero_1", "spell_id": "shadow_step", "target_pos": [1700.0, 1750.0]}
			sim1.apply_command(sp)
			sim2.apply_command(sp)
		sim1.step_tick()
		sim2.step_tick()

	_assert(sim1.save_to_json() == sim2.save_to_json(), "Test 9: Post-load 300-tick continuation diverged")
	_assert_invariants(sim2, "Test 9")
	print("[PASS] 09_json_save_load_roundtrip (immediate + 300-tick post-load byte-identical)")


func _test_10_fuzz_soak_5000_ticks() -> void:
	var sim := Simulation.new()
	sim.new_game(9090)
	sim.apply_command({"type": "create_character", "name": "Fuzzer", "aspect_id": "umbral_veil", "weapon_id": "essence_conduit"})
	sim.world.resources["scrap"] = 600
	sim.world.resources["alloys"] = 120
	sim.world.resources["essence_shards"] = 300
	sim.world.resources["rift_cores"] = 4

	var fuzz_rng := SimRng.new(77777)
	for tick in range(5000):
		if tick % 25 == 0:
			var roll: int = fuzz_rng.range_int(0, 8)
			match roll:
				0:
					sim.apply_command({"type": "move_unit", "unit_ids": ["hero_1"], "target_pos": [fuzz_rng.range_float(-200.0, 4200.0), fuzz_rng.range_float(-200.0, 4200.0)], "queue": fuzz_rng.chance(0.3)})
				1:
					var sp_names := ["shadow_step", "arc_lance", "siphon_ward", "nonexistent_spell"]
					var sid: String = sp_names[fuzz_rng.range_int(0, sp_names.size() - 1)]
					sim.apply_command({"type": "cast_spell", "unit_id": "hero_1", "spell_id": sid, "target_pos": [fuzz_rng.range_float(0.0, 4000.0), fuzz_rng.range_float(0.0, 4000.0)]})
				2:
					sim.apply_command({"type": "forge_craft", "crafter_id": "hero_1", "recipe_id": "craft_rail_carbine", "use_rift_core": fuzz_rng.chance(0.25), "custom_name": "FuzzGun"})
				3:
					sim.apply_command({"type": "recruit_unit"})
				4:
					sim.apply_command({"type": "set_speed", "speed": [1, 2, 4, 99][fuzz_rng.range_int(0, 3)]})
				5:
					# Deliberate malformed / NaN boundary command: must be rejected cleanly without corrupting state
					sim.apply_command({"type": "move_unit", "unit_ids": ["hero_1"], "target_pos": [NAN, INF]})
					sim.apply_command({"type": "unknown_cmd", "junk": 123})
				6:
					sim.apply_command({"type": "interact_object", "unit_id": "hero_1", "kind": "salvage", "target_id": "salvage_outpost_north"})
				7:
					sim.apply_command({"type": "trade_action", "action": "buy_alloys"})
				_:
					var unit_keys: Array = sim.world.units.keys()
					unit_keys.sort()
					var tid: String = str(unit_keys[fuzz_rng.range_int(0, unit_keys.size() - 1)])
					sim.apply_command({"type": "attack_target", "unit_ids": ["hero_1"], "target_id": tid})
		sim.step_tick()
		if tick % 250 == 0:
			_assert_invariants(sim, "Test 10 tick %d" % tick)

	_assert_invariants(sim, "Test 10 final")
	print("[PASS] 10_fuzz_soak_5000_ticks (tick=%d, invariants clean)" % sim.world.tick)
