#!/usr/bin/env bash
# The canned-weather check step: with QS_CANNED_WEATHER=1 the real WeatherState makes no request and leaves the cache alone.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Short root under the runtime dir: qs binds its socket below it and the check TMPDIR leaves little room under 107 bytes.
base="${XDG_RUNTIME_DIR:-}"
[[ -n "$base" && -d "$base" && -w "$base" ]] || base=/tmp
tmp="$(mktemp -d "$base/df-cw.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
trap 'exit 143' INT TERM
cp -RL "$here/../../.config/quickshell" "$tmp/cfg"
cp "$here/shell.qml" "$tmp/cfg/shell.qml"
mkdir -m 700 "$tmp/run" "$tmp/home"
mkdir -p "$tmp/home/.local/state/quickshell"
printf '{"location_name": "Canned Place"}\n' >"$tmp/home/.local/state/quickshell/weather.local.json"
# Where it is allowed, no network at all, so a broken switch cannot spend the weather services' daily quota.
isolate=(unshare --map-current-user --net)
"${isolate[@]}" true 2>/dev/null || isolate=()
out="$("${isolate[@]}" env -i PATH="$PATH" HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" QT_QPA_PLATFORM=offscreen \
  QS_CANNED_WEATHER=1 QML_XHR_DUMP=1 timeout 60 qs -p "$tmp/cfg" 2>&1)" || true
fail() {
  echo "canned-weather: $1"
  echo "$out" | tail -30
  exit 1
}
grep -q 'DONE' <<<"$out" || fail "the harness did not finish"
! grep -q 'FAIL' <<<"$out" || fail "the canned data did not hold"
grep -q '127\.0\.0\.1:9/control' <<<"$out" || fail "the request dump shows nothing, so it proves nothing"
! grep -qE 'open-meteo|ipwho|weather\.gov' <<<"$out" || fail "a request left for a weather service"
[[ ! -e $tmp/home/.cache/quickshell/weather.json ]] || fail "the weather cache was written"
echo "canned-weather: ok"
