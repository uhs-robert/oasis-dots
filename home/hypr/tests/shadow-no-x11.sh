#!/usr/bin/env bash
# Tests that a shadow never opens an X11 display, with every /tmp/.X<n>-lock missing: that is when the next compositor
# takes the owner's :0. Runs shadow.sh's own host start in namespaces of its own (/tmp, network, processes), so a
# failing version takes a display only in there. Then checks that an error in the nested Hyprland's config cannot leave
# its Xwayland on.
# shellcheck disable=SC2154 # the sourced script assigns name, base, runtime, logs and shadow_env
set -u

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
if [[ ${1:-} != --inside ]]; then
  for tool in labwc lua ss unshare; do
    command -v "$tool" >/dev/null || {
      echo "skip: $tool is not installed"
      exit 0
    }
  done
  sandbox=(unshare --user --map-current-user --keep-caps --mount --net --pid --fork --kill-child --mount-proc)
  "${sandbox[@]}" true 2>/dev/null || {
    echo "skip: no unprivileged user namespaces"
    exit 0
  }
  exec "${sandbox[@]}" bash "$here/$(basename "$0")" --inside
fi

mount -t tmpfs -o mode=1777 tmpfs /tmp || exit 1
mkdir -m 1777 /tmp/.X11-unix
export XDG_CACHE_HOME=/tmp/cache
cd /tmp || exit 1
failures=0
fail() {
  failures=$((failures + 1))
  echo "FAIL $*" >&2
}

# shellcheck source=/dev/null # the shadow script, sourced for its functions only
source "$(git -C "$here" rev-parse --show-toplevel)/.claude/skills/shadow/shadow.sh"
set +e +o pipefail
# shellcheck disable=SC2034 # read by set_name
touch_lease=0

x11_opened() {
  compgen -G '/tmp/.X*-lock'
  ls -A /tmp/.X11-unix
  ss -xlH | grep -F X11-unix
}

# expect_no_display <name> [VAR=value...]: the variables go to labwc.
expect_no_display() {
  set_name "$1"
  mkdir -p "$logs"
  mkdir -m 0700 "$runtime"
  shadow_env+=(WLR_RENDERER=pixman "${@:2}")
  local socket pid opened
  socket=$(start_host none) || {
    fail "$1: labwc did not start: $(tail -n 3 "$logs/host.log")"
    return
  }
  [[ -S $runtime/$socket ]] || fail "$1: no Wayland socket in the real runtime dir"
  pid=$(<"$base/host.sid")
  is_host_labwc "$pid" || fail "$1: the recorded pid is not recognised as this shadow's labwc"
  opened=$(x11_opened)
  [[ -z $opened ]] || fail "$1: labwc opened an X11 display: $opened"
  kill_session host
  [[ ! -e /proc/$pid ]] || fail "$1: labwc survived kill_session"
  opened=$(x11_opened)
  [[ -z $opened ]] || fail "$1: X11 files left after labwc stopped: $opened"
}

expect_no_display plain
# WLR_XWAYLAND makes wlroots skip its check for the binary and open a display, which the private /tmp and network
# must then contain, as they would if a later wlroots dropped the check.
expect_no_display contain WLR_XWAYLAND=/nonexistent

set_name config
write_hypr_config 1920x1080 0 /nonexistent
xwayland=$(HYPR_CONFIG="$base/hypr/hyprland.lua" lua -e '
  local enabled = true
  hl = { config = function(t) if t.xwayland then enabled = t.xwayland.enabled end end }
  setmetatable(hl, { __index = function() return function() error("unknown call") end end })
  pcall(dofile, os.getenv("HYPR_CONFIG"))
  print(enabled)')
[[ $xwayland == false ]] || fail "an error in the Hyprland config leaves its Xwayland on"

((failures == 0)) && echo "ok: a shadow opens no X11 display"
exit $((failures > 0))
