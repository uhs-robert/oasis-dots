#!/usr/bin/env bash
# The power-confirm check: no repeated or too-early Enter or click answers, in a headless qs (see run.py).
set -euo pipefail
exec python3 -B -I "$(dirname "${BASH_SOURCE[0]}")/run.py" "$@"
