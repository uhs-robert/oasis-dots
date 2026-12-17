#!/usr/bin/env bash
# Runs .config/user-tmpfiles.d/agent-tmp.conf through systemd-tmpfiles in a probe cache folder. The rule file is passed
# explicitly, so no other user rule runs, and XDG_CACHE_HOME points %C at the probe, so the real ~/.cache/agent-tmp is never read.
set -u

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
rule=$here/../.config/user-tmpfiles.d/agent-tmp.conf
if ! command -v systemd-tmpfiles >/dev/null; then
  echo "agent-tmp-rule: skipped, no systemd-tmpfiles"
  exit 0
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failures=0
fail() {
  failures=$((failures + 1))
  echo "FAIL $*" >&2
}

clean() { XDG_CACHE_HOME=$work/cache systemd-tmpfiles --user "${2:---clean}" "$1" 2>"$work/err" || fail "clean: $(cat "$work/err")"; }

grep -qE '^d %C/agent-tmp 0700 - - 7d$' "$rule" || fail "the rule is not 'd %C/agent-tmp 0700 - - 7d'"

folder=$work/cache/agent-tmp
(umask 077 && mkdir -p "$folder/sub")
touch "$folder/old" "$folder/sub/old-child" "$folder/old-link-target"
ln -s "$folder/old-link-target" "$folder/old-link"
touch "$work/cache/outside"

# Only the age changes, so the shipped age-by decides. A file counts as old by its birth time too, so the files are made
# first and the fresh one after the wait.
sed 's/ 7d$/ 2s/' "$rule" >"$work/probe.conf"
grep -q ' 2s$' "$work/probe.conf" || fail "the probe rule was not made"
sleep 3
echo fresh >"$folder/fresh"
clean "$work/probe.conf"

[[ -e $folder/old || -e $folder/sub/old-child || -e $folder/old-link-target || -L $folder/old-link ]] && fail "an old file stayed"
[[ -e $folder/fresh ]] || fail "a fresh file was deleted"
[[ -d $folder ]] || fail "the folder itself was deleted"
[[ -e $work/cache/outside ]] || fail "a file outside the folder was deleted"
[[ $(stat -c %a "$folder") == 700 ]] || fail "the folder mode is $(stat -c %a "$folder"), want 700"

touch -d '2 days ago' "$folder/two-days"

# The real rule on the same folder keeps everything that is left, and creates (with --create) a missing folder with mode 0700.
clean "$rule"
[[ -e $folder/fresh && -e $folder/two-days ]] || fail "the real rule deleted a file under 7 days old"
rm -rf "$folder"
clean "$rule" --create
[[ -d $folder && $(stat -c %a "$folder") == 700 ]] || fail "the real rule did not create the folder with mode 700"

if [[ $failures -gt 0 ]]; then
  echo "agent-tmp-rule: $failures failed" >&2
  exit 1
fi
echo "agent-tmp-rule: ok"
