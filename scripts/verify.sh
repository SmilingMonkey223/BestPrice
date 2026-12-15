#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

SIM_ONLY=0
if [[ "${1:-}" == "--sim-only" ]]; then
  SIM_ONLY=1
fi

GODOT_VERSION="4.8-stable"
GODOT_BIN="$ROOT_DIR/tools/godot/Godot_v${GODOT_VERSION}_linux.x86_64"
GODOT_ZIP_URL="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip"

if [[ ! -x "$GODOT_BIN" ]]; then
  if command -v godot4 >/dev/null 2>&1; then
    GODOT_BIN="$(command -v godot4)"
  elif command -v godot >/dev/null 2>&1; then
    GODOT_BIN="$(command -v godot)"
  else
    echo "[SETUP] Godot $GODOT_VERSION not found. Installing into tools/godot/ ..."
    mkdir -p "$ROOT_DIR/tools/godot"
    curl -fL -o "$ROOT_DIR/tools/godot/godot.zip" "$GODOT_ZIP_URL"
    unzip -o "$ROOT_DIR/tools/godot/godot.zip" -d "$ROOT_DIR/tools/godot" >/dev/null
    rm -f "$ROOT_DIR/tools/godot/godot.zip"
    chmod +x "$GODOT_BIN"
  fi
fi

echo "[GODOT] Using: $GODOT_BIN ($("$GODOT_BIN" --headless --version))"

echo "=== STAGE 1: Architecture Purity & Static/Parse Check ==="
python3 - <<'PY'
import glob, re, sys

forbidden = re.compile(r"\b(Node2D|CanvasItem|Control|RenderingServer|SceneTree|Viewport|Input)\b|\b(randf|randi|randomize|randfn|randf_range|randi_range)\s*\(")
errors = []
for path in sorted(glob.glob("src/sim/*.gd")):
    with open(path, "r", encoding="utf-8") as f:
        for lineno, line in enumerate(f, 1):
            code = line.split("#", 1)[0]
            m = forbidden.search(code)
            if m:
                errors.append(f"{path}:{lineno}: forbidden sim reference '{m.group(0)}'")
if errors:
    for e in errors:
        print(f"FAIL: {e}", file=sys.stderr)
    sys.exit(1)
print("[PURITY] src/sim/ has zero rendering, Node, Input, or global RNG calls.")
PY

"$GODOT_BIN" --headless --audio-driver Dummy --path "$ROOT_DIR" --import --quit >/dev/null
"$GODOT_BIN" --headless --audio-driver Dummy --path "$ROOT_DIR" --script tests/static_check.gd --quit

echo "=== STAGE 2: Headless Simulation Test Suite ==="
"$GODOT_BIN" --headless --audio-driver Dummy --path "$ROOT_DIR" --script tests/run_sim_tests.gd --quit

if [[ "$SIM_ONLY" -eq 1 ]]; then
  echo "=== SIM-ONLY VERIFY PASSED ==="
  exit 0
fi

echo "=== STAGE 3: Render Smoke Check & Screenshot Verification ==="
rm -rf "$ROOT_DIR/.artifacts/verify"
mkdir -p "$ROOT_DIR/.artifacts/verify"

xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT_BIN" --rendering-driver opengl3 --audio-driver Dummy --path "$ROOT_DIR" -- --smoke-verify

python3 "$ROOT_DIR/scripts/check_screenshots.py" "$ROOT_DIR/.artifacts/verify"
echo "=== ALL VERIFICATION STAGES PASSED ==="
