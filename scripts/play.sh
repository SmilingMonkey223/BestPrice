#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

GODOT_VERSION="4.8-stable"
GODOT_BIN="$ROOT_DIR/tools/godot/Godot_v${GODOT_VERSION}_linux.x86_64"
GODOT_ZIP_URL="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip"

if [[ ! -x "$GODOT_BIN" ]]; then
  if command -v godot4 >/dev/null 2>&1; then
    GODOT_BIN="$(command -v godot4)"
  elif command -v godot >/dev/null 2>&1; then
    GODOT_BIN="$(command -v godot)"
  else
    mkdir -p "$ROOT_DIR/tools/godot"
    curl -fL -o "$ROOT_DIR/tools/godot/godot.zip" "$GODOT_ZIP_URL"
    unzip -o "$ROOT_DIR/tools/godot/godot.zip" -d "$ROOT_DIR/tools/godot" >/dev/null
    rm -f "$ROOT_DIR/tools/godot/godot.zip"
    chmod +x "$GODOT_BIN"
  fi
fi

if [[ ! -f "$ROOT_DIR/.godot/global_script_class_cache.cfg" ]]; then
  "$GODOT_BIN" --headless --audio-driver Dummy --path "$ROOT_DIR" --import --quit >/dev/null
fi

exec "$GODOT_BIN" --path "$ROOT_DIR" "$@"
