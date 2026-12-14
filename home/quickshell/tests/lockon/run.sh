#!/usr/bin/env bash
# The lock-on check: the lifecycle of features/popups/frames/LockOn.qml, in a headless qs (see run.py).
set -euo pipefail
exec python3 -B -I "$(dirname "${BASH_SOURCE[0]}")/run.py" "$@"
