#!/usr/bin/env python3
"""Verify rendered screenshots exist, have valid dimensions, and are non-blank."""

import math
import os
import sys
from PIL import Image


EXPECTED_MIN_WIDTH = 1280
EXPECTED_MIN_HEIGHT = 720
REQUIRED_FILES = [
    "01_char_create.png",
    "02_outpost_overworld.png",
    "03_combat_spell.png",
    "04_forge_ui.png",
]


def analyze_image(path: str) -> tuple[int, int, float, int]:
    with Image.open(path) as img:
        rgb = img.convert("RGB")
        w, h = rgb.size
        pixels = list(rgb.get_flattened_data()) if hasattr(rgb, "get_flattened_data") else list(rgb.getdata())
    n = len(pixels)
    if n == 0:
        return w, h, 0.0, 0
    # Sample every 4th pixel for speed while remaining deterministic
    sampled = pixels[::4]
    sn = len(sampled)
    mean_r = sum(p[0] for p in sampled) / sn
    mean_g = sum(p[1] for p in sampled) / sn
    mean_b = sum(p[2] for p in sampled) / sn
    var = sum(
        ((p[0] - mean_r) ** 2 + (p[1] - mean_g) ** 2 + (p[2] - mean_b) ** 2) / 3.0
        for p in sampled
    ) / sn
    stddev = math.sqrt(var)
    # Count coarse quantized colors (buckets of 16) to reject flat single-color frames
    buckets = {(p[0] >> 4, p[1] >> 4, p[2] >> 4) for p in sampled}
    return w, h, stddev, len(buckets)


def main() -> int:
    if len(sys.argv) < 2:
        print("Usage: check_screenshots.py <artifact_dir>", file=sys.stderr)
        return 2
    out_dir = sys.argv[1]
    if not os.path.isdir(out_dir):
        print(f"FAIL: screenshot directory missing: {out_dir}", file=sys.stderr)
        return 1

    failures = []
    for fname in REQUIRED_FILES:
        fpath = os.path.join(out_dir, fname)
        if not os.path.isfile(fpath):
            failures.append(f"Missing required screenshot: {fpath}")
            continue
        size_bytes = os.path.getsize(fpath)
        if size_bytes < 5000:
            failures.append(f"Screenshot suspiciously tiny ({size_bytes} bytes): {fpath}")
            continue
        w, h, stddev, buckets = analyze_image(fpath)
        print(
            f"[SCREENSHOT] {fname}: {w}x{h}, bytes={size_bytes}, rgb_stddev={stddev:.2f}, color_buckets={buckets}"
        )
        if w < EXPECTED_MIN_WIDTH or h < EXPECTED_MIN_HEIGHT:
            failures.append(f"{fname}: resolution {w}x{h} below {EXPECTED_MIN_WIDTH}x{EXPECTED_MIN_HEIGHT}")
        if stddev < 8.0:
            failures.append(f"{fname}: appears blank/flat (rgb_stddev={stddev:.2f} < 8.0)")
        if buckets < 10:
            failures.append(f"{fname}: degenerate palette diversity ({buckets} buckets < 10)")

    if failures:
        for msg in failures:
            print(f"FAIL: {msg}", file=sys.stderr)
        return 1
    print("ALL SCREENSHOT CHECKS PASSED")
    return 0


if __name__ == "__main__":
    sys.exit(main())
