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
cp "$here/shell.qml" "$here/../Sequencer.qml" "$tmp/cfg/"
mkdir -m 700 "$tmp/run" "$tmp/home"
mkdir -p "$tmp/home/.local/state/quickshell"
# The value equals the shipped default, so the merged settings, and with them the cache key, are the same whether or not
# this file is in when the cache loads. Either order happens.
printf '{"unit": "fahrenheit"}\n' >"$tmp/home/.local/state/quickshell/weather.local.json"
# A cache the real bar would load under those settings.
cache="$tmp/home/.cache/quickshell/weather.json"
mkdir -p "${cache%/*}"
key='{\"latitude\":\"auto\",\"longitude\":\"auto\",\"unit\":\"fahrenheit\",\"days\":7}'
printf '{"settings_key":"%s","current":{"temp":1},"hours":[],"days":[],"location_name":"Cached City","updated":1000,"sunrise":"","sunset":"","moon":{"phase":0.5,"name":"Full Moon"},"utc_offset":0,"data_unit":"fahrenheit","geo_ms":12345}\n' "$key" >"$cache"
cp "$cache" "$tmp/seeded.json"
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
cmp -s "$cache" "$tmp/seeded.json" || fail "the weather cache was changed"
echo "canned-weather: ok"
