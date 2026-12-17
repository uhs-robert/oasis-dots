#!/usr/bin/env bash
# Feeds commands to guard-scratch-in-checkout.sh: test setups in the live checkout are refused, the same elsewhere pass.
set -uo pipefail
hook=$(cd "$(dirname "$0")" && pwd)/../guard-scratch-in-checkout.sh
pass=0 fail=0
base=$(mktemp -d)
trap 'rm -rf "$base"' EXIT
root=$base/checkout
scratch=$base/scratch
mkdir -p "$root/.claude" "$root/existing" "$scratch"

# expect <block|allow> <command> [cwd]
expect() {
  local want=$1 command=$2 dir=${3:-$root} got=allow err
  err=$(jq -n --arg c "$command" --arg d "$dir" '{tool_input: {command: $c}, cwd: $d}' |
    CLAUDE_PROJECT_DIR=$root "$hook" 2>&1 >/dev/null)
  [[ $? -eq 2 ]] && got=block
  if [[ $got == "$want" ]]; then
    echo "ok   $want: ${command//$'\n'/\\n}"
    pass=$((pass + 1))
  else
    echo "FAIL $want: ${command//$'\n'/\\n} (got $got)"
    fail=$((fail + 1))
  fi
  [[ $got != block || $err == *"mktemp -d"* ]] || {
    echo "FAIL message names no mktemp -d: $err"
    fail=$((fail + 1))
  }
}

echo "== blocked in the checkout"
expect block 'git init newrepo'
expect block 'git clone https://example.com/r.git'
expect block 'git worktree add wt'
expect block 'mkdir newdir'
expect block 'mkdir "newdir"'
expect block 'echo hi; git init newrepo'
expect block 'true && mkdir newdir'
expect block 'git init "x;y"'
expect block 'echo "a|b" && git init newrepo'
expect block "cd $root && git init newrepo" "$scratch"
expect block 'cd "'"$root"'" && git init y' "$scratch"

echo "== allowed elsewhere"
expect allow "git init $scratch/r"
expect allow 'git init r' "$scratch"
expect allow "cd $scratch && git init y"
expect allow "cd \"$scratch\" && git init y"
expect allow "cd $scratch; mkdir d"
expect allow "git init .claude/x"
expect allow 'mkdir existing/sub'
expect allow 'mkdir existing'
expect allow "p=\$(mktemp -d)
cd $scratch && git init x"

echo "== quoted text only mentions them"
expect allow 'echo "git init newrepo"'
expect allow 'git commit -m "fix; mkdir newdir"'
expect allow 'git commit -m "x && git init newrepo"'
expect allow 'echo "a | mkdir newdir"'
expect allow $'echo "one\nmkdir newdir"'
expect allow "echo 'a; git clone u'"

echo "== comments, escapes and unbalanced quotes"
expect block $'# don\'t use tmp\ngit init newrepo'
expect block $'echo hi # it\'s ok\nmkdir newdir'
expect block $'echo it\\\'s; git init newrepo'
expect block $'echo \'don\'\\\'\'t\'; mkdir newdir'
expect block $'echo $\'it\\\'s\'; mkdir newdir'
expect block 'echo "unbalanced; mkdir newdir'
expect allow $'# mkdir newdir\necho hi'
expect allow 'echo a#b; echo "x # y; mkdir newdir"'

echo "$pass passed, $fail failed"
((fail == 0))
