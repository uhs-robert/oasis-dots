#!/usr/bin/env bash
# The popup-after-close check: when Popups.after_close runs its queue, in a headless qs (see run.py).
set -euo pipefail
exec python3 -B -I "$(dirname "${BASH_SOURCE[0]}")/run.py" "$@"
