#!/usr/bin/env bash
# Run the full Quickshell bar in an invisible nested Hyprland that agents drive and screenshot,
# isolated from the owner's session: own runtime dir, HOME, session bus and Hyprland instance.
set -euo pipefail

skill_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# The main checkout holds the gitignored bar assets, which a linked worktree lacks.
repo=$(dirname "$(git -C "$skill_dir" rev-parse --path-format=absolute --git-common-dir)")
qs_rel=home/quickshell/.config/quickshell
test_bar="$skill_dir/../owner-test-bar/owner-test-bar.sh"
bars="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/test-bars"
root="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/shadow"
# Holds the qs-shadow link; not a shadow name, so status skips it.
bin_dir="$root/bin"
system_path=/usr/local/bin:/usr/bin:/bin
owner_state="${XDG_STATE_HOME:-$HOME/.local/state}"
owner_data="${XDG_DATA_HOME:-$HOME/.local/share}"
owner_config="${XDG_CONFIG_HOME:-$HOME/.config}"
# With --no-audio the shadow has no PipeWire socket, so the bar's PipeWire connect error is expected; otherwise nothing is.
expected_errors_no_audio='quickshell.service.pipewire'
expected_errors_audio='^$'
fail_pattern='ERROR|TypeError|ReferenceError|Binding loop|is not a type|Could not set initial property|File not found|is not installed|Cannot assign'

die() {
  echo "shadow: $*" >&2
  exit 1
}

now_ms() { echo $(($(date +%s%N) / 1000000)); }

# Each held wtype lasts about 66 minutes and is replaced every 50, so two always overlap.
keyboard_hold_ms=4000000
keyboard_renew_s=3000

# Hyprland's event socket <runtime>/hypr/<62-char signature>/.socket2.sock must fit sun_path (107 chars).
# That is 107 - len("/tmp/shadow-<uid>-") - len("/hypr/") - 62 - len("/.socket2.sock").
max_name_len=$((107 - 13 - ${#UID} - 6 - 62 - 14))

set_name() {
  name=${1:-}
  [[ -n $name ]] || die "missing shadow name"
  [[ $name =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "name '$name' must be lowercase letters, digits and dashes"
  ((${#name} <= max_name_len)) || die "name '$name' is ${#name} chars; at most $max_name_len fit, since Hyprland's socket path under /tmp/shadow-$UID-<name> must stay within 107 chars"
  base="$root/$name"
  runtime="/tmp/shadow-$UID-$name"
  shadow_home="$base/home"
  qs_dir="$base/qs"
  # Per shadow rather than shared, so one shadow's up rewriting its stubs never leaves another running without them.
  shim_dir="$base/shim"
  logs="$base/logs"
  set_env
  ((touch_lease)) && record_use
  return 0
}

# Starts a shadow process detached, without the fd that holds the name's lock: a daemon that kept it would hold the
# lock for as long as the run lives and block every later `up`, `down` and reap of the name. Always called with `&`:
# the exec makes the background subshell the session leader, so `$!` is the session id the .sid files record.
launch() { exec setsid "$@" 9>&-; }

# Runs are reaped when every session that used them is gone and they have sat idle, so each command that names a run
# records its user and renews its lease. Sweeps (status of all, reap) set touch_lease=0 so looking never keeps a run alive.
touch_lease=1
lock_held=0
idle_after_owners_s=120
idle_max_s=$((4 * 3600))

# "<pid> <start time>": the start time keeps a recycled pid from reading as a live owner.
proc_stamp() {
  local stat
  { stat=$(<"/proc/$1/stat"); } 2>/dev/null || return 1
  local rest=${stat##*) } fields
  read -ra fields <<<"$rest"
  echo "$1 ${fields[19]}"
}

# Whoever drives a run is the nearest claude process above this script (its subagents share it), else the terminal
# shell that called it. This script itself ends in milliseconds, so it is never the owner.
owner_stamp() {
  local pid=$$ comm stat rest fields
  while ((pid > 1)); do
    { read -r comm <"/proc/$pid/comm"; } 2>/dev/null || break
    if [[ $comm == claude ]]; then
      proc_stamp "$pid"
      return
    fi
    { stat=$(<"/proc/$pid/stat"); } 2>/dev/null || break
    rest=${stat##*) }
    read -ra fields <<<"$rest"
    pid=${fields[1]}
  done
  proc_stamp "$PPID" || true
}

# Under the name's lock, so a reap in the middle of deciding sees either the old lease or the run already gone, never a
# half-recorded use. `up` and `down` already hold the lock (lock_held). Only `up` creates the owners file: a run the old
# script started has none, and naming it must not put it under the 2 minute rule, since its real driver never renews.
record_use() {
  [[ -d $base ]] || return 0
  [[ -n ${owner_stamp_cached:-} ]] || owner_stamp_cached=$(owner_stamp)
  if ((lock_held)); then
    write_use
    return 0
  fi
  (
    exec 9>"$root/$name.lock"
    flock -w 5 9 || exit 0
    [[ -d $base ]] && write_use
  )
}

write_use() {
  if [[ -f $base/owners && -n $owner_stamp_cached ]] && ! grep -qxF "$owner_stamp_cached" "$base/owners"; then
    echo "$owner_stamp_cached" >>"$base/owners"
  fi
  touch "$base/lease"
}

# Whether the run still has something to stop. A folder `down --keep` or a failed `up` left (it carries `kept`) has not,
# and is skipped without the slow scan for strays. One without that marker and without sessions is either from an older
# script or a teardown that died halfway: it is reapable while a stray process or a test bar remains, so the next pass
# finishes the job, and skipped once nothing is left.
run_needs_teardown() {
  run_has_session && return 0
  [[ -f $base/kept ]] && return 1
  [[ -f $base/test-bar ]] && return 0
  [[ -n $(shadow_pids) ]]
}

# Whether any recorded session of the run still has a process.
run_has_session() {
  local sid_file sid
  for sid_file in "$base"/*.sid; do
    [[ -e $sid_file ]] || continue
    sid=$(<"$sid_file")
    pgrep -s "$sid" >/dev/null && return 0
  done
  return 1
}

owner_alive() { [[ $(proc_stamp "${1%% *}" 2>/dev/null) == "$1" ]]; }

# No owners file means a run the old script started (or one still inside `up`): nobody recorded who uses it, so it is
# never "gone" and only the 4 hour rule can reap it.
owners_gone() {
  local stamp
  [[ -s $base/owners ]] || return 1
  while read -r stamp; do
    [[ -n $stamp ]] || continue
    owner_alive "$stamp" && return 1
  done <"$base/owners" 2>/dev/null
  return 0
}

# Tears down one run if it is abandoned: no recorded owner alive and idle over 2 minutes, or idle over 4 hours whoever
# is alive (a forgotten session). Under the name's lock without waiting, so a run being brought up or down elsewhere is
# skipped, and with the lease and owners read again under it, so a session that just came back keeps its run.
# A run from before leases existed is given one now rather than reaped on a guess.
reap_one() {
  local lock_name=$1
  (
    touch_lease=0
    set_name "$lock_name"
    exec 9>"$root/$name.lock"
    flock -n 9 || exit 0
    [[ -d $base ]] || exit 0
    if [[ ! -f $base/lease ]]; then
      touch "$base/lease"
      exit 0
    fi
    run_needs_teardown || exit 0
    local idle=$(($(date +%s) - $(stat -c %Y "$base/lease")))
    if ((idle > idle_max_s)); then
      echo "shadow: reaping '$name', idle $((idle / 60)) min"
    elif ((idle > idle_after_owners_s)) && owners_gone; then
      echo "shadow: reaping '$name', its sessions are gone and it has been idle $((idle / 60)) min"
    else
      exit 0
    fi
    teardown
    rm -rf "$base"
  ) || echo "shadow: could not reap '$lock_name'; it is left for the next pass" >&2
  return 0
}

reap() {
  [[ -d $root ]] || return 0
  local dir run_name
  for dir in "$root"/*/; do
    [[ -d $dir && ${dir%/} != "$bin_dir" ]] || continue
    # Another tool's folder under the root (not a run name) is none of ours.
    run_name=$(basename "$dir")
    if [[ $run_name =~ ^[a-z0-9][a-z0-9-]*$ ]] && ((${#run_name} <= max_name_len)); then reap_one "$run_name"; fi
  done
}

# Every shadow process has the runtime dir in some variable (XDG_RUNTIME_DIR at least), children included.
# Anchored on "=<runtime>" plus "/" or the end, so shadow "demo" never matches "demo2".
carries_runtime() { grep -qzE "^[A-Z_]+=$runtime(/.*)?\$" "$1" 2>/dev/null; }

# The pattern of bar log lines that are expected in this shadow, which depends on whether it has a PipeWire.
expected_errors() { if [[ -f $base/no-audio ]]; then echo "$expected_errors_no_audio"; else echo "$expected_errors_audio"; fi; }

# labwc has file capabilities, so it is non-dumpable and its environ is unreadable; its command line, which holds this
# shadow's full config path, is the only mark. Whole-string equality keeps "sn1" apart from "sn10" and from the owner's compositor.
# The comm test is a builtin read that spares forking a subshell for every process in /proc.
is_host_labwc() {
  local comm
  { read -r comm <"/proc/$1/comm"; } 2>/dev/null || return 1
  [[ $comm == labwc && $(tr '\0' ' ' <"/proc/$1/cmdline" 2>/dev/null) == "labwc -C $base/labwc " ]]
}

shadow_pids() {
  local env_file pid
  for env_file in /proc/[0-9]*/environ; do
    pid=${env_file#/proc/}
    pid=${pid%/environ}
    [[ $pid == "$$" || $pid == "$BASHPID" ]] && continue
    if carries_runtime "$env_file" || is_host_labwc "$pid"; then echo "$pid"; fi
  done
  return 0
}

# A minimal environment built from nothing: no owner WAYLAND_DISPLAY, HYPRLAND_INSTANCE_SIGNATURE, bus or PipeWire.
# TMUX_TMPDIR gives the bar's tmux picker a private, empty tmux server instead of the owner's sessions.
# An array rather than a function so setsid can exec it.
set_env() {
  shadow_env=(env -i
    HOME="$shadow_home" USER="$USER" LOGNAME="$USER" PATH="$shim_dir:$system_path" LANG="${LANG:-C.UTF-8}" TERM=dumb
    SHADOW_SHIM_LOG="$logs/shim.log" TMUX_TMPDIR="$runtime"
    XDG_RUNTIME_DIR="$runtime" PIPEWIRE_RUNTIME_DIR="$runtime"
    XDG_CONFIG_HOME="$shadow_home/.config" XDG_STATE_HOME="$shadow_home/.local/state"
    XDG_CACHE_HOME="$shadow_home/.cache" XDG_DATA_HOME="$shadow_home/.local/share"
    DBUS_SESSION_BUS_ADDRESS="unix:path=$runtime/bus"
    HYPRLAND_NO_SD_VARS=1 HYPRLAND_NO_SD_NOTIFY=1 HYPRLAND_NO_CRASHREPORTER=1
    LIBSEAT_BACKEND=seatd SEATD_SOCK="$runtime/no-seatd.sock")
  # Canned weather, so shadows spend none of the weather services' quota.
  [[ -n ${SHADOW_REAL_WEATHER:-} ]] || shadow_env+=(QS_CANNED_WEATHER=1)
  # A published clock must not name the owner's timezone.
  ! clean_run || shadow_env+=(TZ=UTC)
}

load_signature() {
  [[ -f $base/signature ]] || die "shadow '$name' is not up (no $base/signature); run: shadow.sh up $name"
  signature=$(<"$base/signature")
}

# Clients only ever see the shadow Hyprland: absolute socket path inside the runtime dir and its own signature.
set_client_env() {
  load_signature
  local wl_socket
  wl_socket="$runtime/$(<"$base/wl-socket")"
  [[ $wl_socket == "$runtime"/wayland-* && -S $wl_socket ]] || die "shadow socket $wl_socket is missing; refusing to send anything"
  client_env=("${shadow_env[@]}" WAYLAND_DISPLAY="$wl_socket" HYPRLAND_INSTANCE_SIGNATURE="$signature" QT_QPA_PLATFORM=wayland)
}

shadow_hyprctl() {
  load_signature
  "${shadow_env[@]}" HYPRLAND_INSTANCE_SIGNATURE="$signature" hyprctl "$@"
}

wait_for() {
  local tries=$1
  shift
  for _ in $(seq "$tries"); do
    "$@" && return 0
    sleep 0.05
  done
  return 1
}

# NVIDIA's node fails nested GBM allocation (bo null), so the first render node of another driver wins.
pick_render_node() {
  if [[ -n ${SHADOW_RENDER_NODE:-} ]]; then
    echo "$SHADOW_RENDER_NODE"
    return
  fi
  local node driver
  for node in /sys/class/drm/renderD*; do
    driver=$(basename "$(readlink -f "$node/device/driver")")
    [[ $driver == nvidia ]] && continue
    echo "/dev/dri/${node##*/}"
    return
  done
  die "no non-NVIDIA render node under /sys/class/drm; set SHADOW_RENDER_NODE=/dev/dri/renderD..."
}

# SHADOW_CLEAN=1 is for pictures that get published: the bar runs from tracked files only, with nothing of the owner's
# config, state, data or user fonts, so it shows what a fresh install would.
clean_run() { [[ -n ${SHADOW_CLEAN:-} ]]; }

# A plain copy with links resolved, so later edits or removal of a worktree cannot change the running bar.
copy_source() {
  local src=$1
  if clean_run; then
    mkdir -p "$qs_dir"
    (cd "$src" && git ls-files -z | xargs -0 cp -L --parents -t "$qs_dir")
  else
    cp -RL "$src" "$qs_dir"
    overlay_ignored_assets "$src"
  fi
}

# Copies of only the non-secret files the bar reads (core/Paths.qml dirs), never links into the owner's state.
seed_home() {
  local file
  mkdir -p "$shadow_home"/.config/fontconfig/conf.d "$shadow_home"/.local/state/{quickshell,hypr} \
    "$shadow_home"/.cache/quickshell "$shadow_home"/.local/share/quickshell
  # Fixed public coordinates: without them the tracked "auto" default looks the owner's city up by IP (ipwho.is) and shows it.
  printf '{"latitude": 40.7128, "longitude": -74.006, "location_name": "Kokiri Forest"}\n' >"$shadow_home/.local/state/quickshell/weather.local.json"
  ! clean_run || return 0
  for file in "$owner_state"/quickshell/*.json "$owner_state"/hypr/*.json "$owner_state"/hypr/theme; do
    # weather.local.json holds the owner's real coordinates.
    [[ ${file##*/} == weather.local.json ]] && continue
    [[ -f $file ]] && cp "$file" "$shadow_home/.local/state/${file#"$owner_state"/}"
  done
  # Opt-in: with frames the GoldenEye skin shows the footage, without them its drawn fallback.
  [[ -n ${SHADOW_GOLDENEYE_FRAMES:-} && -d $owner_data/quickshell/goldeneye-frames ]] && cp -RL "$owner_data/quickshell/goldeneye-frames" "$shadow_home/.local/share/quickshell/"
  [[ -f $owner_config/fontconfig/fonts.conf ]] && cp -L "$owner_config/fontconfig/fonts.conf" "$shadow_home/.config/fontconfig/"
  # The owner's user fonts are read in place (38 MB, not state); fontconfig's cache goes to the throwaway HOME.
  if [[ -d $owner_data/fonts ]]; then
    printf '<?xml version="1.0"?>\n<fontconfig><dir>%s</dir></fontconfig>\n' "$owner_data/fonts" \
      >"$shadow_home/.config/fontconfig/conf.d/00-owner-fonts.conf"
  fi
}

# The shadow shares the owner's PID namespace, hardware and system bus, so commands the bar runs that act on the
# whole machine are shadowed by stubs that log the call to logs/shim.log and exit 0. The case pattern after each
# name lists the calls that only read and may reach the real tool; an empty one blocks every call.
# shadow.sh itself never runs inside shadow_env, so its own pkill/kill reach the real tools.
machine_wide_commands=(
  'pkill:' 'killall:' 'kill:\ -0\ *'
  'systemctl:*\ is-active\ *|*\ is-enabled\ *|*\ status\ *|*\ show\ *|*\ list-units\ *'
  'loginctl:' 'shutdown:' 'reboot:' 'poweroff:' 'halt:' 'sudo:' 'pkexec:' 'keyd:'
  'ddcutil:'
  'nmcli:*\ list\ *|*\ show\ *|*\ general\ *|*\ -g\ *' 'bluetoothctl:' 'rfkill:' 'powerprofilesctl:'
  'busctl:*\ introspect\ *|*\ tree\ *|*\ list\ *|*\ get-property\ *|*\ status\ *'
  'udisksctl:' 'checkupdates:' 'claude:' 'nm-connection-editor:' 'blueman-manager:'
)

# Names shown in the volume popup. They land in a config file and a property string, so quoting characters are refused.
audio_label() {
  [[ $1 =~ ^[A-Za-z0-9\ ._-]+$ ]] || die "audio label '$1' may hold only letters, digits, spaces, dots, dashes and underscores"
  printf '%s' "$1"
}

# The shadow's own pipewire.conf: a null stereo sink as the default audio sink and nothing else that reaches hardware.
# No libspa-alsa, bluez5, v4l2, libcamera or jack in the spa-libs, so the daemon cannot open the owner's sound card
# or camera, and no WirePlumber is started. The `default` metadata object that WirePlumber would write is declared
# here, since the bar's Pipewire service reads the default sink from it. libpipewire-module-access is needed: without
# it every client connect hangs.
write_pipewire_conf() {
  # On its own line: inside sed's argument a refused label would only end the subshell.
  local sink_label
  sink_label=$(audio_label "${SHADOW_SINK_LABEL:-Shadow Speakers}") || exit 1
  sed "s/@SINK_LABEL@/$sink_label/" >"$base/pipewire.conf" <<'CONF'
context.properties = {
    core.daemon = true
    core.name = pipewire-0
}
context.spa-libs = {
    audio.convert.* = audioconvert/libspa-audioconvert
    support.*       = support/libspa-support
}
context.modules = [
    { name = libpipewire-module-protocol-native }
    { name = libpipewire-module-metadata }
    { name = libpipewire-module-spa-node-factory }
    { name = libpipewire-module-client-node }
    { name = libpipewire-module-client-device }
    { name = libpipewire-module-adapter }
    { name = libpipewire-module-link-factory }
    { name = libpipewire-module-access args = { } }
    { name = libpipewire-module-session-manager }
]
context.objects = [
    { factory = spa-node-factory
        args = { factory.name = support.node.driver node.name = Dummy-Driver priority.driver = 200000 }
    }
    { factory = adapter
        args = {
            factory.name = support.null-audio-sink
            node.name = shadow_sink
            node.description = "@SINK_LABEL@"
            media.class = Audio/Sink
            audio.position = [ FL FR ]
            monitor.channel-volumes = true
            object.linger = true
        }
    }
    { factory = metadata
        args = {
            metadata.name = default
            metadata.values = [
                { key = default.audio.sink type = "Spa:String:JSON" value = { name = shadow_sink } }
                { key = default.configured.audio.sink type = "Spa:String:JSON" value = { name = shadow_sink } }
            ]
        }
    }
]
CONF
}

# A fake backlight device under the runtime dir. The brightnessctl stub reports it as `../../../<runtime>/backlight/fake`,
# which Backlight.qml appends to /sys/class/backlight/, so the bar reads these files without any QML change.
fake_backlight_dir() { echo "$runtime/backlight/fake"; }

write_backlight() {
  mkdir -p "$(fake_backlight_dir)"
  echo 255 >"$(fake_backlight_dir)/max_brightness"
  echo 128 >"$(fake_backlight_dir)/brightness"
}

# Replaces the generic brightnessctl stub: info, get, max and set on the fake device work, other devices only log.
# Save and restore (-s, -r and any --s*/--r* abbreviation getopt accepts) are dropped for every device, since -r writes the real backlight.
write_brightnessctl_stub() {
  local real
  real=$(PATH=$system_path type -P brightnessctl || true)
  # shellcheck disable=SC2016 # the stub expands these when it runs
  {
    cat <<'STUB'
#!/bin/sh
# Generated by shadow.sh: the fake backlight lives under $XDG_RUNTIME_DIR/backlight/fake; writes never reach /sys.
echo "$(date +%T) brightnessctl $*" >>"${SHADOW_SHIM_LOG:-/dev/null}"
fake="$XDG_RUNTIME_DIR/backlight/fake"
dev= min=0 class= machine=0 cmd=info value= refuse=0
# A function, so its shifts leave the caller's "$@" intact for the read passthrough below.
parse_args() {
while [ $# -gt 0 ]; do
  case $1 in
  -d | --device) dev=$2; shift ;;
  --device=*) dev=${1#*=} ;;
  -c | --class) class=$2; shift ;;
  -m | --machine-readable) machine=1 ;;
  -n | --min-value) case $2 in [0-9]*) min=$2; shift ;; esac ;;
  -n[0-9]*) min=${1#-n} ;;
  --min-value=*) min=${1#*=} ;;
  -l | --list) cmd=list ;;
  -s | -r | --s* | --r*) refuse=1 ;;
  -[a-zA-Z][a-zA-Z]*) case $1 in *[sr]*) refuse=1 ;; esac ;;
  info | i) cmd=info ;;
  get | g) cmd=get ;;
  max | m) cmd=max ;;
  set | s) cmd=set; shift; value=${1:-}; break ;;
  esac
  shift
done
}
parse_args "$@"
# Save and restore write the device's saved state, and -r writes the real backlight, so no call that carries them goes on.
case " $* " in *\ -s\ * | *\ -r\ * | *\ --s* | *\ --r*) refuse=1 ;; esac
[ "$refuse" = 1 ] && exit 0
is_fake=0
case $dev in fake | */fake) is_fake=1 ;; esac
[ -z "$dev" ] && { [ -z "$class" ] || [ "$class" = backlight ]; } && is_fake=1
[ "$cmd" = list ] && is_fake=0
if [ "$is_fake" = 1 ] && [ -d "$fake" ]; then
  max=$(cat "$fake/max_brightness")
  cur=$(cat "$fake/brightness")
  case $cmd in
  info)
    pct=$(((cur * 100 + max / 2) / max))
    if [ "$machine" = 1 ]; then echo "../../../${XDG_RUNTIME_DIR#/}/backlight/fake,backlight,$cur,$pct%,$max"; else echo "Device 'fake' of class 'backlight': Current brightness: $cur ($pct%)"; fi
    ;;
  get) echo "$cur" ;;
  max) echo "$max" ;;
  set)
    case $value in
    +*%) n=${value#+}; v=$((cur + (${n%\%} * max + 50) / 100)) ;;
    -*%) n=${value#-}; v=$((cur - (${n%\%} * max + 50) / 100)) ;;
    *%+) v=$((cur + (${value%\%+} * max + 50) / 100)) ;;
    *%-) v=$((cur - (${value%\%-} * max + 50) / 100)) ;;
    *%) v=$(((${value%\%} * max + 50) / 100)) ;;
    +*) v=$((cur + ${value#+})) ;;
    *+) v=$((cur + ${value%+})) ;;
    -*) v=$((cur - ${value#-})) ;;
    *-) v=$((cur - ${value%-})) ;;
    *) v=$value ;;
    esac
    [ "$v" -lt "$min" ] && v=$min
    [ "$v" -gt "$max" ] && v=$max
    echo "$v" >"$fake/brightness"
    ;;
  esac
  exit 0
fi
STUB
    # Anything else (the keyboard backlight, other devices): reads reach the real tool, writes only log.
    # A save or restore call has already exited above, so only reads get here.
    [[ -n $real ]] && printf 'case $cmd in info|get|max|list) exec %s "$@" ;; esac\n' "$real"
    echo 'exit 0'
  } >"$shim_dir/brightnessctl"
  chmod +x "$shim_dir/brightnessctl"
}

write_shims() {
  local entry cmd reads real
  rm -rf "$shim_dir"
  mkdir -p "$shim_dir"
  for entry in "${machine_wide_commands[@]}"; do
    cmd=${entry%%:*}
    reads=${entry#*:}
    real=$(PATH=$system_path type -P "$cmd" || true)
    # shellcheck disable=SC2016 # the stub expands $* and $SHADOW_SHIM_LOG when it runs
    {
      printf '#!/bin/sh\n# Generated by shadow.sh: %s acts on the whole machine, so the shadow logs it instead.\n' "$cmd"
      printf 'echo "$(date +%%T) %s $*" >>"${SHADOW_SHIM_LOG:-/dev/null}"\n' "$cmd"
      [[ -n $reads && -n $real ]] && printf 'case " $* " in %s) exec %s "$@" ;; esac\n' "$reads" "$real"
      echo 'exit 0'
    } >"$shim_dir/$cmd"
    chmod +x "$shim_dir/$cmd"
  done
  write_brightnessctl_stub
}

# GreeterSync runs scripts/greeter-data by absolute path from shellDir, so a PATH shim cannot catch it, and the script
# writes the machine's real /var/lib/qs-greeter (and deletes the login music). Replace it in the copy, before the bar
# starts, so every source kind and every later re-fire of the sync lands on the stub. Never touch $src: it is a
# worktree or the owner's checkout.
stub_greeter_data() {
  local script=$qs_dir/scripts/greeter-data
  mkdir -p "$qs_dir/scripts"
  rm -f "$script"
  # shellcheck disable=SC2016 # the stub expands $* and $SHADOW_SHIM_LOG when it runs
  printf '%s\n' '#!/bin/sh' \
    '# Generated by shadow.sh: greeter-data writes the real /var/lib/qs-greeter, so the shadow logs the call instead.' \
    'echo "$(date +%T) greeter-data $*" >>"${SHADOW_SHIM_LOG:-/dev/null}"' \
    'exit 0' >"$script"
  chmod +x "$script"
}

# The shadow has no voxtype daemon, so `voxtype status --follow` is replaced by a stream of the states written to
# $XDG_RUNTIME_DIR/voxtype-state (idle, recording, transcribing). That is the only way to raise the OSD without PipeWire.
write_voxtype_stub() {
  cp "$skill_dir/fake_voxtype.py" "$shim_dir/voxtype"
  chmod +x "$shim_dir/voxtype"
}

# A Lua string literal. The paths come from XDG_CACHE_HOME, which may hold a quote.
lua_string() {
  local text=${1//\\/\\\\}
  text=${text//\"/\\\"}
  text=${text//$'\n'/\\n}
  echo "\"$text\""
}

write_hypr_config() {
  local size=$1 desktop=$2 src=$3 main_lua="$base/hypr/main.lua"
  mkdir -p "$base/hypr"
  cat >"$base/hypr/hyprland.lua" <<EOF
-- Generated by shadow.sh. Nothing else belongs in this file. Xwayland defaults to on and would open a display on the
-- owner's /tmp, and one syntax error here would keep even the first line from running. An error in the other file cannot.
hl.config({ xwayland = { enabled = false } })
dofile($(lua_string "$main_lua"))
EOF
  cat >"$main_lua" <<EOF
-- Generated by shadow.sh. The output starts disabled and is enabled by a reload once the host's first
-- configure is acked; aquamarine otherwise commits a buffer before acking, which wlroots rejects.
local enabled = io.open("$runtime/output-enabled") ~= nil
hl.monitor({ output = "WAYLAND-1", disabled = not enabled, mode = "${size}@60", position = "0x0", scale = "1" })
hl.config({
  misc = { disable_hyprland_logo = true, disable_splash_rendering = true, disable_watchdog_warning = true },
  ecosystem = { no_update_news = true, no_donation_nag = true },
})
EOF
  ((desktop)) || return 0
  # The Lua globals Quickshell dispatches to, from the bar's own checkout; a checkout without the file loads none.
  local frame_lua="${src%/"$qs_rel"}/home/hypr/.config/hypr/config/general/frame.lua"
  [[ -f $frame_lua ]] && cp "$frame_lua" "$base/hypr/frame.lua"
  cat >>"$main_lua" <<EOF
-- --desktop: the tracked config/general gaps, border and rounding, so tiled clients sit where they would on a desktop.
hl.config({ general = { gaps_in = 4, gaps_out = 6, border_size = 2 }, decoration = { rounding = 0 } })
local frame_path = $(lua_string "$base/hypr/frame.lua")
local frame_lua = io.open(frame_path)
if frame_lua then
  frame_lua:close()
  dofile(frame_path)
end
EOF
}

# labwc advertises xdg_wm_base v6 headless, which aquamarine needs; cage, sway and weston cap it at v5.
# Prints the host's socket name.
start_host() {
  local render_node=$1
  command -v labwc >/dev/null || die "the shadow host is labwc, which is not installed (pacman -S labwc)"
  mkdir -p "$base/labwc"
  echo '<labwc_config/>' >"$base/labwc/rc.xml"
  # Headless counts as not nested to labwc, which would then push this env into the owner's systemd/D-Bus activation env.
  launch "${shadow_env[@]}" WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1 WLR_LIBINPUT_NO_DEVICES=1 \
    LABWC_UPDATE_ACTIVATION_ENV=0 WLR_RENDER_DRM_DEVICE="$render_node" \
    "$skill_dir/no-x11.sh" "$runtime" labwc -C "$base/labwc" \
    >"$logs/host.out" 2>"$logs/host.log" </dev/null &
  echo "$!" >"$base/host.sid"
  wait_for 200 compgen -G "$runtime/wayland-*[0-9]" >/dev/null || die "labwc made no socket; see $logs/host.log"
  basename "$(compgen -G "$runtime/wayland-*[0-9]" | head -1)"
}

# Headless labwc has no keyboard, so its seat never sends aquamarine an event and the nested Hyprland stalls
# before it even lists its output. A virtual keyboard (shift down and up) from wtype against the host socket,
# which is inside the runtime dir, gives it one.
host_output_listed() {
  output_listed all && return 0
  "${shadow_env[@]}" WAYLAND_DISPLAY="$runtime/$host_socket" wtype -M shift -m shift 2>/dev/null || true
  sleep 0.2
  return 1
}

held_keyboard_listed() { shadow_hyprctl devices -j 2>/dev/null | jq -e '.keyboards | length > 0' >/dev/null; }
hypr_socket_ready() { compgen -G "$runtime/hypr/*/.socket.sock" >/dev/null; }
output_listed() { grep -q '"WAYLAND-1"' < <(shadow_hyprctl monitors "$@" -j 2>/dev/null); }

# owner-test-bar.sh build only makes a worktree, merges and runs just check; it never stops or swaps the live bar.
# With no branches the bar comes from the caller's worktree (or --from DIR) as it is on disk, uncommitted edits
# included; outside any checkout of this repo it falls back to the main checkout.
worktree_source() {
  local dir=${from:-.} top common repo_common
  top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) || top=
  [[ -z $top && -n $from ]] && die "--from $from is not inside a git checkout"
  repo_common=$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir)
  [[ -n $top ]] && common=$(git -C "$top" rev-parse --path-format=absolute --git-common-dir)
  if [[ -z $top || $common != "$repo_common" ]]; then
    # An unrelated repository around the cwd is no reason to fail when the caller named no checkout.
    [[ -z $from ]] || die "$top is a checkout of another repository, not this one"
    top=$repo
  fi
  [[ -d $top/$qs_rel ]] || die "$top has no $qs_rel"
  echo "$top/$qs_rel"
}

# Gitignored assets (theme.json, FF7 audio) exist only in the main checkout; fill in what the source lacks.
overlay_ignored_assets() {
  [[ ${1%/"$qs_rel"} == "$repo" ]] || "$test_bar" copy-assets "$qs_dir"
}

resolve_source() {
  (($# == 0)) && {
    worktree_source
    return
  }
  # Prefixed so a shadow's bar can never share a name with one the owner is testing.
  local bar="shadow-$name"
  if [[ -e $bars/$bar ]]; then
    pgrep -af "^qs .*-p $bars/$bar/" >/dev/null && die "test bar '$bar' is the owner's live bar; pick another shadow name"
    die "test bar '$bar' exists from an earlier shadow; remove it with: $test_bar remove $bar"
  fi
  "$test_bar" build "$bar" "$@" >&2 || die "owner-test-bar.sh build $bar $* failed"
  echo "$bar" >"$base/test-bar"
  printf '%s\n' "$@" >"$base/branches"
  echo "$bars/$bar/$qs_rel"
}

# Held on fd 9 until this process ends, so a reap or a second `up` of the same name waits or skips instead of racing.
# The lock file lives beside the run's folder because `up` deletes that folder. The wait is bounded: a stuck holder
# means a hung `up`, which should fail loudly.
hold_lock() {
  mkdir -p "$root"
  exec 9>"$root/$name.lock"
  lock_held=1
  flock -w 120 9 || die "shadow '$name' is being started or stopped by another command (lock $root/$name.lock)"
}

# Without this, a failed readiness check would leave the bus, host or Hyprland running, and the next up
# would refuse because the shadow still looks active.
abort_up() {
  local status=$? log
  trap - EXIT
  echo "shadow: '$name' failed to start; stopping what was launched (logs kept in $logs)" >&2
  for log in qs hypr host dbus pipewire; do
    [[ -s $logs/$log.log ]] || continue
    echo "== $log.log (last 10 lines)" >&2
    tail -n 10 "$logs/$log.log" | cut -c1-300 >&2
  done
  teardown
  : >"$base/kept"
  exit "$status"
}

up() {
  # Before set_name, which renews the lease of an old run of the same name and would keep it from being reaped.
  reap
  set_name "${1:-}"
  shift
  local size=1920x1080 desktop=0 from='' audio=1
  local branches=()
  while (($# > 0)); do
    case $1 in
    --size)
      size=${2:?--size needs WxH}
      shift 2
      ;;
    --desktop)
      desktop=1
      shift
      ;;
    --no-audio)
      audio=0
      shift
      ;;
    --from)
      from=${2:?--from needs a worktree directory}
      shift 2
      ;;
    -*) die "unknown argument: $1" ;;
    *)
      branches+=("$1")
      shift
      ;;
    esac
  done
  [[ -z $from || ${#branches[@]} -eq 0 ]] || die "--from and branches are exclusive"
  [[ $size =~ ^[1-9][0-9]*x[1-9][0-9]*$ ]] || die "--size must be WxH, like 1080x1920"
  mkdir -p "$bin_dir"
  hold_lock
  [[ -z $(shadow_pids) ]] || die "shadow '$name' is already running; run: shadow.sh down $name"
  local t0 src render_node host_socket
  t0=$(now_ms)
  rm -rf "$base"
  mkdir -p "$logs"
  : >"$base/owners"
  record_use
  trap abort_up EXIT
  echo "$size" >"$base/size"
  src=$(resolve_source "${branches[@]}")
  local t_src=$(($(now_ms) - t0))
  copy_source "$src"
  stub_greeter_data
  echo "${src%/"$qs_rel"}" >"$base/source"
  seed_home
  ln -sfn "$(command -v qs)" "$bin_dir/qs-shadow"
  write_shims
  write_voxtype_stub
  write_hypr_config "$size" "$desktop" "$src"
  render_node=$(pick_render_node)

  rm -rf "$runtime"
  mkdir -m 0700 "$runtime"
  launch "${shadow_env[@]}" dbus-daemon --session --nofork --address="unix:path=$runtime/bus" >"$logs/dbus.log" 2>&1 </dev/null &
  echo "$!" >"$base/bus.sid"
  wait_for 100 test -S "$runtime/bus" || die "session bus did not start; see $logs/dbus.log"
  write_backlight
  setup_audio "$audio"

  host_socket=$(start_host "$render_node")
  local t_host=$(($(now_ms) - t0))

  launch "${shadow_env[@]}" WAYLAND_DISPLAY="$runtime/$host_socket" Hyprland --config "$base/hypr/hyprland.lua" \
    >"$logs/hypr.log" 2>&1 </dev/null &
  echo "$!" >"$base/hypr.sid"
  wait_for 300 hypr_socket_ready || die "nested Hyprland made no socket; see $logs/hypr.log"
  basename "$(dirname "$(compgen -G "$runtime/hypr/*/.socket.sock" | head -1)")" >"$base/signature"
  wait_for 40 host_output_listed || die "nested Hyprland never listed WAYLAND-1; see $logs/hypr.log"
  sleep 0.3
  touch "$runtime/output-enabled"
  shadow_hyprctl reload >/dev/null
  wait_for 200 output_listed || die "WAYLAND-1 did not enable after reload; see $logs/hypr.log"
  shadow_hyprctl instances -j | jq -r --arg s "$(<"$base/signature")" '.[] | select(.instance == $s) | .wl_socket' >"$base/wl-socket"
  local t_hypr=$(($(now_ms) - t0))

  # Hyprland drops keyboard focus from an OnDemand layer (a picker) when the last keyboard leaves and does not give it
  # back when one returns. `keys` plugs a wtype keyboard in and out per call, so without this one lone keypress is lost.
  # wtype 0.4 overflows 32-bit microseconds above about 4294967 ms, so no single wtype can outlast a long run. The loop
  # starts the next one before the last ends: both keyboards overlap, so there is never a gap. A wtype ends with one
  # tap of Shift_L (press and release), harmless while idle.
  set_client_env
  # shellcheck disable=SC2016 # expanded by the child shell
  launch "${client_env[@]}" sh -c 'while :; do wtype -s "$0" -k Shift_L & sleep "$1"; done' \
    "$keyboard_hold_ms" "$keyboard_renew_s" >"$logs/keyboard.log" 2>&1 </dev/null &
  echo "$!" >"$base/keyboard.sid"
  wait_for 100 held_keyboard_listed || die "the held keyboard never appeared; see $logs/keyboard.log"

  # Launched as qs-shadow, so pgrep -x qs, pkill -x qs and pgrep -af '^qs ' (owner-test-bar, git hooks) never match it.
  launch "${client_env[@]}" "$bin_dir/qs-shadow" -p "$qs_dir" >"$logs/qs.log" 2>&1 </dev/null &
  echo "$!" >"$base/qs.sid"
  wait_for 400 grep -q 'Configuration Loaded' "$logs/qs.log" || die "the bar did not load; see $logs/qs.log"
  local t_qs=$(($(now_ms) - t0))
  trap - EXIT
  sleep 1
  local errors
  errors=$(sed 's/\x1b\[[0-9;]*m//g' "$logs/qs.log" | grep -E "$fail_pattern" | grep -vE "$(expected_errors)" || true)
  echo "shadow: '$name' up from ${src#"$HOME"/} (source ${t_src} ms, host ${t_host} ms, hyprland ${t_hypr} ms, bar ${t_qs} ms)"
  [[ -z $errors ]] || {
    echo "$errors" >&2
    echo "shadow: the bar logged errors (above); full log $logs/qs.log" >&2
  }
}

pw_socket_ready() { [[ -S $runtime/pipewire-0 ]]; }

# pw-cli and pw-dump against the shadow's own PipeWire, which `up` starts. The explicit PIPEWIRE_RUNTIME_DIR (shadow_env
# has it too) and the socket check mean no call can reach the owner's PipeWire, whose socket is under /run/user.
require_pw_socket() {
  [[ -S $runtime/pipewire-0 && $runtime == /tmp/shadow-* ]] || die "shadow '$name' has no PipeWire socket at $runtime/pipewire-0 (started with --no-audio, or not up); refusing"
}

pw_run() { timeout 5 "${shadow_env[@]}" PIPEWIRE_RUNTIME_DIR="$runtime" "$@"; }

# A short probe timeout: wait_for repeats it, so a hung pw-dump must not stretch the wait.
sink_listed() { timeout 1 "${shadow_env[@]}" PIPEWIRE_RUNTIME_DIR="$runtime" pw-dump 2>/dev/null | jq -e '.[] | select(.info.props["node.name"] == "shadow_sink")' >/dev/null; }

sink_id() { pw_run pw-dump | jq -r '[.[] | select(.info.props["node.name"] == "shadow_sink") | .id] | first // empty'; }

# Starts the shadow's private PipeWire from shadow_env, with only the generated conf. A shadow without audio is marked,
# which turns the bar's PipeWire connect error back into an expected one.
setup_audio() {
  if (($1)); then
    write_pipewire_conf
    launch "${shadow_env[@]}" pipewire -c "$base/pipewire.conf" >"$logs/pipewire.log" 2>&1 </dev/null &
    echo "$!" >"$base/pipewire.sid"
    wait_for 100 pw_socket_ready || die "PipeWire made no socket; see $logs/pipewire.log"
    wait_for 60 sink_listed || die "the shadow sink never appeared in PipeWire; see $logs/pipewire.log"
  else
    touch "$base/no-audio"
  fi
}

# Sets the shadow sink's volume or mutes it. The bar shows the cube root of the channel volume (WirePlumber's scale), so
# 40 is stored as 0.4^3 and reads as 40% in the OSD.
volume() {
  set_name "${1:-}"
  local what=${2:-} id vol
  [[ $what =~ ^([0-9]|[1-9][0-9]|100|mute|unmute)$ ]] || die "usage: shadow.sh volume <name> {0-100|mute|unmute}"
  require_pw_socket
  id=$(sink_id)
  [[ -n $id ]] || die "the shadow sink is not in the shadow's PipeWire graph"
  case $what in
  mute) pw_run pw-cli s "$id" Props '{ mute: true }' >/dev/null ;;
  unmute) pw_run pw-cli s "$id" Props '{ mute: false }' >/dev/null ;;
  *)
    vol=$(awk -v p="$what" 'BEGIN { printf "%.6f", (p / 100) ^ 3 }')
    pw_run pw-cli s "$id" Props "{ mute: false, channelVolumes: [ $vol, $vol ] }" >/dev/null
    ;;
  esac
}

# Sets the fake backlight (1-100 %) and asks the bar to re-read it, which raises the brightness OSD.
brightness() {
  set_name "${1:-}"
  local pct=${2:-} dir
  [[ $pct =~ ^([1-9][0-9]?|100)$ ]] || die "usage: shadow.sh brightness <name> <1-100>"
  dir=$(fake_backlight_dir)
  [[ $runtime == /tmp/shadow-* && -f $dir/max_brightness ]] || die "shadow '$name' has no fake backlight at $dir; refusing"
  echo $((pct * $(<"$dir/max_brightness") / 100)) >"$dir/brightness"
  ipc "$name" brightness refresh >/dev/null
}

# Drives the bar by action id, with the parameter checks hypr-act applies. The shadow's Hyprland loads no keymaps, so
# the id is resolved headlessly (act_refs.lua --resolve) and an ipc-kind action is sent through ipc(). A command or lua
# action would act on the owner's machine or need a live Hyprland, so it is refused.
action() {
  set_name "${1:-}" || return 2
  shift
  if (($# == 0)); then
    echo "usage: shadow.sh action <name> <action id> [params...]" >&2
    return 2
  fi
  # Ids come from the checkout the shadow's bar was started from when that is known (--from), else from this script's.
  local checkout plan status kind
  checkout=$(<"$base/source" 2>/dev/null) || checkout=
  [[ -f $checkout/home/hypr/tests/act_refs.lua ]] || checkout=$(CDPATH='' cd -- "$skill_dir/../../.." && pwd)
  plan=$(lua "$checkout/home/hypr/tests/act_refs.lua" --resolve "$@")
  status=$?
  ((status == 0)) || return "$status"
  kind=$(jq -r '.kind // empty' <<<"$plan")
  case $kind in
  ipc)
    # NUL-delimited so a param holding a newline stays one word.
    local -a call
    mapfile -d '' call < <(jq --raw-output0 '.target, .function, .args[]' <<<"$plan")
    ipc "$name" "${call[@]}"
    ;;
  command)
    echo "shadow: action '$1' runs a command ($(jq -r '.argv | join(" ")' <<<"$plan")) that would act on this machine, not the shadow; use spawn or hyprctl instead" >&2
    return 5
    ;;
  lua)
    echo "shadow: action '$1' needs a live Hyprland with the repo keymaps; the shadow loads none" >&2
    return 5
    ;;
  *)
    echo "shadow: action '$1': the resolver returned no known kind: $plan" >&2
    return 5
    ;;
  esac
}

ipc() {
  set_name "${1:-}"
  shift
  (($# > 0)) || die "usage: shadow.sh ipc <name> {show|<target> <function> [args...]}"
  set_client_env
  if [[ $1 == show ]]; then
    "${client_env[@]}" "$bin_dir/qs-shadow" -p "$qs_dir" ipc show
    return
  fi
  local reply
  reply=$("${client_env[@]}" "$bin_dir/qs-shadow" -p "$qs_dir" ipc call "$@" 2>&1)
  [[ -z $reply ]] || echo "$reply"
  # qs exits 0 even when the target or function does not exist.
  if grep -qE '^(Target|Function) not found|^No running instances' <<<"$reply"; then
    die "ipc call $* failed; list targets with: shadow.sh ipc $name show"
  fi
}

keys() {
  set_name "${1:-}"
  shift
  (($# > 0)) || die "usage: shadow.sh keys <name> <wtype args...>"
  # set_client_env refuses unless the socket is inside this shadow's runtime dir; the child checks its own env again.
  set_client_env
  # shellcheck disable=SC2016 # expanded by the child shell
  "${client_env[@]}" sh -c 'case $WAYLAND_DISPLAY in "$0"/*) exec wtype "$@" ;; *) echo "shadow: WAYLAND_DISPLAY outside $0" >&2; exit 1 ;; esac' "$runtime" "$@"
}

# Exit 0 when under 1% of the image's pixels differ from its most common colour.
is_uniform() {
  python3 - "$1" <<'PY'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert("RGB")
colors = im.getcolors(im.size[0] * im.size[1])
top = max(colors)[0]
sys.exit(0 if im.size[0] * im.size[1] - top < 0.01 * im.size[0] * im.size[1] else 1)
PY
}

shot() {
  set_name "${1:-}"
  shift
  local ns="" pad=0 out=""
  while (($# > 0)); do
    case $1 in
    --pad)
      pad=${2:?--pad needs a number}
      shift 2
      ;;
    --out)
      out=${2:?--out needs a path}
      shift 2
      ;;
    -*) die "unknown argument: $1" ;;
    *)
      ns=$1
      shift
      ;;
    esac
  done
  [[ $pad =~ ^[0-9]+$ ]] || die "--pad must be a non-negative integer"
  set_client_env
  mkdir -p "$base/shots"
  out=${out:-$base/shots/${ns:-output}-$(date +%H%M%S).png}
  if [[ -z $ns ]]; then
    "${client_env[@]}" grim "$out"
  else
    local geom x y w h
    geom=$(shadow_hyprctl layers -j | jq -r --arg ns "$ns" '[.[].levels[][] | select(.namespace == $ns)][0] // empty | "\(.x) \(.y) \(.w) \(.h)"')
    [[ -n $geom ]] || die "no layer '$ns' in shadow '$name'; layers: $(shadow_hyprctl layers -j | jq -r '[.[].levels[][].namespace] | unique | join(" ")')"
    read -r x y w h <<<"$geom"
    local x0=$((x - pad < 0 ? 0 : x - pad)) y0=$((y - pad < 0 ? 0 : y - pad))
    "${client_env[@]}" grim -g "$x0,$y0 $((w + x - x0 + pad))x$((h + y - y0 + pad))" "$out"
  fi
  echo "$out"
  # A drawn surface always has text or edges, so a near-uniform layer capture means nothing was drawn yet.
  if [[ -n $ns ]] && is_uniform "$out"; then
    die "'$ns' captured blank (still animating in, or its content failed to load; check logs/qs.log). For popups and the OSD, run shadow.sh wait first"
  fi
}

# Polls a surface's state IPC until it reports itself fully drawn (or closed), so a shot or key press never lands mid-animation.
wait_surface() {
  set_name "${1:-}"
  shift
  local usage="usage: shadow.sh wait <name> {popup <popup>|osd <volume|brightness|voxtype>|popup closed|osd closed|clickhints open|clickhints closed} [--timeout SECONDS]"
  local target=${1:-} want=${2:-} timeout=5 state deadline
  [[ $target =~ ^(popup|osd|clickhints)$ && -n $want ]] || die "$usage"
  shift 2
  [[ ${1:-} != --timeout ]] || timeout=${2:?--timeout needs seconds}
  [[ $timeout =~ ^[0-9]+$ ]] || die "--timeout must be whole seconds"
  [[ $want == closed || $target == clickhints ]] || want="open $want"
  deadline=$(($(now_ms) + timeout * 1000))
  while :; do
    state=$(ipc "$name" "$target" state 2>&1) || die "$target state failed ($state); the bar may predate the $target state IPC"
    [[ $state == "$want" ]] && return 0
    (($(now_ms) < deadline)) || die "$target is '$state' after ${timeout}s, not '$want'"
    sleep 0.05
  done
}

set_voxtype() {
  set_name "${1:-}"
  local state=${2:-}
  [[ $state =~ ^(idle|recording|transcribing)$ ]] || die "usage: shadow.sh voxtype <name> {idle|recording|transcribing}"
  load_signature
  echo "$state" >>"$runtime/voxtype-state"
}

player_listed() { grep -qx shadowfake < <("${shadow_env[@]}" playerctl -l 2>/dev/null); }

# A fake MPRIS player on the shadow's private bus, so the media popup has a track. It starts from shadow_env, never
# client_env (it needs no Wayland), and only once the shadow's own bus socket exists. A second start replaces the first
# (one player, one bus name), and stop on a dead player is a no-op.
player() {
  set_name "${1:-}"
  local action=${2:-}
  [[ $action =~ ^(start|stop)$ ]] || die "usage: shadow.sh player <name> {start|stop} [--title T] [--artist A]"
  shift 2
  if [[ $action == stop ]]; then
    kill_session player
    return 0
  fi
  local -a track=()
  while (($# > 0)); do
    case $1 in
    --title | --artist) track+=("$1" "${2?$1 needs a value}") ;;
    *) die "unknown player option '$1'" ;;
    esac
    shift 2
  done
  [[ -S $runtime/bus ]] || die "shadow '$name' has no bus at $runtime/bus; run: shadow.sh up $name"
  kill_session player
  launch "${shadow_env[@]}" python3 "$skill_dir/fake_player.py" "${track[@]}" >>"$logs/player.log" 2>&1 </dev/null &
  echo "$!" >"$base/player.sid"
  wait_for 100 player_listed || die "the fake player did not appear on the shadow's bus within 5 s; see $logs/player.log"
}

tray_registered() { grep -q '^registered' "$logs/tray.log" 2>/dev/null; }

# Fake tray apps on the shadow's private bus, registered with the bar's own StatusNotifierWatcher. Each dbusmenu Event
# they get is a line in logs/tray.log, so `clicked` lines count the menu picks that reached an app. `relayout` makes
# every app announce a new menu layout with its "Open" entry under a new id, and `drop` makes the first app leave the
# tray. Like the player, it starts from shadow_env, a second start replaces the first, and stop on a dead one is a no-op.
tray() {
  set_name "${1:-}"
  local action=${2:-}
  [[ $action =~ ^(start|stop|relayout|drop)$ ]] || die "usage: shadow.sh tray <name> {start [--items N] [--long N] [--window]|stop|relayout|drop}"
  shift 2
  case $action in
  stop)
    kill_session tray
    return 0
    ;;
  relayout | drop)
    session_running tray || die "no fake tray runs in shadow '$name'; run: shadow.sh tray $name start"
    pkill "-$([[ $action == relayout ]] && echo USR1 || echo USR2)" -s "$(<"$base/tray.sid")" -f fake_tray.py
    return 0
    ;;
  esac
  local -a opts=()
  local with_window=0
  while (($# > 0)); do
    case $1 in
    --items | --long)
      [[ ${2?$1 needs a value} =~ ^[0-9]+$ ]] || die "$1 needs a whole number, got '$2'"
      opts+=("$1" "$2")
      ;;
    --window)
      opts+=("$1")
      with_window=1
      shift
      continue
      ;;
    *) die "unknown tray option '$1'" ;;
    esac
    shift 2
  done
  [[ -S $runtime/bus ]] || die "shadow '$name' has no bus at $runtime/bus; run: shadow.sh up $name"
  kill_session tray
  : >"$logs/tray.log"
  # Only --window needs the shadow's Wayland socket, for the foot windows an Activate maps.
  local -a tray_env=("${shadow_env[@]}")
  if ((with_window)); then
    set_client_env
    tray_env=("${client_env[@]}")
    # A new window takes focus in Hyprland, which would make a refocus check pass with no refocus at all. The rule maps
    # the apps' windows without focus, so any focus on them came from the bar.
    shadow_hyprctl eval "hl.window_rule({ name = 'tray-nofocus', match = { class = '^(betterbird|discord|steam|nextcloud|syncthing|blueman)\$' }, no_initial_focus = true })" >/dev/null
  fi
  launch "${tray_env[@]}" python3 "$skill_dir/fake_tray.py" "${opts[@]}" >>"$logs/tray.log" 2>&1 </dev/null &
  echo "$!" >"$base/tray.sid"
  if ! wait_for 100 tray_registered; then
    # Stopped first, so it cannot finish registering after the failure is reported.
    kill_session tray
    die "the fake tray apps did not register on the shadow's bus within 5 s; see $logs/tray.log"
  fi
}

# The fake app's audio: stereo 48 kHz s16 on stdout, a sine swept from <base> to 5x <base> and back every 6 s under a
# slow tremolo with a faint noise floor, so the meters rise and fall and the piano roll's active bars travel. A steady
# sine would draw one frozen bar. It only ever reaches the null sink.
fake_audio_pcm='
import math, random, struct, sys
base, rate, chunk = float(sys.argv[1]), 48000, 1920
phase = t = 0.0
out = sys.stdout.buffer
while True:
    frames = bytearray()
    for _ in range(chunk):
        freq = base * (1 + 4 * abs((t % 6.0) / 3.0 - 1.0))
        phase += 2 * math.pi * freq / rate
        amp = 14000 * (0.6 + 0.4 * math.sin(2 * math.pi * 1.3 * t))
        v = int(amp * math.sin(phase) + random.uniform(-500, 500))
        frames += struct.pack("<hh", v, v)
        t += 1 / rate
    out.write(frames)
    out.flush()
'

session_running() {
  local sid_file="$base/$1.sid"
  [[ -f $sid_file ]] && pgrep -s "$(<"$sid_file")" >/dev/null
}

# What the stream shows up as in the shadow's PipeWire graph: an app output stream, linked (running) to the sink.
audio_listed() {
  timeout 1 "${shadow_env[@]}" PIPEWIRE_RUNTIME_DIR="$runtime" pw-dump 2>/dev/null |
    jq -e --arg app "${SHADOW_APP_LABEL:-Shadow Fake App}" '.[] | select(.info.props["application.name"] == $app and .info.state == "running")' >/dev/null
}

# A fake playing app on the shadow's private PipeWire, so the volume popup has an app row with live meters and cava
# (method pipewire, on the default sink's monitor) has something to draw. pw-cat alone never links: nothing in the
# private graph autoconnects streams, since no WirePlumber runs for `up`. So this starts WirePlumber's `policy`
# profile beside the stream (linking, default-node metadata and a few services on the private bus; the hardware,
# Bluetooth and camera components are not in that profile, so it cannot reach the owner's devices). WirePlumber has its own session
# (`wireplumber.sid`): it starts once and stays until `down`, because it owns a second `default` metadata object the
# bar may have bound, and stopping it would leave the bar without a default sink. The stream is `audio.sid`; a second
# start replaces it and stop on a dead one is a no-op.
audio() {
  set_name "${1:-}"
  local action=${2:-} freq=200
  [[ $action =~ ^(start|stop)$ ]] || die "usage: shadow.sh audio <name> {start|stop} [--freq HZ]"
  shift 2
  if [[ $action == stop ]]; then
    kill_session audio
    return 0
  fi
  while (($# > 0)); do
    case $1 in
    --freq) freq=${2:?--freq needs a number of Hz} ;;
    *) die "unknown audio option '$1'" ;;
    esac
    shift 2
  done
  [[ $freq =~ ^[1-9][0-9]{1,3}$ ]] || die "--freq must be 10 to 9999 Hz"
  require_pw_socket
  local app_label
  app_label=$(audio_label "${SHADOW_APP_LABEL:-Shadow Fake App}")
  kill_session audio
  if ! session_running wireplumber; then
    kill_session wireplumber
    launch "${shadow_env[@]}" PIPEWIRE_RUNTIME_DIR="$runtime" wireplumber -p policy >>"$logs/audio.log" 2>&1 </dev/null &
    echo "$!" >"$base/wireplumber.sid"
  fi
  # shellcheck disable=SC2016 # the script is for the inner bash, which expands $1 to $3
  launch "${shadow_env[@]}" PIPEWIRE_RUNTIME_DIR="$runtime" bash -c '
    python3 -c "$1" "$2" | pw-cat -p --raw --rate 48000 --channels 2 --format s16 --media-category Playback \
      --target shadow_sink -P "{ application.name=\"$3\" node.name=shadow_fake_app }" -
  ' _ "$fake_audio_pcm" "$freq" "$app_label" >>"$logs/audio.log" 2>&1 </dev/null &
  echo "$!" >"$base/audio.sid"
  wait_for 100 audio_listed || die "the fake app stream never ran in the shadow's PipeWire within 5 s; see $logs/audio.log"
}

client_count_above() { (($(shadow_hyprctl clients -j | jq length) > $1)); }

# A client inside the shadow (default foot), so the bar's reserved zones can be judged against tiled windows. Each
# runs in its own session, which down stops with the rest.
spawn() {
  set_name "${1:-}"
  shift
  (($# > 0)) || set -- foot
  set_client_env
  local before
  before=$(shadow_hyprctl clients -j | jq length)
  launch "${client_env[@]}" "$@" >>"$logs/spawn.log" 2>&1 </dev/null &
  echo "$!" >"$base/spawn-$!.sid"
  wait_for 100 client_count_above "$before" || die "'$*' mapped no window within 5 s; see $logs/spawn.log"
}

# PSS, so libraries and GPU mappings shared with the owner's session are not counted twice.
pss_mb() {
  local pid kb=0 pss
  for pid in "$@"; do
    pss=$(awk '/^Pss:/ { print $2 }' "/proc/$pid/smaps_rollup" 2>/dev/null || true)
    kb=$((kb + ${pss:-0}))
  done
  echo $((kb / 1024))
}

status_one() {
  set_name "$1"
  local pids
  mapfile -t pids < <(shadow_pids)
  if ((${#pids[@]} == 0)); then
    echo "$name: down"
    return
  fi
  local source
  source="worktree $(cat "$base/source" 2>/dev/null || echo unknown)"
  [[ -f $base/branches ]] && source="test bar $(<"$base/test-bar") ($(paste -sd ' ' "$base/branches"))"
  echo "$name: up, ${#pids[@]} processes, $(pss_mb "${pids[@]}") MB PSS, size $(cat "$base/size" 2>/dev/null || echo unknown), source $source"
  echo "  runtime $runtime, signature $(cat "$base/signature" 2>/dev/null || echo none)"
  local component sid
  for component in qs keyboard hypr host bus player tray audio wireplumber pipewire; do
    sid=$(cat "$base/$component.sid" 2>/dev/null || true)
    if [[ -n $sid ]] && pgrep -s "$sid" >/dev/null; then echo "  $component: running (session $sid)"; else echo "  $component: not running"; fi
  done
  local errors
  errors=$(sed 's/\x1b\[[0-9;]*m//g' "$logs/qs.log" 2>/dev/null | grep -E "$fail_pattern" | grep -cvE "$(expected_errors)" || true)
  echo "  bar log: $logs/qs.log ($errors error lines)"
}

status() {
  # Naming a run renews its lease first, so the sweep never judges it on the lease of before this command.
  if (($# > 0)); then set_name "$1"; fi
  reap
  if (($# > 0)); then
    status_one "$1"
    return
  fi
  local dir found=0 touch_lease=0
  for dir in "$root"/*/; do
    [[ -d $dir && ${dir%/} != "$bin_dir" ]] || continue
    found=1
    status_one "$(basename "$dir")"
  done
  ((found)) || echo "shadow: none"
}

# Only sessions whose leader still carries this shadow's runtime dir (or is its labwc), so a recycled session id is never hit.
kill_session() {
  local sid_file="$base/$1.sid" sid
  [[ -f $sid_file ]] || return 0
  sid=$(<"$sid_file")
  if carries_runtime "/proc/$sid/environ" || is_host_labwc "$sid"; then
    pkill -TERM -s "$sid" || true
    for _ in $(seq 40); do
      pgrep -s "$sid" >/dev/null || break
      sleep 0.05
    done
    pkill -KILL -s "$sid" || true
  fi
  rm -f "$sid_file"
}

# Stops whatever of the shadow is running and removes its runtime dir and test bar; logs and shots stay (a failed
# `up` keeps them for debugging, `down` removes them unless asked to keep them).
teardown() {
  local component pid left sid_file
  for sid_file in "$base"/spawn-*.sid; do
    [[ -e $sid_file ]] || continue
    component=${sid_file##*/}
    kill_session "${component%.sid}"
  done
  for component in player tray audio wireplumber qs pipewire keyboard hypr host bus; do kill_session "$component"; done
  if mountpoint -q "$runtime/gvfs" 2>/dev/null; then fusermount -u "$runtime/gvfs" || fusermount -uz "$runtime/gvfs"; fi
  # Strays outside the recorded sessions (a service the bus activated, a daemonized child) get one sweep.
  for pid in $(shadow_pids); do
    echo "shadow: sweeping stray $pid $(tr '\0' ' ' <"/proc/$pid/cmdline" 2>/dev/null)" >&2
    kill -TERM "$pid" 2>/dev/null || true
  done
  sleep 0.5
  left=$(shadow_pids)
  if [[ -n $left ]]; then
    for pid in $left; do echo "  $pid $(tr '\0' ' ' <"/proc/$pid/cmdline" 2>/dev/null)" >&2; done
    die "processes still carry $runtime in their environment or run its labwc (above)"
  fi
  rm -rf "$runtime"
  rm -f "$base/signature" "$base/wl-socket"
  if [[ -f $base/test-bar ]]; then
    "$test_bar" remove "$(<"$base/test-bar")" || die "could not remove test bar $(<"$base/test-bar"); '$name' kept"
    rm -f "$base/test-bar"
  fi
}

down() {
  set_name "${1:-}"
  local keep=${2:-}
  [[ -z $keep || $keep == --keep ]] || die "usage: shadow.sh down <name> [--keep]"
  hold_lock
  teardown
  # The throwaway HOME, the config copy and the shims are rebuilt on every `up`, so only logs and shots would be
  # lost; without --keep the whole folder goes so stopped shadows don't pile up (about 21 MB each).
  if [[ -z $keep && -n $name && $base == "$root/$name" ]]; then
    rm -rf "$base"
    echo "shadow: '$name' down and removed, no process references $runtime"
  else
    [[ ! -d $base ]] || : >"$base/kept"
    echo "shadow: '$name' down, no process references $runtime; logs and shots kept in $base"
  fi
}

usage="usage: shadow.sh {up <name> [--size WxH] [--desktop] [--no-audio] [--from DIR|<branch>...]|spawn <name> [<command>...]|ipc <name> <ipc call args>|action <name> <action id> [params...]|player <name> {start|stop} [--title T] [--artist A]|tray <name> {start [--items N] [--long N] [--window]|stop|relayout|drop}|audio <name> {start|stop} [--freq HZ]|volume <name> {0-100|mute|unmute}|brightness <name> <1-100>|keys <name> <wtype args>|voxtype <name> {idle|recording|transcribing}|hyprctl <name> <args>|wait <name> {popup|osd|clickhints} {<what>|open|closed} [--timeout SECONDS]|shot <name> [<layer namespace>] [--pad N] [--out PATH]|status [<name>]|reap|down <name> [--keep]}"
cmd=${1:-}
(($# > 0)) && shift
# Sourced by the tests, it only defines the functions.
[[ ${BASH_SOURCE[0]} == "$0" ]] || return 0
case $cmd in
up) up "$@" ;;
ipc) ipc "$@" ;;
action) action "$@" ;;
keys) keys "$@" ;;
voxtype) set_voxtype "$@" ;;
player) player "$@" ;;
tray) tray "$@" ;;
audio) audio "$@" ;;
volume) volume "$@" ;;
brightness) brightness "$@" ;;
spawn) spawn "$@" ;;
hyprctl)
  set_name "${1:-}"
  shift
  shadow_hyprctl "$@"
  ;;
wait) wait_surface "$@" ;;
shot) shot "$@" ;;
status) status "$@" ;;
reap) reap ;;
down) down "$@" ;;
*) die "$usage" ;;
esac
