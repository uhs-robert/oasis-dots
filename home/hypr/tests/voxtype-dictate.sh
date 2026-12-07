#!/usr/bin/env bash
# Tests scripts/voxtype-with-media-pause.sh against stubs: what a press does in each voxtype state. The stubs keep
# `voxtype record cancel` off the live daemon, so PATH holds them and a few named tools and nothing else.
set -u

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
script=$here/../.config/hypr/scripts/voxtype-with-media-pause.sh
work=$(mktemp -d) || exit 1
trap 'rm -rf "$work"' EXIT
stubs=$work/stubs
tools=$work/tools
log=$work/log
mkdir -p "$stubs" "$tools" "$work/runtime/voxtype"

for tool in bash cat grep sleep; do
  ln -s "$(type -P "$tool")" "$tools/$tool" || exit 1
done
cat >"$stubs/voxtype" <<'STUB'
#!/usr/bin/env bash
echo "voxtype $*" >>"$LOG"
STUB
cat >"$stubs/playerctl" <<'STUB'
#!/usr/bin/env bash
echo "playerctl $*" >>"$LOG"
[ "$1" = status ] && echo Playing
exit 0
STUB
cat >"$stubs/setsid" <<'STUB'
#!/usr/bin/env bash
echo "setsid" >>"$LOG"
STUB
cat >"$work/voxcmd" <<'STUB'
#!/usr/bin/env bash
echo "voxcmd $*" >>"$LOG"
STUB
chmod +x "$stubs"/* "$work/voxcmd"

fail=0
# press <state> <expected log>: runs the script with voxtype in <state>.
press() {
  local state=$1 want=$2 got
  echo "$state" >"$work/runtime/voxtype/state"
  : >"$log"
  LOG=$log VOXCMD=${VOXCMD_STUB:-$work/voxcmd} XDG_RUNTIME_DIR=$work/runtime PATH=$stubs:$tools "$script" >/dev/null 2>&1
  sleep 0.3 # the detached media poller logs after the script exits
  got=$(cat "$log")
  if [ "$got" != "$want" ]; then
    printf 'FAIL %s\n  want: %s\n  got:  %s\n' "$state" "$want" "$got"
    fail=1
  fi
}

press recording 'voxtype record stop'
press transcribing 'voxcmd listen --cancel-only'
VOXCMD_STUB=$work/absent press transcribing 'voxtype record cancel'
press idle $'playerctl status\nplayerctl pause\nvoxtype record start\nsetsid'
press booting ''

[ "$fail" = 0 ] && echo "ok: voxtype-with-media-pause"
exit "$fail"
