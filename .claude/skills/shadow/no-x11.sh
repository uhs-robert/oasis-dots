#!/usr/bin/env bash
# Runs headless labwc so that it can never open an X11 display, whatever state the lock files in /tmp are in:
#   no-x11.sh <runtime dir> labwc [args...]
# Needs only util-linux and unprivileged user namespaces, so other repos can copy it as it is. It execs, so the
# caller's pid becomes labwc's. If any step fails labwc is not started at all.
#
# labwc has no switch for Xwayland. wlroots takes the first display whose /tmp/.X<n>-lock is missing and removes the
# owner's socket of that number, so a lost /tmp/.X0-lock costs the owner display :0.
# - An Xwayland that cannot be executed makes wlroots give up before it touches a lock or socket. WLR_XWAYLAND pointing
#   at nothing does the opposite: with it set, wlroots skips that check and opens the display.
# - The private /tmp and network namespace (abstract sockets belong to the latter) only matter if a later wlroots drops
#   the check: the display it opens is then one nobody else can see. Clients still connect through the runtime dir,
#   which is the real one; anything else labwc needs must not be under /tmp.
set -euo pipefail

runtime=${1:?usage: no-x11.sh <runtime dir> labwc [args...]}
shift
# shellcheck disable=SC2016 # expanded by the inner shell
exec unshare --user --map-current-user --keep-caps --mount --net sh -euc '
  runtime=$1
  shift
  if [ -e /usr/bin/Xwayland ]; then mount --bind /dev/null /usr/bin/Xwayland; fi
  mount --bind "$runtime" /mnt
  mount -t tmpfs -o mode=1777 tmpfs /tmp
  mkdir -p "$runtime"
  mount --move /mnt "$runtime"
  exec "$@"
' sh "$runtime" "$@"
