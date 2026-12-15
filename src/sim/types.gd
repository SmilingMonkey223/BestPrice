class_name SimTypes
extends RefCounted

## Canonical simulation constants, 12 core data types, and JSON serialization helpers.
## Strictly headless: zero Node, CanvasItem, Input, or global RNG dependencies.

const DT: float = 0.05
const MAP_W: float = 4000.0
const MAP_H: float = 4000.0
const MAX_SQUAD_M1: int = 3

const LIMB_KEYS: Array[String] = [
	"head",
	"chest",
	"stomach",
	"left_arm",
	"right_arm",
	"left_leg",
	"right_leg",
]

const VITAL_LIMBS: Array[String] = ["head", "chest", "stomach"]

const RARITIES: Array[String] = [
	"Common",
	"Uncommon",
	"Rare",
	"Epic",
	"Legendary",
	"Mythic",
]

const RANKS: Array[String] = ["Dormant", "Awakened", "Ascended"]


static func is_finite_float(val: float) -> bool:
	return not is_nan(val) and not is_inf(val)


static func is_finite_vec2(v: Vector2) -> bool:
	return is_finite_float(v.x) and is_finite_float(v.y)


static func vec2_to_arr(v: Vector2) -> Array:
	return [v.x, v.y]


static func arr_to_vec2(arr: Variant, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	if typeof(arr) == TYPE_VECTOR2:
		return arr
	if typeof(arr) == TYPE_ARRAY and arr.size() >= 2:
		return Vector2(float(arr[0]), float(arr[1]))
	return fallback


static func clamp_to_map(pos: Vector2, margin: float = 24.0) -> Vector2:
	return Vector2(
		clampf(pos.x, margin, MAP_W - margin),
		clampf(pos.y, margin, MAP_H - margin)
	)


static func rarity_index(rarity: String) -> int:
	var idx: int = RARITIES.find(rarity)
	return idx if idx >= 0 else 0


static func rank_index(rank: String) -> int:
	var idx: int = RANKS.find(rank)
	return idx if idx >= 0 else 0


class LimbState:
	extends RefCounted
	var key: String = "chest"
	var hp: float = 100.0
	var max_hp: float = 100.0
	var bleed_rate: float = 0.0
	var crippled: bool = false

	static func create(p_key: String, p_max_hp: float) -> LimbState:
		var ls := LimbState.new()
		ls.key = p_key
		ls.max_hp = maxf(1.0, p_max_hp)
		ls.hp = ls.max_hp
		ls.bleed_rate = 0.0
		ls.crippled = false
		return ls

	func to_dict() -> Dictionary:
		return {
			"key": key,
			"hp": hp,
			"max_hp": max_hp,
			"bleed_rate": bleed_rate,
			"crippled": crippled,
		}

	static func from_dict(d: Dictionary) -> LimbState:
		var ls := LimbState.new()
		ls.key = str(d.get("key", "chest"))
		ls.max_hp = maxf(1.0, float(d.get("max_hp", 100.0)))
		ls.hp = clampf(float(d.get("hp", ls.max_hp)), -ls.max_hp, ls.max_hp)
		ls.bleed_rate = maxf(0.0, float(d.get("bleed_rate", 0.0)))
		ls.crippled = bool(d.get("crippled", ls.hp <= 0.0))
		return ls


class ItemInstance:
	extends RefCounted
	var id: String = ""
	var def_id: String = ""
	var slot: String = "weapon"
	var name: String = ""
	var custom_named: bool = false
	var rarity: String = "Common"
	var weapon_class: String = ""
	var damage: float = 0.0
	var armor_pen: float = 0.0
	var armor_bonus: float = 0.0
	var spell_power_bonus: float = 0.0
	var attack_cooldown: float = 1.0
	var attack_range: float = 54.0
	var bleed_on_hit: float = 0.0
	var mag_size: int = 0
	var reload_time: float = 0.0
	var affixes: Array = []
	var rune_slots: int = 0
	var runes: Array = []
	var ego_id: String = ""
	var ego_name: String = ""
	var ego_desc: String = ""
	var value_scrap: int = 10

	func to_dict() -> Dictionary:
		var aff_copy: Array = []
		for a in affixes:
			if typeof(a) == TYPE_DICTIONARY:
				aff_copy.append(a.duplicate(true))
		var rune_copy: Array = []
		for r in runes:
			rune_copy.append(str(r))
		return {
			"id": id,
			"def_id": def_id,
			"slot": slot,
			"name": name,
			"custom_named": custom_named,
			"rarity": rarity,
			"weapon_class": weapon_class,
			"damage": damage,
			"armor_pen": armor_pen,
			"armor_bonus": armor_bonus,
			"spell_power_bonus": spell_power_bonus,
			"attack_cooldown": attack_cooldown,
			"attack_range": attack_range,
			"bleed_on_hit": bleed_on_hit,
			"mag_size": mag_size,
			"reload_time": reload_time,
			"affixes": aff_copy,
			"rune_slots": rune_slots,
			"runes": rune_copy,
			"ego_id": ego_id,
			"ego_name": ego_name,
			"ego_desc": ego_desc,
			"value_scrap": value_scrap,
		}

	static func from_dict(d: Dictionary) -> ItemInstance:
		var item := ItemInstance.new()
		item.id = str(d.get("id", ""))
		item.def_id = str(d.get("def_id", ""))
		item.slot = str(d.get("slot", "weapon"))
		item.name = str(d.get("name", "Unnamed"))
		item.custom_named = bool(d.get("custom_named", false))
		item.rarity = str(d.get("rarity", "Common"))
		item.weapon_class = str(d.get("weapon_class", ""))
		item.damage = float(d.get("damage", 0.0))
		item.armor_pen = float(d.get("armor_pen", 0.0))
		item.armor_bonus = float(d.get("armor_bonus", 0.0))
		item.spell_power_bonus = float(d.get("spell_power_bonus", 0.0))
		item.attack_cooldown = maxf(0.15, float(d.get("attack_cooldown", 1.0)))
		item.attack_range = maxf(10.0, float(d.get("attack_range", 54.0)))
		item.bleed_on_hit = maxf(0.0, float(d.get("bleed_on_hit", 0.0)))
		item.mag_size = int(d.get("mag_size", 0))
		item.reload_time = maxf(0.0, float(d.get("reload_time", 0.0)))
		var raw_affixes: Variant = d.get("affixes", [])
		if typeof(raw_affixes) == TYPE_ARRAY:
			for a in raw_affixes:
				if typeof(a) == TYPE_DICTIONARY:
					item.affixes.append(a.duplicate(true))
		item.rune_slots = int(d.get("rune_slots", 0))
		var raw_runes: Variant = d.get("runes", [])
		if typeof(raw_runes) == TYPE_ARRAY:
			for r in raw_runes:
				item.runes.append(str(r))
		item.ego_id = str(d.get("ego_id", ""))
		item.ego_name = str(d.get("ego_name", ""))
		item.ego_desc = str(d.get("ego_desc", ""))
		item.value_scrap = int(d.get("value_scrap", 10))
		return item


class AspectDef:
	extends RefCounted
	var id: String = ""
	var name: String = ""
	var flaw_id: String = ""
	var description: String = ""
	var spells: Array = []
	var passive_bonuses: Dictionary = {}

	static func from_dict(d: Dictionary) -> AspectDef:
		var a := AspectDef.new()
		a.id = str(d.get("id", ""))
		a.name = str(d.get("name", ""))
		a.flaw_id = str(d.get("flaw_id", ""))
		a.description = str(d.get("description", ""))
		var sp: Variant = d.get("spells", [])
		if typeof(sp) == TYPE_ARRAY:
			for s in sp:
				a.spells.append(str(s))
		var pb: Variant = d.get("passive_bonuses", {})
		if typeof(pb) == TYPE_DICTIONARY:
			a.passive_bonuses = pb.duplicate(true)
		return a


class FlawDef:
	extends RefCounted
	var id: String = ""
	var name: String = ""
	var description: String = ""
	var rule_tag: String = ""
	var params: Dictionary = {}

	static func from_dict(d: Dictionary) -> FlawDef:
		var f := FlawDef.new()
		f.id = str(d.get("id", ""))
		f.name = str(d.get("name", ""))
		f.description = str(d.get("description", ""))
		f.rule_tag = str(d.get("rule_tag", ""))
		var p: Variant = d.get("params", {})
		if typeof(p) == TYPE_DICTIONARY:
			f.params = p.duplicate(true)
		return f


class AffixDef:
	extends RefCounted
	var id: String = ""
	var name: String = ""
	var slot_filter: String = "any"
	var stat: String = ""
	var min_val: float = 0.0
	var max_val: float = 0.0
	var rarity_min: String = "Uncommon"

	static func from_dict(d: Dictionary) -> AffixDef:
		var ax := AffixDef.new()
		ax.id = str(d.get("id", ""))
		ax.name = str(d.get("name", ""))
		ax.slot_filter = str(d.get("slot_filter", "any"))
		ax.stat = str(d.get("stat", ""))
		ax.min_val = float(d.get("min_val", 0.0))
		ax.max_val = float(d.get("max_val", 0.0))
		ax.rarity_min = str(d.get("rarity_min", "Uncommon"))
		return ax


class RecipeDef:
	extends RefCounted
	var id: String = ""
	var result_def_id: String = ""
	var slot: String = "weapon"
	var name: String = ""
	var description: String = ""
	var scrap_cost: int = 0
	var alloy_cost: int = 0
	var essence_cost: int = 0
	var allow_rift_core: bool = true

	static func from_dict(d: Dictionary) -> RecipeDef:
		var r := RecipeDef.new()
		r.id = str(d.get("id", ""))
		r.result_def_id = str(d.get("result_def_id", ""))
		r.slot = str(d.get("slot", "weapon"))
		r.name = str(d.get("name", ""))
		r.description = str(d.get("description", ""))
		r.scrap_cost = int(d.get("scrap_cost", 0))
		r.alloy_cost = int(d.get("alloy_cost", 0))
		r.essence_cost = int(d.get("essence_cost", 0))
		r.allow_rift_core = bool(d.get("allow_rift_core", true))
		return r


class SpellDef:
	extends RefCounted
	var id: String = ""
	var name: String = ""
	var description: String = ""
	var essence_cost: float = 15.0
	var cooldown: float = 4.0
	var range: float = 300.0
	var kind: String = "line_beam"
	var power: float = 30.0
	var armor_pen: float = 0.0
	var radius: float = 0.0
	var shield_amount: float = 0.0

	static func from_dict(d: Dictionary) -> SpellDef:
		var s := SpellDef.new()
		s.id = str(d.get("id", ""))
		s.name = str(d.get("name", ""))
		s.description = str(d.get("description", ""))
		s.essence_cost = float(d.get("essence_cost", 15.0))
		s.cooldown = float(d.get("cooldown", 4.0))
		s.range = float(d.get("range", 300.0))
		s.kind = str(d.get("kind", "line_beam"))
		s.power = float(d.get("power", 30.0))
		s.armor_pen = float(d.get("armor_pen", 0.0))
		s.radius = float(d.get("radius", 0.0))
		s.shield_amount = float(d.get("shield_amount", 0.0))
		return s


class Unit:
	extends RefCounted
	var id: String = ""
	var name: String = ""
	var faction: String = "enemy"
	var archetype_id: String = ""
	var is_player_hero: bool = false
	var is_elite: bool = false
	var is_echo: bool = false
	var is_rival: bool = false
	var rank: String = "Dormant"
	var pos: Vector2 = Vector2.ZERO
	var vel: Vector2 = Vector2.ZERO
	var facing: float = 0.0
	var radius: float = 16.0
	var status: String = "ACTIVE"
	var ko_timer: float = 0.0
	var in_shadow: bool = false
	var in_outpost: bool = false
	var aspect_id: String = ""
	var flaw_id: String = ""
	var flee_locked: bool = false
	var limbs: Dictionary = {}
	var essence: float = 60.0
	var max_essence: float = 60.0
	var ward_shield: float = 0.0
	var ambush_timer: float = 0.0
	var stats: Dictionary = {
		"melee": 5.0,
		"ranged": 5.0,
		"arcana": 5.0,
		"toughness": 5.0,
		"smithing": 5.0,
		"strength": 5.0,
	}
	var base_speed: float = 155.0
	var base_sight: float = 420.0
	var weapon: ItemInstance = null
	var armor: ItemInstance = null
	var relic: ItemInstance = null
	var ammo: int = 0
	var reload_timer: float = 0.0
	var attack_timer: float = 0.0
	var spell_cooldowns: Dictionary = {}
	var orders: Array = []
	var home_pos: Vector2 = Vector2.ZERO
	var ai_cooldown: float = 0.0
	var echo_drop_chance: float = 0.0

	func init_default_limbs(hp_scale: float = 1.0) -> void:
		var base_map: Dictionary = {
			"head": 75.0,
			"chest": 110.0,
			"stomach": 95.0,
			"left_arm": 80.0,
			"right_arm": 80.0,
			"left_leg": 85.0,
			"right_leg": 85.0,
		}
		limbs.clear()
		for k in ["head", "chest", "stomach", "left_arm", "right_arm", "left_leg", "right_leg"]:
			limbs[k] = LimbState.create(k, base_map[k] * hp_scale)

	func total_hp() -> float:
		var s: float = 0.0
		for k in limbs.keys():
			s += maxf(0.0, limbs[k].hp)
		return s

	func total_max_hp() -> float:
		var s: float = 0.0
		for k in limbs.keys():
			s += limbs[k].max_hp
		return maxf(1.0, s)

	func min_vital_ratio() -> float:
		var best: float = 1.0
		for vk in ["head", "chest", "stomach"]:
			if limbs.has(vk):
				var ls: LimbState = limbs[vk]
				best = minf(best, ls.hp / maxf(1.0, ls.max_hp))
		return best

	static func _v2a(v: Vector2) -> Array:
		return [v.x, v.y]

	static func _a2v(arr: Variant, fallback: Vector2 = Vector2.ZERO) -> Vector2:
		if typeof(arr) == TYPE_VECTOR2:
			return arr
		if typeof(arr) == TYPE_ARRAY and arr.size() >= 2:
			return Vector2(float(arr[0]), float(arr[1]))
		return fallback

	func to_dict() -> Dictionary:
		var limb_dicts: Dictionary = {}
		for k in ["head", "chest", "stomach", "left_arm", "right_arm", "left_leg", "right_leg"]:
			if limbs.has(k):
				limb_dicts[k] = limbs[k].to_dict()
		var order_copy: Array = []
		for o in orders:
			if typeof(o) == TYPE_DICTIONARY:
				order_copy.append(o.duplicate(true))
		var cd_copy: Dictionary = {}
		for k in spell_cooldowns.keys():
			cd_copy[str(k)] = float(spell_cooldowns[k])
		return {
			"id": id,
			"name": name,
			"faction": faction,
			"archetype_id": archetype_id,
			"is_player_hero": is_player_hero,
			"is_elite": is_elite,
			"is_echo": is_echo,
			"is_rival": is_rival,
			"rank": rank,
			"pos": _v2a(pos),
			"vel": _v2a(vel),
			"facing": facing,
			"radius": radius,
			"status": status,
			"ko_timer": ko_timer,
			"in_shadow": in_shadow,
			"in_outpost": in_outpost,
			"aspect_id": aspect_id,
			"flaw_id": flaw_id,
			"flee_locked": flee_locked,
			"limbs": limb_dicts,
			"essence": essence,
			"max_essence": max_essence,
			"ward_shield": ward_shield,
			"ambush_timer": ambush_timer,
			"stats": stats.duplicate(true),
			"base_speed": base_speed,
			"base_sight": base_sight,
			"weapon": weapon.to_dict() if weapon != null else null,
			"armor": armor.to_dict() if armor != null else null,
			"relic": relic.to_dict() if relic != null else null,
			"ammo": ammo,
			"reload_timer": reload_timer,
			"attack_timer": attack_timer,
			"spell_cooldowns": cd_copy,
			"orders": order_copy,
			"home_pos": _v2a(home_pos),
			"ai_cooldown": ai_cooldown,
			"echo_drop_chance": echo_drop_chance,
		}

	static func from_dict(d: Dictionary) -> Unit:
		var u := Unit.new()
		u.id = str(d.get("id", ""))
		u.name = str(d.get("name", "Unit"))
		u.faction = str(d.get("faction", "enemy"))
		u.archetype_id = str(d.get("archetype_id", ""))
		u.is_player_hero = bool(d.get("is_player_hero", false))
		u.is_elite = bool(d.get("is_elite", false))
		u.is_echo = bool(d.get("is_echo", false))
		u.is_rival = bool(d.get("is_rival", false))
		u.rank = str(d.get("rank", "Dormant"))
		u.pos = _a2v(d.get("pos", [0.0, 0.0]))
		u.vel = _a2v(d.get("vel", [0.0, 0.0]))
		u.facing = float(d.get("facing", 0.0))
		u.radius = float(d.get("radius", 16.0))
		u.status = str(d.get("status", "ACTIVE"))
		u.ko_timer = float(d.get("ko_timer", 0.0))
		u.in_shadow = bool(d.get("in_shadow", false))
		u.in_outpost = bool(d.get("in_outpost", false))
		u.aspect_id = str(d.get("aspect_id", ""))
		u.flaw_id = str(d.get("flaw_id", ""))
		u.flee_locked = bool(d.get("flee_locked", false))
		var raw_limbs: Variant = d.get("limbs", {})
		if typeof(raw_limbs) == TYPE_DICTIONARY and not raw_limbs.is_empty():
			for k in ["head", "chest", "stomach", "left_arm", "right_arm", "left_leg", "right_leg"]:
				if raw_limbs.has(k) and typeof(raw_limbs[k]) == TYPE_DICTIONARY:
					u.limbs[k] = LimbState.from_dict(raw_limbs[k])
				else:
					u.limbs[k] = LimbState.create(k, 80.0)
		else:
			u.init_default_limbs(1.0)
		u.essence = float(d.get("essence", 60.0))
		u.max_essence = maxf(1.0, float(d.get("max_essence", 60.0)))
		u.ward_shield = maxf(0.0, float(d.get("ward_shield", 0.0)))
		u.ambush_timer = maxf(0.0, float(d.get("ambush_timer", 0.0)))
		var raw_stats: Variant = d.get("stats", {})
		if typeof(raw_stats) == TYPE_DICTIONARY:
			for sk in ["melee", "ranged", "arcana", "toughness", "smithing", "strength"]:
				u.stats[sk] = float(raw_stats.get(sk, 5.0))
		u.base_speed = float(d.get("base_speed", 155.0))
		u.base_sight = float(d.get("base_sight", 420.0))
		var rw: Variant = d.get("weapon", null)
		u.weapon = ItemInstance.from_dict(rw) if typeof(rw) == TYPE_DICTIONARY else null
		var ra: Variant = d.get("armor", null)
		u.armor = ItemInstance.from_dict(ra) if typeof(ra) == TYPE_DICTIONARY else null
		var rr: Variant = d.get("relic", null)
		u.relic = ItemInstance.from_dict(rr) if typeof(rr) == TYPE_DICTIONARY else null
		u.ammo = int(d.get("ammo", 0))
		u.reload_timer = maxf(0.0, float(d.get("reload_timer", 0.0)))
		u.attack_timer = maxf(0.0, float(d.get("attack_timer", 0.0)))
		var raw_cds: Variant = d.get("spell_cooldowns", {})
		if typeof(raw_cds) == TYPE_DICTIONARY:
			for ck in raw_cds.keys():
				u.spell_cooldowns[str(ck)] = float(raw_cds[ck])
		var raw_orders: Variant = d.get("orders", [])
		if typeof(raw_orders) == TYPE_ARRAY:
			for o in raw_orders:
				if typeof(o) == TYPE_DICTIONARY:
					u.orders.append(o.duplicate(true))
		u.home_pos = _a2v(d.get("home_pos", [u.pos.x, u.pos.y]))
		u.ai_cooldown = float(d.get("ai_cooldown", 0.0))
		u.echo_drop_chance = float(d.get("echo_drop_chance", 0.0))
		return u


class RivalState:
	extends RefCounted
	var unit_id: String = "veylan"
	var stage: String = "OUTPOST_PREP"
	var stage_timer: float = 0.0
	var fate_power: int = 35
	var kills: int = 0
	var cache_claimed: bool = false
	var rift_cleared: bool = false
	var bounty_active: bool = false
	var next_target_id: String = ""
	var next_target_pos: Vector2 = Vector2.ZERO
	var eta_seconds: float = 35.0
	var last_rumor_stage: String = ""

	func to_dict() -> Dictionary:
		return {
			"unit_id": unit_id,
			"stage": stage,
			"stage_timer": stage_timer,
			"fate_power": fate_power,
			"kills": kills,
			"cache_claimed": cache_claimed,
			"rift_cleared": rift_cleared,
			"bounty_active": bounty_active,
			"next_target_id": next_target_id,
			"next_target_pos": [next_target_pos.x, next_target_pos.y],
			"eta_seconds": eta_seconds,
			"last_rumor_stage": last_rumor_stage,
		}

	static func from_dict(d: Dictionary) -> RivalState:
		var r := RivalState.new()
		r.unit_id = str(d.get("unit_id", "veylan"))
		r.stage = str(d.get("stage", "OUTPOST_PREP"))
		r.stage_timer = float(d.get("stage_timer", 0.0))
		r.fate_power = int(d.get("fate_power", 35))
		r.kills = int(d.get("kills", 0))
		r.cache_claimed = bool(d.get("cache_claimed", false))
		r.rift_cleared = bool(d.get("rift_cleared", false))
		r.bounty_active = bool(d.get("bounty_active", false))
		r.next_target_id = str(d.get("next_target_id", ""))
		var ntp: Variant = d.get("next_target_pos", [0.0, 0.0])
		if typeof(ntp) == TYPE_ARRAY and ntp.size() >= 2:
			r.next_target_pos = Vector2(float(ntp[0]), float(ntp[1]))
		r.eta_seconds = float(d.get("eta_seconds", 0.0))
		r.last_rumor_stage = str(d.get("last_rumor_stage", ""))
		return r


class RumorEvent:
	extends RefCounted
	var id: String = ""
	var tick: int = 0
	var time_sec: float = 0.0
	var title: String = ""
	var detail: String = ""
	var category: String = "foresight"
	var target_pos: Vector2 = Vector2.ZERO
	var eta_seconds: float = 0.0
	var urgent: bool = false

	func to_dict() -> Dictionary:
		return {
			"id": id,
			"tick": tick,
			"time_sec": time_sec,
			"title": title,
			"detail": detail,
			"category": category,
			"target_pos": [target_pos.x, target_pos.y],
			"eta_seconds": eta_seconds,
			"urgent": urgent,
		}

	static func from_dict(d: Dictionary) -> RumorEvent:
		var r := RumorEvent.new()
		r.id = str(d.get("id", ""))
		r.tick = int(d.get("tick", 0))
		r.time_sec = float(d.get("time_sec", 0.0))
		r.title = str(d.get("title", ""))
		r.detail = str(d.get("detail", ""))
		r.category = str(d.get("category", "foresight"))
		var tp: Variant = d.get("target_pos", [0.0, 0.0])
		if typeof(tp) == TYPE_ARRAY and tp.size() >= 2:
			r.target_pos = Vector2(float(tp[0]), float(tp[1]))
		r.eta_seconds = float(d.get("eta_seconds", 0.0))
		r.urgent = bool(d.get("urgent", false))
		return r


class Command:
	extends RefCounted
	var type: String = ""
	var payload: Dictionary = {}

	static func make(cmd_type: String, cmd_payload: Dictionary = {}) -> Dictionary:
		var d: Dictionary = cmd_payload.duplicate(true)
		d["type"] = cmd_type
		return d


class WorldState:
	extends RefCounted
	var seed: int = 1337
	var rng_state: int = 1337
	var tick: int = 0
	var sim_time: float = 0.0
	var started: bool = false
	var paused: bool = false
	var speed_mult: int = 1
	var player_fate: int = 0
	var world_threat: int = 0
	var active_title: String = "Ash-Born Nobody"
	var titles: Array = ["Ash-Born Nobody"]
	var fate_usurped: bool = false
	var resources: Dictionary = {
		"scrap": 60,
		"alloys": 8,
		"essence_shards": 20,
		"rift_cores": 0,
	}
	var inventory: Array = []
	var units: Dictionary = {}
	var squad_ids: Array = []
	var projectiles: Array = []
	var outpost: Dictionary = {}
	var shadow_zones: Array = []
	var salvage_nodes: Array = []
	var relic_cache: Dictionary = {}
	var rift_gate: Dictionary = {}
	var echo_drops: Array = []
	var rival: RivalState = RivalState.new()
	var rumors: Array = []
	var next_seq_id: int = 100

	func alloc_id(prefix: String) -> String:
		next_seq_id += 1
		return "%s_%05d" % [prefix, next_seq_id]

	func get_squad_units() -> Array[Unit]:
		var out: Array[Unit] = []
		for uid in squad_ids:
			if units.has(uid):
				out.append(units[uid])
		return out

	func to_dict() -> Dictionary:
		var inv_arr: Array = []
		for item in inventory:
			inv_arr.append(item.to_dict())

		var sorted_unit_keys: Array = units.keys()
		sorted_unit_keys.sort()
		var unit_dicts: Dictionary = {}
		for uk in sorted_unit_keys:
			unit_dicts[str(uk)] = units[uk].to_dict()

		var sq_copy: Array = []
		for sid in squad_ids:
			sq_copy.append(str(sid))

		var title_copy: Array = []
		for t in titles:
			title_copy.append(str(t))

		var proj_arr: Array = []
		for p in projectiles:
			proj_arr.append(p.duplicate(true))

		var sz_arr: Array = []
		for sz in shadow_zones:
			sz_arr.append(sz.duplicate(true))

		var sn_arr: Array = []
		for sn in salvage_nodes:
			var sn_c: Dictionary = sn.duplicate(true)
			for ik in ["scrap", "alloys", "essence_shards"]:
				if sn_c.has(ik):
					sn_c[ik] = int(sn_c[ik])
			sn_arr.append(sn_c)

		var out_copy: Dictionary = outpost.duplicate(true)
		if out_copy.has("recruit_cost"):
			out_copy["recruit_cost"] = int(out_copy["recruit_cost"])

		var rg_copy: Dictionary = rift_gate.duplicate(true)
		for rk in ["wave", "max_waves"]:
			if rg_copy.has(rk):
				rg_copy[rk] = int(rg_copy[rk])

		var echo_arr: Array = []
		for ed in echo_drops:
			echo_arr.append(ed.duplicate(true))

		var rumor_arr: Array = []
		for rm in rumors:
			rumor_arr.append(rm.to_dict())

		return {
			"seed": seed,
			"rng_state": rng_state,
			"tick": tick,
			"sim_time": sim_time,
			"started": started,
			"paused": paused,
			"speed_mult": speed_mult,
			"player_fate": player_fate,
			"world_threat": world_threat,
			"active_title": active_title,
			"titles": title_copy,
			"fate_usurped": fate_usurped,
			"resources": resources.duplicate(true),
			"inventory": inv_arr,
			"units": unit_dicts,
			"squad_ids": sq_copy,
			"projectiles": proj_arr,
			"outpost": out_copy,
			"shadow_zones": sz_arr,
			"salvage_nodes": sn_arr,
			"relic_cache": relic_cache.duplicate(true),
			"rift_gate": rg_copy,
			"echo_drops": echo_arr,
			"rival": rival.to_dict(),
			"rumors": rumor_arr,
			"next_seq_id": next_seq_id,
		}

	static func from_dict(d: Dictionary) -> WorldState:
		var w := WorldState.new()
		w.seed = int(d.get("seed", 1337))
		w.rng_state = int(d.get("rng_state", w.seed))
		w.tick = int(d.get("tick", 0))
		w.sim_time = float(d.get("sim_time", 0.0))
		w.started = bool(d.get("started", false))
		w.paused = bool(d.get("paused", false))
		w.speed_mult = int(d.get("speed_mult", 1))
		w.player_fate = int(d.get("player_fate", 0))
		w.world_threat = int(d.get("world_threat", 0))
		w.active_title = str(d.get("active_title", "Ash-Born Nobody"))
		w.titles.clear()
		var raw_titles: Variant = d.get("titles", [])
		if typeof(raw_titles) == TYPE_ARRAY:
			for t in raw_titles:
				w.titles.append(str(t))
		if w.titles.is_empty():
			w.titles.append(w.active_title)
		w.fate_usurped = bool(d.get("fate_usurped", false))

		var raw_res: Variant = d.get("resources", {})
		if typeof(raw_res) == TYPE_DICTIONARY:
			for rk in ["scrap", "alloys", "essence_shards", "rift_cores"]:
				w.resources[rk] = int(raw_res.get(rk, 0))

		var raw_inv: Variant = d.get("inventory", [])
		if typeof(raw_inv) == TYPE_ARRAY:
			for item_d in raw_inv:
				if typeof(item_d) == TYPE_DICTIONARY:
					w.inventory.append(ItemInstance.from_dict(item_d))

		var raw_units: Variant = d.get("units", {})
		if typeof(raw_units) == TYPE_DICTIONARY:
			for uk in raw_units.keys():
				if typeof(raw_units[uk]) == TYPE_DICTIONARY:
					w.units[str(uk)] = Unit.from_dict(raw_units[uk])

		var raw_sq: Variant = d.get("squad_ids", [])
		if typeof(raw_sq) == TYPE_ARRAY:
			for sid in raw_sq:
				w.squad_ids.append(str(sid))

		var raw_proj: Variant = d.get("projectiles", [])
		if typeof(raw_proj) == TYPE_ARRAY:
			for p in raw_proj:
				if typeof(p) == TYPE_DICTIONARY:
					w.projectiles.append(p.duplicate(true))

		var raw_outpost: Variant = d.get("outpost", {})
		if typeof(raw_outpost) == TYPE_DICTIONARY:
			w.outpost = raw_outpost.duplicate(true)
			if w.outpost.has("recruit_cost"):
				w.outpost["recruit_cost"] = int(w.outpost["recruit_cost"])

		var raw_sz: Variant = d.get("shadow_zones", [])
		if typeof(raw_sz) == TYPE_ARRAY:
			for sz in raw_sz:
				if typeof(sz) == TYPE_DICTIONARY:
					w.shadow_zones.append(sz.duplicate(true))

		var raw_sn: Variant = d.get("salvage_nodes", [])
		if typeof(raw_sn) == TYPE_ARRAY:
			for sn in raw_sn:
				if typeof(sn) == TYPE_DICTIONARY:
					var sn_c: Dictionary = sn.duplicate(true)
					for ik in ["scrap", "alloys", "essence_shards"]:
						if sn_c.has(ik):
							sn_c[ik] = int(sn_c[ik])
					w.salvage_nodes.append(sn_c)

		var raw_rc: Variant = d.get("relic_cache", {})
		if typeof(raw_rc) == TYPE_DICTIONARY:
			w.relic_cache = raw_rc.duplicate(true)

		var raw_rg: Variant = d.get("rift_gate", {})
		if typeof(raw_rg) == TYPE_DICTIONARY:
			w.rift_gate = raw_rg.duplicate(true)
			for rk in ["wave", "max_waves"]:
				if w.rift_gate.has(rk):
					w.rift_gate[rk] = int(w.rift_gate[rk])

		var raw_echo: Variant = d.get("echo_drops", [])
		if typeof(raw_echo) == TYPE_ARRAY:
			for ed in raw_echo:
				if typeof(ed) == TYPE_DICTIONARY:
					w.echo_drops.append(ed.duplicate(true))

		var raw_rival: Variant = d.get("rival", {})
		if typeof(raw_rival) == TYPE_DICTIONARY:
			w.rival = RivalState.from_dict(raw_rival)

		var raw_rumors: Variant = d.get("rumors", [])
		if typeof(raw_rumors) == TYPE_ARRAY:
			for rm in raw_rumors:
				if typeof(rm) == TYPE_DICTIONARY:
					w.rumors.append(RumorEvent.from_dict(rm))

		w.next_seq_id = int(d.get("next_seq_id", 100))
		return w
