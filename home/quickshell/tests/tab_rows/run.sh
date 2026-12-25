#!/usr/bin/env bash
# The tab-rows check: chips that fit one row share it, in a headless qs (see run.py).
set -euo pipefail
exec python3 -B -I "$(dirname "${BASH_SOURCE[0]}")/run.py" "$@"
