#!/usr/bin/env bash
# Tests that a shadow never opens an X11 display, with every /tmp/.X<n>-lock missing: that is when the next compositor
# takes the owner's :0. Runs shadow.sh's own host start in namespaces of its own (/tmp, network, processes), so a
# failing version takes a display only in there. Then checks that no error in the nested Hyprland's config can leave its
# Xwayland on.
# shellcheck disable=SC2154 # the sourced script assigns name, base, runtime, logs and shadow_env
set -u

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
if [[ ${1:-} != --inside ]]; then
  for tool in labwc lua unshare; do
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
checkout_root=$(git -C "$here" rev-parse --show-toplevel) || exit 1
cd /tmp || exit 1
failures=0
fail() {
  failures=$((failures + 1))
  echo "FAIL $*" >&2
}

# shellcheck source=/dev/null # the shadow script, sourced for its functions only
source "$checkout_root/.claude/skills/shadow/shadow.sh"
set +e +o pipefail
# shellcheck disable=SC2034 # read by set_name
touch_lease=0

# x11_opened <pid|self>: the X11 files and sockets that process sees, in its own mount and network namespace.
x11_opened() {
  compgen -G "/proc/$1/root/tmp/.X*-lock"
  ls -A "/proc/$1/root/tmp/.X11-unix" 2>/dev/null
  grep -F X11-unix "/proc/$1/net/unix"
}

# start_labwc <name> [VAR=value...]: the variables go to labwc. Sets labwc_pid.
start_labwc() {
  set_name "$1"
  mkdir -p "$logs"
  mkdir -m 0700 "$runtime"
  shadow_env+=(WLR_RENDERER=pixman "${@:2}")
  local socket
  socket=$(start_host none) || {
    fail "$1: labwc did not start: $(tail -n 3 "$logs/host.log")"
    return 1
  }
  [[ -S $runtime/$socket ]] || fail "$1: no Wayland socket in the real runtime dir"
  labwc_pid=$(<"$base/host.sid")
  is_host_labwc "$labwc_pid" || fail "$1: the recorded pid is not recognised as this shadow's labwc"
  [[ -d /proc/$labwc_pid/root/tmp && -r /proc/$labwc_pid/net/unix ]] || fail "$1: cannot look inside labwc's namespaces"
}

stop_labwc() {
  kill_session host
  [[ ! -e /proc/$labwc_pid ]] || fail "$name: labwc survived kill_session"
}

expect_host_untouched() {
  local opened
  opened=$(x11_opened self)
  [[ -z $opened ]] || fail "$name: X11 display outside labwc's namespaces $1: $opened"
}

# The first layer: labwc opens no display at all, not even one that only it can see.
start_labwc plain && {
  opened=$(x11_opened "$labwc_pid")
  [[ -z $opened ]] || fail "plain: labwc opened an X11 display: $opened"
  expect_host_untouched "while labwc runs"
  stop_labwc
  expect_host_untouched "after labwc stopped"
}

# The second layer: WLR_XWAYLAND makes wlroots skip its check for the binary and open a display, as a later wlroots
# without the check would, and nobody else may see that one.
start_labwc contain WLR_XWAYLAND=/nonexistent && {
  [[ -n $(x11_opened "$labwc_pid") ]] || fail "contain: labwc opened no display, so this case tests nothing"
  expect_host_untouched "while labwc runs"
  stop_labwc
  expect_host_untouched "after labwc stopped"
}

# xwayland_after <config>: what the config leaves Xwayland at, where every call but hl.config is an error.
xwayland_after() {
  HYPR_CONFIG=$1 lua -e '
    local enabled = true
    hl = { config = function(t) if t.xwayland then enabled = t.xwayland.enabled end end }
    setmetatable(hl, { __index = function() return function() error("unknown call") end end })
    pcall(dofile, os.getenv("HYPR_CONFIG"))
    print(enabled)'
}

set_name config
write_hypr_config 1920x1080 0 /nonexistent
[[ $(xwayland_after "$base/hypr/hyprland.lua") == false ]] || fail "a runtime error in the Hyprland config leaves its Xwayland on"
# Whichever file holds the settings gets the error, so moving them into the --config file fails here.
settings_file=$(grep -l hl.monitor "$base"/hypr/*.lua)
[[ -f $settings_file ]] || fail "not exactly one Hyprland config file calls hl.monitor: $settings_file"
echo 'local x = = 1' >>"$settings_file"
[[ $(xwayland_after "$base/hypr/hyprland.lua") == false ]] || fail "a syntax error in the Hyprland config leaves its Xwayland on"

# shellcheck disable=SC2034 # read by set_name
root='/tmp/a "quoted" \cache'
set_name quoted
# shellcheck disable=SC2154 # qs_rel comes from the sourced script
write_hypr_config 1920x1080 1 "$checkout_root/$qs_rel"
[[ $(xwayland_after "$base/hypr/hyprland.lua") == false ]] || fail "a quote in the cache path leaves Xwayland on"
for config in "$base"/hypr/*.lua; do
  HYPR_CONFIG=$config lua -e 'assert(loadfile(os.getenv("HYPR_CONFIG")))' 2>/dev/null || fail "a quote in the cache path breaks $(basename "$config")"
done

((failures == 0)) && echo "ok: a shadow opens no X11 display"
exit $((failures > 0))
