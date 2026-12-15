extends Node2D

## Main Godot 4 controller bridging headless Simulation with thin View renderers,
## CameraController, HudBar, modals, F5/F9 save/load, and --smoke-verify screenshot capture.

const QUICKSAVE_PATH: String = "user://ash_and_fate_quicksave.json"

@onready var world_renderer: WorldRenderer = $WorldRenderer
@onready var unit_renderer: UnitRenderer = $UnitRenderer
@onready var fx_layer: FxLayer = $FxLayer
@onready var camera: CameraController = $CameraController
@onready var ui_layer: CanvasLayer = $UiLayer
@onready var hud_bar: HudBar = $UiLayer/HudBar
@onready var char_create_modal: CharCreateModal = $UiLayer/CharCreateModal
@onready var forge_modal: ForgeModal = $UiLayer/ForgeModal
@onready var rumor_modal: RumorModal = $UiLayer/RumorModal
@onready var outpost_modal: OutpostModal = $UiLayer/OutpostModal
@onready var pause_modal: PauseMenuModal = $UiLayer/PauseMenuModal

var sim: Simulation = Simulation.new()
var selected_ids: Array = []
var primed_spell_id: String = ""
var hovered_unit_id: String = ""
var last_crafted_item_id: String = ""
var _elapsed: float = 0.0
var _smoke_running: bool = false


func _ready() -> void:
	var theme := UiTheme.build_theme()
	hud_bar.theme = theme
	char_create_modal.theme = theme
	forge_modal.theme = theme
	rumor_modal.theme = theme
	outpost_modal.theme = theme
	pause_modal.theme = theme

	_connect_signals()
	sim.new_game(1337)

	if _is_smoke_verify():
		_smoke_running = true
		call_deferred("_run_smoke_verify")
		return

	_open_char_create()
	_sync_all_views()


func _is_smoke_verify() -> bool:
	for arg in OS.get_cmdline_user_args():
		if str(arg) == "--smoke-verify":
			return true
	for arg in OS.get_cmdline_args():
		if str(arg) == "--smoke-verify":
			return true
	return false


func _connect_signals() -> void:
	camera.selection_changed.connect(_on_camera_selection_changed)
	camera.rmb_order_requested.connect(_on_rmb_order_requested)

	hud_bar.speed_selected.connect(_on_speed_selected)
	hud_bar.pause_toggled.connect(_on_pause_toggled)
	hud_bar.open_forge.connect(func() -> void: _toggle_modal(forge_modal))
	hud_bar.open_rumors.connect(func() -> void: _toggle_modal(rumor_modal))
	hud_bar.open_outpost.connect(func() -> void: _toggle_modal(outpost_modal))
	hud_bar.open_pause_menu.connect(func() -> void: _toggle_modal(pause_modal))
	hud_bar.unit_card_clicked.connect(_on_hud_unit_clicked)
	hud_bar.spell_clicked.connect(_on_hud_spell_clicked)
	hud_bar.bind_echo_clicked.connect(_on_hud_bind_echo)
	hud_bar.minimap_clicked.connect(func(wpos: Vector2) -> void: camera.pan_to(wpos))

	char_create_modal.character_created.connect(_on_character_created)

	forge_modal.craft_requested.connect(_on_forge_craft)
	forge_modal.equip_requested.connect(_on_forge_equip)
	forge_modal.socket_requested.connect(_on_forge_socket)
	forge_modal.rename_requested.connect(_on_forge_rename)
	forge_modal.closed.connect(_close_all_modals)

	rumor_modal.locate_pos_requested.connect(func(wpos: Vector2) -> void:
		_close_all_modals()
		camera.pan_to(wpos)
	)
	rumor_modal.title_selected.connect(func(t: String) -> void:
		sim.apply_command({"type": "select_title", "title": t})
		_sync_all_views()
	)
	rumor_modal.closed.connect(_close_all_modals)

	outpost_modal.recruit_requested.connect(_on_recruit_requested)
	outpost_modal.trade_requested.connect(_on_trade_requested)
	outpost_modal.closed.connect(_close_all_modals)

	pause_modal.resume_requested.connect(_close_all_modals)
	pause_modal.save_requested.connect(_quicksave)
	pause_modal.load_requested.connect(_quickload)
	pause_modal.new_run_requested.connect(func() -> void:
		sim.new_game(1337 + int(Time.get_ticks_msec() % 9000))
		fx_layer.clear()
		selected_ids.clear()
		primed_spell_id = ""
		last_crafted_item_id = ""
		_open_char_create()
		_sync_all_views()
	)
	pause_modal.quit_requested.connect(func() -> void: get_tree().quit(0))


func _process(delta: float) -> void:
	if _smoke_running:
		return

	_elapsed += delta
	var ui_blocked: bool = _any_modal_open()

	camera.update_camera(delta, fx_layer, ui_blocked)
	fx_layer.step_fx(delta, camera.position)
	hud_bar.step_ui(delta)

	var mworld: Vector2 = get_global_mouse_position()
	hovered_unit_id = "" if ui_blocked else camera.find_hovered_unit(mworld, sim)

	if not ui_blocked and sim.world != null and sim.world.started:
		if fx_layer.hitstop_remaining <= 0.0:
			var prev_tick: int = sim.world.tick
			var ticks: int = sim.step_frame(delta)
			if ticks > 0 or sim.world.tick != prev_tick:
				_consume_sim_events()
		else:
			# Still consume any command-generated events immediately even during hitstop
			_consume_sim_events()
	else:
		_consume_sim_events()

	_sync_all_views()


func _unhandled_input(event: InputEvent) -> void:
	if _smoke_running or event == null:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if _is_text_input_focused():
			if event.keycode == KEY_ESCAPE:
				var focus_owner: Control = get_viewport().gui_get_focus_owner()
				if focus_owner != null:
					focus_owner.release_focus()
			return

		if event.keycode == KEY_ESCAPE:
			if primed_spell_id != "":
				primed_spell_id = ""
				_sync_all_views()
				return
			if char_create_modal.visible:
				return
			if forge_modal.visible or rumor_modal.visible or outpost_modal.visible:
				_close_all_modals()
				return
			_toggle_modal(pause_modal)
			return

		if char_create_modal.visible:
			return

		if event.keycode == KEY_F5:
			_quicksave()
			return
		if event.keycode == KEY_F9:
			_quickload()
			return
		if event.keycode == KEY_F:
			_toggle_modal(forge_modal)
			return
		if event.keycode == KEY_B:
			_toggle_modal(rumor_modal)
			return
		if event.keycode == KEY_T:
			_toggle_modal(outpost_modal)
			return

		if _any_modal_open():
			return

		match event.keycode:
			KEY_SPACE:
				_on_pause_toggled()
				return
			KEY_1:
				_on_speed_selected(1)
				return
			KEY_2:
				_on_speed_selected(2)
				return
			KEY_3:
				_on_speed_selected(4)
				return
			KEY_Q:
				_cast_spell_at_cursor("shadow_step")
				return
			KEY_E:
				_cast_spell_at_cursor("arc_lance")
				return
			KEY_R:
				_cast_spell_at_cursor("siphon_ward")
				return

	# Handle primed spell click before camera selection
	if not _any_modal_open() and primed_spell_id != "" and event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
			var sp: String = primed_spell_id
			primed_spell_id = ""
			_cast_spell_at_cursor(sp)
			get_viewport().set_input_as_handled()
			return

	camera.handle_world_input(event, sim, fx_layer, _any_modal_open())


func _is_text_input_focused() -> bool:
	var focus: Control = get_viewport().gui_get_focus_owner()
	return (focus is LineEdit) or (focus is TextEdit)


func _any_modal_open() -> bool:
	return (
		char_create_modal.visible
		or forge_modal.visible
		or rumor_modal.visible
		or outpost_modal.visible
		or pause_modal.visible
	)


func _open_char_create() -> void:
	forge_modal.visible = false
	rumor_modal.visible = false
	outpost_modal.visible = false
	pause_modal.visible = false
	char_create_modal.open_modal(sim.data)
	char_create_modal.visible = true


func _close_all_modals() -> void:
	forge_modal.visible = false
	rumor_modal.visible = false
	outpost_modal.visible = false
	pause_modal.visible = false
	if sim.world != null and not sim.world.started:
		char_create_modal.visible = true


func _toggle_modal(target: Control) -> void:
	if char_create_modal.visible:
		return
	var was_visible: bool = target.visible
	_close_all_modals()
	if not was_visible:
		target.visible = true
		_sync_open_modals()


func _sync_all_views() -> void:
	world_renderer.sync_world(sim, selected_ids, _elapsed)
	unit_renderer.sync_world(sim, selected_ids, hovered_unit_id, _elapsed)
	hud_bar.sync_state(sim, selected_ids, primed_spell_id)
	_sync_open_modals()


func _sync_open_modals() -> void:
	var primary_uid: String = _primary_selected_unit_id()
	if forge_modal.visible:
		forge_modal.sync_state(sim, primary_uid, last_crafted_item_id)
	if rumor_modal.visible:
		rumor_modal.sync_state(sim)
	if outpost_modal.visible:
		outpost_modal.sync_state(sim)


func _consume_sim_events() -> void:
	if sim.events_this_tick.is_empty():
		return
	fx_layer.ingest_sim_events(sim.events_this_tick)
	for ev_var in sim.events_this_tick:
		if typeof(ev_var) != TYPE_DICTIONARY:
			continue
		var ev: Dictionary = ev_var
		if str(ev.get("type", "")) == "toast":
			hud_bar.push_toast(str(ev.get("text", ev.get("message", ""))), str(ev.get("color", "cyan")))
	sim.events_this_tick.clear()


func _primary_selected_unit_id() -> String:
	if sim.world == null:
		return "hero_1"
	for sid in selected_ids:
		var uid: String = str(sid)
		if sim.world.units.has(uid):
			var u: SimTypes.Unit = sim.world.units[uid]
			if u != null and u.faction == "player" and u.status == "ACTIVE":
				return uid
	if not sim.world.squad_ids.is_empty():
		return str(sim.world.squad_ids[0])
	return "hero_1"


func _active_selected_ids() -> Array:
	if sim.world == null:
		return []
	var out: Array = []
	for sid in selected_ids:
		var uid: String = str(sid)
		if sim.world.units.has(uid):
			var u: SimTypes.Unit = sim.world.units[uid]
			if u != null and u.faction == "player" and u.status == "ACTIVE":
				out.append(uid)
	if out.is_empty() and sim.world.units.has("hero_1"):
		var hero: SimTypes.Unit = sim.world.units["hero_1"]
		if hero != null and hero.status == "ACTIVE":
			out.append("hero_1")
	return out


func _on_character_created(hero_name: String, aspect_id: String, weapon_id: String) -> void:
	char_create_modal.visible = false
	sim.apply_command({
		"type": "create_character",
		"name": hero_name,
		"aspect_id": aspect_id,
		"weapon_id": weapon_id,
	})
	selected_ids = ["hero_1"]
	var hero: SimTypes.Unit = sim.world.units.get("hero_1", null)
	if hero != null:
		camera.pan_to(hero.pos)
	_consume_sim_events()
	_sync_all_views()


func _on_camera_selection_changed(unit_ids: Array) -> void:
	selected_ids = unit_ids.duplicate()
	_sync_all_views()


func _on_hud_unit_clicked(unit_id: String) -> void:
	selected_ids = [unit_id]
	if sim.world != null and sim.world.units.has(unit_id):
		var u: SimTypes.Unit = sim.world.units[unit_id]
		if u != null:
			camera.pan_to(u.pos)
	_sync_all_views()


func _on_hud_spell_clicked(spell_id: String) -> void:
	if primed_spell_id == spell_id:
		primed_spell_id = ""
	else:
		primed_spell_id = spell_id
		hud_bar.push_toast("Click target location to cast %s (Esc to cancel)" % spell_id.replace("_", " ").capitalize(), "cyan")
	_sync_all_views()


func _cast_spell_at_cursor(spell_id: String) -> void:
	if sim.world == null or not sim.world.started:
		return
	var caster_id: String = _primary_selected_unit_id()
	var wpos: Vector2 = get_global_mouse_position()
	var res: Dictionary = sim.apply_command({
		"type": "cast_spell",
		"unit_id": caster_id,
		"spell_id": spell_id,
		"target_pos": [wpos.x, wpos.y],
	})
	if not bool(res.get("ok", false)):
		hud_bar.push_toast("Cannot cast: %s" % str(res.get("reason", "unavailable")).replace("_", " "), "amber")
	_consume_sim_events()
	_sync_all_views()


func _on_hud_bind_echo(echo_id: String) -> void:
	var uid: String = _primary_selected_unit_id()
	var res: Dictionary = sim.apply_command({
		"type": "bind_echo",
		"unit_id": uid,
		"echo_id": echo_id,
	})
	if not bool(res.get("ok", false)):
		hud_bar.push_toast(str(res.get("reason", "Failed to bind Echo")), "crimson")
	_consume_sim_events()
	_sync_all_views()


func _on_rmb_order_requested(world_pos: Vector2, queued: bool) -> void:
	if sim.world == null or not sim.world.started:
		return

	var order_units: Array = _active_selected_ids()
	if order_units.is_empty():
		hud_bar.push_toast("No active unit selected.", "amber")
		return
	var lead_uid: String = str(order_units[0])

	# 1. Hostile unit (or Veylan clicked directly)
	var clicked_enemy: SimTypes.Unit = _find_unit_at_pos(world_pos, true)
	if clicked_enemy != null:
		sim.apply_command({
			"type": "attack_target",
			"unit_ids": order_units,
			"target_id": clicked_enemy.id,
			"queue": queued,
		})
		_consume_sim_events()
		_sync_all_views()
		return

	# 2. Unbound Echo drop
	for ed_var in sim.world.echo_drops:
		if typeof(ed_var) != TYPE_DICTIONARY:
			continue
		var ed: Dictionary = ed_var
		if bool(ed.get("bound", false)):
			continue
		var ep: Vector2 = SimTypes.arr_to_vec2(ed.get("pos", [0.0, 0.0]))
		if world_pos.distance_to(ep) <= 46.0:
			sim.apply_command({
				"type": "interact_object",
				"unit_id": lead_uid,
				"kind": "bind_echo",
				"target_id": str(ed.get("id", "")),
				"target_pos": [ep.x, ep.y],
				"queue": queued,
			})
			_sync_all_views()
			return

	# 3. Unclaimed Hidden Relic Cache
	if not sim.world.relic_cache.is_empty() and not bool(sim.world.relic_cache.get("claimed", false)):
		var cp: Vector2 = SimTypes.arr_to_vec2(sim.world.relic_cache.get("pos", [3150.0, 980.0]))
		if world_pos.distance_to(cp) <= 78.0:
			sim.apply_command({
				"type": "interact_object",
				"unit_id": lead_uid,
				"kind": "claim_cache",
				"target_id": str(sim.world.relic_cache.get("id", "hidden_relic_cache")),
				"target_pos": [cp.x, cp.y],
				"queue": queued,
			})
			_sync_all_views()
			return

	# 4. Minor Rift Gate
	if not sim.world.rift_gate.is_empty() and str(sim.world.rift_gate.get("state", "IDLE")) == "IDLE":
		var rp: Vector2 = SimTypes.arr_to_vec2(sim.world.rift_gate.get("pos", [3220.0, 3050.0]))
		if world_pos.distance_to(rp) <= 95.0:
			sim.apply_command({
				"type": "interact_object",
				"unit_id": lead_uid,
				"kind": "enter_rift",
				"target_id": str(sim.world.rift_gate.get("id", "minor_rift_gate")),
				"target_pos": [rp.x, rp.y],
				"queue": queued,
			})
			_sync_all_views()
			return

	# 5. Unlooted Salvage Node
	for sn_var in sim.world.salvage_nodes:
		if typeof(sn_var) != TYPE_DICTIONARY:
			continue
		var sn: Dictionary = sn_var
		if bool(sn.get("looted", false)) or bool(sn.get("claimed", false)) or bool(sn.get("depleted", false)):
			continue
		var sp: Vector2 = SimTypes.arr_to_vec2(sn.get("pos", [0.0, 0.0]))
		if world_pos.distance_to(sp) <= 50.0:
			sim.apply_command({
				"type": "interact_object",
				"unit_id": lead_uid,
				"kind": "salvage",
				"target_id": str(sn.get("id", "")),
				"target_pos": [sp.x, sp.y],
				"queue": queued,
			})
			_sync_all_views()
			return

	# 6. Outpost station shortcuts (Forge anvil / Trader / Rumor pylon)
	if not sim.world.outpost.is_empty():
		var forge_p: Vector2 = SimTypes.arr_to_vec2(sim.world.outpost.get("forge_pos", [650.0, 2080.0]))
		var trader_p: Vector2 = SimTypes.arr_to_vec2(sim.world.outpost.get("trader_pos", [800.0, 2070.0]))
		var board_p: Vector2 = SimTypes.arr_to_vec2(sim.world.outpost.get("board_pos", [730.0, 1890.0]))
		if world_pos.distance_to(forge_p) <= 40.0:
			_toggle_modal(forge_modal)
			return
		if world_pos.distance_to(trader_p) <= 40.0:
			_toggle_modal(outpost_modal)
			return
		if world_pos.distance_to(board_p) <= 40.0:
			_toggle_modal(rumor_modal)
			return

	# 7. Default ground move (spread squad slightly when ordering multiple units)
	if order_units.size() == 1:
		var mv: Dictionary = sim.apply_command({
			"type": "move_unit",
			"unit_ids": order_units,
			"target_pos": [world_pos.x, world_pos.y],
			"queue": queued,
		})
		if not bool(mv.get("ok", false)) and mv.has("reason"):
			hud_bar.push_toast(str(mv["reason"]), "amber")
	else:
		var idx: int = 0
		for uid in order_units:
			var ang: float = (TAU / float(order_units.size())) * float(idx)
			var offset: Vector2 = Vector2(cos(ang), sin(ang)) * 28.0
			var dest: Vector2 = SimTypes.clamp_to_map(world_pos + offset)
			var mv: Dictionary = sim.apply_command({
				"type": "move_unit",
				"unit_ids": [uid],
				"target_pos": [dest.x, dest.y],
				"queue": queued,
			})
			if not bool(mv.get("ok", false)) and mv.has("reason"):
				hud_bar.push_toast(str(mv["reason"]), "amber")
			idx += 1

	_consume_sim_events()
	_sync_all_views()


func _find_unit_at_pos(world_pos: Vector2, hostile_only: bool) -> SimTypes.Unit:
	if sim.world == null:
		return null
	var best: SimTypes.Unit = null
	var best_d: float = INF
	var keys: Array = sim.world.units.keys()
	keys.sort()
	for k in keys:
		var u: SimTypes.Unit = sim.world.units[k]
		if u == null or u.status != "ACTIVE":
			continue
		if hostile_only and u.faction == "player":
			continue
		var hit_r: float = maxf(u.radius + 12.0, 28.0)
		var d: float = world_pos.distance_to(u.pos)
		if d <= hit_r and d < best_d:
			best_d = d
			best = u
	return best


func _on_speed_selected(spd: int) -> void:
	sim.apply_command({"type": "set_speed", "speed": spd})
	_sync_all_views()


func _on_pause_toggled() -> void:
	sim.apply_command({"type": "toggle_pause"})
	_sync_all_views()


func _on_forge_craft(crafter_id: String, recipe_id: String, use_rift_core: bool, custom_name: String) -> void:
	var res: Dictionary = sim.apply_command({
		"type": "forge_craft",
		"crafter_id": crafter_id,
		"recipe_id": recipe_id,
		"use_rift_core": use_rift_core,
		"custom_name": custom_name,
	})
	if bool(res.get("ok", false)) and res.has("item"):
		var crafted: SimTypes.ItemInstance = res["item"]
		if crafted != null:
			last_crafted_item_id = crafted.id
	elif res.has("reason"):
		hud_bar.push_toast(str(res["reason"]), "crimson")
	_consume_sim_events()
	_sync_all_views()


func _on_forge_equip(unit_id: String, item_id: String) -> void:
	var res: Dictionary = sim.apply_command({"type": "equip_item", "unit_id": unit_id, "item_id": item_id})
	if not bool(res.get("ok", false)) and res.has("reason"):
		hud_bar.push_toast(str(res["reason"]), "crimson")
	_consume_sim_events()
	_sync_all_views()


func _on_forge_socket(item_id: String, rune_id: String) -> void:
	var res: Dictionary = sim.apply_command({"type": "socket_rune", "item_id": item_id, "rune_id": rune_id})
	if not bool(res.get("ok", false)) and res.has("reason"):
		hud_bar.push_toast(str(res["reason"]), "crimson")
	_consume_sim_events()
	_sync_all_views()


func _on_forge_rename(item_id: String, new_name: String) -> void:
	var res: Dictionary = sim.apply_command({"type": "rename_item", "item_id": item_id, "new_name": new_name})
	if not bool(res.get("ok", false)) and res.has("reason"):
		hud_bar.push_toast(str(res["reason"]), "amber")
	_sync_all_views()


func _on_recruit_requested() -> void:
	var res: Dictionary = sim.apply_command({"type": "recruit_unit"})
	if not bool(res.get("ok", false)) and res.has("reason"):
		hud_bar.push_toast(str(res["reason"]), "crimson")
	_consume_sim_events()
	_sync_all_views()


func _on_trade_requested(action: String, item_id: String) -> void:
	var res: Dictionary = sim.apply_command({"type": "trade_action", "action": action, "item_id": item_id})
	if not bool(res.get("ok", false)) and res.has("reason"):
		hud_bar.push_toast(str(res["reason"]), "crimson")
	_consume_sim_events()
	_sync_all_views()


func _quicksave() -> void:
	if sim.world == null or not sim.world.started:
		return
	var json_str: String = sim.save_to_json()
	var f := FileAccess.open(QUICKSAVE_PATH, FileAccess.WRITE)
	if f == null:
		var err_msg: String = "Save failed: unable to open %s" % QUICKSAVE_PATH
		hud_bar.push_toast(err_msg, "crimson")
		pause_modal.set_feedback(err_msg)
		return
	f.store_string(json_str)
	f.close()
	var msg: String = "Game Saved cleanly to Quicksave (F5)"
	hud_bar.push_toast(msg, "green")
	pause_modal.set_feedback(msg)


func _quickload() -> void:
	if not FileAccess.file_exists(QUICKSAVE_PATH):
		var no_msg: String = "No save file found (press F5 first)"
		hud_bar.push_toast(no_msg, "amber")
		pause_modal.set_feedback(no_msg)
		return
	var f := FileAccess.open(QUICKSAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var txt: String = f.get_as_text()
	f.close()
	if sim.load_from_json(txt):
		fx_layer.clear()
		primed_spell_id = ""
		last_crafted_item_id = ""
		selected_ids = ["hero_1"] if sim.world.units.has("hero_1") else []
		if sim.world.units.has("hero_1"):
			camera.pan_to(sim.world.units["hero_1"].pos)
		_close_all_modals()
		char_create_modal.visible = false
		_sync_all_views()
		var msg: String = "Game Loaded cleanly (F9)"
		hud_bar.push_toast(msg, "cyan")
		pause_modal.set_feedback(msg)
	else:
		var err_msg: String = "Failed to load save: invalid format"
		hud_bar.push_toast(err_msg, "crimson")
		pause_modal.set_feedback(err_msg)


func _run_smoke_verify() -> void:
	var out_dir: String = ProjectSettings.globalize_path("res://.artifacts/verify")
	DirAccess.make_dir_recursive_absolute(out_dir)

	# Shot 1: Character Creation screen
	_open_char_create()
	_sync_all_views()
	await _wait_frames(4)
	_capture_png(out_dir.path_join("01_char_create.png"))

	# Shot 2: Cinderwatch Outpost Overworld + 2-unit squad + HUD + Minimap + Foresight Ticker
	_on_character_created("Cinder", "umbral_veil", "monoblade")
	sim.world.resources["scrap"] = 120
	sim.world.resources["alloys"] = 18
	sim.world.resources["essence_shards"] = 60
	sim.apply_command({"type": "recruit_unit"})
	selected_ids = sim.world.squad_ids.duplicate()
	camera.pan_to(Vector2(760.0, 1980.0))
	for _i in range(16):
		sim.step_tick()
		_consume_sim_events()
		fx_layer.step_fx(0.05, camera.position)
		hud_bar.step_ui(0.05)
	_elapsed += 0.8
	_sync_all_views()
	await _wait_frames(4)
	_capture_png(out_dir.path_join("02_outpost_overworld.png"))

	# Shot 3: Active Combat + Arc Lance Spell Beam + Railgun Tracer + Floating Limb Damage Callouts
	var hero: SimTypes.Unit = sim.world.units["hero_1"]
	var kaelen: SimTypes.Unit = sim.world.units.get("kaelen", null)
	var patrol_target: SimTypes.Unit = sim.world.units.get("wastes_patrol_0", null)
	var combat_center: Vector2 = patrol_target.pos if patrol_target != null else Vector2(1460.0, 1840.0)
	hero.pos = combat_center + Vector2(-115.0, 18.0)
	hero.in_outpost = false
	if kaelen != null:
		kaelen.pos = combat_center + Vector2(-150.0, -45.0)
		kaelen.in_outpost = false
	if patrol_target != null:
		sim.apply_command({"type": "attack_target", "unit_ids": sim.world.squad_ids.duplicate(), "target_id": patrol_target.id})
	camera.pan_to(combat_center + Vector2(-40.0, 0.0))

	for step_i in range(18):
		sim.step_tick()
		_consume_sim_events()
		fx_layer.step_fx(0.05, camera.position)
		hud_bar.step_ui(0.05)
		if step_i == 12:
			sim.apply_command({"type": "cast_spell", "unit_id": "hero_1", "spell_id": "siphon_ward", "target_pos": [hero.pos.x, hero.pos.y]})
			_consume_sim_events()
		if step_i == 15:
			sim.apply_command({"type": "cast_spell", "unit_id": "hero_1", "spell_id": "arc_lance", "target_pos": [combat_center.x + 80.0, combat_center.y]})
			_consume_sim_events()
		_elapsed += 0.05

	_sync_all_views()
	await _wait_frames(3)
	_capture_png(out_dir.path_join("03_combat_spell.png"))

	# Shot 4: Arc-Forge UI showing Rift-Core Mythic + Ego custom-named weapon
	sim.world.resources["scrap"] = 400
	sim.world.resources["alloys"] = 80
	sim.world.resources["essence_shards"] = 120
	sim.world.resources["rift_cores"] = 3
	hero.stats["smithing"] = 34.0
	var chosen_item: SimTypes.ItemInstance = null
	for attempt in range(4):
		var cr: Dictionary = sim.apply_command({
			"type": "forge_craft",
			"crafter_id": "hero_1",
			"recipe_id": "craft_rift_monoblade",
			"use_rift_core": true,
			"custom_name": "Ash-Severer",
		})
		if bool(cr.get("ok", false)) and cr.has("item"):
			var it: SimTypes.ItemInstance = cr["item"]
			chosen_item = it
			if it.rarity == "Mythic" and it.ego_id != "":
				break
	if chosen_item != null:
		last_crafted_item_id = chosen_item.id
		if chosen_item.rune_slots > 0:
			sim.apply_command({"type": "socket_rune", "item_id": chosen_item.id, "rune_id": "ember_weave"})
	_consume_sim_events()
	_close_all_modals()
	forge_modal.visible = true
	_sync_all_views()
	await _wait_frames(4)
	_capture_png(out_dir.path_join("04_forge_ui.png"))

	print("SMOKE VERIFY SCREENSHOTS CAPTURED IN: ", out_dir)
	get_tree().quit(0)


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await get_tree().process_frame


func _capture_png(abs_path: String) -> void:
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		var err: int = img.save_png(abs_path)
		if err != OK:
			printerr("Failed to save screenshot ", abs_path, " err=", err)
