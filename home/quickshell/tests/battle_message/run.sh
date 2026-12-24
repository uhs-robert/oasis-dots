#!/usr/bin/env bash
# The battle-message check: the FF7 weather alert box shows its whole title, in a headless qs (see run.py).
set -euo pipefail
exec python3 -B -I "$(dirname "${BASH_SOURCE[0]}")/run.py" "$@"
