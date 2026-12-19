#!/usr/bin/env bash
# The skin-watch check: the log follower of SkinWatch.qml in a headless qs (see run.py).
set -euo pipefail
exec python3 -B -I "$(dirname "${BASH_SOURCE[0]}")/run.py" "$@"
