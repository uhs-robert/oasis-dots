#!/usr/bin/env bash
# PreToolUse(Bash): refuse test setups (git init/clone/worktree add, mkdir) created directly in the live checkout.
set -u
input=$(cat)
cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
cwd=$(jq -r '.cwd // empty' <<<"$input")
root=${CLAUDE_PROJECT_DIR:-}
[[ -n $cmd && -n $root ]] || exit 0
root=$(realpath -m "$root")
cwd=${cwd:-$PWD}

resolve() {
  local p=${1//[\'\"]/}
  [[ $p != *[\$\`]* ]] || return 1
  [[ $p != "~"* ]] || p="$HOME${p#\~}"
  [[ $p == /* ]] || p="$cur/$p"
  realpath -m "$p"
}

blocked() {
  local rel first
  [[ $1 == "$root"/* ]] || return 1
  rel=${1#"$root"/}
  first=${rel%%/*}
  [[ $first != .claude ]] || return 1
  [[ ! -e $root/$first ]]
}

targets_of() {
  local -a pos=()
  local skip=0 arg
  for arg in "${@:2}"; do
    [[ $arg == "#"* || $arg =~ ^[0-9\&]*[\<\>] ]] && break
    if ((skip)); then
      skip=0
      continue
    fi
    case $arg in
    -b | -B | --branch | --depth | -o | -c | --template | --separate-git-dir | --reference | -m | --mode) skip=1 ;;
    -*) ;;
    *) pos+=("$arg") ;;
    esac
  done
  case $1 in
  mkdir) printf '%s\n' "${pos[@]}" ;;
  init) ((${#pos[@]})) && printf '%s\n' "${pos[-1]}" ;;
  clone)
    if ((${#pos[@]} > 1)); then
      printf '%s\n' "${pos[-1]}"
    elif ((${#pos[@]} == 1)); then
      local name=${pos[0]%/}
      name=${name##*/}
      name=${name##*:}
      printf '%s\n' "${name%.git}"
    fi
    ;;
  worktree) ((${#pos[@]})) && printf '%s\n' "${pos[0]}" ;;
  esac
}

strip_heredocs() {
  awk '
    skip { line = $0; if (tabs) sub(/^\t+/, "", line); if (line == word) skip = 0; next }
    { print }
    match($0, /<<[-~]?[ ]*["\x27]?[A-Za-z_][A-Za-z_0-9]*["\x27]?/) {
      w = substr($0, RSTART, RLENGTH); tabs = (w ~ /^<<-/)
      sub(/^<<[-~]?[ ]*["\x27]?/, "", w); sub(/["\x27]$/, "", w); word = w; skip = 1
    }'
}

placeholder=$'\001'
# Reads quotes the way the shell does. Outside quotes a backslash escapes the next character and a # at the start of a
# word begins a comment, dropped up to the newline. Inside single quotes nothing is special; $'..' and ".." let a
# backslash escape. Mode ops hides ; & | and newlines inside quotes as \002. Mode ph replaces each quoted text with
# $placeholder. A quote still open at the end means the text did not parse: it comes back unmasked, so the caller
# looks at more, not less.
scan_quotes() {
  awk -v mode="$1" -v ph="$placeholder" 'BEGIN { RS = "\001"; ORS = "" } {
    s = $0; n = length(s); out = ""; q = ""; prev = "\n"
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1); d = substr(s, i + 1, 1)
      if (q == "") {
        if (c == "\\") {
          i++
          out = out c ((mode == "ops" && d ~ /[;&|]/) ? "\002" : d); prev = "x"
        } else if (c == "#" && prev ~ /[ \t\n;&|(]/) {
          while (i < n && substr(s, i + 1, 1) != "\n") i++
        } else if (c == "\"" || c == "\x27") {
          q = (c == "\x27" && prev == "$") ? "A" : c
          out = out (mode == "ph" ? ph : c); prev = "x"
        } else { out = out c; prev = c }
      } else {
        closer = (q == "A") ? "\x27" : q
        if (c == closer) { q = ""; if (mode == "ops") out = out c }
        else if (c == "\\" && q != "\x27") {
          i++
          if (mode == "ops") out = out c ((d ~ /[;&|\n]/) ? "\002" : d)
        } else if (mode == "ops") out = out ((c ~ /[;&|\n]/) ? "\002" : c)
      }
    }
    print (q == "") ? out : s
  }'
}

cur=$cwd
close=")"
while IFS= read -r segment; do
  read -ra words <<<"$segment"
  ((${#words[@]})) || continue
  words[0]=${words[0]#[({]}
  words[-1]=${words[-1]%"$close"}
  [[ -n ${words[0]} ]] || continue
  kind=""
  case ${words[0]} in
  cd | pushd)
    if ((${#words[@]} > 1)) && next=$(resolve "${words[1]}"); then cur=$next; fi
    continue
    ;;
  mkdir) kind="mkdir" ;;
  git)
    case ${words[1]:-} in
    init | clone) kind=${words[1]} ;;
    worktree) [[ ${words[2]:-} == add ]] && kind=worktree ;;
    esac
    ;;
  esac
  [[ -n $kind ]] || continue
  if [[ $kind == worktree ]]; then
    args=("${words[@]:3}")
  elif [[ $kind == mkdir ]]; then
    args=("${words[@]:1}")
  else
    args=("${words[@]:2}")
  fi
  while IFS= read -r target; do
    [[ -n $target ]] || continue
    path=$(resolve "$target") || continue
    if blocked "$path"; then
      echo "guard: test setups do not go in the live checkout ($root). Run mktemp -d, then cd to the path it prints in the command that follows." >&2
      exit 2
    fi
  done < <(targets_of "$kind" "${args[@]}")
done < <(strip_heredocs <<<"$cmd" | sed 's/>&/>/g; s/&>/>/g' | scan_quotes ops | tr -s "&|;" "\n")
exit 0
