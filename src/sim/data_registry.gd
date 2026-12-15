class_name DataRegistry
extends RefCounted

## Headless JSON data registry and entity/item factory for ASH & FATE.
## Strictly deterministic and pure: zero scene tree, rendering, input, or global RNG usage.

var loaded: bool = false
var load_errors: Array[String] = []

var weapons: Dictionary = {}
var armor: Dictionary = {}
var spells: Dictionary = {}
var aspects: Dictionary = {}
var flaws: Dictionary = {}
var affixes: Array[SimTypes.AffixDef] = []
var affixes_by_id: Dictionary = {}
var runes: Dictionary = {}
var egos: Dictionary = {}
var recipes: Dictionary = {}
var recipe_order: Array[String] = []
var enemies: Dictionary = {}
var world_template: Dictionary = {}


func clear() -> void:
	loaded = false
	load_errors.clear()
	weapons.clear()
	armor.clear()
	spells.clear()
	aspects.clear()
	flaws.clear()
	affixes.clear()
	affixes_by_id.clear()
	runes.clear()
	egos.clear()
	recipes.clear()
	recipe_order.clear()
	enemies.clear()
	world_template.clear()


func get_errors() -> Array[String]:
	return load_errors.duplicate()


func load_all(base_dir: String = "res://src/data") -> bool:
	clear()

	var raw_weapons: Variant = _load_json_dict(base_dir.path_join("weapons.json"), "weapons")
	var raw_armor: Variant = _load_json_dict(base_dir.path_join("armor.json"), "armor")
	var raw_spells: Variant = _load_json_dict(base_dir.path_join("spells.json"), "spells")
	var raw_aspects: Variant = _load_json_dict(base_dir.path_join("aspects.json"), "aspects")
	var raw_flaws: Variant = _load_json_dict(base_dir.path_join("flaws.json"), "flaws")
	var raw_affixes: Variant = _load_json_dict(base_dir.path_join("affixes.json"), "affixes")
	var raw_recipes: Variant = _load_json_dict(base_dir.path_join("recipes.json"), "recipes")
	var raw_enemies: Variant = _load_json_dict(base_dir.path_join("enemies.json"), "enemies")
	var raw_world: Variant = _load_json_dict(base_dir.path_join("world_template.json"), "world_template")

	if typeof(raw_weapons) == TYPE_DICTIONARY:
		_parse_item_section(raw_weapons, weapons, "weapons", "weapon")
	if typeof(raw_armor) == TYPE_DICTIONARY:
		_parse_item_section(raw_armor, armor, "armor", "armor")
	if typeof(raw_spells) == TYPE_DICTIONARY:
		_parse_spells(raw_spells)
	if typeof(raw_flaws) == TYPE_DICTIONARY:
		_parse_flaws(raw_flaws)
	if typeof(raw_aspects) == TYPE_DICTIONARY:
		_parse_aspects(raw_aspects)
	if typeof(raw_affixes) == TYPE_DICTIONARY:
		_parse_affixes_bundle(raw_affixes)
	if typeof(raw_recipes) == TYPE_DICTIONARY:
		_parse_recipes(raw_recipes)
	if typeof(raw_enemies) == TYPE_DICTIONARY:
		_parse_enemies(raw_enemies)
	if typeof(raw_world) == TYPE_DICTIONARY:
		_parse_world_template(raw_world)

	_validate_cross_references()

	loaded = load_errors.is_empty()
	return loaded


func _load_json_dict(path: String, section_name: String) -> Variant:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		load_errors.append("Missing or unreadable %s file: %s" % [section_name, path])
		return null
	var text: String = f.get_as_text()
	if text.strip_edges().is_empty():
		load_errors.append("Empty %s JSON file: %s" % [section_name, path])
		return null
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null:
		load_errors.append("Invalid JSON syntax in %s: %s" % [section_name, path])
		return null
	if typeof(parsed) != TYPE_DICTIONARY:
		load_errors.append("Expected root JSON object in %s: %s" % [section_name, path])
		return null
	var d: Dictionary = parsed
	if d.is_empty():
		load_errors.append("Required section '%s' is empty: %s" % [section_name, path])
		return null
	return d


func _parse_item_section(raw: Dictionary, target: Dictionary, section_name: String, default_slot: String) -> void:
	for key in raw.keys():
		var entry: Variant = raw[key]
		if typeof(entry) != TYPE_DICTIONARY:
			load_errors.append("%s entry '%s' must be an object" % [section_name, str(key)])
			continue
		var d: Dictionary = entry.duplicate(true)
		var id_str: String = str(d.get("id", str(key)))
		if id_str.is_empty():
			load_errors.append("%s entry has empty id" % section_name)
			continue
		d["id"] = id_str
		if not d.has("slot") or str(d["slot"]).is_empty():
			d["slot"] = default_slot
		target[id_str] = d
	if target.is_empty():
		load_errors.append("Required section '%s' produced zero valid entries" % section_name)


func _parse_spells(raw: Dictionary) -> void:
	for key in raw.keys():
		var entry: Variant = raw[key]
		if typeof(entry) != TYPE_DICTIONARY:
			load_errors.append("spells entry '%s' must be an object" % str(key))
			continue
		var d: Dictionary = entry.duplicate(true)
		if not d.has("id") or str(d["id"]).is_empty():
			d["id"] = str(key)
		var sp: SimTypes.SpellDef = SimTypes.SpellDef.from_dict(d)
		if sp.id.is_empty():
			load_errors.append("Spell entry missing id")
			continue
		spells[sp.id] = sp
	if spells.is_empty():
		load_errors.append("Required section 'spells' is empty")


func _parse_flaws(raw: Dictionary) -> void:
	for key in raw.keys():
		var entry: Variant = raw[key]
		if typeof(entry) != TYPE_DICTIONARY:
			load_errors.append("flaws entry '%s' must be an object" % str(key))
			continue
		var d: Dictionary = entry.duplicate(true)
		if not d.has("id") or str(d["id"]).is_empty():
			d["id"] = str(key)
		var fl: SimTypes.FlawDef = SimTypes.FlawDef.from_dict(d)
		if fl.id.is_empty():
			load_errors.append("Flaw entry missing id")
			continue
		flaws[fl.id] = fl
	if flaws.is_empty():
		load_errors.append("Required section 'flaws' is empty")


func _parse_aspects(raw: Dictionary) -> void:
	for key in raw.keys():
		var entry: Variant = raw[key]
		if typeof(entry) != TYPE_DICTIONARY:
			load_errors.append("aspects entry '%s' must be an object" % str(key))
			continue
		var d: Dictionary = entry.duplicate(true)
		if not d.has("id") or str(d["id"]).is_empty():
			d["id"] = str(key)
		var asp: SimTypes.AspectDef = SimTypes.AspectDef.from_dict(d)
		if asp.id.is_empty():
			load_errors.append("Aspect entry missing id")
			continue
		aspects[asp.id] = asp
	if aspects.is_empty():
		load_errors.append("Required section 'aspects' is empty")


func _parse_affixes_bundle(raw: Dictionary) -> void:
	if not raw.has("affixes"):
		load_errors.append("affixes.json missing required 'affixes' section")
	else:
		var raw_ax: Variant = raw["affixes"]
		if typeof(raw_ax) == TYPE_ARRAY:
			for entry in raw_ax:
				if typeof(entry) == TYPE_DICTIONARY:
					var ax: SimTypes.AffixDef = SimTypes.AffixDef.from_dict(entry)
					if ax.id.is_empty():
						load_errors.append("Affix entry missing id")
						continue
					affixes.append(ax)
					affixes_by_id[ax.id] = ax
		elif typeof(raw_ax) == TYPE_DICTIONARY:
			var ax_dict: Dictionary = raw_ax
			for k in ax_dict.keys():
				var entry: Variant = ax_dict[k]
				if typeof(entry) == TYPE_DICTIONARY:
					var d: Dictionary = entry.duplicate(true)
					if not d.has("id") or str(d["id"]).is_empty():
						d["id"] = str(k)
					var ax: SimTypes.AffixDef = SimTypes.AffixDef.from_dict(d)
					if ax.id.is_empty():
						load_errors.append("Affix entry missing id")
						continue
					affixes.append(ax)
					affixes_by_id[ax.id] = ax
		else:
			load_errors.append("affixes.json 'affixes' must be an array or object")
		if affixes.is_empty():
			load_errors.append("affixes.json 'affixes' section is empty")

	if not raw.has("runes"):
		load_errors.append("affixes.json missing required 'runes' section")
	else:
		_parse_named_dict_or_array(raw["runes"], runes, "runes")

	if not raw.has("egos"):
		load_errors.append("affixes.json missing required 'egos' section")
	else:
		_parse_named_dict_or_array(raw["egos"], egos, "egos")


func _parse_named_dict_or_array(raw_val: Variant, target: Dictionary, section_name: String) -> void:
	if typeof(raw_val) == TYPE_DICTIONARY:
		var d_in: Dictionary = raw_val
		for k in d_in.keys():
			var entry: Variant = d_in[k]
			if typeof(entry) != TYPE_DICTIONARY:
				load_errors.append("%s entry '%s' must be an object" % [section_name, str(k)])
				continue
			var d: Dictionary = entry.duplicate(true)
			var id_str: String = str(d.get("id", str(k)))
			if id_str.is_empty():
				load_errors.append("%s entry missing id" % section_name)
				continue
			d["id"] = id_str
			target[id_str] = d
	elif typeof(raw_val) == TYPE_ARRAY:
		var arr_in: Array = raw_val
		for entry in arr_in:
			if typeof(entry) != TYPE_DICTIONARY:
				load_errors.append("%s array entry must be an object" % section_name)
				continue
			var d: Dictionary = entry.duplicate(true)
			var id_str: String = str(d.get("id", ""))
			if id_str.is_empty():
				load_errors.append("%s array entry missing id" % section_name)
				continue
			target[id_str] = d
	else:
		load_errors.append("affixes.json '%s' must be an object or array" % section_name)

	if target.is_empty():
		load_errors.append("affixes.json '%s' section is empty" % section_name)


func _parse_recipes(raw: Dictionary) -> void:
	for key in raw.keys():
		var entry: Variant = raw[key]
		if typeof(entry) != TYPE_DICTIONARY:
			load_errors.append("recipes entry '%s' must be an object" % str(key))
			continue
		var d: Dictionary = entry.duplicate(true)
		if not d.has("id") or str(d["id"]).is_empty():
			d["id"] = str(key)
		var r: SimTypes.RecipeDef = SimTypes.RecipeDef.from_dict(d)
		if r.id.is_empty():
			load_errors.append("Recipe entry missing id")
			continue
		recipes[r.id] = r
		recipe_order.append(r.id)
	if recipes.is_empty():
		load_errors.append("Required section 'recipes' is empty")


func _parse_enemies(raw: Dictionary) -> void:
	for key in raw.keys():
		var entry: Variant = raw[key]
		if typeof(entry) != TYPE_DICTIONARY:
			load_errors.append("enemies entry '%s' must be an object" % str(key))
			continue
		var d: Dictionary = entry.duplicate(true)
		var id_str: String = str(d.get("id", str(key)))
		if id_str.is_empty():
			load_errors.append("Enemy template missing id")
			continue
		d["id"] = id_str
		enemies[id_str] = d
	if enemies.is_empty():
		load_errors.append("Required section 'enemies' is empty")


func _parse_world_template(raw: Dictionary) -> void:
	world_template = raw.duplicate(true)
	var required_dicts: Array[String] = ["outpost", "relic_cache", "rift_gate"]
	for req_d in required_dicts:
		var val: Variant = world_template.get(req_d, null)
		if typeof(val) != TYPE_DICTIONARY or (val as Dictionary).is_empty():
			load_errors.append("world_template.json missing or empty object '%s'" % req_d)

	var required_arrays: Array[String] = ["shadow_zones", "salvage_nodes", "patrols", "rival_spawn"]
	for req_a in required_arrays:
		var val: Variant = world_template.get(req_a, null)
		if typeof(val) != TYPE_ARRAY or (val as Array).is_empty():
			load_errors.append("world_template.json missing or empty array '%s'" % req_a)


func _validate_cross_references() -> void:
	for asp_id in aspects.keys():
		var asp: SimTypes.AspectDef = aspects[asp_id]
		if asp.flaw_id.is_empty() or not flaws.has(asp.flaw_id):
			load_errors.append("Aspect '%s' references missing flaw '%s'" % [asp.id, asp.flaw_id])
		for sp_id in asp.spells:
			if not spells.has(str(sp_id)):
				load_errors.append("Aspect '%s' references missing spell '%s'" % [asp.id, str(sp_id)])

	for rec_id in recipes.keys():
		var rec: SimTypes.RecipeDef = recipes[rec_id]
		if get_item_def(rec.result_def_id).is_empty():
			load_errors.append("Recipe '%s' references missing item def '%s'" % [rec.id, rec.result_def_id])

	for arch_id in enemies.keys():
		var tpl: Dictionary = enemies[arch_id]
		var w_id: String = str(tpl.get("weapon_id", ""))
		if not w_id.is_empty() and get_item_def(w_id).is_empty():
			load_errors.append("Enemy '%s' references missing weapon_id '%s'" % [arch_id, w_id])
		var a_id: String = str(tpl.get("armor_id", ""))
		if not a_id.is_empty() and get_item_def(a_id).is_empty():
			load_errors.append("Enemy '%s' references missing armor_id '%s'" % [arch_id, a_id])
		var r_id: String = str(tpl.get("relic_id", ""))
		if not r_id.is_empty() and get_item_def(r_id).is_empty():
			load_errors.append("Enemy '%s' references missing relic_id '%s'" % [arch_id, r_id])
		var asp_id: String = str(tpl.get("aspect_id", ""))
		if not asp_id.is_empty() and not aspects.has(asp_id):
			load_errors.append("Enemy '%s' references missing aspect_id '%s'" % [arch_id, asp_id])
		var fl_id: String = str(tpl.get("flaw_id", ""))
		if not fl_id.is_empty() and not flaws.has(fl_id):
			load_errors.append("Enemy '%s' references missing flaw_id '%s'" % [arch_id, fl_id])

	if not world_template.is_empty():
		var raw_patrols: Variant = world_template.get("patrols", [])
		if typeof(raw_patrols) == TYPE_ARRAY:
			for p in raw_patrols:
				if typeof(p) == TYPE_DICTIONARY:
					var archs: Variant = p.get("archetypes", [])
					if typeof(archs) == TYPE_ARRAY:
						for aid in archs:
							if not enemies.has(str(aid)):
								load_errors.append("World patrol references missing enemy '%s'" % str(aid))

		var raw_cache: Variant = world_template.get("relic_cache", {})
		if typeof(raw_cache) == TYPE_DICTIONARY:
			var guards: Variant = raw_cache.get("guards", [])
			if typeof(guards) == TYPE_ARRAY:
				for gid in guards:
					if not enemies.has(str(gid)):
						load_errors.append("Relic cache references missing guard '%s'" % str(gid))
			var reward_item: String = str(raw_cache.get("reward_item_def_id", ""))
			if not reward_item.is_empty() and get_item_def(reward_item).is_empty():
				load_errors.append("Relic cache references missing reward item '%s'" % reward_item)

		var raw_rift: Variant = world_template.get("rift_gate", {})
		if typeof(raw_rift) == TYPE_DICTIONARY:
			for wk in ["wave_1_enemies", "wave_2_enemies"]:
				var wave_arr: Variant = raw_rift.get(wk, [])
				if typeof(wave_arr) == TYPE_ARRAY:
					for eid in wave_arr:
						if not enemies.has(str(eid)):
							load_errors.append("Rift gate %s references missing enemy '%s'" % [wk, str(eid)])
			var echo_arch: String = str(raw_rift.get("guaranteed_echo_archetype", ""))
			if not echo_arch.is_empty() and not enemies.has(echo_arch):
				load_errors.append("Rift gate references missing echo archetype '%s'" % echo_arch)

		var raw_recruit: Variant = world_template.get("recruit_spawn", {})
		if typeof(raw_recruit) == TYPE_DICTIONARY and not (raw_recruit as Dictionary).is_empty():
			var rec_arch: String = str(raw_recruit.get("archetype_id", ""))
			if not rec_arch.is_empty() and not enemies.has(rec_arch):
				load_errors.append("World recruit_spawn references missing enemy '%s'" % rec_arch)


func get_item_def(def_id: String) -> Dictionary:
	if weapons.has(def_id):
		return (weapons[def_id] as Dictionary).duplicate(true)
	if armor.has(def_id):
		return (armor[def_id] as Dictionary).duplicate(true)
	return {}


func get_spell_def(spell_id: String) -> SimTypes.SpellDef:
	return spells.get(spell_id, null)


func get_aspect_def(aspect_id: String) -> SimTypes.AspectDef:
	return aspects.get(aspect_id, null)


func get_flaw_def(flaw_id: String) -> SimTypes.FlawDef:
	return flaws.get(flaw_id, null)


func get_recipe_def(recipe_id: String) -> SimTypes.RecipeDef:
	return recipes.get(recipe_id, null)


func get_all_recipes() -> Array[SimTypes.RecipeDef]:
	var out: Array[SimTypes.RecipeDef] = []
	for rid in recipe_order:
		if recipes.has(rid):
			out.append(recipes[rid])
	return out


func get_affix_def(affix_id: String) -> SimTypes.AffixDef:
	return affixes_by_id.get(affix_id, null)


func get_affixes_for_slot(slot: String, max_rarity: String = "Mythic") -> Array[SimTypes.AffixDef]:
	var out: Array[SimTypes.AffixDef] = []
	var max_idx: int = SimTypes.rarity_index(max_rarity)
	for ax in affixes:
		if ax.slot_filter == "any" or ax.slot_filter == slot:
			if SimTypes.rarity_index(ax.rarity_min) <= max_idx:
				out.append(ax)
	return out


func get_playable_aspects() -> Array[SimTypes.AspectDef]:
	var out: Array[SimTypes.AspectDef] = []
	for aid in ["umbral_veil", "crimson_conduit", "aegis_bulwark"]:
		if aspects.has(aid):
			out.append(aspects[aid])
	return out


func get_rune_def(rune_id: String) -> Dictionary:
	if runes.has(rune_id):
		return (runes[rune_id] as Dictionary).duplicate(true)
	return {}


func get_ego_def(ego_id: String) -> Dictionary:
	if egos.has(ego_id):
		return (egos[ego_id] as Dictionary).duplicate(true)
	return {}


func get_enemy_template(archetype_id: String) -> Dictionary:
	if enemies.has(archetype_id):
		return (enemies[archetype_id] as Dictionary).duplicate(true)
	return {}


func get_world_template() -> Dictionary:
	return world_template.duplicate(true)


static func _default_rune_slots_for_rarity(rarity: String) -> int:
	match rarity:
		"Common":
			return 0
		"Uncommon", "Rare":
			return 1
		"Epic", "Legendary":
			return 2
		"Mythic":
			return 3
		_:
			return 0


func make_item(world: SimTypes.WorldState, def_id: String, rarity: String = "Common") -> SimTypes.ItemInstance:
	var item := SimTypes.ItemInstance.new()
	var clean_rarity: String = rarity if SimTypes.RARITIES.has(rarity) else "Common"
	item.id = world.alloc_id("itm") if world != null else "itm_%s" % def_id
	item.def_id = def_id
	item.rarity = clean_rarity

	var d: Dictionary = get_item_def(def_id)
	if d.is_empty():
		item.slot = "weapon"
		item.name = def_id if not def_id.is_empty() else "Broken Scrap"
		item.rune_slots = _default_rune_slots_for_rarity(clean_rarity)
		return item

	item.slot = str(d.get("slot", "weapon"))
	item.name = str(d.get("name", def_id))
	item.custom_named = false
	item.weapon_class = str(d.get("weapon_class", ""))
	item.damage = float(d.get("damage", d.get("dmg", 0.0)))
	item.armor_pen = float(d.get("armor_pen", 0.0))
	item.armor_bonus = float(d.get("armor_bonus", 0.0))
	item.spell_power_bonus = float(d.get("spell_power_bonus", 0.0))
	item.attack_cooldown = maxf(0.15, float(d.get("attack_cooldown", d.get("cd", 1.0))))
	item.attack_range = maxf(10.0, float(d.get("attack_range", d.get("range", 54.0))))
	item.bleed_on_hit = maxf(0.0, float(d.get("bleed_on_hit", d.get("bleed", 0.0))))
	item.mag_size = int(d.get("mag_size", 0))
	item.reload_time = maxf(0.0, float(d.get("reload_time", 0.0)))
	item.affixes = []
	item.rune_slots = _default_rune_slots_for_rarity(clean_rarity)
	item.runes = []
	item.ego_id = ""
	item.ego_name = ""
	item.ego_desc = ""

	var r_idx: int = SimTypes.rarity_index(clean_rarity)
	var value_mults: Array[float] = [1.0, 1.35, 1.75, 2.3, 3.0, 4.0]
	var mult: float = value_mults[clampi(r_idx, 0, value_mults.size() - 1)]
	var base_val: int = maxi(1, int(d.get("value_scrap", 10)))
	item.value_scrap = maxi(1, int(round(float(base_val) * mult)))
	return item


func apply_aspect_creation_bonuses(unit: SimTypes.Unit) -> void:
	## Applies one-time starting Aspect bonuses (max limb HP, max Essence, paired Flaw).
	## Called automatically by make_unit_from_template; call once after init_default_limbs on custom units.
	if unit == null or unit.aspect_id.is_empty() or not aspects.has(unit.aspect_id):
		return
	var asp: SimTypes.AspectDef = aspects[unit.aspect_id]
	if unit.flaw_id.is_empty() and not asp.flaw_id.is_empty():
		unit.flaw_id = asp.flaw_id

	if asp.passive_bonuses.has("limb_hp_mult"):
		var hp_mult: float = maxf(0.1, float(asp.passive_bonuses["limb_hp_mult"]))
		for limb_key in unit.limbs.keys():
			var ls: SimTypes.LimbState = unit.limbs[limb_key]
			ls.max_hp = maxf(1.0, ls.max_hp * hp_mult)
			ls.hp = ls.max_hp

	if asp.passive_bonuses.has("max_essence_bonus"):
		var ess_bonus: float = float(asp.passive_bonuses["max_essence_bonus"])
		unit.max_essence = maxf(1.0, unit.max_essence + ess_bonus)
		unit.essence = unit.max_essence


func make_unit_from_template(
	world: SimTypes.WorldState,
	archetype_id: String,
	custom_id: String = "",
	pos: Vector2 = Vector2.ZERO
) -> SimTypes.Unit:
	var u := SimTypes.Unit.new()
	u.id = custom_id if not custom_id.is_empty() else (world.alloc_id("unit") if world != null else "unit_%s" % archetype_id)
	u.archetype_id = archetype_id

	var safe_pos: Vector2 = pos if SimTypes.is_finite_vec2(pos) else Vector2.ZERO
	u.pos = Vector2(
		clampf(safe_pos.x, 0.0, SimTypes.MAP_W),
		clampf(safe_pos.y, 0.0, SimTypes.MAP_H)
	)
	u.home_pos = u.pos
	u.status = "ACTIVE"

	var tpl: Dictionary = enemies.get(archetype_id, {})
	if tpl.is_empty():
		u.name = archetype_id if not archetype_id.is_empty() else "Unknown Unit"
		u.init_default_limbs(1.0)
		return u

	u.name = str(tpl.get("name", archetype_id))
	u.faction = str(tpl.get("faction", "enemy"))
	u.is_player_hero = bool(tpl.get("is_player_hero", false))
	u.is_elite = bool(tpl.get("is_elite", false))
	u.is_echo = bool(tpl.get("is_echo", false))
	u.is_rival = bool(tpl.get("is_rival", false))
	u.rank = str(tpl.get("rank", "Dormant"))
	if not SimTypes.RANKS.has(u.rank):
		u.rank = "Dormant"
	u.radius = maxf(6.0, float(tpl.get("radius", 16.0)))
	u.aspect_id = str(tpl.get("aspect_id", ""))
	u.flaw_id = str(tpl.get("flaw_id", ""))
	u.base_speed = maxf(20.0, float(tpl.get("base_speed", 155.0)))
	u.base_sight = maxf(60.0, float(tpl.get("base_sight", 420.0)))
	u.echo_drop_chance = clampf(float(tpl.get("echo_drop_chance", 0.0)), 0.0, 1.0)

	var raw_stats: Variant = tpl.get("stats", {})
	if typeof(raw_stats) == TYPE_DICTIONARY:
		for sk in ["melee", "ranged", "arcana", "toughness", "smithing", "strength"]:
			u.stats[sk] = float(raw_stats.get(sk, u.stats.get(sk, 5.0)))

	var hp_scale: float = maxf(0.1, float(tpl.get("hp_scale", 1.0)))
	u.init_default_limbs(hp_scale)

	var max_ess: float = maxf(1.0, float(tpl.get("max_essence", 60.0)))
	u.max_essence = max_ess
	u.essence = max_ess

	apply_aspect_creation_bonuses(u)

	var weapon_id: String = str(tpl.get("weapon_id", ""))
	if not weapon_id.is_empty():
		var weapon_rarity: String = str(tpl.get("weapon_rarity", "Common"))
		u.weapon = make_item(world, weapon_id, weapon_rarity)
		if u.weapon != null and u.weapon.mag_size > 0:
			u.ammo = u.weapon.mag_size

	var armor_id: String = str(tpl.get("armor_id", ""))
	if not armor_id.is_empty():
		var armor_rarity: String = str(tpl.get("armor_rarity", "Common"))
		u.armor = make_item(world, armor_id, armor_rarity)

	var relic_id: String = str(tpl.get("relic_id", ""))
	if not relic_id.is_empty():
		var relic_rarity: String = str(tpl.get("relic_rarity", "Common"))
		u.relic = make_item(world, relic_id, relic_rarity)

	return u
