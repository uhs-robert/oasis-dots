#!/usr/bin/env bash
# Sourced by the scripts that shoot a shadow bar.

# Exit 0 when the capture is blank (under 1% of pixels differ from what lies behind it), 1 when not, 2 when it cannot compare.
# The optional third argument "x y w h" crops the second image, which is then a whole-output shot.
is_blank() {
  python3 - "$@" <<'PY'
import sys
try:
    from PIL import Image, ImageChops
    a, b = (Image.open(f).convert("RGB") for f in sys.argv[1:3])
    if len(sys.argv) > 3:
        x, y, w, h = map(int, sys.argv[3].split())
        b = b.crop((x, y, x + w, y + h))
    if a.size != b.size:
        sys.exit(2)
    diff = ImageChops.difference(a, b).convert("L").point(lambda v: 255 if v > 16 else 0)
    changed = diff.histogram()[255]
except Exception:
    sys.exit(2)
sys.exit(0 if changed < 0.01 * a.size[0] * a.size[1] else 1)
PY
}
