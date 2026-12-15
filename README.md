# ASH & FATE

A brutal, real-time-with-pause, squad-based post-collapse arcanotech sandbox RPG built with **Godot 4.8** (`GDScript`).

You begin as a Fate-0 nobody in a rusted Ash-Outpost while **Veylan, The Chosen** — a live AI "Designated Protagonist" — roams the wastes hunting patrols, claiming relic caches, and clearing Rifts on a real clock. Awaken an Aspect paired with a mandatory Flaw, forge mythic gear at the Arc-Forge, survive limb-based tactical combat, bind fallen elites as Echoes, and steal the Protagonist's Destiny.

## Quick Start (1 Command)

### Windows PowerShell 5.1
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\play.ps1
```

### Linux
```bash
./scripts/play.sh
```

Both launchers automatically download Godot `4.8-stable` locally into `tools/godot/` (gitignored) if missing.

## Verification

### Windows PowerShell 5.1
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\verify.ps1
```

### Linux
```bash
./scripts/verify.sh
```

Verification executes 3 stages:
1. **Stage 1 — Purity & Static Check**: Ensures `src/sim/` has zero rendering/input/global-RNG leaks and validates all JSON data + GDScript + scenes headlessly.
2. **Stage 2 — Headless Simulation Suite**: Tests fixed-seed determinism, 7-limb damage/bleed/KO, all 3 weapons & spells, Aspect+Flaw trade-offs, Arc-Forge + Mythic/Ego crafting, Echo binding, Rival Protagonist race outcomes, Rift Trial rank-up, lossless JSON save/load, and a 5,000-tick fuzz soak.
3. **Stage 3 — Render Smoke Check**: Captures and verifies non-blank `1280x720` screenshots across Character Creation, Outpost/Overworld, Combat/Spells, and Arc-Forge UI into `.artifacts/verify/`.

## Controls (Milestone 1)

- `WASD` / `Middle-Mouse Drag` / screen edge: Pan camera (`Mouse Wheel`: Zoom)
- `Left-Click` / Drag Box: Select squad units
- `Right-Click`: Move, attack, salvage wreckage, claim cache, enter Rift Gate, or bind Echo (`Shift+RMB` queues orders)
- `Space`: Pause / Unpause | `1` / `2` / `3`: `1x` / `2x` / `4x` speed
- `Q` / `E` / `R`: Cast *Shadow Step*, *Arc Lance*, *Siphon Ward* toward cursor
- `F`: Arc-Forge | `B`: Foresight Board | `T`: Cinderwatch Outpost Hub
- `F5` / `F9`: Quicksave / Quickload | `Esc`: Cancel / Pause Menu

## Documentation

- [Architecture & Invariants](docs/ARCHITECTURE.md)
- [Milestone 2+ Backlog](docs/BACKLOG.md)
