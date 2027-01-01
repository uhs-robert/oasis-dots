#!/usr/bin/env bash
# The animated-looks check: workspace looks on a fake workspace list, in a headless qs (see run.py).
set -euo pipefail
exec python3 -B -I "$(dirname "${BASH_SOURCE[0]}")/run.py" "$@"
