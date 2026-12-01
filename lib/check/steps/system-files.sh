#!/usr/bin/env bash
# Fails when SYSTEM_FILES (lib/common/system-files.sh) does not describe system/: a tracked file without a row or a row without a file, a git
# mode or an installer line that differs from its row, or a removal order that breaks pacman or Firefox halfway.
set -u

repo_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/../../.." && pwd)
cd "$repo_dir" || exit 1
source lib/common/system-files.sh || exit 1

status=0
problem() {
  printf '%s\n' "$1" >&2
  status=1
}

paths=''
for mode in 644 755; do
  list=$(system_files mode "$mode") || exit 1
  paths+=$list$'\n'
done
# Quoted paths (core.quotePath) never match a row, so a name with odd characters is reported.
tracked=$(git ls-files -s system) || exit 1

# Installed with the row's mode, but tracked with the other one. A line whose modes agree fails below, so this list only shrinks.
git_mode_differs=$'\netc/keyd/default.conf\nusr/local/bin/yazi-root\nusr/local/sbin/yazi\n'

# The code of an installer without its comment lines, which can name a path the code no longer installs.
code_of() { grep -hv '^[[:space:]]*#' "$@"; }
all_code=$(code_of lib/install/*.sh) || exit 1

# The installer text that a row's install word promises, one line per text. install=system rows have none: install_system_files loops over them.
expected_texts() {
  local path=$1 mode=$2
  # shellcheck disable=SC2016  # the installers hold these variables unexpanded
  case $3 in
  firefox) echo "system.sh sudo install -Dm$mode system/$path /$path" ;;
  greetd)
    if [[ $path == etc/tuigreet/config.toml ]]; then
      echo "greeter.sh system/$path >\"\$tmp\""
      echo "greeter.sh sudo install -Dm$mode \"\$tmp\" /$path"
    else
      echo "greeter.sh sudo install -Dm$mode system/$path /$path"
    fi
    ;;
  greeter)
    if [[ $path == etc/greetd/quickshell/* ]]; then
      echo 'greeter.sh cp -r "$repo/system/etc/greetd/quickshell/."'
      echo "greeter.sh --chmod=D755,F$mode"
    else
      echo "greeter.sh sudo install -Dm$mode '\$repo/system/$path' /$path"
    fi
    ;;
  ssh) echo "tailnet-ssh.sh sudo install -Dm$mode \"\$DOTFILES_DIR/system/$path\"" ;;
  pacman) echo "pacman.sh sudo install -Dm$mode \"\$DOTFILES_DIR/system/$path\"" ;;
  root) echo "system.sh sudo install -Dm$mode \"\$DOTFILES_DIR/system/$path\" /$path" ;;
  esac
}

while IFS= read -r path; do
  [[ -n $path ]] || continue
  mode=$(system_file_field "$path" mode) && installer=$(system_file_field "$path" install) || exit 1

  entry=$(awk -F '\t' -v path="system/$path" '$2 == path' <<<"$tracked")
  if [[ -z $entry ]]; then
    problem "lib/common/system-files.sh has a row for system/$path, which git does not track"
    continue
  fi
  git_mode=${entry%% *}
  if [[ $git_mode_differs == *$'\n'"$path"$'\n'* ]]; then
    [[ $git_mode != "100$mode" ]] || problem "system/$path now has its row's mode: remove it from git_mode_differs in lib/check/steps/system-files.sh"
  elif [[ $git_mode != "100$mode" ]]; then
    problem "system/$path is $git_mode in git, its row says $mode"
  fi

  if [[ $installer == none ]]; then
    [[ $all_code != *"system/$path"* ]] || problem "system/$path has install=none, but lib/install names it"
  fi
  while read -r file text; do
    [[ -n $file ]] || continue
    code=$(code_of "lib/install/$file") || exit 1
    [[ $code == *"$text"* ]] || problem "system/$path has install=$installer and mode $mode, but lib/install/$file does not hold: $text"
  done < <(expected_texts "$path" "$mode" "$installer")
done <<<"$paths"

while IFS=$'\t' read -r _ path; do
  [[ $'\n'$paths == *$'\n'"${path#system/}"$'\n'* ]] || problem "$path has no row in lib/common/system-files.sh"
done <<<"$tracked"

order=$(printf '%s\n' "${SYSTEM_FILES[@]}" | awk '{ print $1 }')
expect_before() {
  local first second
  first=$(grep -nxF "$1" <<<"$order" | cut -d: -f1)
  second=$(grep -nxF "$2" <<<"$order" | cut -d: -f1)
  if [[ -z $first || -z $second ]] || ! ((first < second)); then problem "the row for $1 must come before $2"; fi
}
# A partial uninstall must not leave a hook that Execs a removed script, or a pref that names a removed cfg.
expect_before etc/pacman.d/hooks/voxtype-gpu-setup.hook usr/local/bin/voxtype-gpu-setup
expect_before usr/lib/firefox/defaults/pref/autoconfig.js usr/lib/firefox/mozilla.cfg

exit "$status"
