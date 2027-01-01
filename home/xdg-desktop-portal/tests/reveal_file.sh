#!/usr/bin/env bash
# Runs reveal-file and the FileManager1 wrapper that calls it with hostile names, against stubs for the terminal, Yazi,
# hyprctl and systemctl, and a private tmux server: every path must arrive at Yazi unchanged and run nothing.
# The wrapper reads hyprctl's answer with jq.
# The hostile names are meant literally.
# shellcheck disable=SC2016
set -u

repo_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/../../.." && pwd)
reveal="$repo_dir/home/xdg-desktop-portal/.local/bin/reveal-file"
wrapper="$repo_dir/home/xdg-desktop-portal/.config/org.freedesktop.FileManager1.common/yazi-wrapper.sh"
# Short, as a tmux socket path has a length limit.
work=$(mktemp -d /tmp/reveal.XXXXXX) || exit 1
socket="reveal-$$"
clients=()
cleanup() {
  [[ -n ${real_tmux-} ]] && TMUX_TMPDIR="$work" "$real_tmux" -L "$socket" kill-server 2>/dev/null
  ((${#clients[@]})) && kill "${clients[@]}" 2>/dev/null
  [[ -n ${kitty_pid-} ]] && kill "$kitty_pid" 2>/dev/null
  rm -rf "$work"
}
trap cleanup EXIT

real_tmux=$(command -v tmux)
mkdir -p "$work/bin" "$work/home/.local/bin" "$work/home/.tmux/scripts" "$work/files" "$work/state/hypr/bin"
ln -s "$reveal" "$work/home/.local/bin/reveal-file"
ln -s "$repo_dir/home/tmux/.tmux/scripts/tool.sh" "$work/home/.tmux/scripts/tool.sh"

stub() { # $1 name, stdin body
  { echo '#!/bin/bash' && cat; } >"$work/bin/$1"
  chmod +x "$work/bin/$1"
}
printf '#!/bin/sh\n' >"$work/home/.tmux/scripts/background.sh"
chmod +x "$work/home/.tmux/scripts/background.sh"
# Each call writes its argv NUL-terminated, then renames, so a reader never sees half a record.
stub yazi <<STUB
grep SigIgn /proc/\$\$/status >"$work/yazi.signals"
printf '%s\0' "\$@" >"$work/yazi.tmp" && mv "$work/yazi.tmp" "$work/yazi.args"
sleep 30
STUB
stub fake-term <<STUB
grep SigIgn /proc/\$\$/status >"$work/term.signals"
printf '%s' "\${WAYLAND_DISPLAY-unset}" >"$work/term.display"
printf '%s' "\$PATH" >"$work/term.path"
printf '%s\0' "\$@" >"$work/term.tmp" && mv "$work/term.tmp" "$work/term.args"
STUB
cp "$work/bin/fake-term" "$work/state/hypr/bin/term"
# Like tmux itself, an inherited TMUX picks the server.
stub tmux <<STUB
[[ -n \${TMUX-} ]] && exec "$real_tmux" "\$@"
exec "$real_tmux" -L "$socket" -f /dev/null "\$@"
STUB
stub systemd-run <<STUB
printf '%s ' "\$@" >"$work/scope.args"
while [[ \$1 != -- ]]; do shift; done
shift
exec "\$@"
STUB
# reveal-file asks for a scope only when a user manager's socket is there.
mkdir -p "$work/run/systemd"
python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$work/run/systemd/private"
stub hyprctl <<STUB
printf '{"pid": %s}\n' "\$(cat "$work/focused-pid")"
STUB
stub systemctl <<STUB
printf 'HOME=/nowhere\nWAYLAND_DISPLAY=wayland-9\n'
[[ -e "$work/no-path" ]] || printf 'PATH=%s\n' "$work/bin:$PATH:/imported/bin"
STUB
stub ya <<STUB
printf '%s ' "\$@" >"$work/ya.args"
STUB
# A process named like a terminal, which is how the wrapper knows one.
stub kitty <<'STUB'
while :; do sleep 1; done
STUB
"$work/bin/kitty" &
kitty_pid=$!

export HOME="$work/home" XDG_STATE_HOME="$work/state" PATH="$work/bin:$PATH" TMUX_TMPDIR="$work" XDG_RUNTIME_DIR="$work/run"
unset TMUX TERMCMD TERMINAL WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE

failures=0
ok() { printf 'ok   %s\n' "$1"; }
fail() {
  printf 'FAIL %s\n' "$1" >&2
  failures=$((failures + 1))
}
reset() { rm -f "$work"/{term,yazi}.{args,display,signals,path} "$work"/{ya,scope}.args "$work/pwned"; }
# Bit 2 of the SigIgn mask is SIGINT.
expect_interruptible() { # $1 case name, $2 signals record
  local mask=''
  [[ -e $2 ]] && read -r _ mask <"$2"
  if [[ -n $mask ]] && ((! (16#$mask & 2))); then ok "$1"; else fail "$1: SigIgn $mask"; fi
}
await() {
  local _
  for _ in {1..100}; do
    [[ -e $1 ]] && return 0
    sleep 0.05
  done
  return 1
}
# $1 case name, $2 record file, then the argv it must hold.
expect() {
  local name=$1 record=$2
  shift 2
  await "$record"
  if [[ -e $record ]] && cmp -s <(printf '%s\0' "$@") "$record" && [[ ! -e $work/pwned ]]; then
    ok "$name"
  else
    fail "$name: got $(tr '\0' '|' <"$record" 2>/dev/null)"
  fi
}

cd "$work/files" || exit 1
names=(
  'a b.png'
  "q\"uo'te.png"
  '$(touch ../pwned).png'
  '`touch ../pwned`.png'
  '#(touch ../pwned) #{pane_id}.png'
  '-rf.png'
  'ends;'
  'ends\;'
  ';'
  'back\slash %20.png'
)
mkdir 'a folder'

# New window.
for name in "${names[@]}"; do
  reset
  "$reveal" -- "$name"
  expect "window: $name" "$work/term.args" -e yazi -- "$work/files/$name"
done
reset
"$reveal" --window -- "$work/files/a folder"
expect "window: a folder" "$work/term.args" -e yazi -- "$work/files/a folder"
reset
TERMCMD="$work/bin/fake-term --flag" "$reveal" -- '$(touch ../pwned).png'
expect "window: TERMCMD keeps paths as arguments" "$work/term.args" --flag yazi -- "$work/files/\$(touch ../pwned).png"

# As started by a program that ignores Ctrl+C, which is what an agent's children do.
reset
(trap '' INT && exec "$reveal" -- 'a b.png')
expect "window: caller ignores Ctrl+C" "$work/term.args" -e yazi -- "$work/files/a b.png"
expect_interruptible "window: Ctrl+C works again" "$work/term.signals"
if [[ $(cat "$work/scope.args" 2>/dev/null) == *"--scope "*"--expand-environment=no --slice=app.slice -- "* ]]; then
  ok "window: its own scope outside the agent's"
else
  fail "window: scope args $(cat "$work/scope.args" 2>/dev/null)"
fi

# Through the wrapper with no terminal focused, in the shape the D-Bus service uses: the method, TERMCMD or _null_, then
# each URI without its file:// and still percent-encoded.
echo $$ >"$work/focused-pid"
reset
"$wrapper" ShowItems _null_ '/x/a%20b%27%22%24%28c%29%3B.png'
expect "uri: a space and shell characters" "$work/term.args" -e yazi -- "/x/a b'\"\$(c);.png"
reset
"$wrapper" ShowItems _null_ '/x/caf%C3%A9'
expect "uri: a non-ASCII name" "$work/term.args" -e yazi -- '/x/café'
reset
"$wrapper" ShowItems _null_ '/x/50%25%2541' '/x/%5Cn'
expect "uri: a literal % and backslash, two items" "$work/term.args" -e yazi -- '/x/50%%41' '/x/\n'
reset
"$wrapper" ShowItems _null_ 'localhost/x/%2Dd' 'https://example.com/y'
expect "uri: localhost host, web link dropped" "$work/term.args" -e yazi -- '/x/-d'
reset
"$wrapper" ShowItems _null_ 'file:///x/a%20b'
expect "uri: a file:// left on" "$work/term.args" -e yazi -- '/x/a b'
reset
"$wrapper" ShowFolders _null_ "$work/files/a%20folder"
expect "uri: a folder" "$work/term.args" -e yazi -- "$work/files/a folder"
if [[ $(cat "$work/term.display") == wayland-9 ]]; then
  ok "no WAYLAND_DISPLAY: imported from systemd"
else
  fail "no WAYLAND_DISPLAY: terminal saw $(cat "$work/term.display")"
fi
if [[ $(cat "$work/term.path") == *:/imported/bin ]]; then
  ok "PATH: imported from systemd"
else
  fail "PATH: terminal saw $(cat "$work/term.path")"
fi
reset
touch "$work/no-path"
"$wrapper" ShowItems _null_ /x/a
expect "PATH: none published, still opens" "$work/term.args" -e yazi -- /x/a
rm "$work/no-path"
reset
"$wrapper" ShowItems "$work/bin/fake-term --flag" /x/a
expect "TERMCMD from the service config is the terminal" "$work/term.args" --flag yazi -- /x/a
reset
"$wrapper" ShowItemProperties _null_ /x/a
await "$work/term.args"
id=$(tr '\0' '\n' <"$work/term.args" | sed -n '/^--client-id$/{n;p}')
if [[ -n $id && $(cat "$work/ya.args" 2>/dev/null) == "emit-to $id spot " ]]; then
  ok "properties: spot sent to that Yazi"
else
  fail "properties: id '$id', ya got $(cat "$work/ya.args" 2>/dev/null)"
fi
# The imv key quits only when this succeeds.
if XDG_STATE_HOME="$work/none" TERMINAL="$work/no-such-terminal" "$reveal" -- /x/a 2>/dev/null; then
  fail "no terminal: reported success"
else
  ok "no terminal: reports failure"
fi

if [[ -z $real_tmux ]] || ! command -v script >/dev/null; then
  echo "skip tmux cases: need tmux and script"
  exit $((failures > 0))
fi

reset
"$reveal" --tmux -- 'a b.png'
expect "no tmux server: new window" "$work/term.args" -e yazi -- "$work/files/a b.png"

tmux new-session -d -s old -x 200 -y 50 'sleep 300'
tmux new-session -d -s new -x 200 -y 50 'sleep 300'
reset
"$reveal" --tmux -- 'a b.png'
expect "no attached client: new window" "$work/term.args" -e yazi -- "$work/files/a b.png"

attach() { # $1 session
  local before
  before=$(tmux list-clients | wc -l)
  TERM=xterm-256color script -qfc "tmux attach -t $1" /dev/null </dev/null >/dev/null 2>&1 &
  clients+=($!)
  local _
  for _ in {1..100}; do
    (($(tmux list-clients | wc -l) > before)) && return
    sleep 0.05
  done
  fail "attach $1"
}
# Client activity is counted in whole seconds.
attach old
sleep 1.1
attach new
# Three columns with the left one active, so "beside the active pane" and "at the window's right edge" differ.
tmux split-window -d -h -t new:0.0 'sleep 300'
active=$(tmux display-message -p -t new: '#{pane_id}')

panes() { tmux list-panes -t "$1:" -F '#{pane_id}'; }
close_new_panes() { tmux kill-pane -a -t "$active" && tmux split-window -d -h -t "$active" 'sleep 300'; }

for name in "${names[@]}" 'a folder'; do
  reset
  "$reveal" --tmux -- "$name"
  expect "tmux: $name" "$work/yazi.args" -- "$work/files/$name"
  [[ -e $work/term.args ]] && fail "tmux: $name also opened a window"
  close_new_panes
done

reset
"$reveal" --tmux -- 'a b.png'
await "$work/yazi.args"
new_pane=$(tmux display-message -p -t new: '#{pane_id}')
beside=$(tmux display-message -p -t "$active" '#{e|+:#{pane_right},2}')
left=$(tmux display-message -p -t "$new_pane" '#{pane_left}')
if [[ $new_pane != "$active" && $left == "$beside" && $(panes old | wc -l) == 1 ]]; then
  ok "tmux: beside the active pane of the newest client"
else
  fail "tmux: pane $new_pane at column $left, want $beside; old has $(panes old | wc -l) panes"
fi
close_new_panes

# The environment of an imv started from a click in Claude Code: a TMUX that is not the server in use and a TMUX_PANE
# from the older client.
stale=$(tmux list-panes -t old: -F '#{pane_id}')
reset
(trap '' INT && TMUX="$work/gone,1,0" TMUX_PANE="$stale" exec "$reveal" --tmux -- 'a b.png')
expect "tmux: stale TMUX and TMUX_PANE" "$work/yazi.args" -- "$work/files/a b.png"
expect_interruptible "tmux: Ctrl+C works in the pane" "$work/yazi.signals"
[[ $(panes old | wc -l) == 1 && $(panes new | wc -l) == 3 ]] || fail "tmux: stale TMUX_PANE chose the pane"
close_new_panes

echo "$kitty_pid" >"$work/focused-pid"
reset
"$wrapper" ShowItems _null_ "$work/files/ends%3B"
expect "wrapper: focused terminal gets a pane" "$work/yazi.args" -- "$work/files/ends;"
close_new_panes
echo $$ >"$work/focused-pid"
reset
"$wrapper" ShowItems _null_ "$work/files/ends%3B"
expect "wrapper: another app gets a window" "$work/term.args" -e yazi -- "$work/files/ends;"

[[ $failures -eq 0 ]]
