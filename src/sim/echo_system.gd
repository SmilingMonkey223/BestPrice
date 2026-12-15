class_name EchoSystem
extends RefCounted

## Deterministic Echo drop spawning and squad binding.
## Strictly headless: zero rendering or global RNG dependencies.

const BIND_RANGE_PX: float = 140.0


static func try_spawn_echo_drop(
	world: SimTypes.WorldState,
	defeated_unit: SimTypes.Unit,
	force_spawn: bool,
	rng: SimRng,
	events: Array
) -> void:
	if world == null or defeated_unit == null:
		return
	if defeated_unit.faction != "enemy":
		return
	if not defeated_unit.is_elite and not force_spawn:
		return

	# Prevent duplicate Echo drops from the same source unit.
	for ed in world.echo_drops:
		if typeof(ed) == TYPE_DICTIONARY and str(ed.get("source_unit_id", "")) == defeated_unit.id:
			return

	if not force_spawn:
		if rng == null or not rng.chance(defeated_unit.echo_drop_chance):
			return

	var drop_pos: Vector2 = SimTypes.clamp_to_map(defeated_unit.pos)
	var echo_id: String = world.alloc_id("echo")
	var echo_name: String = "Echo of " + defeated_unit.name
	var drop: Dictionary = {
		"id": echo_id,
		"source_unit_id": defeated_unit.id,
		"name": echo_name,
		"archetype_id": "warden_echo",
		"pos": [drop_pos.x, drop_pos.y],
		"aspect_id": "aegis_bulwark",
		"flaw_id": "iron_oath",
		"bound": false,
	}
	world.echo_drops.append(drop)

	events.append({
		"type": "echo_drop",
		"echo_id": echo_id,
		"source_unit_id": defeated_unit.id,
		"name": echo_name,
		"pos": [drop_pos.x, drop_pos.y],
	})
	var msg: String = "Echo Manifested: " + echo_name
	events.append({
		"type": "toast",
		"text": msg,
		"message": msg,
		"color": "violet",
	})


static func bind_echo(
	world: SimTypes.WorldState,
	binder: SimTypes.Unit,
	echo_id: String,
	data: DataRegistry,
	events: Array
) -> Dictionary:
	if world == null or data == null:
		return {"ok": false, "reason": "Invalid state"}
	if binder == null or binder.status != "ACTIVE" or binder.faction != "player":
		return {"ok": false, "reason": "Binder must be an active player unit"}
	if world.squad_ids.size() >= SimTypes.MAX_SQUAD_M1:
		return {"ok": false, "reason": "Squad cap (%d) reached" % SimTypes.MAX_SQUAD_M1}

	var target_echo: Dictionary = {}
	var found: bool = false
	var best_dist: float = INF

	for ed_var in world.echo_drops:
		if typeof(ed_var) != TYPE_DICTIONARY:
			continue
		var ed: Dictionary = ed_var
		if bool(ed.get("bound", false)):
			continue
		if echo_id != "":
			if str(ed.get("id", "")) == echo_id:
				target_echo = ed
				found = true
				break
		else:
			var ep: Vector2 = SimTypes.arr_to_vec2(ed.get("pos", [0.0, 0.0]))
			var d: float = binder.pos.distance_to(ep)
			if d < best_dist:
				best_dist = d
				target_echo = ed
				found = true

	if not found:
		return {"ok": false, "reason": "No unbound Echo available"}

	var echo_pos: Vector2 = SimTypes.arr_to_vec2(target_echo.get("pos", [0.0, 0.0]))
	if binder.pos.distance_to(echo_pos) > BIND_RANGE_PX:
		return {"ok": false, "reason": "Move within 140px of the Echo to bind it"}

	var custom_uid: String = world.alloc_id("echo_unit")
	var archetype_id: String = str(target_echo.get("archetype_id", "warden_echo"))
	var spawn_pos: Vector2 = SimTypes.clamp_to_map(echo_pos)
	var echo_unit: SimTypes.Unit = data.make_unit_from_template(world, archetype_id, custom_uid, spawn_pos)
	if echo_unit == null:
		return {"ok": false, "reason": "Missing Echo unit template: " + archetype_id}

	echo_unit.name = str(target_echo.get("name", "Bound Echo"))
	echo_unit.faction = "player"
	echo_unit.is_echo = true
	echo_unit.is_elite = false
	echo_unit.rank = "Awakened"
	echo_unit.aspect_id = str(target_echo.get("aspect_id", "aegis_bulwark"))
	echo_unit.flaw_id = str(target_echo.get("flaw_id", "iron_oath"))
	echo_unit.pos = spawn_pos
	echo_unit.home_pos = spawn_pos
	echo_unit.status = "ACTIVE"

	world.units[echo_unit.id] = echo_unit
	if not world.squad_ids.has(echo_unit.id):
		world.squad_ids.append(echo_unit.id)

	target_echo["bound"] = true
	world.player_fate += 10

	events.append({
		"type": "echo_bound",
		"echo_id": str(target_echo.get("id", "")),
		"unit_id": echo_unit.id,
		"name": echo_unit.name,
		"pos": [spawn_pos.x, spawn_pos.y],
	})
	var msg: String = "Echo Bound: %s joined squad (+10 Fate)" % echo_unit.name
	events.append({
		"type": "toast",
		"text": msg,
		"message": msg,
		"color": "violet",
	})

	return {"ok": true, "unit": echo_unit, "echo": target_echo}
