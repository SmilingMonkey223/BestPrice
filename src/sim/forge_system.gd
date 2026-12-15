class_name ForgeSystem
extends RefCounted

## Deterministic Arc-Forge crafting, rarity odds, affix/rune/ego rolling, equipping, renaming, and trading.
## Strictly headless: zero rendering or global RNG dependencies.

const RARITY_MULT: Dictionary = {
	"Common": 1.0,
	"Uncommon": 1.18,
	"Rare": 1.38,
	"Epic": 1.65,
	"Legendary": 2.0,
	"Mythic": 2.45,
}

const RUNE_SLOTS_BY_RARITY: Dictionary = {
	"Common": 0,
	"Uncommon": 1,
	"Rare": 1,
	"Epic": 2,
	"Legendary": 2,
	"Mythic": 3,
}

const AFFIX_COUNT_BY_RARITY: Dictionary = {
	"Common": 0,
	"Uncommon": 1,
	"Rare": 2,
	"Epic": 3,
	"Legendary": 4,
	"Mythic": 4,
}

const MOD_SUBDICTS: Array[String] = [
	"bonuses",
	"stat_bonuses",
	"passive_bonuses",
	"stats",
	"mods",
	"effects",
]

const IGNORED_META_KEYS: Array[String] = [
	"id",
	"name",
	"desc",
	"description",
	"slot_filter",
	"slot",
	"stat",
	"value",
	"val",
	"amount",
	"cost",
	"rarity_min",
	"value_scrap",
]


static func compute_rarity_odds(smithing: float, use_rift_core: bool) -> Dictionary:
	var s: float = maxf(0.0, smithing)
	if use_rift_core:
		var t: float = clampf(s / 25.0, 0.0, 1.0)
		var p_mythic: float = lerpf(0.25, 0.55, t)
		var rem: float = maxf(0.0, 1.0 - p_mythic)
		var leg_share: float = lerpf(0.45, 0.78, t)
		var p_legendary: float = rem * leg_share
		var p_epic: float = maxf(0.0, 1.0 - p_mythic - p_legendary)
		return {
			"Common": 0.0,
			"Uncommon": 0.0,
			"Rare": 0.0,
			"Epic": p_epic,
			"Legendary": p_legendary,
			"Mythic": p_mythic,
		}

	var w_common: float = 55.0 * exp(-0.07 * s)
	var w_uncommon: float = 30.0 * exp(-0.03 * s) + 4.0
	var w_rare: float = 12.0 + 1.1 * minf(s, 35.0)
	var w_epic: float = 1.5 + 1.1 * maxf(0.0, minf(s, 45.0) - 2.0)
	var w_legendary: float = 0.5 + 0.65 * maxf(0.0, minf(s, 50.0) - 4.0)
	var w_mythic: float = 0.15 * maxf(0.0, minf(s, 60.0) - 15.0)

	var weights: Array[float] = [
		w_common,
		w_uncommon,
		w_rare,
		w_epic,
		w_legendary,
		w_mythic,
	]
	var total: float = 0.0
	for w in weights:
		total += maxf(0.0, w)
	if total <= 0.0:
		return {
			"Common": 1.0,
			"Uncommon": 0.0,
			"Rare": 0.0,
			"Epic": 0.0,
			"Legendary": 0.0,
			"Mythic": 0.0,
		}

	var out: Dictionary = {}
	var acc: float = 0.0
	var last_nonzero: int = 0
	for i in range(SimTypes.RARITIES.size()):
		if weights[i] > 0.0:
			last_nonzero = i
	for i in range(SimTypes.RARITIES.size()):
		var key: String = SimTypes.RARITIES[i]
		if i == last_nonzero:
			out[key] = maxf(0.0, 1.0 - acc)
		else:
			var p: float = maxf(0.0, weights[i] / total)
			out[key] = p
			acc += p
	return out


static func craft_item(
	world: SimTypes.WorldState,
	crafter: SimTypes.Unit,
	recipe_id: String,
	use_rift_core: bool,
	custom_name: String,
	rng: SimRng,
	data: DataRegistry,
	events: Array
) -> Dictionary:
	if world == null or rng == null or data == null:
		return {"ok": false, "reason": "Invalid simulation state"}
	if crafter == null or not world.units.has(crafter.id) or not world.squad_ids.has(crafter.id):
		return {"ok": false, "reason": "No valid squad crafter selected"}
	if crafter.status != "ACTIVE":
		return {"ok": false, "reason": "Crafter must be active"}

	if not data.recipes.has(recipe_id):
		return {"ok": false, "reason": "Unknown recipe: " + recipe_id}
	var recipe: SimTypes.RecipeDef = data.recipes[recipe_id]
	if recipe == null:
		return {"ok": false, "reason": "Unknown recipe: " + recipe_id}
	if use_rift_core and not recipe.allow_rift_core:
		return {"ok": false, "reason": "Recipe does not allow Rift Core infusion"}

	var scrap: int = int(world.resources.get("scrap", 0))
	var alloys: int = int(world.resources.get("alloys", 0))
	var essence: int = int(world.resources.get("essence_shards", 0))
	var cores: int = int(world.resources.get("rift_cores", 0))

	if scrap < recipe.scrap_cost or alloys < recipe.alloy_cost or essence < recipe.essence_cost:
		return {"ok": false, "reason": "Insufficient forging resources"}
	if use_rift_core and cores < 1:
		return {"ok": false, "reason": "Requires at least 1 Rift Core"}

	# Deduct crafting materials atomically.
	world.resources["scrap"] = scrap - recipe.scrap_cost
	world.resources["alloys"] = alloys - recipe.alloy_cost
	world.resources["essence_shards"] = essence - recipe.essence_cost
	if use_rift_core:
		world.resources["rift_cores"] = cores - 1

	var smithing_val: float = float(crafter.stats.get("smithing", 5.0))
	var odds: Dictionary = compute_rarity_odds(smithing_val, use_rift_core)
	var weights: Array = []
	for r in SimTypes.RARITIES:
		weights.append(float(odds.get(r, 0.0)))
	var r_idx: int = rng.pick_weighted(weights)
	var rarity: String = SimTypes.RARITIES[clampi(r_idx, 0, SimTypes.RARITIES.size() - 1)]

	var item: SimTypes.ItemInstance = data.make_item(world, recipe.result_def_id, rarity)
	if item == null:
		# Refund on unexpected missing item template.
		world.resources["scrap"] = scrap
		world.resources["alloys"] = alloys
		world.resources["essence_shards"] = essence
		if use_rift_core:
			world.resources["rift_cores"] = cores
		return {"ok": false, "reason": "Missing item template: " + recipe.result_def_id}

	item.rarity = rarity
	var mult: float = float(RARITY_MULT.get(rarity, 1.0))
	if item.damage > 0.0:
		item.damage *= mult
	if item.armor_pen > 0.0:
		item.armor_pen = clampf(item.armor_pen * mult, 0.0, 0.95)
	if item.armor_bonus > 0.0:
		item.armor_bonus *= mult
	if item.spell_power_bonus > 0.0:
		item.spell_power_bonus *= mult
	if item.bleed_on_hit > 0.0:
		item.bleed_on_hit *= mult

	item.rune_slots = int(RUNE_SLOTS_BY_RARITY.get(rarity, 0))

	# Roll affixes matching slot & rarity threshold.
	var affix_count: int = int(AFFIX_COUNT_BY_RARITY.get(rarity, 0))
	if affix_count > 0 and not data.affixes.is_empty():
		var eligible: Array[SimTypes.AffixDef] = []
		var slot_fallback: Array[SimTypes.AffixDef] = []
		var r_ord: int = SimTypes.rarity_index(rarity)
		for ax in data.affixes:
			if ax == null:
				continue
			if _affix_matches_slot(ax, item):
				slot_fallback.append(ax)
				if r_ord >= SimTypes.rarity_index(ax.rarity_min):
					eligible.append(ax)
		if eligible.is_empty():
			eligible = slot_fallback
		var pool: Array[SimTypes.AffixDef] = eligible.duplicate()
		for _i in range(affix_count):
			if pool.is_empty():
				pool = eligible.duplicate()
			if pool.is_empty():
				break
			var pick_idx: int = rng.range_int(0, pool.size() - 1)
			var chosen: SimTypes.AffixDef = pool[pick_idx]
			pool.remove_at(pick_idx)
			var val: float = rng.range_float(chosen.min_val, chosen.max_val)
			item.affixes.append({
				"id": chosen.id,
				"name": chosen.name,
				"stat": chosen.stat,
				"value": val,
			})
			_apply_stat_modifier(item, chosen.stat, val)

	# Custom naming on Rare+ items.
	var trimmed_name: String = custom_name.strip_edges()
	if SimTypes.rarity_index(rarity) >= 2 and trimmed_name != "":
		item.name = trimmed_name
		item.custom_named = true

	# Ego Awakening check.
	if not data.egos.is_empty():
		var awaken_ego: bool = false
		if rarity == "Mythic":
			awaken_ego = true
		elif use_rift_core and rng.chance(0.55):
			awaken_ego = true
		elif rarity == "Legendary" and rng.chance(0.35):
			awaken_ego = true
		if awaken_ego:
			var ego_keys: Array[String] = []
			for ek in data.egos.keys():
				var ed_var: Variant = data.egos[ek]
				if typeof(ed_var) == TYPE_DICTIONARY:
					var ed: Dictionary = ed_var
					var sf: String = str(ed.get("slot_filter", ed.get("slot", "any")))
					if sf == "any" or sf == "" or sf == item.slot:
						ego_keys.append(str(ek))
			if ego_keys.is_empty():
				for ek in data.egos.keys():
					ego_keys.append(str(ek))
			ego_keys.sort()
			if not ego_keys.is_empty():
				var e_idx: int = rng.range_int(0, ego_keys.size() - 1)
				var chosen_ego_id: String = ego_keys[e_idx]
				var ego_dict_var: Variant = data.egos[chosen_ego_id]
				if typeof(ego_dict_var) == TYPE_DICTIONARY:
					var ego_dict: Dictionary = ego_dict_var
					item.ego_id = chosen_ego_id
					item.ego_name = str(ego_dict.get("name", chosen_ego_id))
					item.ego_desc = str(ego_dict.get("desc", ego_dict.get("description", "")))
					_apply_mod_dict(item, ego_dict)
					var ego_msg: String = "MYTHIC EGO AWAKENED: " + item.ego_name + " (" + item.name + ")"
					events.append({
						"type": "toast",
						"text": ego_msg,
						"message": ego_msg,
						"color": "gold",
					})

	# Grant crafter progression stats.
	var smith_gain: float = 2.5 + (2.0 if use_rift_core else 0.0)
	var str_gain: float = 0.6 + (0.4 if use_rift_core else 0.0)
	crafter.stats["smithing"] = smithing_val + smith_gain
	crafter.stats["strength"] = float(crafter.stats.get("strength", 5.0)) + str_gain

	world.inventory.append(item)

	events.append({
		"type": "forge_craft",
		"crafter_id": crafter.id,
		"pos": [crafter.pos.x, crafter.pos.y],
		"item_id": item.id,
		"item_name": item.name,
		"rarity": item.rarity,
		"slot": item.slot,
		"use_rift_core": use_rift_core,
		"ego_id": item.ego_id,
	})
	var craft_msg: String = "Forged %s %s" % [item.rarity, item.name]
	events.append({
		"type": "toast",
		"text": craft_msg,
		"message": craft_msg,
		"color": "amber",
	})

	return {"ok": true, "item": item}


static func equip_item(
	world: SimTypes.WorldState,
	unit: SimTypes.Unit,
	item_id: String,
	events: Array
) -> Dictionary:
	if world == null or unit == null:
		return {"ok": false, "reason": "Invalid unit or world"}
	if unit.status == "DEAD":
		return {"ok": false, "reason": "Cannot equip gear on a dead unit"}

	var inv_idx: int = -1
	var target_item: SimTypes.ItemInstance = null
	for i in range(world.inventory.size()):
		var cand: SimTypes.ItemInstance = world.inventory[i]
		if cand != null and cand.id == item_id:
			inv_idx = i
			target_item = cand
			break

	if inv_idx == -1 or target_item == null:
		return {"ok": false, "reason": "Item not found in inventory"}

	if target_item.slot != "weapon" and target_item.slot != "armor" and target_item.slot != "relic":
		return {"ok": false, "reason": "Unsupported item slot: " + target_item.slot}

	world.inventory.remove_at(inv_idx)

	match target_item.slot:
		"weapon":
			if unit.weapon != null:
				world.inventory.append(unit.weapon)
			unit.weapon = target_item
			unit.ammo = target_item.mag_size
			unit.reload_timer = 0.0
		"armor":
			if unit.armor != null:
				world.inventory.append(unit.armor)
			unit.armor = target_item
		"relic":
			if unit.relic != null:
				world.inventory.append(unit.relic)
			unit.relic = target_item

	events.append({
		"type": "equip_item",
		"unit_id": unit.id,
		"item_id": target_item.id,
		"item_name": target_item.name,
		"slot": target_item.slot,
	})
	return {"ok": true, "item": target_item}


static func rename_item(
	world: SimTypes.WorldState,
	item_id: String,
	new_name: String
) -> Dictionary:
	if world == null:
		return {"ok": false, "reason": "Invalid world"}
	var trimmed: String = new_name.strip_edges()
	if trimmed == "":
		return {"ok": false, "reason": "Item name cannot be empty"}

	var item: SimTypes.ItemInstance = _find_item_anywhere(world, item_id)
	if item == null:
		return {"ok": false, "reason": "Item not found"}

	if SimTypes.rarity_index(item.rarity) < 2:
		return {"ok": false, "reason": "Requires Rare or higher rarity to rename"}

	item.name = trimmed
	item.custom_named = true
	return {"ok": true, "item": item}


static func socket_rune(
	world: SimTypes.WorldState,
	item_id: String,
	rune_id: String,
	data: DataRegistry,
	events: Array
) -> Dictionary:
	if world == null or data == null:
		return {"ok": false, "reason": "Invalid state"}

	var item: SimTypes.ItemInstance = _find_item_anywhere(world, item_id)
	if item == null:
		return {"ok": false, "reason": "Item not found"}

	if not data.runes.has(rune_id):
		return {"ok": false, "reason": "Unknown rune: " + rune_id}

	if item.runes.size() >= item.rune_slots:
		return {"ok": false, "reason": "No empty rune slots remaining"}

	var essence: int = int(world.resources.get("essence_shards", 0))
	if essence < 10:
		return {"ok": false, "reason": "Requires 10 Essence Shards"}

	world.resources["essence_shards"] = essence - 10

	var rune_var: Variant = data.runes[rune_id]
	var rune_name: String = rune_id
	if typeof(rune_var) == TYPE_DICTIONARY:
		var rune_dict: Dictionary = rune_var
		rune_name = str(rune_dict.get("name", rune_id))
		_apply_mod_dict(item, rune_dict)

	item.runes.append(rune_id)

	events.append({
		"type": "socket_rune",
		"item_id": item.id,
		"rune_id": rune_id,
		"rune_name": rune_name,
	})
	var msg: String = "Socketed %s into %s" % [rune_name, item.name]
	events.append({
		"type": "toast",
		"text": msg,
		"message": msg,
		"color": "cyan",
	})
	return {"ok": true, "item": item}


static func trade_action(
	world: SimTypes.WorldState,
	action: String,
	item_id: String,
	events: Array
) -> Dictionary:
	if world == null:
		return {"ok": false, "reason": "Invalid world"}

	var scrap: int = int(world.resources.get("scrap", 0))
	var alloys: int = int(world.resources.get("alloys", 0))
	var essence: int = int(world.resources.get("essence_shards", 0))

	match action:
		"buy_alloys":
			if scrap < 20:
				return {"ok": false, "reason": "Requires 20 Scrap"}
			world.resources["scrap"] = scrap - 20
			world.resources["alloys"] = alloys + 4
			events.append({"type": "trade", "action": action})
			var msg1: String = "Traded 20 Scrap for 4 Alloys"
			events.append({"type": "toast", "text": msg1, "message": msg1, "color": "amber"})
			return {"ok": true, "action": action}

		"buy_essence":
			if scrap < 25:
				return {"ok": false, "reason": "Requires 25 Scrap"}
			world.resources["scrap"] = scrap - 25
			world.resources["essence_shards"] = essence + 10
			events.append({"type": "trade", "action": action})
			var msg2: String = "Traded 25 Scrap for 10 Essence Shards"
			events.append({"type": "toast", "text": msg2, "message": msg2, "color": "cyan"})
			return {"ok": true, "action": action}

		"sell_alloys":
			if alloys < 3:
				return {"ok": false, "reason": "Requires 3 Alloys"}
			world.resources["alloys"] = alloys - 3
			world.resources["scrap"] = scrap + 14
			events.append({"type": "trade", "action": action})
			var msg3: String = "Sold 3 Alloys for 14 Scrap"
			events.append({"type": "toast", "text": msg3, "message": msg3, "color": "amber"})
			return {"ok": true, "action": action}

		"sell_item":
			var inv_idx: int = -1
			var target: SimTypes.ItemInstance = null
			for i in range(world.inventory.size()):
				var cand: SimTypes.ItemInstance = world.inventory[i]
				if cand != null and cand.id == item_id:
					inv_idx = i
					target = cand
					break
			if inv_idx == -1 or target == null:
				return {"ok": false, "reason": "Unequipped item not found in inventory"}
			world.inventory.remove_at(inv_idx)
			var gain: int = maxi(0, target.value_scrap)
			world.resources["scrap"] = scrap + gain
			events.append({
				"type": "trade",
				"action": action,
				"item_id": item_id,
				"scrap_gained": gain,
			})
			var msg4: String = "Sold %s for %d Scrap" % [target.name, gain]
			events.append({"type": "toast", "text": msg4, "message": msg4, "color": "amber"})
			return {"ok": true, "action": action, "scrap_gained": gain}

	return {"ok": false, "reason": "Unknown trade action: " + action}


static func _find_item_anywhere(world: SimTypes.WorldState, item_id: String) -> SimTypes.ItemInstance:
	for item in world.inventory:
		if item != null and item.id == item_id:
			return item
	for u in world.get_squad_units():
		if u.weapon != null and u.weapon.id == item_id:
			return u.weapon
		if u.armor != null and u.armor.id == item_id:
			return u.armor
		if u.relic != null and u.relic.id == item_id:
			return u.relic
	for uid in world.units.keys():
		var u: SimTypes.Unit = world.units[uid]
		if u == null or u.faction != "player":
			continue
		if u.weapon != null and u.weapon.id == item_id:
			return u.weapon
		if u.armor != null and u.armor.id == item_id:
			return u.armor
		if u.relic != null and u.relic.id == item_id:
			return u.relic
	return null


static func _affix_matches_slot(ax: SimTypes.AffixDef, item: SimTypes.ItemInstance) -> bool:
	if ax.slot_filter == "any" or ax.slot_filter == "":
		return true
	if ax.slot_filter == item.slot:
		return true
	if item.weapon_class != "" and ax.slot_filter == item.weapon_class:
		return true
	return false


static func _apply_mod_dict(item: SimTypes.ItemInstance, d: Dictionary) -> void:
	if d.has("stat"):
		var stat_key: String = str(d.get("stat", ""))
		var stat_val: float = float(d.get("value", d.get("val", d.get("amount", 0.0))))
		_apply_stat_modifier(item, stat_key, stat_val)

	var applied_nested: bool = false
	for sub_key in MOD_SUBDICTS:
		if d.has(sub_key) and typeof(d[sub_key]) == TYPE_DICTIONARY:
			var sub: Dictionary = d[sub_key]
			for sk in sub.keys():
				_apply_stat_modifier(item, str(sk), float(sub[sk]))
			applied_nested = true

	if not applied_nested:
		for k in d.keys():
			var ks: String = str(k)
			if IGNORED_META_KEYS.has(ks):
				continue
			var v: Variant = d[k]
			if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
				_apply_stat_modifier(item, ks, float(v))


static func _apply_stat_modifier(item: SimTypes.ItemInstance, stat_name: String, val: float) -> void:
	match stat_name:
		"damage", "damage_bonus":
			item.damage = maxf(0.0, item.damage + val)
		"damage_mult":
			item.damage = maxf(0.0, item.damage * val)
		"armor_pen", "armor_pen_bonus":
			item.armor_pen = clampf(item.armor_pen + val, 0.0, 0.95)
		"armor_bonus", "armor":
			item.armor_bonus = maxf(0.0, item.armor_bonus + val)
		"spell_power_bonus", "spell_power":
			item.spell_power_bonus = maxf(0.0, item.spell_power_bonus + val)
		"bleed_on_hit", "bleed", "bleed_bonus":
			item.bleed_on_hit = maxf(0.0, item.bleed_on_hit + val)
		"attack_cooldown", "attack_cooldown_reduction":
			if val < 0.0:
				item.attack_cooldown = maxf(0.30, item.attack_cooldown + val)
			else:
				item.attack_cooldown = maxf(0.30, item.attack_cooldown - val)
		"attack_cooldown_mult", "cooldown_mult":
			item.attack_cooldown = maxf(0.30, item.attack_cooldown * val)
		"attack_range", "range_bonus", "attack_range_bonus":
			item.attack_range = maxf(10.0, item.attack_range + val)
		"mag_size":
			if item.mag_size > 0:
				item.mag_size = maxi(1, item.mag_size + int(round(val)))
		"reload_time":
			if item.reload_time > 0.0:
				if val < 0.0:
					item.reload_time = maxf(0.25, item.reload_time + val)
				else:
					item.reload_time = maxf(0.25, item.reload_time - val)
		"value_scrap":
			item.value_scrap = maxi(1, item.value_scrap + int(round(val)))
