#!/usr/bin/env bash
# Replays the merge, refusal, conflict, pre-merge and review-gate cases against merge-prs.sh with a local origin and the
# fake gh.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
script=${1:-$here/../merge-prs.sh}
# The retry pause would slow every failing-read case.
export MERGE_PRS_GH_RETRY_PAUSE=0
# Every case's repo lives under one folder, removed on exit: a case makes a fresh one, and 200 of them per run filled
# /tmp's inodes when they were left behind.
suite=$(mktemp -d)
trap 'cd /; rm -rf "$suite"' EXIT
pass=0 fail=0
check() { if eval "$2"; then
  echo "ok   $1"
  pass=$((pass + 1))
else
  echo "FAIL $1"
  fail=$((fail + 1))
fi; }
g() { git -c user.name=t -c user.email=t@t "$@"; }
show() { while IFS= read -r line; do printf '   | %s\n' "$line"; done <<<"$1"; }

setup() {
  root=$(mktemp -d -p "$suite")
  export ORIGIN=$root/origin.git GH_STATE=$root/state
  git init -q --bare -b main "$ORIGIN"
  g clone -q "$ORIGIN" "$root/main" 2>/dev/null
  cd "$root/main" || exit 1
  echo a >a
  g add a
  g commit -qm A
  g push -q origin main
  g switch -qc child
  echo c >c
  g add c
  g commit -qm C
  g push -q origin child
  # Main moves on after the branch was cut, so the head is behind its base.
  g switch -q main
  echo p >p
  g add p
  g commit -qm "P (rebased)"
  g push -q origin main
  g switch -q child
  printf 'head=child\nbase=main\nstate=OPEN\n' >"$GH_STATE"
}

echo "== main checkout sitting on the PR branch"
setup
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "merges" "grep -q '^7 merged (rebase)' <<<\"\$out\""
check "switches the main checkout to main" "grep -q 'switched .* to main' <<<\"\$out\""
check "deletes the local branch" "! git -C '$root/main' show-ref -q --verify refs/heads/child"
check "pulls main" "grep -q '^pulled ' <<<\"\$out\""
check "main has A, P once and C" "[[ \$(git -C '$root/main' log --format=%s main) == \$'C\nP (rebased)\nA' ]]"

echo "== already-merged PR alone: cleanup still runs"
setup
sed -i 's/^state=OPEN/state=MERGED/' "$GH_STATE"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "says it is already merged" "grep -q '^#7 already merged' <<<\"\$out\""
check "does not merge again" "! grep -q '^7 merged' <<<\"\$out\""
check "deletes the local branch" "! git -C '$root/main' show-ref -q --verify refs/heads/child"

echo "== already-merged PR first in the list: the rest still merges"
setup
printf 'head=gone-branch\nbase=main\nstate=MERGED\n' >"$GH_STATE.7"
mv "$GH_STATE" "$GH_STATE.8"
# Its head is gone from origin, so unpushed work on the local branch must survive.
g branch -q gone-branch main
g switch -q gone-branch
echo unpushed >unpushed
g add unpushed
g commit -qm unpushed
g switch -q child
out=$(PATH="$here:$PATH" "$script" 7 8 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "says #7 is already merged" "grep -q '^#7 already merged' <<<\"\$out\""
check "merges #8" "grep -q '^8 merged (rebase)' <<<\"\$out\""
check "deletes the local branch" "! git -C '$root/main' show-ref -q --verify refs/heads/child"
check "keeps the branch whose head is unavailable" "git -C '$root/main' show-ref -q --verify refs/heads/gone-branch"
check "says why it kept it" "grep -q 'kept gone-branch: the head of #7' <<<\"\$out\""

echo "== already-merged PR: an unrelated open PR is not reported"
setup
printf 'head=gone-branch\nbase=main\nstate=MERGED\n' >"$GH_STATE.7"
mv "$GH_STATE" "$GH_STATE.8"
g branch -q gone-branch main
g push -q origin gone-branch
g switch -q -c unrelated main
echo u >u
g add u
g commit -qm U
g push -q origin unrelated
printf 'head=unrelated\nbase=main\nstate=OPEN\n' >"$GH_STATE.9"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
show "$out"
check "no warning" "! grep -q warning <<<\"\$out\""

echo "== closed PR is still refused"
setup
sed -i 's/^state=OPEN/state=CLOSED/' "$GH_STATE"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "stops with an error" "[[ $code != 0 ]]"
check "names the state" "grep -q 'PR 7 is CLOSED' <<<\"\$out\""

echo "== PR based on another branch is refused"
setup
sed -i 's/^base=main/base=parent/' "$GH_STATE"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "stops with an error" "[[ $code != 0 ]]"
check "says the base is not main" "grep -q '#7 is based on parent, not main' <<<\"\$out\""
check "does not merge" "grep -q '^state=OPEN' '$GH_STATE'"

echo "== PR retargeted after the up-front check is refused"
setup
echo merge_base=parent >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "stops with an error" "[[ $code != 0 ]]"
check "says it was retargeted" "grep -q '#7 was retargeted to parent, not main' <<<\"\$out\""
check "does not merge" "grep -q '^state=OPEN' '$GH_STATE'"

echo "== fork PR is refused"
setup
echo cross=true >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "stops with an error" "[[ $code != 0 ]]"
check "says it is from a fork" "grep -q '#7 is from a fork' <<<\"\$out\""
check "does not merge" "grep -q '^state=OPEN' '$GH_STATE'"
setup
printf 'cross=true\n' >>"$GH_STATE"
sed -i 's/^state=OPEN/state=MERGED/' "$GH_STATE"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "refuses a merged fork PR too" "[[ $code != 0 ]] && grep -q '#7 is from a fork' <<<\"\$out\""
check "keeps the local branch" "git -C '$root/main' show-ref -q --verify refs/heads/child"

echo "== main held by another worktree"
setup
g worktree add -q "$root/elsewhere" main
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "merges" "grep -q '^7 merged (rebase)' <<<\"\$out\""
check "keeps the branch with a reason" "grep -q 'kept branch child: .*could not switch' <<<\"\$out\""

echo "== conflict with main"
setup
printf 'conflicting_oid=%s\n' "$(git rev-parse child)" >>"$GH_STATE"
before=$(git -C "$ORIGIN" rev-parse child)
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "stops with an error" "[[ $code != 0 ]]"
check "names the conflict" "grep -q 'conflicts with main' <<<\"\$out\""
check "leaves the PR branch untouched" "[[ \$(git -C '$ORIGIN' rev-parse child) == '$before' ]]"
check "keeps the PR open" "grep -q '^state=OPEN' '$GH_STATE'"

echo "== review gate: unresolved thread"
setup
echo "open_threads=2" >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "stops with an error" "[[ $code != 0 ]]"
check "names the threads" "grep -q '#7: 2 unresolved review thread' <<<\"\$out\""
check "keeps the PR open" "grep -q '^state=OPEN' '$GH_STATE'"

echo "== review gate: Codex review failed"
setup
printf 'codex=Failed\ncodex_commit=abc1234\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "stops with an error" "[[ $code != 0 ]]"
check "says how to rerun Codex" "grep -q '@codex review' <<<\"\$out\""

echo "== review gate: Codex review of an older commit"
setup
printf 'codex=Completed\ncodex_commit=abc1234\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "notes the unreviewed commits" "grep -q 'covers abc1234, not the head' <<<\"\$out\""

echo "== review gate: only fixes since the Codex review"
setup
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;fix(x): handle y;test: cover y\nreviewed_files=a;b\nhead_files=a;b\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "notes the fixes" "grep -q 'are small changes to files it reviewed' <<<\"\$out\""
check "does not request a review" "! grep -q '^commented=' '$GH_STATE'"

echo "== review gate: a merge of main since the Codex review"
setup
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;Merge remote-tracking branch origin/main;fix: y\nmerged_c2=m1\nstatus_m1=behind\nreviewed_files=a\nhead_files=a\ncommit_files_c2=a:400;z:300\ncommit_files_c3=a:2\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "passes, not counting main's lines" "[[ $code == 0 ]]"
check "does not request a review" "! grep -q '^commented=' '$GH_STATE'"

echo "== review gate: a merge of another branch since the Codex review"
setup
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;Merge branch feat/z\nmerged_c2=z1\nreviewed_files=a\nhead_files=a\ncommit_files_c2=a:30\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "stops with an error" "[[ $code != 0 ]]"
check "counts the merge's lines" "grep -q '30 lines changed since the review' <<<\"\$out\""

echo "== review gate: generated-only commit since the Codex review"
setup
mkdir -p .claude
printf '# build output\n\npublic/\nmin/\n' >.claude/generated-paths
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;build: rebuild public\nreviewed_files=a\nhead_files=a;public/x.js;min/y.js\ncommit_files_c2=public/x.js;min/y.js\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "notes the generated paths" "grep -q 'are small changes to files it reviewed or touch generated paths' <<<\"\$out\""

echo "== review gate: generated and other files in one commit since the Codex review"
setup
mkdir -p .claude
printf 'public/\n' >.claude/generated-paths
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;build: rebuild public\nreviewed_files=a\nhead_files=a;public/x.js;c\ncommit_files_c2=public/x.js;c\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "stops with an error" "[[ $code != 0 ]]"
check "names the new file" "grep -q 'was not in the reviewed changes' <<<\"\$out\""

echo "== review gate: a fix that also adds generated files"
setup
mkdir -p .claude
printf 'public/\n' >.claude/generated-paths
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;fix: y\nreviewed_files=a\nhead_files=a;public/x.js\ncommit_files_c2=a;public/x.js\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "passes" "[[ $code == 0 ]]"
check "does not note generated-only commits" "! grep -q 'touch generated paths' <<<\"\$out\""

echo "== review gate: no generated-paths file leaves a build commit gated"
setup
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;build: rebuild public\nreviewed_files=a\nhead_files=a;public/x.js\ncommit_files_c2=public/x.js\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "stops with an error" "[[ $code != 0 ]]"
check "names the new file" "grep -q 'was not in the reviewed changes' <<<\"\$out\""

echo "== review gate: new work since the Codex review"
setup
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;feat: add z\nreviewed_files=a\nhead_files=a\ncommit_files_c2=a:30\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "stops with an error" "[[ $code != 0 ]]"
check "names the size" "grep -q '30 lines changed since the review' <<<\"\$out\""
check "keeps the PR open" "grep -q '^state=OPEN' '$GH_STATE'"

echo "== review gate: the size rule ignores the subject and counts all later commits"
setup
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;feat: add z\nreviewed_files=a\nhead_files=a\ncommit_files_c2=a:20\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "20 lines in a feat commit pass" "[[ $code == 0 ]] && grep -q 'are small changes to files it reviewed' <<<\"\$out\""
setup
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;fix: y;fix: z\nreviewed_files=a\nhead_files=a\ncommit_files_c2=a:11\ncommit_files_c3=a:10\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "11 + 10 lines in two fix commits fail" "[[ $code != 0 ]] && grep -q '21 lines changed since the review' <<<\"\$out\""

echo "== review gate: a file with no countable lines forces a review"
setup
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;fix: y\nreviewed_files=a\nhead_files=a\ncommit_files_c2=a:0\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "fails" "[[ $code != 0 ]]"
check "names the file" "grep -q 'a changed with no countable lines' <<<\"\$out\""
echo "== review gate: a later commit reusing a reviewed subject is still counted"
setup
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;feat: add x\nreviewed_files=a\nhead_files=a\ncommit_files_c2=a:30\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "fails" "[[ $code != 0 ]]"
check "counts its lines" "grep -q '30 lines changed since the review' <<<\"\$out\""
echo "== review gate: lines are summed over the files of one commit"
setup
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;fix: y\nreviewed_files=a;b\nhead_files=a;b\ncommit_files_c2=a:12;b:9\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "fails" "[[ $code != 0 ]]"
check "sums to 21" "grep -q '21 lines changed since the review' <<<\"\$out\""
echo "== review gate: generated lines are left out of the count"
setup
mkdir -p .claude
printf 'public/\n' >.claude/generated-paths
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;fix: y\nreviewed_files=a\nhead_files=a;public/x.js\ncommit_files_c2=a:5;public/x.js:500\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "passes" "[[ $code == 0 ]]"

echo "== review gate: a rebased commit with the reviewed subject and content passes"
setup
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x\nrebased=1\nreviewed_files=a\nhead_files=a\ncommit_files_c1=a:25\ncommit_files_h1=a:25\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "passes" "[[ $code == 0 ]]"

echo "== review gate: a rebased commit with the same subject and counts but other content is counted"
setup
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x\nrebased=1\nreviewed_files=a\nhead_files=a\ncommit_files_c1=a:25\ncommit_files_h1=a:25\ncommit_patch_h1=other\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "fails" "[[ $code != 0 ]]"
check "counts its lines" "grep -q '25 lines changed since the review' <<<\"\$out\""

echo "== review gate: a rebased commit whose file has no patch is counted"
setup
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x\nrebased=1\nreviewed_files=a\nhead_files=a\ncommit_files_c1=a:25\ncommit_files_h1=a:25\ncommit_nopatch_h1=1\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "fails" "[[ $code != 0 ]]"

echo "== review gate: a fix that reaches a new file"
setup
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;fix: y\nreviewed_files=a\nhead_files=a;c\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "fails" "[[ $code != 0 ]]"
check "names the file" "grep -q 'c was not in the reviewed changes' <<<\"\$out\""
check "does not request a review under --check" "! grep -q '^commented=' '$GH_STATE'"
check "names the --check rerun that requests one" "grep -q 'rerun with --check --wait-review --request-review' <<<\"\$out\""

echo "== --wait-review alone: new work over the limit is refused, no review requested"
setup
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;feat: add z\nreviewed_files=a\nhead_files=a\ncommit_files_c2=a:30\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" MERGE_PRS_REVIEW_POLL=0 timeout 30 "$script" --wait-review 7 2>&1)
code=$?
show "$out"
check "stops with an error" "[[ $code != 0 ]]"
check "posts no comment" "! grep -q '^commented' '$GH_STATE'"
check "does not merge" "! grep -q 'merged' <<<\"\$out\""
check "names --request-review" "grep -q 'rerun with --wait-review --request-review' <<<\"\$out\""
check "names --skip-review-gate" "grep -q 'or with --skip-review-gate' <<<\"\$out\""

echo "== --wait-review --request-review: new work gets a review requested and waited for"
setup
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;feat: add z\nreviewed_files=a\nhead_files=a\ncommit_files_c2=a:30\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" MERGE_PRS_REVIEW_POLL=0 timeout 30 "$script" --wait-review --request-review 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "requests a review" "grep -q '^commented=1' '$GH_STATE'"
check "merges" "grep -q '^7 merged (rebase)' <<<\"\$out\""

echo "== --check --wait-review --request-review: new work gets a review requested, nothing merged"
setup
printf 'codex=Completed\ncodex_commit=abc1234\nreviewed_subjects=feat: add x\nhead_subjects=feat: add x;feat: add z\nreviewed_files=a\nhead_files=a\ncommit_files_c2=a:30\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" MERGE_PRS_REVIEW_POLL=0 timeout 30 "$script" --check --wait-review --request-review 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "requests a review" "grep -q '^commented=1' '$GH_STATE'"
check "does not merge" "! grep -q 'merged' <<<\"\$out\""

echo "== review gate: reviewer states skipped by the owner, threads clean"
setup
printf 'codex=Running\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --skip-review-gate 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "merges past a running review" "grep -q '^7 merged (rebase)' <<<\"\$out\""
check "requests nothing" "! grep -q '^commented' '$GH_STATE'"

echo "== --check: clean PR"
setup
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "does not merge" "grep -q '^state=OPEN' '$GH_STATE' && ! grep -q merged <<<\"\$out\""

echo "== --check: unresolved thread"
setup
echo "open_threads=2" >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "fails" "[[ $code != 0 ]]"
check "names the threads" "grep -q '#7: 2 unresolved review thread' <<<\"\$out\""
check "does not merge" "grep -q '^state=OPEN' '$GH_STATE'"

echo "== --check: Codex review running"
setup
printf 'codex=Running\ncodex_commit=abc1234\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "fails" "[[ $code != 0 ]]"
check "says the review is running" "grep -q '#7: the Codex review is still running' <<<\"\$out\""
check "does not merge" "grep -q '^state=OPEN' '$GH_STATE'"

echo "== --check: fresh PR that Codex has not started on"
setup
printf 'codex=Pending\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "fails" "[[ $code != 0 ]]"
check "says Codex has not started" "grep -q '#7: opened under 300s ago and Codex has not started on it' <<<\"\$out\""

echo "== --wait-review: Codex starts and finishes on a fresh PR"
setup
printf 'codex_pending_reads=2\ncodex_commit=abc1234\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" MERGE_PRS_REVIEW_POLL=0 "$script" --check --wait-review 7 2>&1)
code=$?
show "$out"
check "passes" "[[ $code == 0 ]]"
check "says it is waiting" "grep -q 'waiting up to' <<<\"\$out\""

echo "== --wait-review: the wait logs its state changes and no heartbeat when it is short"
setup
printf 'codex_pending_reads=2\ncodex_commit=abc1234\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" MERGE_PRS_REVIEW_POLL=0 "$script" --check --wait-review 7 2>&1)
show "$out"
check "logs the change to Completed" "grep -Eq '#7 Codex review: Pending, reviewed [0-9a-f]+ -> Completed, reviewed [0-9a-f]+ after [0-9]+s' <<<\"\$out\""
check "logs no heartbeat" "! grep -q 'still' <<<\"\$out\""

echo "== --wait-review: a wait that stays unchanged logs a heartbeat, not one line per poll"
setup
printf 'codex_pending_reads=9999\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" MERGE_PRS_REVIEW_POLL=0 MERGE_PRS_REVIEW_WAIT=3 MERGE_PRS_WAIT_HEARTBEAT=1 timeout 30 "$script" --check --wait-review 7 2>&1)
show "$out"
# shellcheck disable=SC2034 # read by the check string below.
beats=$(grep -c 'Codex review: still Pending, reviewed .*, waited' <<<"$out")
check "logs a heartbeat" "((beats >= 1))"
check "logs at most one per second" "((beats <= 4))"

echo "== --wait-review: Codex never starts on a fresh PR"
setup
printf 'codex_pending_reads=9999\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" MERGE_PRS_REVIEW_POLL=0 MERGE_PRS_REVIEW_WAIT=1 timeout 30 "$script" --check --wait-review 7 2>&1)
code=$?
show "$out"
check "fails" "[[ $code != 0 ]]"
check "says no review came" "grep -q '#7: still no Codex review after' <<<\"\$out\""

echo "== --wait-review: a fresh PR in a repo without Codex passes once the window is over"
setup
printf 'codex_pending_reads=1\n' >>"$GH_STATE"
# The fake reports Completed after the pending reads; this repo has no Codex, so report none instead.
sed -i 's/^codex_pending_reads=1$/codex_pending_reads=1\nno_codex=1/' "$GH_STATE"
out=$(PATH="$here:$PATH" MERGE_PRS_REVIEW_POLL=0 "$script" --check --wait-review 7 2>&1)
code=$?
show "$out"
check "passes" "[[ $code == 0 ]]"

echo "== review_jq: Codex status with no summary comment"
# The jq the gate runs on GitHub's answer, taken from the script so the fake gh cannot stand in for it.
review_defs=$(sed -n '/^review_start_s=/,/^review_poll_s=/p' "$script")
pr_json() {
  jq -n --arg created "$1" --argjson reactions "$2" --arg body "${3:-hi}" \
    '{data: {repository: {pullRequest: {headRefOid: "abc", createdAt: $created, reviewThreads: {nodes: []},
      comments: {nodes: [{body: $body}]}, reactions: {nodes: $reactions}}}}}'
}
# shellcheck disable=SC2154 # review_jq comes from the eval of the script's definitions.
review_status() { (eval "$review_defs" && jq -r "$review_jq" | cut -f2); }
review_jq_commit() { (eval "$review_defs" && jq -r "$review_jq" | cut -f3); }
fresh=$(date -u -d '-30 sec' +%FT%TZ)
old=$(date -u -d '-1 hour' +%FT%TZ)
codex_eyes='[{"user": {"login": "chatgpt-codex-connector[bot]"}}]'
check "a fresh PR is Pending" "[[ \$(pr_json '$fresh' '[]' | review_status) == Pending ]]"
check "an old PR is none" "[[ \$(pr_json '$old' '[]' | review_status) == none ]]"
check "Codex's eyes are Running" "[[ \$(pr_json '$old' '$codex_eyes' | review_status) == Running ]]"
check "a person's eyes are not" "[[ \$(pr_json '$fresh' '[{\"user\": {\"login\": \"someone\"}}]' | review_status) == Pending ]]"
check "a reaction from a deleted account is skipped" "[[ \$(pr_json '$old' '[{\"user\": null}]' | review_status) == none ]]"
# shellcheck disable=SC2016,SC2034 # The backticks are the table's own markdown; the check strings eval the variable.
with_commit_body='codex-pull-request-review-summary | **Completed** | `abc1234` |'
check "a summary comment wins over the eyes" "[[ \$(pr_json '$fresh' '$codex_eyes' \"\$with_commit_body\" | review_status) == Completed ]]"
out=$(MERGE_PRS_REVIEW_START=5m PATH="$here:$PATH" "$script" --check 7 2>&1)
check "a window that is not seconds is refused by name" "grep -q 'MERGE_PRS_REVIEW_START must be a number of seconds' <<<\"\$out\""

echo "== review_jq: a Completed summary with no commit"
# Codex's summary for an unreviewed PR: Completed, an em dash in the Commit column.
no_commit_body='codex-pull-request-review-summary | **Completed** | — |'
check "no commit is Unreviewed" "[[ \$(pr_json '$old' '[]' '$no_commit_body' | review_status) == Unreviewed ]]"
check "a commit is still Completed" "[[ \$(pr_json '$old' '[]' \"\$with_commit_body\" | review_status) == Completed ]]"
check "a Failed summary with no commit stays Failed" "[[ \$(pr_json '$old' '[]' 'codex-pull-request-review-summary | **Failed** | — |' | review_status) == Failed ]]"

echo "== review gate: Codex completed without a commit, --check"
setup
printf 'codex=Completed\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "fails" "[[ $code != 0 ]]"
check "names the review request" "grep -q '@codex review' <<<\"\$out\""
check "posts no comment" "! grep -q '^commented=' '$GH_STATE'"
check "does not try to compare" "! grep -q 'cannot compare' <<<\"\$out\""

echo "== --wait-review: Codex completed without a commit gets a review requested"
setup
printf 'codex=Completed\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" MERGE_PRS_REVIEW_POLL=0 timeout 30 "$script" --wait-review 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "requests a review" "grep -q '^commented=1' '$GH_STATE'"
check "merges" "grep -q '^7 merged (rebase)' <<<\"\$out\""

echo "== --wait-review: the first wait runs out on a Running review that ends Unreviewed"
setup
printf 'codex_running_reads=2\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" MERGE_PRS_REVIEW_POLL=1 MERGE_PRS_REVIEW_WAIT=2 timeout 60 "$script" --wait-review 7 2>&1)
code=$?
show "$out"
check "requests a review" "grep -q '^commented=1' '$GH_STATE'"
check "waits for the requested review and merges" "[[ $code == 0 ]] && grep -q '^7 merged (rebase)' <<<\"\$out\""

echo "== --wait-review: Codex keeps answering without a commit"
setup
printf 'codex=Completed\ncodex_never_reviews=1\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" MERGE_PRS_REVIEW_POLL=0 MERGE_PRS_REVIEW_WAIT=1 timeout 30 "$script" --check --wait-review --request-review 7 2>&1)
code=$?
show "$out"
check "fails" "[[ $code != 0 && $code != 124 ]]"
check "says Codex has not reviewed" "grep -q 'Codex has not reviewed the head .* after [0-9][0-9]*s' <<<\"\$out\""
check "comments exactly once" "[[ \$(grep -c '@codex review' <<<\"\$out\") -le 1 ]] && grep -q '^commented=1' '$GH_STATE'"

echo "== --wait-review: Codex review finishes while waiting"
setup
printf 'codex_running_reads=2\ncodex_commit=abc1234\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" MERGE_PRS_REVIEW_POLL=0 "$script" --check --wait-review 7 2>&1)
code=$?
show "$out"
check "passes" "[[ $code == 0 ]]"
check "says it is waiting" "grep -q 'waiting up to' <<<\"\$out\""

echo "== --wait-review: Codex review outlasts the wait"
setup
printf 'codex_running_reads=99\ncodex_commit=abc1234\n' >>"$GH_STATE"
out=$(PATH="$here:$PATH" MERGE_PRS_REVIEW_POLL=0 MERGE_PRS_REVIEW_WAIT=1 timeout 30 "$script" --check --wait-review 7 2>&1)
code=$?
show "$out"
check "fails" "[[ $code != 0 ]]"
check "stops at the limit even with a zero poll interval" "[[ $code != 124 ]] && grep -q 'still running after [0-9][0-9]*s' <<<\"\$out\""

# Installs .claude/pre-merge in the main checkout from the given body; each run logs its environment to $root/env.
# shellcheck disable=SC2016 # The single-quoted text is the hook script's own source.
pre_merge_hook() {
  mkdir -p .claude
  {
    printf '#!/usr/bin/env bash\nset -e\n'
    printf 'echo "$MERGE_PRS_PR $MERGE_PRS_BRANCH $MERGE_PRS_BASE $MERGE_PRS_REPO_ROOT $PWD" >>"%s/env"\n' "$root"
    printf 'echo hook ran\n%s\n' "$1"
  } >.claude/pre-merge
  chmod +x .claude/pre-merge
}
# shellcheck disable=SC2016
commit_build='echo built >"built-$MERGE_PRS_BRANCH"; git add .; git -c user.name=t -c user.email=t@t commit -qm "build: $MERGE_PRS_BRANCH"'

echo "== pre-merge: no script"
setup
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "does not mention pre-merge" "! grep -q pre-merge <<<\"\$out\""

echo "== pre-merge: script that commits"
setup
pre_merge_hook "$commit_build"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "announces the step and streams the output" "grep -q '^merge-prs: pre-merge #7' <<<\"\$out\" && grep -q '^hook ran' <<<\"\$out\""
check "gives the script its environment" "[[ \$(cut -d' ' -f1-4 '$root/env') == '7 child main $root/main' ]] && [[ \$(cut -d' ' -f5 '$root/env') != '$root/main' ]]"
check "merges" "grep -q '^7 merged (rebase)' <<<\"\$out\""
check "merged the pre-merge commit" "[[ \$(git -C '$ORIGIN' log --format=%s main | head -n 1) == 'build: child' ]]"
check "removes the temporary worktree" "[[ \$(git worktree list | wc -l) == 1 ]]"

echo "== pre-merge: script that changes nothing"
setup
pre_merge_hook "true"
before=$(git -C "$ORIGIN" rev-parse child)
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "runs the script" "grep -q '^hook ran' <<<\"\$out\""
check "merges" "grep -q '^7 merged (rebase)' <<<\"\$out\""
check "adds no commit" "! grep -q 'pre-merge committed' <<<\"\$out\" && [[ \$(git -C '$ORIGIN' log --format=%s main | head -n 1) == C ]]"

echo "== pre-merge: script that fails"
setup
pre_merge_hook "echo boom; exit 3"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "stops with an error" "[[ $code != 0 ]]"
check "names the PR" "grep -q 'pre-merge step failed on #7' <<<\"\$out\""
check "shows the output" "grep -q '^boom' <<<\"\$out\""
check "does not merge" "grep -q '^state=OPEN' '$GH_STATE'"
check "removes the temporary worktree" "[[ \$(git worktree list | wc -l) == 1 ]]"

echo "== pre-merge: --check never runs it"
setup
pre_merge_hook "$commit_build"
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
show "$out"
check "passes" "[[ $code == 0 ]]"
check "does not run the script" "[[ ! -e '$root/env' ]]"

# A repo whose src the pre-merge step minifies into out/src.min, a generated path. Source lines 2 and 7 are far enough
# apart for two PRs to edit them without a source conflict, while both rebuild the one line of out/src.min.
# shellcheck disable=SC2016
minify='mkdir -p out; tr "\n" " " <src >out/src.min; git add -A out; git diff --cached --quiet || git -c user.name=t -c user.email=t@t commit -qm "build: minify"'
init_build_repo() {
  root=$(mktemp -d -p "$suite")
  export ORIGIN=$root/origin.git GH_STATE=$root/state
  git init -q --bare -b main "$ORIGIN"
  g clone -q "$ORIGIN" "$root/main" 2>/dev/null
  cd "$root/main" || exit 1
  printf '1\n2\n3\n4\n5\n6\n7\n8\n' >src
  mkdir out
  tr '\n' ' ' <src >out/src.min
  g add -A
  g commit -qm A
  g push -q origin main
  : >"$GH_STATE"
  printf '.claude\n' >>.git/info/exclude
  mkdir -p .claude
  printf 'out/\n' >.claude/generated-paths
  pre_merge_hook "$minify"
}
edit_src() {
  sed -i "s/^$1\$/$2/" src
  g commit -qam "$3"
}

echo "== pre-merge: a head behind its base is rebased before the build"
init_build_repo
g switch -qc a main
edit_src 2 2a "feat: a"
g push -q origin a
g switch -qc c main
edit_src 7 7c "feat: c"
g push -q origin c
g switch -q main
printf 'head=a\nbase=main\nstate=OPEN\nreal_merge=1\n' >"$GH_STATE.7"
printf 'head=c\nbase=main\nstate=OPEN\nreal_merge=1\n' >"$GH_STATE.8"
out=$(PATH="$here:$PATH" "$script" 7 8 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "rebases #8 onto the merged #7" "grep -q '^#8 rebased onto main' <<<\"\$out\""
check "merges both" "grep -q '^7 merged (rebase)' <<<\"\$out\" && grep -q '^8 merged (rebase)' <<<\"\$out\""
check "main has both builds and both edits" "[[ \$(git -C '$ORIGIN' log --format=%s main) == \$'build: minify\nfeat: c\nbuild: minify\nfeat: a\nA' ]]"
check "the output matches the merged source" "[[ \$(git -C '$ORIGIN' show main:out/src.min) == \$(git -C '$ORIGIN' show main:src | tr '\n' ' ') ]]"

echo "== pre-merge: a branch carrying an outdated build commit is recovered"
init_build_repo
g switch -qc c main
edit_src 7 7c "feat: c"
eval "$minify"
g push -q origin c
g switch -q main
edit_src 2 2a "feat: a"
eval "$minify"
g push -q origin main
printf 'head=c\nbase=main\nstate=OPEN\nreal_merge=1\n' >"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "drops the generated-only commit" "grep -q 'dropping 1 generated-only commit(s) the pre-merge step rebuilds' <<<\"\$out\""
check "the output matches the merged source" "[[ \$(git -C '$ORIGIN' show main:out/src.min) == \$(git -C '$ORIGIN' show main:src | tr '\n' ' ') ]]"

echo "== pre-merge: GitHub still reporting the old head is not taken for a settled state"
setup
pre_merge_hook "$commit_build"
printf 'lag_reads=99\nstale_oid=%s\n' "$(git rev-parse child)" >>"$GH_STATE"
out=$(PATH="$here:$PATH" MERGE_PRS_MERGEABLE_WAIT=1 timeout 60 "$script" 7 2>&1)
code=$?
show "$out"
check "stops with an error" "[[ $code != 0 && $code != 124 ]]"
check "says GitHub has not caught up" "grep -q 'GitHub has not caught up' <<<\"\$out\""
check "does not merge" "grep -q '^state=OPEN' '$GH_STATE'"

echo "== --check: refuses merge options"
setup
out=$(PATH="$here:$PATH" "$script" --check --keep-branch 7 2>&1)
code=$?
show "$out"
check "fails" "[[ $code != 0 ]]"
check "says why" "grep -q 'cannot be combined' <<<\"\$out\""

# ---- The reviewer gate: which reviewers are waited for, and each one's state.
# The registry is the built-in one only; a test that needs a repo layer writes .claude/reviewers.json in the main checkout.
iso() { date -u -d "$1" +%FT%TZ; }
head_of() { git -C "$ORIGIN" rev-parse child; }
# Gate tests start from setup; history_logins=none leaves CodeRabbit the only reviewer inferred unless a test says more.
gate_setup() {
  setup
  printf 'history_logins=none\n' >>"$GH_STATE"
}
# A CodeRabbit repo whose head was pushed $1 ago.
cr_setup() {
  gate_setup
  printf 'suites=coderabbitai\nhead_date=%s\n' "$(iso "-$1")" >>"$GH_STATE"
}
# The head's CodeRabbit check run: status, conclusion, started and completed (minutes ago, empty for none).
cr_run() {
  printf 'cr_run=CodeRabbit|%s|%s|%s|%s\n' "$1" "$2" "$(iso "-$3")" "$([[ -z $4 ]] || iso "-$4")" >>"$GH_STATE"
}
cr_reviewed_head() { printf 'cr_reviews=coderabbitai[bot]|%s\n' "$(head_of)" >>"$GH_STATE"; }
comment() { printf '{"login":"%s","created_at":"%s","body":"%s"}\n' "$1" "$(iso "$2")" "$3" >>"$GH_STATE.comments"; }
gate() {
  out=$(PATH="$here:$PATH" MERGE_PRS_REVIEW_POLL=0 MERGE_PRS_REVIEW_WAIT=${WAIT:-1} timeout 60 "$script" "$@" 2>&1)
  code=$?
  show "$out"
}

echo "== gate: both reviewers Done merges"
cr_setup "30 min"
printf 'history_logins=chatgpt-codex-connector\ncodex=Completed\ncodex_commit=%s\n' "$(head_of | cut -c1-7)" >>"$GH_STATE"
cr_run completed success "25 min" "20 min"
cr_reviewed_head
gate 7
check "merges" "[[ $code == 0 ]] && grep -q '^7 merged (rebase)' <<<\"\$out\""

echo "== gate: CodeRabbit running blocks"
cr_setup "30 min"
cr_run in_progress "" "25 min" ""
gate --check 7
check "fails naming CodeRabbit" "[[ $code != 0 ]] && grep -q '#7: the CodeRabbit check is in_progress' <<<\"\$out\""

echo "== gate: --wait-review passes once CodeRabbit finishes"
cr_setup "30 min"
cr_run completed success "25 min" "20 min"
cr_reviewed_head
printf 'cr_running_reads=2\ncr_run_running=CodeRabbit|in_progress||%s|\n' "$(iso '-25 min')" >>"$GH_STATE"
# A wait that cannot run out under load: the reads, not the clock, end it.
WAIT=600 gate --check --wait-review 7
check "passes" "[[ $code == 0 ]] && grep -q '^ready:' <<<\"\$out\""
check "polled, since the first reads were running" "grep -q '^cr_running_reads=0' '$GH_STATE'"

echo "== gate: CodeRabbit rate-limited, no check run"
cr_setup "30 min"
comment 'coderabbitai[bot]' '-5 min' 'Rate limit exceeded, please try again later'
gate 7
check "notes it and merges" "[[ $code == 0 ]] && grep -q 'note: #7 CodeRabbit posted that it is unavailable' <<<\"\$out\" && grep -q '^7 merged' <<<\"\$out\""

echo "== gate: CodeRabbit check conclusions that are unavailable or failed"
cr_setup "30 min"
cr_run completed skipped "25 min" "20 min"
gate --check 7
check "skipped is unavailable, a note" "[[ $code == 0 ]] && grep -q 'its check concluded skipped' <<<\"\$out\""
for failed_conclusion in failure timed_out; do
  cr_setup "30 min"
  cr_run completed $failed_conclusion "25 min" "20 min"
  gate --check 7
  check "$failed_conclusion blocks as failed" "[[ $code != 0 ]] && grep -q 'concluded $failed_conclusion' <<<\"\$out\""
done

echo "== gate: Codex failed next to a usage-limit comment"
cr_setup "30 min"
printf 'history_logins=chatgpt-codex-connector\ncodex=Failed\ncodex_commit=abc1234\n' >>"$GH_STATE"
cr_run completed success "25 min" "20 min"
cr_reviewed_head
comment 'chatgpt-codex-connector[bot]' '-5 min' 'You have reached your Codex usage limits for code reviews.'
gate 7
check "Codex is skipped with a note and the PR merges" "[[ $code == 0 ]] && grep -q 'note: #7 Codex is unavailable (usage limit); not waiting for it. If no local review covered this head, run the Opus fallback review (review-fallback.md) before merging, and note the unavailable reviewer in the PR body.' <<<\"\$out\" && grep -q '^7 merged' <<<\"\$out\""

echo "== gate: Codex failed alone"
gate_setup
printf 'history_logins=chatgpt-codex-connector\ncodex=Failed\ncodex_commit=abc1234\n' >>"$GH_STATE"
gate 7
check "blocks" "[[ $code != 0 ]] && grep -q 'the Codex review failed' <<<\"\$out\""

echo "== gate: a usage-limit comment older than the head is ignored"
gate_setup
printf 'history_logins=chatgpt-codex-connector\ncodex=Failed\ncodex_commit=abc1234\nhead_date=%s\n' "$(iso '-1 min')" >>"$GH_STATE"
comment 'chatgpt-codex-connector[bot]' '-30 min' 'You have reached your Codex usage limits for code reviews.'
gate 7
check "still blocks" "[[ $code != 0 ]] && grep -q 'the Codex review failed' <<<\"\$out\""

echo "== gate: Codex failed gets one re-request under --wait-review"
gate_setup
printf 'history_logins=chatgpt-codex-connector\ncodex=Failed\ncodex_commit=abc1234\n' >>"$GH_STATE"
gate --wait-review 7
check "comments @codex review and then merges" "[[ $code == 0 ]] && grep -q '^commented=1' '$GH_STATE' && grep -q '^7 merged' <<<\"\$out\""

echo "== gate: a reviewer that never started"
cr_setup "30 min"
gate --check 7
check "past start_s it is a note" "[[ $code == 0 ]] && grep -q 'note: #7 CodeRabbit has no check on the head' <<<\"\$out\""
cr_setup "30 sec"
gate --check 7
check "within start_s it is pending" "[[ $code != 0 ]] && grep -q '#7: no CodeRabbit check on the head yet' <<<\"\$out\""
gate_setup
printf 'history_logins=chatgpt-codex-connector\ncodex=none\n' >>"$GH_STATE"
gate --check 7
check "Codex past its window is a note" "[[ $code == 0 ]] && grep -q 'note: #7 Codex has not started' <<<\"\$out\""

echo "== gate: unresolved threads block when the reviewer states are skipped or unavailable"
gate_setup
echo "open_threads=2" >>"$GH_STATE"
gate --skip-review-gate 7
check "--skip-review-gate still stops on threads" "[[ $code != 0 ]] && grep -q '#7: 2 unresolved review thread' <<<\"\$out\""
check "and leaves the PR open" "grep -q '^state=OPEN' '$GH_STATE'"
cr_setup "30 min"
comment 'coderabbitai[bot]' '-5 min' 'Review skipped: rate limit'
echo "open_threads=1" >>"$GH_STATE"
gate --check 7
check "an unavailable reviewer does not excuse threads" "[[ $code != 0 ]] && grep -q '#7: 1 unresolved review thread' <<<\"\$out\" && grep -q 'unavailable' <<<\"\$out\""

echo "== gate: --check --skip-review-gate is allowed"
gate_setup
printf 'codex=Running\n' >>"$GH_STATE"
gate --check --skip-review-gate 7
check "passes without reading reviewers" "[[ $code == 0 ]] && grep -q 'reviewer states skipped' <<<\"\$out\""
gate --check --keep-branch 7
check "--keep-branch is still refused" "[[ $code != 0 ]] && grep -q 'cannot be combined' <<<\"\$out\""

echo "== gate inference: which reviewers are waited for"
cr_setup "30 sec"
gate --check 7
check "an app with a check suite gates" "[[ $code != 0 ]] && grep -q 'CodeRabbit' <<<\"\$out\""
gate_setup
gate --check 7
check "no suite: not waited for" "[[ $code == 0 ]]"
gate_setup
printf 'history_logins=chatgpt-codex-connector\ncodex=Running\n' >>"$GH_STATE"
gate --check 7
check "a comment-only bot seen in recent PRs gates" "[[ $code != 0 ]] && grep -q 'the Codex review is still running' <<<\"\$out\""
gate_setup
printf 'codex=Running\n' >>"$GH_STATE"
gate --check 7
check "a comment-only bot not seen is not waited for" "[[ $code == 0 ]]"
gate_setup
printf 'history_logins=someone;chatgpt-codex-connector[bot]\ncodex=Running\n' >>"$GH_STATE"
gate --check 7
check "a [bot] author name still matches" "[[ $code != 0 ]]"
cr_setup "30 sec"
mkdir -p "$root/main/.claude"
echo '{"reviewers":[{"name":"coderabbit","gate":"never"}]}' >"$root/main/.claude/reviewers.json"
gate --check 7
check "never skips it even with the suite" "[[ $code == 0 ]]"
gate_setup
printf 'head_date=%s\n' "$(iso '-30 sec')" >>"$GH_STATE"
mkdir -p "$root/main/.claude"
echo '{"reviewers":[{"name":"coderabbit","gate":"always"}]}' >"$root/main/.claude/reviewers.json"
gate --check 7
check "always waits though nothing shows it installed" "[[ $code != 0 ]] && grep -q 'no CodeRabbit check on the head yet' <<<\"\$out\""
gate_setup
printf 'suites=claude;vercel\ncodex=Running\n' >>"$GH_STATE"
gate --check 7
check "the claude and vercel suites do not gate" "[[ $code == 0 ]]"
cr_setup "30 sec"
printf 'suites=%s;coderabbitai\n' "$(seq -f 'app%g' 1 34 | paste -sd ';')" >>"$GH_STATE"
gate --check 7
check "a suite on the second page is found" "[[ $code != 0 ]] && grep -q 'CodeRabbit' <<<\"\$out\""

echo "== gate: CodeRabbit done signal"
cr_setup "30 min"
cr_run completed success "25 min" "30 sec"
comment 'coderabbitai[bot]' '-1 min' "<!-- final_review_risk_coverage {\\\"coveredCommitId\\\":\\\"$(head_of)\\\"} -->"
gate --check 7
check "success inside the settle window is not done" "[[ $code != 0 ]] && grep -q 'waiting 180s for a review' <<<\"\$out\""
cr_setup "30 min"
cr_run completed success "25 min" "10 min"
comment 'coderabbitai[bot]' '-9 min' "<!-- final_review_risk_coverage {\\\"coveredCommitId\\\":\\\"$(head_of)\\\"} -->"
gate --check 7
check "after the settle window it is done" "[[ $code == 0 ]]"
cr_setup "30 min"
cr_run completed success "25 min" "5 sec"
cr_reviewed_head
gate --check 7
check "a review of the head ends the wait at once" "[[ $code == 0 ]]"
cr_setup "30 min"
cr_run completed success "25 min" "5 sec"
cr_reviewed_head
echo "open_threads=3" >>"$GH_STATE"
gate --check 7
check "findings that arrive as threads still block" "[[ $code != 0 ]] && grep -q '#7: 3 unresolved review thread' <<<\"\$out\""
cr_setup "30 min"
cr_run completed success "25 min" "10 min"
comment 'coderabbitai[bot]' '-9 min' "<!-- final_review_risk_coverage {\\\"coveredCommitId\\\":\\\"1111111111111111111111111111111111111111\\\"} -->"
gate --check 7
check "a marker covering an older commit blocks" "[[ $code != 0 ]] && grep -q 'summary covers 1111111, not the head' <<<\"\$out\""
cr_setup "30 min"
cr_run completed success "25 min" "10 min"
gate --check 7
check "no marker at all falls back to check plus settle" "[[ $code == 0 ]]"
cr_setup "30 min"
cr_run completed success "25 min" "30 sec"
gate --check 7
check "and inside the settle window it waits" "[[ $code != 0 ]]"

echo "== gate: unclassified CodeRabbit conclusions"
cr_setup "3 min"
cr_run completed cancelled "2 min" "1 min"
gate --check 7
check "a cancelled run is pending while a new one may replace it" "[[ $code != 0 ]] && grep -q 'was cancelled; a new run should replace it' <<<\"\$out\""
cr_setup "30 min"
cr_run completed cancelled "25 min" "20 min"
gate --check 7
check "after start_s it has failed" "[[ $code != 0 ]] && grep -q 'was cancelled and no new run replaced it' <<<\"\$out\""
cr_setup "30 min"
cr_run completed cancelled "25 min" "20 min"
printf 'cr_after=CodeRabbit|completed|success|%s|%s\n' "$(iso '-15 min')" "$(iso '-10 min')" >>"$GH_STATE"
gate --wait-review 7
check "--wait-review asks once and then passes" "[[ $code == 0 ]] && grep -q '^commented_cr=1' '$GH_STATE' && grep -q '^7 merged' <<<\"\$out\""
cr_setup "30 min"
cr_run completed cancelled "25 min" "20 min"
gate --check --wait-review 7
check "--check never comments without --request-review" "[[ $code != 0 ]] && ! grep -q '^commented_cr' '$GH_STATE'"
cr_setup "30 min"
cr_run completed action_required "25 min" "20 min"
gate --wait-review 7
check "action_required needs the owner and is never re-requested" "[[ $code != 0 ]] && grep -q 'needs owner action' <<<\"\$out\" && ! grep -q '^commented_cr' '$GH_STATE'"
cr_setup "30 min"
cr_run completed startup_failure "25 min" "20 min"
gate --check 7
check "an unknown conclusion fails with its value" "[[ $code != 0 ]] && grep -q 'concluded startup_failure' <<<\"\$out\""

echo "== gate: a cancelled run that the done signal covers"
cr_setup "30 min"
cr_run completed cancelled "25 min" "20 min"
cr_reviewed_head
gate --check 7
check "a review of the head makes cancelled Done" "[[ $code == 0 ]]"
cr_setup "30 min"
cr_run completed cancelled "25 min" "20 min"
comment 'coderabbitai[bot]' '-19 min' "<!-- final_review_risk_coverage {\\\"coveredCommitId\\\":\\\"$(head_of)\\\"} -->"
gate --check 7
check "a head-covering marker past settle_s makes cancelled Done" "[[ $code == 0 ]]"
cr_setup "30 min"
cr_run completed cancelled "25 min" "20 min"
gate --check 7
check "cancelled with no done signal still fails" "[[ $code != 0 ]] && grep -q 'was cancelled and no new run replaced it' <<<\"\$out\""

echo "== gate: a completed run with no completion time"
cr_setup "30 min"
cr_run completed success "25 min" ""
gate --check 7
check "fails with a message, not a midnight timestamp" "[[ $code != 0 ]] && grep -q 'records no completion time' <<<\"\$out\""

echo "== gate: a push while the reviewers are checked"
cr_setup "30 min"
printf 'history_logins=chatgpt-codex-connector\ncodex=Completed\ncodex_commit=%s\nreviewed_subjects=feat: c\nhead_subjects=feat: late push\nreviewed_files=c\nhead_files=c;late\npush_on_cr_read=1\n' "$(head_of | cut -c1-7)" >>"$GH_STATE"
cr_run completed success "25 min" "20 min"
cr_reviewed_head
gate 7
check "Codex is asked again on the new head and blocks it" "[[ $code != 0 ]] && grep -q 'need their own review' <<<\"\$out\" && ! grep -q '^7 merged' <<<\"\$out\""

echo "== gate: a push between the reviewers passing and the merge"
gate_setup
echo 'push_on_merge_read=1' >>"$GH_STATE"
gate 7
check "the merge is refused for the unreviewed head" "[[ $code != 0 ]] && grep -q 'after its reviewers passed' <<<\"\$out\" && ! grep -q '^7 merged' <<<\"\$out\""

echo "== gate: a failed check-runs call"
cr_setup "30 min"
echo 'cr_api_fail=1' >>"$GH_STATE"
gate 7
check "stops rather than reading it as no runs" "[[ $code != 0 ]] && grep -q 'cannot read the check runs' <<<\"\$out\" && ! grep -q '^7 merged' <<<\"\$out\""

echo "== gate: the start window counts from the push, not the commit date"
cr_setup "30 min"
printf 'push_date=%s\n' "$(iso '-30 sec')" >>"$GH_STATE"
gate --check 7
check "an old commit pushed just now is still pending" "[[ $code != 0 ]] && grep -q 'no CodeRabbit check on the head yet' <<<\"\$out\""
cr_setup "30 min"
gate --check 7
check "with no suite it falls back to the commit date" "[[ $code == 0 ]] && grep -q 'has no check on the head 18' <<<\"\$out\""

echo "== gate: a re-requested CodeRabbit review gets its own wait"
# Each leg reads "running" twice, then ends: its last running read is 1 poll in, so a restarted wait needs more than 4 s and
# has 7 s to spare under load. The loop checks the deadline before each sleep and reads once more after it, so leg 2 without
# a restart reads running at 8 s and 12 s and checks 12 s against the 11 s wait: it gives up before the final read.
cr_setup "30 min"
cr_run completed failure "25 min" "20 min"
printf 'cr_running_reads=2\ncr_run_running=CodeRabbit|in_progress||%s|\ncr_after=CodeRabbit|completed|success|%s|%s\ncr_after_running_reads=2\n' \
  "$(iso '-25 min')" "$(iso '-1 min')" "$(iso '-10 min')" >>"$GH_STATE"
cr_reviewed_head
out=$(PATH="$here:$PATH" MERGE_PRS_REVIEW_POLL=4 MERGE_PRS_REVIEW_WAIT=11 timeout 120 "$script" --check --wait-review --request-review 7 2>&1)
code=$?
show "$out"
check "the wait restarts at the request" "[[ $code == 0 ]] && grep -q '^ready:' <<<\"\$out\""

echo "== gate: a summary_comment reviewer that is not Codex"
gate_setup
mkdir -p "$root/main/.claude"
echo '{"reviewers":[{"name":"other","label":"Other","gate":"always","github":{"signal":"summary_comment"}}]}' >"$root/main/.claude/reviewers.json"
gate --check 7
check "blocks as a format it cannot read" "[[ $code != 0 ]] && grep -q '#7: reviewer other signals by summary_comment' <<<\"\$out\""

echo "== gate: check names are matched whole"
gate_setup
printf 'head_date=%s\ncr_run=Merge|completed|success|%s|%s\n' "$(iso '-30 sec')" "$(iso '-25 min')" "$(iso '-20 min')" >>"$GH_STATE"
mkdir -p "$root/main/.claude"
echo '{"reviewers":[{"name":"qodo","label":"Qodo","gate":"always","github":{"signal":"check_run","check_names":["Qodo Merge"]}}]}' >"$root/main/.claude/reviewers.json"
gate --check 7
check "a check named after one word of Qodo Merge is not its run" "[[ $code != 0 ]] && grep -q 'no Qodo check on the head yet' <<<\"\$out\""

echo "== gate: a Codex quota comment older than the push"
gate_setup
printf 'history_logins=chatgpt-codex-connector\ncodex=Failed\ncodex_commit=abc1234\nhead_date=%s\npush_date=%s\n' "$(iso '-30 min')" "$(iso '-1 min')" >>"$GH_STATE"
comment 'chatgpt-codex-connector[bot]' '-5 min' 'You have reached your Codex usage limits for code reviews.'
gate 7
check "does not excuse a head pushed after it" "[[ $code != 0 ]] && grep -q 'the Codex review failed' <<<\"\$out\""

echo "== gate: a failed commit-date read"
gate_setup
printf 'history_logins=chatgpt-codex-connector\ncodex=Failed\ncodex_commit=abc1234\nhead_date_fail=1\n' >>"$GH_STATE"
comment 'chatgpt-codex-connector[bot]' '-30 min' 'You have reached your Codex usage limits for code reviews.'
gate 7
check "Codex path stops instead of excusing the review" "[[ $code != 0 ]] && grep -q 'cannot read the commit' <<<\"\$out\" && ! grep -q 'is unavailable' <<<\"\$out\""
cr_setup "30 min"
echo 'head_date_fail=1' >>"$GH_STATE"
gate 7
check "check-run path stops rather than reading a bogus time" "[[ $code != 0 ]] && grep -q 'cannot read the commit' <<<\"\$out\" && ! grep -q '^7 merged' <<<\"\$out\""

echo "== retry_gh: a read that fails then recovers"
# retry_gh is run on its own, from the script's own text, against the fake gh.
retry_read() {
  (
    # shellcheck disable=SC1090 # The text is the script's own function.
    source <(sed -n '/^retry_gh()/,/^}/p' "$script")
    PATH="$here:$PATH" retry_gh "$@"
  )
}
gate_setup
printf 'head_date=2001-02-03T04:05:06Z\nhead_date_fail_reads=2\n' >>"$GH_STATE"
out=$(retry_read api repos/me/repo/commits/abc --jq .commit.committer.date 2>&1)
code=$?
check "two failures are retried and the answer comes back clean" "[[ $code == 0 && \$out == 2001-02-03T04:05:06Z ]]"
gate_setup
printf 'head_date=2001-02-03T04:05:06Z\nhead_date_fail_reads=3\n' >>"$GH_STATE"
out=$(retry_read api repos/me/repo/commits/abc --jq .commit.committer.date 2>&1)
code=$?
check "three failures return the failing code with the last stderr" "[[ $code == 1 && \$out == 'gh: HTTP 502' ]]"
gate_setup
comment 'someone[bot]' '-5 min' 'row one'
comment 'someone[bot]' '-4 min' 'row two'
echo 1 >"$GH_STATE.page_fail"
out=$(retry_read api --paginate repos/me/repo/issues/7/comments 2>/dev/null)
check "a paginated read that fails after page 1 prints each row once" "[[ \$(grep -c 'row one' <<<\"\$out\") == 1 && \$(grep -c 'row two' <<<\"\$out\") == 1 ]]"

echo "== gate: a read that fails three times dies"
cr_setup "30 min"
echo 'head_date_fail_reads=3' >>"$GH_STATE"
gate 7
check "with the old message" "[[ $code != 0 ]] && grep -q 'cannot read the commit' <<<\"\$out\""

echo "== gate: an unreadable completion time"
cr_setup "30 min"
printf 'cr_run=CodeRabbit|completed|success|%s|garbage\n' "$(iso '-25 min')" >>"$GH_STATE"
gate 7
check "stops rather than reading it as settled" "[[ $code != 0 ]] && grep -q 'cannot read the time garbage' <<<\"\$out\" && ! grep -q '^7 merged' <<<\"\$out\""

echo "== gate: gate always on a reviewer merge-prs cannot read"
gate_setup
mkdir -p "$root/main/.claude"
echo '{"reviewers":[{"name":"codex","gate":"always","github":{"signal":"bogus"}}]}' >"$root/main/.claude/reviewers.json"
gate --check 7
check "blocks rather than dropping it" "[[ $code != 0 ]] && grep -q 'reviewer codex has gate always but its signal \"bogus\"' <<<\"\$out\""

echo "== review_jq: Codex's machine-readable state"
codex_state_body() { printf 'codex-pull-request-review-summary\n<!-- codex-review-state:v1 {"code_review":{"commit_sha":"%s","status":"%s"},"security_review":{"status":"completed"}} -->\n%s' "$1" "$2" "$3"; }
check "the JSON status is read" "[[ \$(pr_json '$old' '[]' \"\$(codex_state_body abc1234def running '')\" | review_status) == Running ]]"
check "the JSON commit is read" "[[ \$(pr_json '$old' '[]' \"\$(codex_state_body abc1234def completed '')\" | review_jq_commit) == abc1234def ]]"
check "the JSON wins over a stale table" "[[ \$(pr_json '$old' '[]' \"\$(codex_state_body abc1234def failed '| **Completed** | \`1111111\` |')\" | review_status) == Failed ]]"
check "a null commit is Unreviewed" "[[ \$(pr_json '$old' '[]' 'codex-pull-request-review-summary <!-- codex-review-state:v1 {\"code_review\":{\"commit_sha\":null,\"status\":\"completed\"}} -->' | review_status) == Unreviewed ]]"
# shellcheck disable=SC2016,SC2034 # Markdown backticks; used by the eval in the check below.
broken_marker_body='codex-pull-request-review-summary <!-- codex-review-state:v1 {oops} --> | **Completed** | `abc1234` |'
check "a broken marker falls back to the table" "[[ \$(pr_json '$old' '[]' \"\$broken_marker_body\" | review_status) == Completed ]]"

# Background processes a lock case started; a failed wait kills them so the suite does not hang or leak them.
fixtures=()
stop_fixtures() {
  local pid
  for pid in "${fixtures[@]}"; do
    pkill -P "$pid" 2>/dev/null
    kill "$pid" 2>/dev/null
  done
  fixtures=()
}
alive() { [[ -n $(ps -o stat= -p "$1" 2>/dev/null) && $(ps -o stat= -p "$1") != Z* ]]; }
# await <pid> <what> <condition> [log]: polls the condition for up to 30 s. A dead <pid> or the deadline fails the whole
# suite, showing the log, since every later case in the group depends on it.
await() {
  local pid=$1 what=$2 cond=$3 log=${4-} i
  for ((i = 0; i < 600; i++)); do
    eval "$cond" && return 0
    alive "$pid" || break
    sleep 0.05
  done
  eval "$cond" && return 0
  echo "FAIL waiting for $what ($(alive "$pid" && echo "timed out" || echo "process exited"))"
  [[ -z $log || ! -f $log ]] || show "$(<"$log")"
  stop_fixtures
  exit 1
}
lock_path() { echo "$(git -C "$root/main" rev-parse --path-format=absolute --git-common-dir)/merge-prs.lock"; }
# Holds merge-prs.lock the way a running merge-prs.sh does, until $root/release appears (or 60 s pass), and returns once it
# is held.
hold_lock() {
  local lock
  lock=$(lock_path)
  rm -f "$root/release"
  (
    exec 9>>"$lock"
    flock 9
    echo "pid 4242 on testhost, merging 99" >"$lock"
    for ((i = 0; i < 600; i++)); do
      [[ -e $root/release ]] && break
      sleep 0.1
    done
  ) &
  holder=$!
  fixtures+=("$holder")
  await "$holder" "the fixture to take the lock" "[[ -s '$lock' ]]"
}
release_holder() {
  touch "$root/release"
  wait "$holder" 2>/dev/null
  fixtures=()
}

echo "== lock: a second run waits for the first and names the holder"
setup
hold_lock
PATH="$here:$PATH" "$script" 7 >"$root/run.out" 2>&1 &
run=$!
fixtures+=("$run")
await "$run" "the run to report the wait" "grep -q 'waiting for the merge lock' '$root/run.out'" "$root/run.out"
release_holder
wait "$run"
code=$?
out=$(<"$root/run.out")
show "$out"
check "exits 0 once the holder lets go" "[[ $code == 0 ]]"
check "names the holder" "grep -q 'waiting for the merge lock held by: pid 4242 on testhost, merging 99' <<<\"\$out\""
check "merges after the wait" "grep -q '^7 merged' <<<\"\$out\""

echo "== lock: the gate is read again after the wait"
setup
hold_lock
PATH="$here:$PATH" "$script" 7 >"$root/run.out" 2>&1 &
run=$!
fixtures+=("$run")
await "$run" "the run to report the wait" "grep -q 'waiting for the merge lock' '$root/run.out'" "$root/run.out"
echo "open_threads=1" >>"$GH_STATE"
release_holder
wait "$run"
code=$?
out=$(<"$root/run.out")
show "$out"
check "a thread opened during the wait blocks the merge" "[[ $code != 0 ]] && grep -q '1 unresolved review thread' <<<\"\$out\" && ! grep -q '^7 merged' <<<\"\$out\""

echo "== lock: the second gate does not wait for a reviewer while holding the lock"
cr_setup "30 min"
cr_run completed success "25 min" "20 min"
cr_reviewed_head
hold_lock
MERGE_PRS_REVIEW_POLL=0 MERGE_PRS_REVIEW_WAIT=600 PATH="$here:$PATH" timeout 30 "$script" --wait-review --request-review 7 >"$root/run.out" 2>&1 &
run=$!
fixtures+=("$run")
await "$run" "the run to report the wait" "grep -q 'waiting for the merge lock' '$root/run.out'" "$root/run.out"
sed -i '/^cr_run=/d' "$GH_STATE"
cr_run in_progress "" "25 min" ""
release_holder
wait "$run"
code=$?
out=$(<"$root/run.out")
show "$out"
check "stops on the running reviewer instead of waiting for it" "[[ $code == 1 ]] && grep -q 'the CodeRabbit check is in_progress' <<<\"\$out\" && ! grep -q '^7 merged' <<<\"\$out\""

echo "== lock: a child of gh that outlives the run does not keep the lock"
setup
GH_LINGER=$root/linger PATH="$here:$PATH" "$script" 7 >"$root/run.out" 2>&1
code=$?
show "$(<"$root/run.out")"
check "the run merged" "[[ $code == 0 ]]"
check "the child is still running" "alive \"\$(head -n 1 '$root/linger')\""
check "the lock is free right after the run" "flock -n '$(lock_path)' true"
xargs -r kill <"$root/linger" 2>/dev/null

echo "== lock: a reviewer that appears during the wait gates the second check"
gate_setup
hold_lock
PATH="$here:$PATH" timeout 30 "$script" 7 >"$root/run.out" 2>&1 &
run=$!
fixtures+=("$run")
await "$run" "the run to report the wait" "grep -q 'waiting for the merge lock' '$root/run.out'" "$root/run.out"
sed -i '/^history_logins=/d' "$GH_STATE"
printf 'history_logins=chatgpt-codex-connector\ncodex=Running\ncodex_commit=%s\n' "$(head_of | cut -c1-7)" >>"$GH_STATE"
release_holder
wait "$run"
code=$?
out=$(<"$root/run.out")
show "$out"
check "Codex's first summary during the wait blocks the merge" "[[ $code == 1 ]] && grep -qi 'codex' <<<\"\$out\" && ! grep -q '^7 merged' <<<\"\$out\""

echo "== lock: a check suite that appears during the wait gates the second check"
gate_setup
hold_lock
PATH="$here:$PATH" MERGE_PRS_REVIEW_WAIT=1 timeout 30 "$script" 7 >"$root/run.out" 2>&1 &
run=$!
fixtures+=("$run")
await "$run" "the run to report the wait" "grep -q 'waiting for the merge lock' '$root/run.out'" "$root/run.out"
printf 'suites=coderabbitai\nhead_date=%s\n' "$(iso '-1 min')" >>"$GH_STATE"
release_holder
wait "$run"
code=$?
out=$(<"$root/run.out")
show "$out"
check "CodeRabbit's installation during the wait blocks the merge" "[[ $code != 0 ]] && grep -qi 'coderabbit' <<<\"\$out\" && ! grep -q '^7 merged' <<<\"\$out\""

echo "== lock: the wait times out"
setup
hold_lock
out=$(MERGE_PRS_LOCK_WAIT=1 PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
release_holder
show "$out"
check "exits non-zero" "[[ $code != 0 ]]"
check "says it gave up and who holds the lock" "grep -q 'gave up after 1s waiting for the merge lock.*pid 4242' <<<\"\$out\""
check "merges nothing" "! grep -q '^7 merged' <<<\"\$out\""

echo "== lock: --check never waits on it"
setup
hold_lock
out=$(MERGE_PRS_LOCK_WAIT=1 PATH="$here:$PATH" timeout 4 "$script" --check 7 2>&1)
code=$?
release_holder
show "$out"
check "passes while the lock is held" "[[ $code == 0 ]] && grep -q '^ready' <<<\"\$out\""

echo "== lock: a caller's own lock file does not block it"
setup
(
  exec 8>>"$(git -C "$root/main" rev-parse --path-format=absolute --git-common-dir)/wrapper.lock"
  flock 8
  PATH="$here:$PATH" "$script" 7 >"$root/nested.out" 2>&1
)
code=$?
out=$(<"$root/nested.out")
show "$out"
check "merges while wrapper.lock is held" "[[ $code == 0 ]] && grep -q '^7 merged' <<<\"\$out\""

echo "== lock: two runs on different PRs take turns"
setup
g switch -qc child2 main
echo d >d
g add d
g commit -qm D
g push -q origin child2
g switch -q child
printf 'head=child2\nbase=main\nstate=OPEN\n' >"$GH_STATE.8"
cp "$GH_STATE" "$GH_STATE.7"
# The hook logs its start and end and holds PR 7 until the test sees PR 8 waiting.
# shellcheck disable=SC2016 # The hook's own source.
pre_merge_hook 'echo "start $MERGE_PRS_PR" >>"'"$root"'/order"; touch "'"$root"'/started.$MERGE_PRS_PR"
for i in $(seq 300); do [ -e "'"$root"'/release" ] && break; sleep 0.1; done
echo "end $MERGE_PRS_PR" >>"'"$root"'/order"'
PATH="$here:$PATH" "$script" 7 >"$root/run7.out" 2>&1 &
first=$!
fixtures+=("$first")
await "$first" "the first hook to start" "[[ -e '$root/started.7' ]]" "$root/run7.out"
PATH="$here:$PATH" "$script" 8 >"$root/run8.out" 2>&1 &
second=$!
fixtures+=("$second")
await "$second" "the second run to report the wait" "grep -q 'waiting for the merge lock' '$root/run8.out'" "$root/run8.out"
touch "$root/release"
wait "$first"
code7=$?
wait "$second"
code8=$?
fixtures=()
show "$(<"$root/run8.out")"
check "both exit 0" "[[ $code7 == 0 && $code8 == 0 ]]"
check "the second run waited and named the first as the holder" "grep -q 'held by: pid $first on $HOSTNAME, merging 7' '$root/run8.out'"
check "the first run did not wait" "! grep -q 'waiting for the merge lock' '$root/run7.out'"
check "the hooks ran one after the other" "[[ \$(paste -sd, '$root/order') == 'start 7,end 7,start 8,end 8' ]]"

echo "== lock: released after a failed run"
setup
pre_merge_hook 'exit 1'
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
check "the run failed" "[[ $code != 0 ]]"
check "the lock is free" "flock -n '$(lock_path)' true"

echo "== lock: released after a signal"
setup
# shellcheck disable=SC2016 # The hook's own source.
pre_merge_hook 'for i in $(seq 300); do [ -e "'"$root"'/release" ] && break; sleep 0.1; done'
PATH="$here:$PATH" "$script" 7 >"$root/run.out" 2>&1 &
victim=$!
fixtures+=("$victim")
await "$victim" "the hook to start" "[[ -e '$root/env' ]]" "$root/run.out"
kill -TERM "$victim"
wait "$victim" 2>/dev/null
check "the lock is free while the hook may still run" "timeout 5 flock -w 3 '$(lock_path)' true"
touch "$root/release"
fixtures=()

# A repo that merges through its own tool: the marker is read from the repo the merge goes to, wherever the run starts.
refused() { # name, output, exit code
  # check evals its expression with check's own $2, so the output goes through a named variable.
  # shellcheck disable=SC2034 # read inside the evaluated expression
  local refusal_output=$2
  check "$1: refused" "[[ $3 != 0 ]] && grep -qF 'me/repo refuses merges by merge-prs.sh (.claude/merge-prs-refuse): use ship-it' <<<\"\$refusal_output\""
  check "$1: nothing merged" "grep -q '^state=OPEN' '$GH_STATE' && [[ \$(git -C '$ORIGIN' log -1 --format=%s main) != C ]]"
}
echo "== merge refused in a repo with .claude/merge-prs-refuse"
setup
echo 'refuse=use ship-it' >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
refused "main checkout" "$out" $?
show "$out"
g worktree add -q --detach "$root/wt"
out=$(cd "$root/wt" && PATH="$here:$PATH" "$script" 7 2>&1)
refused "worktree" "$out" $?
mkdir -p "$root/main/sub"
out=$(cd "$root/main/sub" && PATH="$here:$PATH" "$script" 7 2>&1)
refused "subdirectory" "$out" $?
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
check "--check still runs" "[[ $code == 0 ]] && ! grep -q refuses <<<\"\$out\""
out=$(PATH="$here:$PATH" MERGE_PRS_FROM_REPO_TOOL=1 "$script" 7 2>&1)
code=$?
check "the repo's own tool merges" "[[ $code == 0 ]] && grep -q '^7 merged (rebase)' <<<\"\$out\""

echo "== merge refused when only the local checkout has .claude/merge-prs-refuse"
setup
mkdir -p .claude
echo 'use ship-it' >.claude/merge-prs-refuse
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
refused "local marker" "$out" $?
# From an unrelated cwd, merge-prs.sh resolves its main checkout through GIT_DIR and finds the marker there.
other=$(mktemp -d -p "$suite")
git init -q "$other"
out=$(cd "$other" && GIT_DIR=$root/main/.git PATH="$here:$PATH" "$script" 7 2>&1)
refused "GIT_DIR from another repo" "$out" $?

echo "== GH_REPO picks which repo's marker counts"
setup
echo 'refuse=use ship-it' >>"$GH_STATE"
out=$(GH_REPO=elsewhere/repo PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
check "a merge into another repo goes ahead" "[[ $code == 0 ]] && grep -q '^7 merged (rebase)' <<<\"\$out\""
setup
echo 'refuse=use ship-it' >>"$GH_STATE"
out=$(cd "$other" && GH_REPO=me/repo PATH="$here:$PATH" "$script" 7 2>&1)
refused "GH_REPO from another repo" "$out" $?

# The local marker is only a fallback for the repo the checkout belongs to; another repo's marker must not refuse this one.
setup
mkdir -p .claude
echo 'use ship-it' >.claude/merge-prs-refuse
out=$(GH_REPO=elsewhere/repo PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
check "GH_REPO to another repo ignores the checkout's marker" "[[ $code == 0 ]] && grep -q '^7 merged (rebase)' <<<\"\$out\""

# Squash and merge never rebase. The branch br carries a merge commit of main (resolved to its own side of a conflicting
# edit) and main has moved on since, so a rebase of br conflicts while GitHub still calls it mergeable. The origin refuses
# non-fast-forward pushes, so any force-push by the script fails the case.
init_merge_commit_repo() {
  root=$(mktemp -d -p "$suite")
  export ORIGIN=$root/origin.git GH_STATE=$root/state
  git init -q --bare -b main "$ORIGIN"
  git -C "$ORIGIN" config receive.denyNonFastForwards true
  g clone -q "$ORIGIN" "$root/main" 2>/dev/null
  cd "$root/main" || exit 1
  printf '1\n2\n3\n' >f
  echo x >g
  g add .
  g commit -qm A
  g push -q origin main
  g switch -qc br
  sed -i 's/^2$/b/' f
  g commit -qam B1
  g push -q origin br
  g switch -q main
  sed -i 's/^2$/m/' f
  g commit -qam M1
  g push -q origin main
  g switch -q br
  g merge -q origin/main -X ours -m "merge main"
  g push -q origin br
  g switch -q main
  echo y >g
  g commit -qam M2
  g push -q origin main
  g switch -q br
  printf '.claude\n' >>.git/info/exclude
  printf 'head=br\nbase=main\nstate=OPEN\nreal_merge=1\n' >"$GH_STATE"
}
origin_head() { git -C "$ORIGIN" rev-parse refs/heads/br; }

for method in squash merge; do
  echo "== $method: a merge-commit head behind its base is not rebased, and the pre-merge step still runs"
  init_merge_commit_repo
  pre_merge_hook ''
  before=$(origin_head)
  out=$(PATH="$here:$PATH" "$script" --method "$method" --keep-branch 7 2>&1)
  code=$?
  show "$out"
  check "exits 0" "[[ $code == 0 ]]"
  check "merges with the method" "grep -q '^7 merged ($method)' <<<\"\$out\""
  check "merges the base into the head" "grep -q '^#7 merged main into br' <<<\"\$out\""
  check "never reports a rebase or conflict" "! grep -qE 'rebase|conflicts with' <<<\"\$out\""
  check "ran the hook on the updated head" "grep -q '^hook ran' <<<\"\$out\""
  check "main keeps the branch's resolution of the edit" "[[ \$(git -C '$ORIGIN' show main:f | sed -n 2p) == b ]]"
  check "the pushed head extends the old one (no force)" "[[ \$(origin_head) != $before ]] && git -C '$ORIGIN' merge-base --is-ancestor $before br"
done

echo "== squash: the head the script pushed is merged although the gate ran on the old head"
init_merge_commit_repo
pre_merge_hook ''
gated=$(origin_head)
main_before=$(git -C "$ORIGIN" rev-parse main)
out=$(PATH="$here:$PATH" "$script" --method squash --keep-branch 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "no pushed-after-review stop" "! grep -q 'after its reviewers passed' <<<\"\$out\""
check "the head moved past the gated one" "[[ \$(origin_head) != $gated ]] && git -C '$ORIGIN' merge-base --is-ancestor $gated br"
check "the pushed head carries the base as it stood" "git -C '$ORIGIN' merge-base --is-ancestor $main_before br"

echo "== rebase: a merge-commit head behind its base still rebases and stops as before"
init_merge_commit_repo
pre_merge_hook ''
before=$(origin_head)
out=$(PATH="$here:$PATH" "$script" 7 2>&1)
code=$?
show "$out"
check "stops" "[[ $code != 0 ]]"
check "names the by-hand rebase" "grep -q '#7 conflicts with main; rebase br onto origin/main by hand' <<<\"\$out\""
check "leaves the head alone" "[[ \$(origin_head) == $before ]]"
check "does not merge" "grep -q '^state=OPEN' '$GH_STATE'"

echo "== squash: without a pre-merge step a head behind its base is left alone"
init_merge_commit_repo
before=$(origin_head)
out=$(PATH="$here:$PATH" "$script" --method squash --keep-branch 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "merges" "grep -q '^7 merged (squash)' <<<\"\$out\""
check "pushes nothing" "[[ \$(origin_head) == $before ]]"

echo "== pre-merge: --check leaves a head behind its base alone"
init_merge_commit_repo
pre_merge_hook ''
before=$(origin_head)
out=$(PATH="$here:$PATH" "$script" --check 7 2>&1)
code=$?
check "passes" "[[ $code == 0 ]]"
check "pushes nothing" "[[ \$(origin_head) == $before ]]"
check "does not run the hook" "[[ ! -e '$root/env' ]]"

for method in squash merge; do
  echo "== $method: a PR GitHub calls conflicting is brought up to date by a merge of the base, without force"
  init_merge_commit_repo
  before=$(origin_head)
  echo "conflicting_oid=$before" >>"$GH_STATE"
  out=$(PATH="$here:$PATH" "$script" --method "$method" 7 2>&1)
  code=$?
  show "$out"
  check "exits 0" "[[ $code == 0 ]]"
  check "merges the base in" "grep -q '^#7 merged main into br' <<<\"\$out\""
  check "merges with the method" "grep -q '^7 merged ($method)' <<<\"\$out\""
  check "never rebases" "! grep -q 'rebase' <<<\"\$out\""
done

echo "== squash: a real conflict with the base stops for the owner, with nothing pushed"
init_merge_commit_repo
g switch -q br
sed -i 's/^3$/c/' f
g commit -qam B2
g push -q origin br
g switch -q main
sed -i 's/^3$/z/' f
g commit -qam M3
g push -q origin main
g switch -q br
before=$(origin_head)
echo "conflicting_oid=$before" >>"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --method squash 7 2>&1)
code=$?
show "$out"
check "stops" "[[ $code != 0 ]]"
check "says to merge by hand" "grep -q '#7 conflicts with main; merge origin/main into br by hand' <<<\"\$out\""
check "pushes nothing" "[[ \$(origin_head) == $before ]]"
check "does not merge" "grep -q '^state=OPEN' '$GH_STATE'"
check "removes the temporary worktree" "[[ \$(git worktree list | wc -l) == 1 ]]"
check "the lock is free" "flock -n '$(lock_path)' true"

for method in squash merge; do
  echo "== $method: a conflict only in generated paths takes the base's side and the pre-merge step rebuilds them"
  init_build_repo
  git -C "$ORIGIN" config receive.denyNonFastForwards true
  g switch -qc c main
  edit_src 7 7c "feat: c"
  eval "$minify"
  g push -q origin c
  g switch -q main
  edit_src 2 2a "feat: a"
  eval "$minify"
  g push -q origin main
  printf 'head=c\nbase=main\nstate=OPEN\nreal_merge=1\nconflicting_oid=%s\n' "$(git -C "$ORIGIN" rev-parse c)" >"$GH_STATE"
  out=$(PATH="$here:$PATH" "$script" --method "$method" 7 2>&1)
  code=$?
  show "$out"
  check "exits 0" "[[ $code == 0 ]]"
  check "merges the base in" "grep -q '^#7 merged main into c' <<<\"\$out\""
  check "merges with the method" "grep -q '^7 merged ($method)' <<<\"\$out\""
  check "never rebases" "! grep -q 'rebase' <<<\"\$out\""
  check "the output matches the merged source" "[[ \$(git -C '$ORIGIN' show main:out/src.min) == \$(git -C '$ORIGIN' show main:src | tr '\n' ' ') ]]"
  check "main has both edits" "[[ \$(git -C '$ORIGIN' show main:src | sed -n '2p;7p' | paste -sd,) == 2a,7c ]]"
done

echo "== squash: a source conflict next to a generated one still stops for the owner"
init_build_repo
git -C "$ORIGIN" config receive.denyNonFastForwards true
g switch -qc c main
edit_src 2 2c "feat: c"
eval "$minify"
g push -q origin c
g switch -q main
edit_src 2 2a "feat: a"
eval "$minify"
g push -q origin main
before=$(git -C "$ORIGIN" rev-parse c)
printf 'head=c\nbase=main\nstate=OPEN\nreal_merge=1\nconflicting_oid=%s\n' "$before" >"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --method squash 7 2>&1)
code=$?
show "$out"
check "stops" "[[ $code != 0 ]]"
check "says to merge by hand" "grep -q '#7 conflicts with main; merge origin/main into c by hand' <<<\"\$out\""
check "pushes nothing" "[[ \$(git -C '$ORIGIN' rev-parse c) == $before ]]"
check "removes the temporary worktree" "[[ \$(git worktree list | wc -l) == 1 ]]"

echo "== squash: a generated entry without a slash does not claim a source file that starts with its name"
init_build_repo
git -C "$ORIGIN" config receive.denyNonFastForwards true
printf 'out\n' >.claude/generated-paths
echo base >outline.c
g add outline.c
g commit -qm "add outline"
g push -q origin main
g switch -qc c main
edit_src 7 7c "feat: c"
echo branch >outline.c
g commit -qam "edit outline on c"
eval "$minify"
g push -q origin c
g switch -q main
edit_src 2 2a "feat: a"
echo main >outline.c
g commit -qam "edit outline on main"
eval "$minify"
g push -q origin main
before=$(git -C "$ORIGIN" rev-parse c)
printf 'head=c\nbase=main\nstate=OPEN\nreal_merge=1\nconflicting_oid=%s\n' "$before" >"$GH_STATE"
out=$(PATH="$here:$PATH" "$script" --method squash 7 2>&1)
code=$?
show "$out"
check "stops" "[[ $code != 0 ]]"
check "says to merge by hand" "grep -q '#7 conflicts with main; merge origin/main into c by hand' <<<\"\$out\""
check "pushes nothing" "[[ \$(git -C '$ORIGIN' rev-parse c) == $before ]]"

echo "== squash: a merge that fails for a reason other than a conflict shows git's message"
init_merge_commit_repo
pre_merge_hook ''
before=$(origin_head)
git config user.useConfigOnly true
git config --unset user.name 2>/dev/null
git config --unset user.email 2>/dev/null
out=$(env -u GIT_AUTHOR_NAME -u GIT_AUTHOR_EMAIL -u GIT_COMMITTER_NAME -u GIT_COMMITTER_EMAIL GIT_CONFIG_GLOBAL=/dev/null HOME=/nonexistent GIT_CONFIG_NOSYSTEM=1 PATH="$here:$PATH" "$script" --method squash 7 2>&1)
code=$?
show "$out"
check "stops" "[[ $code != 0 ]]"
check "does not blame a conflict" "! grep -q 'conflicts with' <<<\"\$out\""
check "names the failed merge" "grep -q 'cannot merge origin/main into br for #7' <<<\"\$out\""
check "pushes nothing" "[[ \$(origin_head) == $before ]]"

echo "== squash: a push to the head while the merge of the base is pushed is refused, not overwritten"
init_merge_commit_repo
pre_merge_hook ''
# The origin hook moves br once, just before the script's push lands, the way another session pushing would.
cat >"$ORIGIN/hooks/pre-receive" <<HOOK
#!/usr/bin/env bash
[ -e "$root/inject" ] || exit 0
rm "$root/inject"
unset GIT_QUARANTINE_PATH GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
tree=\$(git rev-parse br^{tree})
new=\$(git -c user.name=t -c user.email=t@t commit-tree -p br -m other "\$tree")
git update-ref refs/heads/br "\$new"
HOOK
chmod +x "$ORIGIN/hooks/pre-receive"
touch "$root/inject"
out=$(PATH="$here:$PATH" "$script" --method squash 7 2>&1)
code=$?
show "$out"
check "stops" "[[ $code != 0 ]]"
check "names the refused push" "grep -q 'cannot push the merge of main into br' <<<\"\$out\""
check "the other session's commit is still the head" "[[ \$(git -C '$ORIGIN' log -1 --format=%s br) == other ]]"
check "does not run the hook" "! grep -q '^hook ran' <<<\"\$out\""
check "does not merge" "grep -q '^state=OPEN' '$GH_STATE'"
check "removes the temporary worktree" "[[ \$(git worktree list | wc -l) == 1 ]]"
check "the lock is free" "flock -n '$(lock_path)' true"

echo "== squash: a head that moves after the merge of the base fails the pinned merge"
init_merge_commit_repo
# The hook pushes a commit from another clone, as another session would while the pre-merge step runs.
# shellcheck disable=SC2016 # The hook's own source.
pre_merge_hook 'd=$(mktemp -d); git clone -q "'"$ORIGIN"'" "$d/c"; git -C "$d/c" checkout -q br
echo late >"$d/c/late"; git -C "$d/c" add late; git -C "$d/c" -c user.name=t -c user.email=t@t commit -qm late
git -C "$d/c" push -q origin br; rm -rf "$d"'
out=$(PATH="$here:$PATH" "$script" --method squash 7 2>&1)
code=$?
show "$out"
check "stops" "[[ $code != 0 ]]"
check "reports the failed merge" "grep -q 'merge of 7 failed' <<<\"\$out\" && grep -q 'Head branch was modified' <<<\"\$out\""
check "does not merge" "grep -q '^state=OPEN' '$GH_STATE'"
check "keeps the late commit on the head" "[[ \$(git -C '$ORIGIN' log -1 --format=%s br) == late ]]"
check "the lock is free" "flock -n '$(lock_path)' true"

echo "== lock: two squash runs with heads behind their base take turns, each merging the base in under the lock"
init_merge_commit_repo
git -C "$ORIGIN" config --unset receive.denyNonFastForwards
git -C "$ORIGIN" config receive.denyNonFastForwards true
g switch -qc br7 main
echo seven >seven
g add seven
g commit -qm S7
g push -q origin br7
g switch -qc br8 main
echo eight >eight
g add eight
g commit -qm S8
g push -q origin br8
g switch -q main
echo z >z
g add z
g commit -qm M4
g push -q origin main
g switch -q br
printf 'head=br7\nbase=main\nstate=OPEN\nreal_merge=1\n' >"$GH_STATE.7"
printf 'head=br8\nbase=main\nstate=OPEN\nreal_merge=1\n' >"$GH_STATE.8"
rm -f "$GH_STATE"
before8=$(git -C "$ORIGIN" rev-parse br8)
main_before=$(git -C "$ORIGIN" rev-parse main)
# shellcheck disable=SC2016 # The hook's own source.
pre_merge_hook 'echo "start $MERGE_PRS_PR" >>"'"$root"'/order"; touch "'"$root"'/started.$MERGE_PRS_PR"
for i in $(seq 300); do [ -e "'"$root"'/release" ] && break; sleep 0.1; done
echo "end $MERGE_PRS_PR" >>"'"$root"'/order"'
PATH="$here:$PATH" "$script" --method squash --keep-branch 7 >"$root/run7.out" 2>&1 &
first=$!
fixtures+=("$first")
await "$first" "the first hook to start" "[[ -e '$root/started.7' ]]" "$root/run7.out"
PATH="$here:$PATH" "$script" --method squash --keep-branch 8 >"$root/run8.out" 2>&1 &
second=$!
fixtures+=("$second")
await "$second" "the second run to report the wait" "grep -q 'waiting for the merge lock' '$root/run8.out'" "$root/run8.out"
check "the second run has not touched its head while waiting" "[[ \$(git -C '$ORIGIN' rev-parse br8) == $before8 ]]"
touch "$root/release"
wait "$first"
code7=$?
wait "$second"
code8=$?
fixtures=()
show "$(<"$root/run8.out")"
check "both exit 0" "[[ $code7 == 0 && $code8 == 0 ]]"
check "the hooks ran one after the other" "[[ \$(paste -sd, '$root/order') == 'start 7,end 7,start 8,end 8' ]]"
check "the second head took in the base as it stood before the run" "git -C '$ORIGIN' merge-base --is-ancestor $main_before br8"
check "the second head contains the first PR's squash" "git -C '$ORIGIN' merge-base --is-ancestor \$(git -C '$ORIGIN' log --format=%H --grep='^squash: br7' main) br8"
check "main has both squashes, one each" "[[ \$(git -C '$ORIGIN' log --format=%s main | grep -c '^squash: ') == 2 ]]"

# Sibling cleanup. The wrapper answers the open-PR reads by head or base (every state file with that head or base and
# state=OPEN, plus one per matching line of $GH_STATE.open_heads or $GH_STATE.open_bases) and hands every other call to
# the fake gh. $GH_STATE.pr_list_fail makes every read fail, $GH_STATE.pr_list_fail_head only the head read of the
# branch it names. $GH_STATE.push_on_list names a branch someone pushes to during a read, after the run's last fetch;
# with $GH_STATE.fetch_on_list the main checkout then fetches it, as another agent's fetch would. The PR's merge commit
# is the content of $GH_STATE.merge_commit; without it the read fails.
mkdir -p "$suite/sibling-bin"
cat >"$suite/sibling-bin/gh" <<EOF
#!/usr/bin/env bash
if [[ \$* == "pr view"*"mergeCommit"* ]]; then
  [[ -f \$GH_STATE.merge_commit ]] || exit 1
  cat "\$GH_STATE.merge_commit"
  exit 0
fi
if [[ \$* == "pr list"*"--state open"* ]]; then
  [[ ! -e \$GH_STATE.pr_list_fail ]] || { echo "gh: HTTP 502" >&2; exit 1; }
  side=head
  [[ \$* == *"--head "* ]] || side=base
  want=\$(sed -E "s/.*--\$side ([^ ]+).*/\\\\1/" <<<"\$*")
  if [[ \$side == head && -f \$GH_STATE.pr_list_fail_head && \$want == "\$(<"\$GH_STATE.pr_list_fail_head")" ]]; then
    echo "gh: HTTP 502" >&2
    exit 1
  fi
  if [[ -f \$GH_STATE.push_on_list ]]; then
    branch=\$(<"\$GH_STATE.push_on_list")
    rm "\$GH_STATE.push_on_list"
    w=\$(mktemp -d)
    git clone -q -b "\$branch" "\$ORIGIN" "\$w/c"
    echo late >"\$w/c/late"
    git -C "\$w/c" add late
    git -C "\$w/c" -c user.name=t -c user.email=t@t commit -qm late
    git -C "\$w/c" push -q origin "HEAD:\$branch"
    rm -rf "\$w"
    [[ ! -f \$GH_STATE.fetch_on_list ]] || git -C "\${ORIGIN%/origin.git}/main" fetch -q origin
  fi
  count=0
  for file in "\$GH_STATE" "\$GH_STATE".[0-9]*; do
    [[ -f \$file ]] || continue
    grep -qxF "\$side=\$want" "\$file" && grep -qx 'state=OPEN' "\$file" && count=\$((count + 1))
  done
  [[ ! -f \$GH_STATE.open_\${side}s ]] || count=\$((count + \$(grep -cxF -- "\$want" "\$GH_STATE.open_\${side}s")))
  echo "\$count"
  exit 0
fi
exec "$here/gh" "\$@"
EOF
chmod +x "$suite/sibling-bin/gh"
sib_path="$suite/sibling-bin:$here:$PATH"

# Pushes a sibling of child: a copy of child, plus a commit adding the file $2 when given.
sibling() {
  g branch -q "$1" child
  if [[ -n ${2-} ]]; then
    g worktree add -q "$root/wt-tmp" "$1"
    echo extra >"$root/wt-tmp/$2"
    g -C "$root/wt-tmp" add "$2"
    g -C "$root/wt-tmp" commit -qm "extra $2"
    g worktree remove "$root/wt-tmp"
  fi
  g push -q origin "$1"
}
on_origin() { git -C "$ORIGIN" show-ref -q --verify "refs/heads/$1"; }

echo "== siblings: merged copies go; extra work, open PRs and other names stay"
setup
sibling child-final
sibling child-pr2b
sibling child-pr3 extra
sibling child-retry1
echo child-retry1 >"$GH_STATE.open_heads"
# These share the prefix but not the stem: an attempt suffix must be the whole rest of the name.
sibling child-extra
sibling children
sibling child-final-old
g worktree add -q "$root/wt-pr2b" child-pr2b
out=$(PATH="$sib_path" "$script" 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "merges" "grep -q '^7 merged (rebase)' <<<\"\$out\""
check "deletes the merged copy child-final" "! on_origin child-final"
check "deletes the merged copy child-pr2b" "! on_origin child-pr2b"
check "removes the clean worktree and local branch of child-pr2b" "[[ ! -d '$root/wt-pr2b' ]] && ! git -C '$root/main' show-ref -q --verify refs/heads/child-pr2b"
check "keeps child-pr3, which has an unmerged change" "on_origin child-pr3"
check "says why it kept child-pr3" "grep -q 'kept sibling child-pr3: its extra differs from main' <<<\"\$out\""
check "keeps child-retry1, which has an open PR" "on_origin child-retry1"
check "says child-retry1 has an open PR" "grep -q 'kept sibling child-retry1: it has an open PR' <<<\"\$out\""
check "keeps child-extra, children and child-final-old" "on_origin child-extra && on_origin children && on_origin child-final-old"
check "does not name the non-siblings" "! grep -qE 'child-extra|children|child-final-old' <<<\"\$out\""
check "main is still there" "on_origin main"

echo "== siblings: a sibling in a dirty worktree is kept with a warning"
setup
sibling child-final
g worktree add -q "$root/wt-final" child-final
echo wip >"$root/wt-final/wip"
out=$(PATH="$sib_path" "$script" 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "keeps it on origin" "on_origin child-final"
check "keeps the worktree and the local branch" "[[ -f '$root/wt-final/wip' ]] && git -C '$root/main' show-ref -q --verify refs/heads/child-final"
check "warns" "grep -q 'kept sibling child-final: skipped dirty worktree $root/wt-final' <<<\"\$out\""

echo "== siblings: a local sibling with commits origin lacks is kept"
setup
sibling child-final
g worktree add -q "$root/wt-final" child-final
echo local >"$root/wt-final/local"
g -C "$root/wt-final" add local
g -C "$root/wt-final" commit -qm local
out=$(PATH="$sib_path" "$script" 7 2>&1)
show "$out"
check "keeps it on origin" "on_origin child-final"
check "says why" "grep -q 'kept sibling child-final: local commits not on origin/child-final' <<<\"\$out\""

echo "== siblings: a push to a sibling after the fetch keeps it"
setup
sibling child-final
echo child-final >"$GH_STATE.push_on_list"
out=$(PATH="$sib_path" "$script" 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "keeps it on origin" "on_origin child-final"
check "says the delete failed" "grep -q 'kept sibling child-final: cannot delete it on origin' <<<\"\$out\""

echo "== siblings: gh failing keeps every sibling"
setup
sibling child-final
sibling child-pr3
touch "$GH_STATE.pr_list_fail"
out=$(PATH="$sib_path" "$script" 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "keeps both" "on_origin child-final && on_origin child-pr3"
check "says why" "grep -q 'kept every sibling of child: cannot read their open PRs' <<<\"\$out\""

echo "== siblings: --no-siblings deletes nothing"
setup
sibling child-final
sibling child-pr3
out=$(PATH="$sib_path" "$script" --no-siblings 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "merges" "grep -q '^7 merged (rebase)' <<<\"\$out\""
check "keeps both" "on_origin child-final && on_origin child-pr3"
check "says nothing about siblings" "! grep -q sibling <<<\"\$out\""
out=$(PATH="$sib_path" "$script" --check --no-siblings 7 2>&1)
code=$?
check "--check refuses it" "[[ $code != 0 ]] && grep -q 'cannot be combined' <<<\"\$out\""

echo "== siblings: --keep-branch deletes nothing"
setup
sibling child-final
out=$(PATH="$sib_path" "$script" --keep-branch 7 2>&1)
show "$out"
check "keeps the sibling" "on_origin child-final"

echo "== siblings: a squash merge of a suffixed head finds its stem and the stem's other suffixes"
setup
g branch -q child-final2 child
g push -q origin child-final2
sibling child-pr3
sed -i 's/^head=child$/head=child-final2/' "$GH_STATE"
out=$(PATH="$sib_path" "$script" --method squash 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "deletes child-pr3 on origin" "! on_origin child-pr3"
check "deletes the bare stem child, the first attempt" "! on_origin child"
check "switches the clean main checkout off child and deletes it" "[[ \$(git -C '$root/main' branch --show-current) == main ]] && ! git -C '$root/main' show-ref -q --verify refs/heads/child"

echo "== siblings: -vN names and a bare suffix are not siblings"
setup
g branch -q release child
g push -q origin release
sed -i 's/^head=child$/head=release/' "$GH_STATE"
for name in release-v2 release-v3 retry2; do
  g branch -q "$name" child
  g push -q origin "$name"
done
out=$(PATH="$sib_path" "$script" 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "keeps release-v2, release-v3 and retry2" "on_origin release-v2 && on_origin release-v3 && on_origin retry2"

echo "== siblings: a long-lived stem with no changes of its own stays when a suffixed head merges"
setup
g branch -q release-pr2 child
g push -q origin release-pr2
g push -q origin "main~1:refs/heads/release"
sed -i 's/^head=child$/head=release-pr2/' "$GH_STATE"
out=$(PATH="$sib_path" "$script" 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "keeps release" "on_origin release && grep -q 'kept sibling release: it has no changes of its own' <<<\"\$out\""

echo "== siblings: a merge commit makes a copy of the head an ancestor, and the copy still goes"
setup
sibling child-final
# A pointer at an older main had no changes of its own before the merge either, so it stays.
g push -q origin "main~1:refs/heads/child-retry3"
head_before=$(git rev-parse child)
out=$(PATH="$sib_path" "$script" --method merge 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "merges with a merge commit" "grep -q '^7 merged (merge)' <<<\"\$out\" && git -C '$ORIGIN' merge-base --is-ancestor $head_before main"
check "deletes the copy" "! on_origin child-final"
check "keeps the pointer" "on_origin child-retry3 && grep -q 'kept sibling child-retry3: it has no changes of its own' <<<\"\$out\""

echo "== siblings: an already-merged PR still cleans its siblings"
setup
sibling child-final
# The PR's change reached main by hand.
g switch -q main
g cherry-pick child >/dev/null
g push -q origin main
g switch -q child
sed -i 's/^state=OPEN/state=MERGED/' "$GH_STATE"
out=$(PATH="$sib_path" "$script" 7 2>&1)
code=$?
show "$out"
check "exits 0" "[[ $code == 0 ]]"
check "deletes the sibling" "! on_origin child-final"

echo "== siblings: a sibling with no changes of its own is kept"
setup
# An older commit of main, as a pointer branch or a retry pushed before any work.
g push -q origin "main~1:refs/heads/child-retry3"
out=$(PATH="$sib_path" "$script" 7 2>&1)
show "$out"
check "keeps it on origin" "on_origin child-retry3"
check "says why" "grep -q 'kept sibling child-retry3: it has no changes of its own' <<<\"\$out\""

echo "== siblings: a push and a fetch during the open-PR reads keep the sibling"
setup
sibling child-final
echo child-final >"$GH_STATE.push_on_list"
touch "$GH_STATE.fetch_on_list"
out=$(PATH="$sib_path" "$script" 7 2>&1)
show "$out"
check "keeps it on origin with the new work" "on_origin child-final && git -C '$ORIGIN' cat-file -e child-final:late"
check "says the delete failed" "grep -q 'kept sibling child-final: cannot delete it on origin' <<<\"\$out\""

echo "== siblings: a sibling that is the base of an open PR is kept"
setup
sibling child-final
printf 'head=stacked\nbase=child-final\nstate=OPEN\n' >"$GH_STATE.9"
out=$(PATH="$sib_path" "$script" 7 2>&1)
show "$out"
check "keeps it on origin" "on_origin child-final"
check "says it has an open PR" "grep -q 'kept sibling child-final: it has an open PR' <<<\"\$out\""

echo "== siblings: a local branch named origin/<sibling> does not stand in for it"
setup
sibling child-pr3 extra
# Unqualified, origin/child-pr3 names this local branch, a merged copy, before the remote-tracking ref.
g branch -q origin/child-pr3 child
out=$(PATH="$sib_path" "$script" 7 2>&1)
show "$out"
check "keeps the remote sibling with its extra work" "on_origin child-pr3"
check "says why" "grep -q 'kept sibling child-pr3: its extra differs from main' <<<\"\$out\""

echo "== siblings: every open-PR read finishes before the first delete"
setup
sibling child-final
sibling child-pr3
# Only the read for the second sibling fails, after the first sibling's reads passed.
echo child-pr3 >"$GH_STATE.pr_list_fail_head"
out=$(PATH="$sib_path" "$script" 7 2>&1)
show "$out"
check "keeps both" "on_origin child-final && on_origin child-pr3"
check "says why" "grep -q 'kept every sibling of child: cannot read their open PRs' <<<\"\$out\""

echo "== siblings: a commit made during the remote delete keeps the local branch"
setup
sibling child-final
g worktree add -q "$root/wt-final" child-final
# Origin's hook commits in the sibling's worktree while it receives the delete.
cat >"$ORIGIN/hooks/pre-receive" <<EOF
#!/usr/bin/env bash
while read -r old new ref; do
  [[ \$ref == refs/heads/child-final && \$new =~ ^0+\$ ]] || continue
  env -i PATH="\$PATH" HOME="\$HOME" bash -c 'cd "$root/wt-final" && echo late >late && git add late &&
    git -c user.name=t -c user.email=t@t commit -qm late' >/dev/null 2>&1
done
EOF
chmod +x "$ORIGIN/hooks/pre-receive"
out=$(PATH="$sib_path" "$script" 7 2>&1)
show "$out"
check "deletes it on origin" "! on_origin child-final"
check "keeps the local branch with the new commit" "[[ \$(git -C '$root/main' log -1 --format=%s child-final 2>/dev/null) == late ]]"
check "keeps the worktree" "[[ -f '$root/wt-final/late' ]]"
check "says why" "grep -q 'kept local branch child-final: it moved' <<<\"\$out\""

echo "== siblings: after a merge commit, a sibling that sets one of the PR's files back is kept"
setup
# The PR changes two files: a, and a new g2.
echo a2 >a
echo g2 >g2
g add a g2
g commit -qm "a2 and g2"
g push -q origin child
g branch -q child-final child
g worktree add -q "$root/wt-tmp" child-final
echo a >"$root/wt-tmp/a"
g -C "$root/wt-tmp" commit -qam "set a back"
g worktree remove "$root/wt-tmp"
g push -q origin child-final
out=$(PATH="$sib_path" "$script" --method merge 7 2>&1)
show "$out"
check "keeps it on origin" "on_origin child-final"
check "says why" "grep -q 'kept sibling child-final: its a differs from main' <<<\"\$out\""

echo "== siblings: a submodule change hidden by diff.ignoreSubmodules still keeps the sibling"
setup
sibling child-final
g worktree add -q "$root/wt-tmp" child-final
g -C "$root/wt-tmp" update-index --add --cacheinfo "160000,$(git rev-parse main),sub"
g -C "$root/wt-tmp" commit -qm "bump sub"
g worktree remove --force "$root/wt-tmp"
g push -q origin child-final
git config diff.ignoreSubmodules all
out=$(PATH="$sib_path" "$script" 7 2>&1)
show "$out"
check "keeps it on origin" "on_origin child-final"
check "says why" "grep -q 'kept sibling child-final: its sub differs from main' <<<\"\$out\""

echo "== siblings: an already-merged PR with a merge commit measures from before that merge"
setup
sibling child-final
g switch -q main
g merge -q --no-ff -m "merge child" child
g push -q origin main
git rev-parse HEAD >"$GH_STATE.merge_commit"
g switch -q child
sed -i 's/^state=OPEN/state=MERGED/' "$GH_STATE"
out=$(PATH="$sib_path" "$script" 7 2>&1)
show "$out"
check "deletes the copy of the head" "! on_origin child-final"
# Without the merge commit it keeps the copy, the safe side.
setup
sibling child-final
g switch -q main
g merge -q --no-ff -m "merge child" child
g push -q origin main
g switch -q child
sed -i 's/^state=OPEN/state=MERGED/' "$GH_STATE"
out=$(PATH="$sib_path" "$script" 7 2>&1)
show "$out"
check "with no merge commit known, keeps it" "on_origin child-final"

echo "== siblings: a bare -retry is not a sibling"
setup
sibling child-retry
out=$(PATH="$sib_path" "$script" 7 2>&1)
show "$out"
check "keeps child-retry" "on_origin child-retry && ! grep -q child-retry <<<\"\$out\""

echo "== siblings: the main checkout on a sibling with uncommitted changes keeps it"
setup
g branch -q child-final2 child
g push -q origin child-final2
sed -i 's/^head=child$/head=child-final2/' "$GH_STATE"
echo edit >>c
out=$(PATH="$sib_path" "$script" 7 2>&1)
show "$out"
check "keeps child on origin and in the main checkout" "on_origin child && [[ \$(git -C '$root/main' branch --show-current) == child ]]"
check "keeps the edit" "grep -q edit '$root/main/c'"
check "says why" "grep -q 'kept sibling child: checked out in the main checkout .*uncommitted changes' <<<\"\$out\""

echo "== resolve-thread.sh"
bash "$here/resolve-thread.sh" || fail=$((fail + 1))

echo "$pass passed, $fail failed"
((fail == 0))
