#!/usr/bin/env bash
# The bundled-fonts check: every weight of FF7's and TIE's fonts resolves to the intended file, in a headless qs (see run.py).
set -euo pipefail
exec python3 -B -I "$(dirname "${BASH_SOURCE[0]}")/run.py" "$@"
