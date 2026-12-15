# ASH & FATE — Architecture & Milestone 1 Specification

## 1. Core Architectural Boundary (Strict Sim vs. View Separation)

ASH & FATE enforces a strict one-way dependency boundary:

```
src/data/*.json  --->  src/sim/ (Headless, Deterministic, Fixed-Timestep 20 Hz)
                            ^
                            | (read-only state snapshots + sim.events_this_tick + apply_command)
                       src/view/ (Godot 4 SceneTree, Shaders, Camera, Input, UI)
```

### Hard Rules
1. **`src/sim/` is 100% headless and pure**:
   - No `Node`, `Node2D`, `CanvasItem`, `Control`, `RenderingServer`, `SceneTree`, `Input`, `Viewport`, or global `randf()`/`randi()`/`randomize()` calls anywhere under `src/sim/`.
   - All randomness flows strictly through `SimRng` (`src/sim/rng.gd`), a deterministic 32-bit `xorshift32` PRNG stored as an integer inside `WorldState`.
   - Fixed simulation timestep `SimTypes.DT = 0.05` (20 Hz). Frame rate and speed toggles (`Pause`, `1x`, `2x`, `4x`) only control how many fixed steps `src/view/` runs per frame.
2. **`src/data/` is pure data**:
   - Weapons, armor, relics, spells, aspects, flaws, affixes, runes, egos, recipes, enemy templates, and world layout live in `src/data/*.json` and are loaded/validated once by `DataRegistry` (`src/sim/data_registry.gd`).
3. **`src/view/` is thin presentation & command emission**:
   - User clicks, hotkeys, and UI buttons emit normalized `Command` dictionaries into `Simulation.apply_command(cmd)`.
   - `Simulation` populates `events_this_tick` with plain-data visual events (slashes, tracers, beams, floating numbers, toasts) consumed by `src/view/fx_layer.gd` and `src/view/hud_bar.gd`.

---

## 2. Core Data Shapes (`src/sim/types.gd`)

All 12 core types have explicit schemas, default constructors, and lossless `to_dict()` / `from_dict()` serialization:

| Type | Kind | Key Fields & Role |
|---|---|---|
| `WorldState` | State Root | `seed`, `rng_state`, `tick`, `sim_time`, `started`, `paused`, `speed_mult`, `player_fate`, `world_threat`, `active_title`, `titles`, `fate_usurped`, `resources`, `inventory`, `units`, `squad_ids`, `projectiles`, `outpost`, `shadow_zones`, `salvage_nodes`, `relic_cache`, `rift_gate`, `echo_drops`, `rival`, `rumors`, `next_seq_id` |
| `Unit` | Entity | `id`, `name`, `faction`, `archetype_id`, `is_player_hero`, `is_elite`, `is_echo`, `is_rival`, `rank`, `pos`, `vel`, `facing`, `radius`, `status` (`ACTIVE`/`KO`/`DEAD`), `ko_timer`, `in_shadow`, `in_outpost`, `aspect_id`, `flaw_id`, `flee_locked`, `limbs` (7 `LimbState`), `essence`, `max_essence`, `ward_shield`, `ambush_timer`, `stats` (`melee`, `ranged`, `arcana`, `toughness`, `smithing`, `strength`), `weapon`, `armor`, `relic`, `ammo`, `reload_timer`, `attack_timer`, `spell_cooldowns`, `orders`, `home_pos`, `echo_drop_chance` |
| `LimbState` | Sub-state | `key` (`head`, `chest`, `stomach`, `left_arm`, `right_arm`, `left_leg`, `right_leg`), `hp`, `max_hp`, `bleed_rate`, `crippled` |
| `AspectDef` | Data Def | `id`, `name`, `flaw_id`, `description`, `spells`, `passive_bonuses` |
| `FlawDef` | Data Def | `id`, `name`, `description`, `rule_tag` (`ash_blind`, `glass_pulse`, `iron_oath`, `hubris_beacon`), `params` |
| `ItemInstance` | Entity | `id`, `def_id`, `slot`, `name`, `custom_named`, `rarity` (`Common`..`Mythic`), `weapon_class`, `damage`, `armor_pen`, `armor_bonus`, `spell_power_bonus`, `attack_cooldown`, `attack_range`, `bleed_on_hit`, `mag_size`, `reload_time`, `affixes`, `rune_slots`, `runes`, `ego_id`, `ego_name`, `ego_desc`, `value_scrap` |
| `AffixDef` | Data Def | `id`, `name`, `slot_filter`, `stat`, `min_val`, `max_val`, `rarity_min` |
| `RecipeDef` | Data Def | `id`, `result_def_id`, `slot`, `name`, `description`, `scrap_cost`, `alloy_cost`, `essence_cost`, `allow_rift_core` |
| `SpellDef` | Data Def | `id`, `name`, `description`, `essence_cost`, `cooldown`, `range`, `kind`, `power`, `armor_pen`, `radius`, `shield_amount` |
| `RivalState` | Sub-state | `unit_id`, `stage` (`OUTPOST_PREP` -> `HUNT_PATROL` -> `MARCH_CACHE` -> `CLAIM_CACHE` -> `MARCH_RIFT` -> `ATTEMPT_RIFT` / `HOSTILE_PURSUIT` / `DEFEATED`), `stage_timer`, `fate_power`, `kills`, `cache_claimed`, `rift_cleared`, `bounty_active`, `next_target_id`, `next_target_pos`, `eta_seconds` |
| `RumorEvent` | Feed Item | `id`, `tick`, `time_sec`, `title`, `detail`, `category`, `target_pos`, `eta_seconds`, `urgent` |
| `Command` | Input Msg | `type` + validated payload (`create_character`, `move_unit`, `attack_target`, `cast_spell`, `interact_object`, `forge_craft`, `equip_item`, `rename_item`, `socket_rune`, `trade_action`, `recruit_unit`, `set_speed`, `toggle_pause`) |

---

## 3. Simulation Invariants (Checked Automatically)

1. **Determinism**: Identical `seed` + identical sequence of `Command` inputs produces byte-identical serialized `WorldState` JSON at any tick.
2. **Lossless Save/Load Round-Trip**: `save_to_json()` -> `load_from_json()` restores exact `WorldState`, including `rng_state` (32-bit int), `next_seq_id`, limb states, order queues, item affixes/egos, and rival timers. Advancing N ticks after reload produces byte-identical state to advancing without saving.
3. **Numerical Integrity**: Zero `NaN` or `INF` values in unit positions, velocities, limb HP, essence, shield, projectile positions/velocities, or timers.
4. **Spatial Bounds**: Every unit position remains strictly clamped inside `[0.0, 4000.0] x [0.0, 4000.0]`.
5. **Limb & KO Rules**:
   - Every unit owns all 7 limbs (`head`, `chest`, `stomach`, `left_arm`, `right_arm`, `left_leg`, `right_leg`), each with `max_hp > 0` and `-max_hp <= hp <= max_hp`, `bleed_rate >= 0`.
   - Knocked out (`KO`) occurs when any vital limb drops `<= 0` (not instant death). `DEAD` occurs only if a vital limb reaches `<= -0.75 * max_hp`.
   - Crippled arms (`<= 0`) reduce attack effectiveness; crippled legs (`<= 0`) reduce movement speed (floored at 25% of base speed).
6. **Aspect & Flaw Enforcement**:
   - *Ash-Blind*: Sight is `0.70x` outside shadow zones and `1.60x` regen inside shadow zones.
   - *Glass Pulse*: `+35%` spell power; every cast applies self-damage + minor bleed to `chest`.
   - *Iron Oath*: `+25%` damage mitigation; when vital HP ratio < 40% while an ally is `KO` nearby, `flee_locked = true` and retreat commands away from threats are rejected.
7. **Squad Cap**: Active player squad obeys `squad_ids.size() <= SimTypes.MAX_SQUAD_M1` (3 in Milestone 1).

---

## 4. Milestone 1 Vertical Slice Map & Controls

- **Region Size**: `4000 x 4000 px` seeded Ash-Wastes sector:
  - **Cinderwatch Ash-Outpost** `(720, 2000)`: Safe zone, fast healing, Arc-Forge, Scrap Trader, Foresight Board, recruitable ally *Kaelen, Rust-Slinger* (45 Scrap).
  - **6 Shadow Cover Zones**: Megastructure shadow pools granting *Ash-Blind* / *Umbral Veil* cover & ambush bonuses.
  - **7 Salvageable Wreckage Nodes**: Scrap, Alloys, Essence Shards.
  - **4 Roaming Patrols**: Scavengers, Rail Raiders, Cinder Hounds, and *Wastes Stalker (Elite)*.
  - **Hidden Relic Cache** `(3150, 980)`: Guarded timed objective sought by Rival Protagonist **Veylan, The Chosen**.
  - **Minor Rift Gate** `(3220, 3050)`: 2-wave trial arena promoting living squadmates `Dormant -> Awakened`, awarding a Rift Core + Essence Shards + guaranteed Hollow Warden Echo drop on first clear.
- **Controls**:
  - `WASD` / `MMB Drag` / screen-edge: Pan camera | `Mouse Wheel`: Zoom
  - `LMB` / Drag Box: Select squad units | `RMB`: Context move / attack / salvage / claim / enter rift / bind echo (`Shift+RMB` queues)
  - `Space`: Pause / Unpause | `1` / `2` / `3`: Set `1x` / `2x` / `4x` speed
  - `Q` / `E` / `R`: Cast *Shadow Step* / *Arc Lance* / *Siphon Ward* toward cursor
  - `F` / `B` / `T`: Toggle Arc-Forge / Foresight Board / Outpost Hub
  - `F5` / `F9`: Quicksave / Quickload | `Esc`: Cancel / Pause Menu
