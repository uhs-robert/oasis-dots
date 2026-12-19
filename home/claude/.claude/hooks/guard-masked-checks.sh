#!/usr/bin/env bash
# PreToolUse(Bash): refuse commits and --continue steps with conflict markers staged, check runs piped into a filter
# that hides their exit code from && or ||, synthetic CPU load, and process kills by name or pattern.
set -u
input=$(cat)
cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
cwd=$(jq -r '.cwd // empty' <<<"$input")
[[ -n $cmd ]] || exit 0
cwd=${cwd:-$PWD}

deny() {
  jq -n --arg r "$1" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $r}}'
  exit 0
}

# Heredoc bodies are text (commit messages, files being written), not commands.
cmd=$(awk '
  skip { line = $0; if (tabs) sub(/^\t+/, "", line); if (line == word) skip = 0; next }
  { print }
  match($0, /<<[-~]?[ ]*["\x27]?[A-Za-z_][A-Za-z_0-9]*["\x27]?/) {
    w = substr($0, RSTART, RLENGTH); tabs = (w ~ /^<<-/)
    sub(/^<<[-~]?[ ]*["\x27]?/, "", w); sub(/["\x27]$/, "", w); word = w; skip = 1
  }' <<<"$cmd")
# One line, with fd redirections and |& out of the way, so & and | only appear as list and pipe operators and a
# newline reads as the ; it is.
flatten() { sed -E ':a; /\\$/ { N; s/\\\n/ /; ba }; s/[0-9]*>&[0-9-]*/ /g; s/&>>?/>/g; s/\|&/|/g' | tr '\n' ';'; }
flat=$(flatten <<<"$cmd")

# Command position: start of a list or pipeline element, or the body of a loop or if, past common wrappers.
at_cmd='(^|[;&|(`{]|\$\(|(do|then|else)[[:space:]])[[:space:]]*((sudo|nohup|exec|nice|timeout[[:space:]]+[0-9.]+[smhd]?)[[:space:]]+)*'
rest='([^;&|]|\|[^|&])*' # the rest of a pipeline, up to the next list operator
yes_to_null="${at_cmd}yes([[:space:]][^;&|]*)?(\|$rest)?>[[:space:]]*/dev/null"
stress="${at_cmd}stress(-ng)?([[:space:]]|;|$)"
busy_loop='(while[[:space:]]+(true|:|\[[[:space:]]*1[[:space:]]*\])|for[[:space:]]*\(\([[:space:]]*;[[:space:]]*;[[:space:]]*\)\))[[:space:]]*;[[:space:];]*do[[:space:];]+(:|true)[[:space:]]*;[[:space:];]*done'
if [[ $flat =~ $yes_to_null || $flat =~ $stress || $flat =~ $busy_loop ]]; then
  deny "the owner works on this machine: find flakes from failure output, not synthetic CPU load"
fi

# Other sessions run the same test suites, so a name or pattern kill takes their runs down too. Scoping to children
# of a known parent (-P) is the one pattern kill that stays inside this session.
pattern_kill="${at_cmd}(killall|pkill)([[:space:]][^;&|]*)?(;|$)"
pgrep_kill="${at_cmd}pgrep([[:space:]][^;&|]*)?\|[[:space:]]*xargs([[:space:]][^;&|]*)?[[:space:]]kill"
subst_kill="${at_cmd}kill([[:space:]][^;&|]*)?(\\\$\\(|\`)[[:space:]]*pgrep[^)\`]*"
# Each kill is judged on its own: a scoped one earlier in the command must not excuse a later one.
unchecked=$flat
while [[ $unchecked =~ $pattern_kill || $unchecked =~ $pgrep_kill || $unchecked =~ $subst_kill ]]; do
  kill_cmd=${BASH_REMATCH[0]}
  unscoped=0
  scan=$kill_cmd
  # Not $rest: the masked-check rule below still needs that regex.
  while [[ $scan == *pgrep* ]]; do # every pgrep in a substitution needs its own -P
    scan=${scan#*pgrep}
    pgrep_args=${scan%%pgrep*}
    pgrep_args=${pgrep_args%%[;&|]*} # a later command's -P (xargs -P) must not count
    [[ $pgrep_args =~ [[:space:]](-P|--parent)[[:space:]=] ]] || unscoped=1
  done
  [[ $kill_cmd == *pgrep* ]] || [[ $kill_cmd =~ [[:space:]](-P|--parent)[[:space:]=] ]] || unscoped=1
  # Signal 0 only probes that a process exists.
  [[ $kill_cmd =~ (^|[^[:alnum:]_-])kill[[:space:]]+-0[[:space:]] ]] && unscoped=0
  ((unscoped == 0)) ||
    deny "a kill by name or pattern also hits other sessions' processes (they run the same suites): kill the PIDs you started (\$! when you launch them), or scope with pkill -P <your parent pid>"
  unchecked=${unchecked/"$kill_cmd"/ }
done

word='[^[:space:];&|]'
checks="just[[:space:]]+check|make[[:space:]]+(check|test)|(npm([[:space:]]+run)?|pnpm|yarn)[[:space:]]+test|pytest"
checks+="|(cargo|go)[[:space:]]+test|($word*/)?tests/run$word*\.sh"
# A repo adds its own check commands to .claude/check-commands, one command or path (globs allowed) per line.
repo_checks=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)/.claude/check-commands
if [[ -f $repo_checks ]]; then
  while IFS= read -r entry; do
    entry=$(sed -E 's/#.*//; s/^[[:space:]]+//; s/[[:space:]]+$//' <<<"$entry")
    [[ -n $entry ]] || continue
    pattern=$(sed -E 's/[].^$+?(){}|[]/\\&/g; s/[[:space:]]+/[[:space:]]+/g' <<<"$entry")
    pattern=${pattern//\*/"$word*"}
    # A path also matches when run as ./path or by an absolute path.
    [[ $entry != */* ]] || pattern="$word*$pattern"
    checks+="|$pattern"
  done <"$repo_checks"
fi
masked="(^|[[:space:];&|(])($checks)([[:space:]][^;&|]*)?\|[[:space:]]*(tail|head|grep)([[:space:]]$rest)?(&&|\|\|)"
pipefail='-[a-zA-Z]*o[[:space:]]+pipefail'
if [[ $flat =~ $masked ]]; then
  check=${BASH_REMATCH[2]}
  [[ ${BASH_REMATCH[0]} =~ \|[[:space:]]*(tail|head|grep) ]]
  filter=${BASH_REMATCH[1]}
  # Only a pipefail set in the pipeline's own shell counts: drop the ( ... ) groups that closed before it, since
  # their settings die with the subshell.
  before=${flat%%"${BASH_REMATCH[0]}"*}
  while [[ $before =~ \([^\(\)]*\) ]]; do before=${before/"${BASH_REMATCH[0]}"/ }; done
  [[ $before =~ $pipefail ]] ||
    deny "$check | $filter hides its exit code from &&: write it to a log and tail the log, or set -o pipefail"
fi

[[ $flat =~ git ]] || exit 0

resolve() {
  local p=${1//[\'\"]/}
  [[ $p != *[\$\`]* ]] || return 1
  [[ $p != "~"* ]] || p="$HOME${p#\~}"
  [[ $p == /* ]] || p="$cur/$p"
  realpath -m "$p"
}

# Files in the repo at $1 that would carry conflict markers into the commit. Scope "index" is what is staged now;
# "tracked" adds unstaged changes to tracked files (commit -a); "worktree" also adds untracked files, for a `git add`
# earlier in the command, whose pathspecs are not worth parsing; "paths" is the worktree content of the pathspecs
# after the scope (commit <pathspec>), relative to $dir, the directory the command runs in.
marked_files() {
  local top=$1 scope=$2 files
  shift 2
  files=$({
    if [[ $scope == paths ]]; then
      git -C "$dir" ls-files --full-name -- "$@"
    else
      git -C "$top" diff --cached --name-only --diff-filter=d
    fi
    [[ $scope == index || $scope == paths ]] || git -C "$top" diff --name-only --diff-filter=d
    [[ $scope != worktree ]] || git -C "$top" ls-files --others --exclude-standard
  } | sort -u)
  [[ -n $files ]] || return 0
  local file
  while IFS= read -r file; do
    if [[ $scope == index ]]; then
      git -C "$top" show ":$file" 2>/dev/null
    else
      cat -- "$top/$file" 2>/dev/null
    fi | has_markers && echo "$file"
  done <<<"$files"
}

# A <<<<<<<, ||||||| or >>>>>>> at the start of a line. A bare ======= is left out: it also underlines Markdown
# headings, and a real conflict that has one also has a <<<<<<< line. -I skips binary files.
has_markers() {
  grep -qIE '^(<{7}|\|{7}|>{7})( |$)'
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

# Whether a segment leaves files alone. Unknown commands count as editing: a script or a checkout may resolve a conflict.
only_reads() {
  local text=" $* "
  text=${text//>\/dev\/null/}
  text=${text//> \/dev\/null/}
  [[ $text != *">"* ]] || return 1
  case $1 in
  echo | printf | grep | rg | ls | cat | head | tail | wc | cut | sort | test | '[' | true | sleep | export | set | pwd) return 0 ;;
  esac
  return 1
}

# The files are read before the command runs, so after an earlier step that may edit them the markers found here may be
# gone by the time git commits. The note hands the check to check-committed-markers.sh, which looks at the new commits.
# A background command gets no note, because its PostToolUse comes before it has committed anything.
defer_marker_check() {
  local id head dir_
  [[ $(jq -r '.tool_input.run_in_background // false' <<<"$input") != true ]] || return 1
  id=$(jq -r '.tool_use_id // empty' <<<"$input")
  [[ $id =~ ^[A-Za-z0-9_-]+$ ]] || return 1
  head=$(git -C "$1" rev-parse -q --verify HEAD) || return 1
  dir_=${CLAUDE_MARKER_CHECK_DIR:-${XDG_RUNTIME_DIR:-/tmp}/claude-marker-checks}
  mkdir -p "$dir_" && printf '%s\t%s\n' "$head" "$1" >>"$dir_/$id"
}

cur=$cwd
staged_tops=" "
may_have_edited=false
while IFS= read -r segment; do
  read -ra words <<<"$segment"
  ((${#words[@]})) || continue
  words[0]=${words[0]#[({]}
  i=0
  while ((i < ${#words[@]})) && [[ ${words[i]} =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do ((i++)); done
  # Test the index, not an empty word: in '( fix-it )' the stripped paren leaves words[0] empty before a real command.
  if ((i == ${#words[@]})); then
    case $segment in
    *\$\(* | *'`'* | *'>'* | *'<('*) may_have_edited=true ;;
    esac
    continue
  fi
  case ${words[i]:-} in
  cd | pushd)
    if [[ -z ${words[i + 1]:-} ]]; then
      cur=$HOME
    elif next=$(resolve "${words[i + 1]}"); then
      cur=$next
    fi
    continue
    ;;
  git) ;;
  *)
    only_reads "${words[@]:i}" || may_have_edited=true
    continue
    ;;
  esac
  dir=$cur
  ((i++))
  # Global options before the subcommand; successive -C paths stack like cd.
  while ((i < ${#words[@]})) && [[ ${words[i]} == -* ]]; do
    case ${words[i]} in
    -C)
      saved=$cur
      cur=$dir
      dir=$(resolve "${words[i + 1]:-}") || dir=""
      cur=$saved
      ((i += 2))
      ;;
    -c | --git-dir | --work-tree | --namespace) ((i += 2)) ;;
    *) ((i++)) ;;
    esac
  done
  [[ -n $dir ]] || continue
  sub=${words[i]:-}
  args=" ${words[*]:i+1} "
  scope=""
  case $sub in
  add) top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) && staged_tops+="$top " ;;
  commit) scope=index ;;
  rebase | cherry-pick | merge | am | revert) [[ $args == *" --continue "* ]] && scope=index || may_have_edited=true ;;
  status | log | diff | show | fetch | push | branch | rev-parse | ls-files | grep) ;;
  *) may_have_edited=true ;;
  esac
  [[ -n $scope ]] || continue
  top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) || continue
  [[ $staged_tops == *" $top "* ]] && scope=worktree
  # commit -a stages every tracked change.
  [[ $scope == index && $sub == commit && $args =~ [[:space:]](-[b-zA-Z]*a[a-zA-Z]*|--all)[[:space:]] ]] && scope=tracked
  pathspecs=()
  with_index=""
  if [[ $scope == index && $sub == commit ]]; then
    # Each quoted text becomes a placeholder inside its word, so a word keeps its place (-m "x" f still reads f as a
    # pathspec). Option values are skipped; what is left is the pathspecs.
    read -ra cargs <<<"$(scan_quotes ph <<<"${words[*]:i+1}")"
    skip_next=false
    only_dashes=false
    unreadable=""
    for word_ in "${cargs[@]}"; do
      if $skip_next; then
        skip_next=false
      elif [[ $word_ == ")" ]]; then
        :
      elif [[ $word_ =~ ^[0-9\&]*[\<\>] ]]; then
        # A redirection is no file name; a bare operator takes the next word as its target.
        [[ $word_ =~ ^[0-9\&]*(\>\>?|\<|\>\&|\<\&)$ ]] && skip_next=true
      elif $only_dashes; then
        pathspecs+=("${word_//[\'\"]/}")
      else
        case $word_ in
        --) only_dashes=true ;;
        -m | -F | -C | -c | -t | --message | --file | --author | --date | --cleanup | --template | --reuse-message | --reedit-message | --fixup | --squash | --trailer) skip_next=true ;;
        -i | --include) with_index=1 ;;
        # A short group is read up to its first option with a value. Letters after it are that value (-mfix), and the
        # next word is a value only when nothing follows (-qm "x"). -i inside a group counts as -i.
        -[a-zA-Z]*)
          group=${word_#-}
          for ((k = 0; k < ${#group}; k++)); do
            case ${group:k:1} in
            i) with_index=1 ;;
            [aeonpqsvz]) ;;
            [mFCct])
              ((k == ${#group} - 1)) && skip_next=true
              break
              ;;
            *) break ;;
            esac
          done
          ;;
        -*) ;;
        *) pathspecs+=("${word_//[\'\"]/}") ;;
        esac
      fi
    done
    # A quoted pathspec cannot be read back, and one that matches nothing would skip the check: look at every
    # tracked change instead.
    for word_ in "${pathspecs[@]}"; do [[ $word_ != *"$placeholder"* ]] || unreadable=1; done
    if [[ -n $unreadable ]]; then
      pathspecs=()
      scope=tracked
    fi
    ((${#pathspecs[@]})) && scope=paths
  fi
  files=$(marked_files "$top" "$scope" "${pathspecs[@]}")
  # commit -i also takes what is already staged.
  [[ -z $with_index ]] || files=$(printf '%s\n' "$files" "$(marked_files "$top" index)" | sed '/^$/d')
  [[ -n $files ]] || continue
  $may_have_edited && defer_marker_check "$top" && continue
  deny "conflict markers staged in $(paste -sd ' ' <<<"$files"): resolve them, git add, then continue"
done < <(scan_quotes ops <<<"$cmd" | flatten | tr -s '&|;' '\n')
exit 0
