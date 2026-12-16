#!/usr/bin/env bash
# Tests the gh-dash entry of install_dev_tools with stubbed fzf and gh on a PATH holding only those stubs plus sh,
# so nothing touches the network and a gh-dash installed on this machine stays invisible.
set -u
repo_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/../../.." && pwd)
scratch=$(mktemp -d) || exit 1
trap 'rm -rf "$scratch"' EXIT

PKG_DIR="$repo_dir/packages" # read by read_ini_section
export PKG_DIR
source "$repo_dir/lib/common/output.sh"
source "$repo_dir/lib/common/packages.sh"
source "$repo_dir/lib/install/dev-tools.sh"

failures=0
check() {
  if ! "$@"; then
    printf 'FAIL %s: %s\n' "$case_name" "$*" >&2
    failures=$((failures + 1))
  fi
}

# A fresh stub dir per case. gh logs its argv; flag files in the scratch dir set whether it is logged in, whether
# gh-dash is listed and whether the install fails.
new_case() {
  case_name="$1"
  stubs="$scratch/stubs"
  rm -rf "$stubs" "$scratch"/*.log "$scratch"/gh_*
  mkdir -p "$stubs"
  ln -s "$(command -v sh)" "$stubs/sh"
  ln -s "$(command -v awk)" "$stubs/awk"
  printf '#!/bin/sh\necho fzf-ran >>"%s"\necho gh-dash\n' "$scratch/fzf.log" >"$stubs/fzf"
  chmod +x "$stubs/fzf"
}
has_gh() {
  cat >"$stubs/gh" <<STUB
#!/bin/sh
echo "gh \$*" >>"$scratch/gh.log"
case "\$1 \$2" in
"auth status") [ -e "$scratch/gh_logged_in" ] ;;
"extension list") [ ! -e "$scratch/gh_has_dash" ] || printf 'gh dash\tdlvhdr/gh-dash\tv4.27.0\n' ;;
"extension install") [ ! -e "$scratch/gh_install_fails" ] ;;
esac
STUB
  chmod +x "$stubs/gh"
}
installs() { [[ -f "$scratch/gh.log" ]] && awk '/extension install/ { n++ } END { print n + 0 }' "$scratch/gh.log" || echo 0; }

# Only the stub dir is on PATH while the picker runs, so command -v cannot find a real gh. The picker runs under
# set -e, as install.sh runs it, and "continued" proves a handled failure did not stop the install.
run_picker() { (
  set -e
  PATH="$stubs" install_dev_tools
  echo continued
) 2>&1; }

OPT_YES=0
new_case 'no gh is skipped'
out=$(run_picker)
check grep -q 'needs the GitHub CLI' <<<"$out"
check grep -qx continued <<<"$out"

new_case 'already installed is skipped'
has_gh
touch "$scratch/gh_logged_in" "$scratch/gh_has_dash"
out=$(run_picker)
check test "$(installs)" = 0
check grep -q 'already present' <<<"$out"

new_case 'logged out prints the commands and installs nothing'
has_gh
out=$(run_picker)
check test "$(installs)" = 0
check grep -qF 'gh auth login && gh extension install dlvhdr/gh-dash' <<<"$out"

new_case 'logged in installs it'
has_gh
touch "$scratch/gh_logged_in"
out=$(run_picker)
check test "$(installs)" = 1
check grep -qF 'gh extension install dlvhdr/gh-dash' "$scratch/gh.log"
check grep -q 'gh-dash installed' <<<"$out"

new_case 'failed install is not reported as installed'
has_gh
touch "$scratch/gh_logged_in" "$scratch/gh_install_fails"
out=$(run_picker)
check grep -q 'install failed' <<<"$out"
check test -z "$(grep -F 'gh-dash installed' <<<"$out")"
check grep -qx continued <<<"$out"

new_case 'picker lists gh-dash'
check grep -qx gh-dash < <(read_ini_section devtools.ini TOOLS)

exit $((failures > 0))
