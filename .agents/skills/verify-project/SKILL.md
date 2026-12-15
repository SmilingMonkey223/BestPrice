---
name: verify-project
description: Deterministic verification harness and Milestone 1 feature proof guide for ASH & FATE (Godot 4.8).
---
# ASH & FATE — Project Verification Guide

## Single-Command Verification

- **Linux / VM (full 3-stage check)**: `./scripts/verify.sh` (or `./scripts/verify.sh --sim-only` for sim-only fast loop)
- **Windows PowerShell 5.1 (full 3-stage check)**: `powershell -ExecutionPolicy Bypass -File .\scripts\verify.ps1`

All scripts auto-provision Godot `4.8-stable` locally inside `tools/godot/` (gitignored) if missing.

## Three Verification Stages

1. **Stage 1 — Purity & Static Check**:
   - Verifies `src/sim/*.gd` has zero `Node2D`, `CanvasItem`, `Control`, `RenderingServer`, `SceneTree`, `Viewport`, `Input`, or global RNG (`randf`/`randi`/`randomize`) calls.
   - Runs `tests/static_check.gd` via Godot `--headless` to validate every JSON data file under `src/data/` and load/compile every `.gd` and `.tscn` script cleanly.
2. **Stage 2 — Headless Simulation Test Suite**:
   - Runs `tests/run_sim_tests.gd` covering determinism, 7-limb damage/impairment/KO/bleed, weapon classes & spells, Aspect+Flaw enforcement, Forge crafting + Mythic/Ego chase, Echo binding, Rival Protagonist interception race (player-wins & rival-wins), Rift Trial rank-up, lossless JSON Save/Load round-trip, and a 5,000-tick fuzz soak.
3. **Stage 3 — Render Smoke Check & Screenshot Inspection**:
   - Launches `res://src/view/main.tscn` with `--rendering-driver opengl3 -- --smoke-verify` (under `xvfb-run` on Linux), renders 4 key game states (`01_char_create.png`, `02_outpost_overworld.png`, `03_combat_spell.png`, `04_forge_ui.png`) into `.artifacts/verify/`, and verifies dimensions (`>= 1280x720`) and non-blank pixel variance.

## Feature Map (Milestone 1)

| Feature | Entry Point / Flow | Required Proof |
|---|---|---|
| Seeded World & Determinism | `Simulation.new_game(seed)` | Identical JSON snapshot after 600 ticks across independent runs |
| Limb HP, Bleed & KO | `LimbSystem.apply_damage` / `step_unit` | Arm/leg crippling impairs speed/dmg; vital <= 0 causes `KO` (not instant death); fatal threshold causes `DEAD` |
| 3 Weapons & 3 Spells | `CombatSystem` / `SpellSystem` | Monoblade bleed, Rail-Carbine ammo/reload/pierce, Conduit + Shadow Step / Arc Lance / Siphon Ward |
| 3 Aspect+Flaw Pairs | `AspectFlawSystem` | *Ash-Blind* sight/regen, *Glass Pulse* +35% spell + chest recoil/bleed, *Iron Oath* +25% def + flee lock |
| Arc-Forge & Mythic/Ego | `ForgeSystem.craft_item` | Resource deduction, Smithing+Strength XP, Rare+ custom name, Rift Core Mythic/Ego chase |
| Echo Drop & Binding | `EchoSystem` | Elite/Warden drop spawn + squad binding obeying 3-unit cap |
| Rival Protagonist Race | `RivalAI` | Timed pathing Outpost -> Patrol -> Cache -> Rift; player win grants Fate + title + pursuit; rival win upgrades Veylan |
| Minor Rift Trial | `RiftSystem` | 2-wave arena clear promotes `Dormant -> Awakened` + grants Rift Core & guaranteed Echo drop |
| Save/Load Round-Trip | `F5`/`F9` / `save_to_json` | Exact state equality + identical post-load 300-tick trajectory |
| UI & Visual Readability | `--smoke-verify` + `view_file` | 4 non-blank 1280x720 screenshots with clean Linear-grade spacing and zero overlapping HUD text |

## Non-Negotiable Rules

- Never add suppressions, skip assertions, or stub core simulation paths to make verification pass.
- Always run `./scripts/verify.sh` cold and visually inspect `.artifacts/verify/*.png` after view/UI changes.
