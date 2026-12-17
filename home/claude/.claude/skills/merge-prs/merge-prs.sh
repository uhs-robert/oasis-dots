#!/usr/bin/env bash
# Merge PRs into the default branch in order, then clean up local worktrees and branches.
set -euo pipefail

usage="usage: merge-prs.sh [--method rebase|squash|merge] [--keep-branch] [--no-siblings] [--skip-review-gate] [--wait-review [--request-review]] <pr>...
       merge-prs.sh --check [--skip-review-gate] [--wait-review [--request-review]] <pr>..."

die() {
  echo "merge-prs: $*" >&2
  exit 1
}

print_help() {
  echo "$usage"
  cat <<'EOF'

Checks every PR, merges them in the order given, then cleans up. Stops at the first failure. PRs must come from this
repository and be based on the default branch: stacked and fork PRs are refused before anything merges.

Options
  --method M          Force rebase, squash or merge. Default: the first of those the repo allows.
  --check             Run only the review gate and exit 0 when every PR passes. Takes no lock and never runs the
                      pre-merge step. Cannot be combined with --method, --keep-branch or --no-siblings.
  --wait-review       Wait for a running or not yet started review instead of stopping, and ask once more after a
                      failed one.
  --request-review    With --wait-review: comment the reviewer's request when a later change needs its own review.
  --skip-review-gate  Ignore the reviewers' states. Unresolved threads still block.
  --keep-branch       Keep the remote branch and skip local and sibling cleanup.
  --no-siblings       Keep sibling branches on origin.

Review gate
  A PR is blocked by an unresolved review thread, or by a gating reviewer that is running or failed. Which reviewers
  gate comes from orchestrator/reviewers.sh: "never" is skipped, "always" is waited for, and "auto" counts only when
  the reviewer is installed on the repo.
  - A reviewer that has not started blocks only while the PR is fresh (MERGE_PRS_REVIEW_START). After that it is a note.
  - A reviewer that hit a usage or rate limit is unavailable: a note, not a block.
  - Codex is read from its summary comment. A summary that names no commit reviewed nothing.
  - CodeRabbit is read from its check run on the head. With no posted review, a clean pass counts once
    MERGE_PRS_SETTLE has passed and its summary names the head.
  - A Codex review of an older commit still counts when the later commits change at most 20 lines, all in files it
    covered. Rebases and generated paths do not count as changes. Otherwise get a new review
    (--wait-review --request-review) or a waiver (--skip-review-gate).

Conflicts and stale heads
  - squash, merge: the base is merged into the head and pushed without force.
  - rebase: a conflicting PR is rebased and force-pushed with a lease only when that drops a generated-only commit the
    pre-merge step rebuilds.
  - Any other conflict stops the run, to be resolved by hand.

Cleanup
  - Clean worktrees and local branches of merged PRs are removed, and the main checkout is pulled when it is on the
    default branch with no tracked changes. Dirty worktrees and branches with extra commits are kept with a warning.
  - Siblings (other attempts at the same branch, such as x-final, x-pr2 and x-retry2 for x) are deleted on origin only
    when the default branch already has all their content. One with an open PR, a dirty worktree or newer commits
    stays, and a "kept sibling" line gives the reason.
  - A PR that is already merged counts as done and is still cleaned up. A closed PR stops the run.

Files a repo can commit
  .claude/merge-prs-refuse   Names the repo's own merge tool. merge-prs.sh then refuses to merge there by itself.
                             --check still runs.
  .claude/generated-paths    Path prefixes of generated files, one per line, # for comments. The gate ignores them.
  .claude/pre-merge          Executable, run before each merge in a temporary worktree at an up-to-date PR head, with
                             MERGE_PRS_PR, MERGE_PRS_BRANCH, MERGE_PRS_BASE and MERGE_PRS_REPO_ROOT set. A commit it
                             makes is pushed and merged. A non-zero exit stops the run.

Environment (seconds)
  MERGE_PRS_REVIEW_START    300    how long a review that has not started still blocks
  MERGE_PRS_SETTLE          180    wait after a CodeRabbit check that posts no review
  MERGE_PRS_REVIEW_WAIT     1200   --wait-review limit per reviewer
  MERGE_PRS_REVIEW_POLL     20     --wait-review poll interval
  MERGE_PRS_WAIT_HEARTBEAT  60     --wait-review progress line interval
  MERGE_PRS_WAIT            600    limit for a queued merge
  MERGE_PRS_LOCK_WAIT       900    wait for another merge run in this repo (merge-prs.lock in the git common dir)
EOF
}

# Runs gh, retrying a failed call up to 3 times. Only for calls that only read: a retried write can apply twice (a
# graphql mutation stays on plain gh). Each try is buffered and its stdout printed only on success, so a --paginate call
# that fails on page 2 does not print page 1 again on the retry. After the last failed try, that try's stderr is printed
# and its exit code returned.
retry_gh() {
  local try out err_file code
  err_file=$(mktemp)
  for try in 1 2 3; do
    code=0
    out=$(gh "$@" 2>"$err_file") || code=$?
    if ((code == 0)); then
      [[ -z $out ]] || printf '%s\n' "$out"
      cat "$err_file" >&2
      rm -f "$err_file"
      return 0
    fi
    ((try == 3)) || sleep "${MERGE_PRS_GH_RETRY_PAUSE:-2}"
  done
  cat "$err_file" >&2
  rm -f "$err_file"
  return "$code"
}

method=""
keep_branch=false
clean_siblings=true
review_gate=true
wait_review=false
request_review=false
check_only=false
prs=()
while (($#)); do
  case $1 in
  --method)
    (($# > 1)) || die "$usage"
    method=$2
    shift 2
    ;;
  --method=*)
    method=${1#*=}
    shift
    ;;
  --keep-branch)
    keep_branch=true
    shift
    ;;
  --no-siblings)
    clean_siblings=false
    shift
    ;;
  --skip-review-gate)
    review_gate=false
    shift
    ;;
  --check)
    check_only=true
    shift
    ;;
  --wait-review)
    wait_review=true
    shift
    ;;
  --request-review)
    request_review=true
    shift
    ;;
  -h | --help)
    print_help
    exit 0
    ;;
  -*) die "$usage" ;;
  *)
    prs+=("$1")
    shift
    ;;
  esac
done
((${#prs[@]})) || die "$usage"
[[ -z $method || $method =~ ^(rebase|squash|merge)$ ]] || die "$usage"
# --check only reads, unless --request-review lets it ask for a review of a changed head (a caller waiting for reviews
# before it merges); options that steer a merge are refused rather than silently ignored. --skip-review-gate is not one:
# it narrows what is read to the unresolved threads.
! $check_only || [[ -z $method && $keep_branch == false && $clean_siblings == true ]] ||
  die "--check cannot be combined with --method, --keep-branch or --no-siblings"

worktrees=$(git worktree list --porcelain) || die "not inside a git repository"
main_dir=$(awk '/^worktree /{print substr($0, 10); exit}' <<<"$worktrees")
cd "$main_dir"

repo_info=$(gh repo view --json nameWithOwner,defaultBranchRef,rebaseMergeAllowed,squashMergeAllowed,mergeCommitAllowed \
  --jq '[.nameWithOwner, .defaultBranchRef.name, .rebaseMergeAllowed, .squashMergeAllowed, .mergeCommitAllowed] | @tsv') ||
  die "cannot read the repository settings"
IFS=$'\t' read -r slug default rebase_ok squash_ok merge_ok <<<"$repo_info"

# A repo with its own merge tool commits .claude/merge-prs-refuse (text naming that tool), and the tool calls merge-prs.sh
# with MERGE_PRS_FROM_REPO_TOOL=1. A committed marker survives forks and renames, where a hardcoded slug would not. It is
# read from the default branch of $slug, the repo the merge writes to, so a cwd, worktree, GIT_DIR or GH_REPO that
# retargets the run moves the check with it, and deleting the local copy does not lift it.
if ! $check_only && [[ ${MERGE_PRS_FROM_REPO_TOOL-} != 1 ]]; then
  # shellcheck disable=SC2016 # GraphQL variables, not shell ones.
  refuse_text=$(retry_gh api graphql -F owner="${slug%%/*}" -F name="${slug#*/}" -f expr="$default:.claude/merge-prs-refuse" \
    -f query='query($owner: String!, $name: String!, $expr: String!) {
      repository(owner: $owner, name: $name) { object(expression: $expr) { ... on Blob { text } } } }' \
    --jq '.data.repository.object.text // ""') || die "cannot read whether $slug merges through its own tool"
  # The local copy is a fallback for the repo the checkout belongs to: with GH_REPO aimed elsewhere it is another repo's marker.
  # A checkout whose repo cannot be read keeps the fallback, so a lookup failure never weakens the refusal.
  local_slug=$(env -u GH_REPO gh repo view --json nameWithOwner --jq .nameWithOwner 2>/dev/null) || local_slug=$slug
  [[ -n $refuse_text || $local_slug != "$slug" || ! -f $main_dir/.claude/merge-prs-refuse ]] ||
    refuse_text=$(<"$main_dir/.claude/merge-prs-refuse")
  [[ -z $refuse_text ]] || die "$slug refuses merges by merge-prs.sh (.claude/merge-prs-refuse): $refuse_text"
fi

if ! $check_only; then
  declare -A allowed=([rebase]=$rebase_ok [squash]=$squash_ok [merge]=$merge_ok)
  if [[ -n $method ]]; then
    [[ ${allowed[$method]} == true ]] || die "$method merges are not allowed in $slug"
  else
    for candidate in rebase squash merge; do
      if [[ ${allowed[$candidate]} == true ]]; then
        method=$candidate
        break
      fi
    done
    [[ -n $method ]] || die "$slug allows no merge method"
  fi
fi

review_start_s=${MERGE_PRS_REVIEW_START:-300}
# It is spliced into the jq program below, where anything but a number fails as "cannot read the review state".
[[ $review_start_s =~ ^[0-9]+$ ]] || die "MERGE_PRS_REVIEW_START must be a number of seconds, not $review_start_s"

# One query per PR: unresolved review threads, and the Codex summary comment's status and reviewed commit, if the repo uses Codex.
# The summary's machine-readable codex-review-state marker is read first, its status table as the fallback.
# Codex posts that comment about a minute after a PR opens, so with none yet its eyes reaction counts as Running, and a
# PR younger than review_start_s is Pending rather than "none": a repo without Codex only waits out that window.
# A Completed summary with no commit in its table is Unreviewed: Codex writes one when it never ran a review (quota,
# outage), so it pins nothing and must not pass as a clean review of the head.
# shellcheck disable=SC2016 # GraphQL and jq variables, not shell ones.
review_query='query($owner: String!, $name: String!, $number: Int!) {
  repository(owner: $owner, name: $name) { pullRequest(number: $number) {
    headRefOid
    createdAt
    reviewThreads(first: 100) { nodes { isResolved } }
    comments(last: 100) { nodes { body } }
    reactions(content: EYES, first: 20) { nodes { user { login } } }
  } }
}'
# shellcheck disable=SC2016
review_jq='.data.repository.pullRequest as $p
  | ([$p.comments.nodes[] | select(.body | contains("codex-pull-request-review-summary"))] | last | .body // "") as $codex
  | (if any($p.reactions.nodes[]; (.user.login // "") | startswith("chatgpt-codex")) then "Running"
     elif (now - ($p.createdAt | fromdateiso8601)) < '"$review_start_s"' then "Pending"
     else "none" end) as $no_summary
  | ([$codex | capture("codex-review-state:v1 (?<j>\\{.*?\\}) -->")? | .j | fromjson? | .code_review?] | first // null) as $state
  | ({running: "Running", completed: "Completed", failed: "Failed"}[($state.status // "" | ascii_downcase)]) as $state_status
  | ($state_status // ($codex | capture("\\*\\*(?<s>Running|Completed|Failed)\\*\\*").s) // $no_summary) as $status
  | ($state.commit_sha // ($codex | capture("\\| `(?<c>[0-9a-f]{7,40})` \\|").c) // "-") as $commit
  | [([$p.reviewThreads.nodes[] | select(.isResolved | not)] | length),
     (if $status == "Completed" and $commit == "-" then "Unreviewed" else $status end),
     $commit,
     $p.headRefOid] | @tsv'

review_wait_s=${MERGE_PRS_REVIEW_WAIT:-1200}
review_poll_s=${MERGE_PRS_REVIEW_POLL:-20}

read_review() {
  retry_gh api graphql -F owner="${slug%%/*}" -F name="${slug#*/}" -F number="$1" -f query="$review_query" \
    --jq "$review_jq" || die "cannot read the review state of #$1"
}

# Path prefixes a repo lists in .claude/generated-paths (build output a hook commits), one per line, # for comments.
generated_prefixes() {
  local top line
  top=$(git rev-parse --show-toplevel 2>/dev/null) || return 0
  [[ -f $top/.claude/generated-paths ]] || return 0
  while IFS= read -r line || [[ -n $line ]]; do
    line=${line#"${line%%[![:space:]]*}"}
    line=${line%"${line##*[![:space:]]}"}
    [[ -z $line || $line == '#'* ]] || printf '%s\n' "$line"
  done <"$top/.claude/generated-paths"
}

# Whether the file sits under any of the prefixes given after it.
under_prefix() {
  local file=$1 prefix
  shift
  for prefix in "$@"; do
    [[ $file == "$prefix"* ]] && return 0
  done
  return 1
}

# Whether the file is one of the paths given after it or sits inside one as a directory. Unlike under_prefix it does not
# match a sibling that merely starts with the same letters (out vs outline.c): it decides whose side wins a conflict, so a
# wrong match would silently drop a source edit. A string prefix that is not a whole path never matches, which stops the run.
within_path() {
  local file=$1 path
  shift
  for path in "$@"; do
    path=${path%/}
    [[ -n $path && ($file == "$path" || $file == "$path/"*) ]] && return 0
  done
  return 1
}

commit_rows='.commits[] | [.sha, (.commit.message | split("\n")[0])] | @tsv'
# The same with each commit's merged-in parents between, "-" for an ordinary commit (read collapses an empty tab field).
head_rows='.commits[] | [.sha, (if (.parents | length) > 1 then (.parents[1:] | map(.sha) | join(" ")) else "-" end), (.commit.message | split("\n")[0])] | @tsv'

# True when every given commit is already on the default branch.
merges_only_default() {
  local parent status
  for parent in $1; do
    status=$(retry_gh api "repos/$slug/compare/$default...$parent" --jq .status) || die "cannot compare $parent with $default"
    [[ $status == behind || $status == identical ]] || return 1
  done
}

# What a rebase leaves unchanged about a commit: per file its name and a hash of its patch without the "@@" hunk headers
# (which carry line offsets). Empty when any file has no patch (binary, too large), so such a commit never matches.
# Sets commit_signature_of rather than printing, so the cache survives; each commit's patches are fetched once per run.
declare -A signature_cache=()
commit_signature() {
  local sha=$1 rows file patch_json hash
  commit_signature_of=${signature_cache[$sha]-}
  [[ -z ${signature_cache[$sha]+set} ]] || return 0
  rows=$(retry_gh api --paginate "repos/$slug/commits/$sha" --jq '.files[] | [.filename, (.patch | if . == null then null else (split("\n") | map(select(startswith("@@") | not)) | join("\n")) end | tojson)] | @tsv') ||
    die "cannot read the patches of $sha"
  commit_signature_of=""
  while IFS=$'\t' read -r file patch_json; do
    [[ -n $file ]] || continue
    if [[ $patch_json == null ]]; then
      commit_signature_of=""
      break
    fi
    hash=$(sha256sum <<<"$patch_json")
    commit_signature_of+="$file ${hash%% *}"$'\n'
  done <<<"$rows"
  [[ -z $commit_signature_of ]] || commit_signature_of=$(sort <<<"$commit_signature_of")
  signature_cache[$sha]=$commit_signature_of
}

# Whether a commit has the subject and patch content of one of the reviewed commits (rows of "sha<TAB>subject").
reviewed_by_content() {
  local sha=$1 subject=$2 rows=$3 other other_subject mine
  commit_signature "$sha"
  mine=$commit_signature_of
  [[ -n $mine ]] || return 1
  while IFS=$'\t' read -r other other_subject; do
    [[ $other_subject == "$subject" ]] || continue
    commit_signature "$other"
    [[ $commit_signature_of == "$mine" ]] && return 0
  done <<<"$rows"
  return 1
}

# Later commits up to this many changed lines skip re-review.
small_fix_lines=20

# Sets rereview_why to the reason the commits after Codex's review need a review of their own; empty when together they
# change at most small_fix_lines lines, all in files the review covered. Sets generated_skipped when a commit was ignored
# for touching only generated paths.
# Compares each side against the default branch, so commits picked up by a rebase after the review are not counted, and
# skips a merge that only brings the default branch in, which is the same catch-up done without a force-push.
# Not run in a subshell, so the two variables reach the caller.
rereview_reason() {
  local reviewed=$1 head=$2 reviewed_commits head_shas merged covered changed new_file sha file changes sha_files_text only_generated lines=0 unmeasured=""
  local -a prefixes=()
  rereview_why=""
  generated_skipped=false
  mapfile -t prefixes < <(generated_prefixes)
  reviewed_commits=$(retry_gh api "repos/$slug/compare/$default...$reviewed" --jq "$commit_rows") ||
    die "cannot compare $reviewed with $default"
  head_shas=$(retry_gh api "repos/$slug/compare/$default...$head" --jq "$head_rows") ||
    die "cannot compare $head with $default"
  while IFS=$'\t' read -r sha merged subject; do
    [[ -n $sha ]] || continue
    [[ $merged == - ]] || ! merges_only_default "$merged" || continue
    ! grep -q "^$sha"$'\t' <<<"$reviewed_commits" || continue
    # A rebase gives the reviewed commits new shas; the same subject with the same files and counts is still that commit.
    ! reviewed_by_content "$sha" "$subject" "$reviewed_commits" || continue
    # Generated files never count; a commit of only those is the hook's rebuild, not work to review.
    sha_files_text=$(retry_gh api --paginate "repos/$slug/commits/$sha" --jq '.files[] | [.filename, .changes] | @tsv') || die "cannot read the files of $sha"
    only_generated=1
    while IFS=$'\t' read -r file changes; do
      [[ -n $file ]] || continue
      ((${#prefixes[@]})) && under_prefix "$file" "${prefixes[@]}" && continue
      only_generated=0
      # A binary, mode-only or submodule change reports no lines, so its size is unknown.
      ((changes > 0)) || unmeasured=$file
      lines=$((lines + changes))
    done <<<"$sha_files_text"
    if ((only_generated)) && [[ -n $sha_files_text ]]; then
      generated_skipped=true
    fi
  done <<<"$head_shas"
  if ((lines > small_fix_lines)); then
    rereview_why="$lines lines changed since the review, over the $small_fix_lines-line limit"
    return
  fi
  if [[ -n $unmeasured ]]; then
    rereview_why="$unmeasured changed with no countable lines"
    return
  fi
  covered=$(retry_gh api "repos/$slug/compare/$default...$reviewed" --jq '.files[].filename') ||
    die "cannot list the files of $reviewed"
  changed=$(retry_gh api "repos/$slug/compare/$default...$head" --jq '.files[].filename') ||
    die "cannot list the files of $head"
  new_file=""
  while IFS= read -r file; do
    [[ -n $file ]] || continue
    ! grep -qxF -- "$file" <<<"$covered" || continue
    ((${#prefixes[@]})) && under_prefix "$file" "${prefixes[@]}" && continue
    new_file=$file
    break
  done <<<"$changed"
  [[ -z $new_file ]] || rereview_why="$new_file was not in the reviewed changes"
}

# One stderr line per state change while a wait polls, plus a heartbeat every wait_beat_s so a long unchanged wait does not
# look like a hang. The heartbeat is timed by the clock, not counted per poll, so a zero poll interval cannot flood the log.
# Callers set wait_seen to the state they start from and wait_beat to $SECONDS.
wait_beat_s=${MERGE_PRS_WAIT_HEARTBEAT:-60}
wait_seen="" wait_beat=0
wait_note() {
  local what=$1 state=$2 elapsed=$3 limit=$4
  if [[ $state != "$wait_seen" ]]; then
    echo "merge-prs: $what: ${wait_seen:-?} -> $state after ${elapsed}s" >&2
    wait_seen=$state wait_beat=$SECONDS
  elif ((SECONDS - wait_beat >= wait_beat_s)); then
    echo "merge-prs: $what: still $state, waited ${elapsed}s of ${limit}s" >&2
    wait_beat=$SECONDS
  fi
}

# Polls until the Codex review stops running and, given "head", until it covers the PR's head commit, or, given "retry",
# until it is no longer the Failed one a re-request was made over.
# Timed by the clock rather than by summing sleeps, so a zero poll interval still stops at the limit.
poll_review() {
  local number=$1 until=${2:-} started=$SECONDS
  # Each poll gets the whole wait: a request made after an earlier poll ran out of time must still be waited for.
  waited=0 wait_beat=$SECONDS
  # The reviewed commit is part of the state: a wait for a review of the head can see it change while the status stays.
  wait_seen=$status${reviewed:+", reviewed ${reviewed:0:7}"}
  while ((waited < review_wait_s)); do
    if [[ $status != Running && $status != Pending ]]; then
      case $until in
      head) [[ $status != Failed && $head != "$reviewed"* ]] || return 0 ;;
      retry) [[ $status == Failed ]] || return 0 ;;
      *) return 0 ;;
      esac
    fi
    sleep "$review_poll_s"
    waited=$((SECONDS - started))
    info=$(read_review "$number")
    IFS=$'\t' read -r open status reviewed head <<<"$info"
    # The loop condition keeps the time from before the read, so a clock tick during the read cannot end the wait early.
    wait_note "#$number Codex review" "$status${reviewed:+", reviewed ${reviewed:0:7}"}" "$((SECONDS - started))" "$review_wait_s"
  done
}

# The reviewer registry decides who gates: reviewers.sh merges the built-in file and the repo's.
reviewers_sh=${MERGE_PRS_REVIEWERS:-$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../orchestrator/reviewers.sh}
reviewers_json=""
gating=()

# One field of one registry entry, as raw jq output.
rjq() {
  jq -r --arg n "$1" ".[] | select(.name == \$n) | $2" <<<"$reviewers_json"
}

# Login forms differ by API: "app/x" and "x[bot]" are both "x".
bare_login() {
  local login=${1#app/}
  printf '%s\n' "${login%\[bot\]}"
}

# Empties the reviewer discovery the gates cache. Every cached item is listed here and nowhere else, so one added to
# infer_connected cannot be left stale after the lock wait.
reset_discovery() {
  suite_slugs="" suites_loaded=false history_logins="" history_loaded=false
}
reset_discovery

# Whether a reviewer is installed on the repo, for a gate of auto. An app reviewer shows as a check suite on the default
# branch head; the suite's own status stays queued for CodeRabbit, so only its slug counts. A reviewer that is only a
# commenting bot (no app slug) shows as an author among the comments of the last 10 PRs. Each source is read once per run.
infer_connected() {
  local name=$1 app_slug=$2 login
  if [[ -n $app_slug ]]; then
    if ! $suites_loaded; then
      suite_slugs=$(retry_gh api --paginate "repos/$slug/commits/$default/check-suites?per_page=100" --jq '.check_suites[].app.slug') ||
        die "cannot read the check suites of $default"
      suites_loaded=true
    fi
    grep -qxF -- "$app_slug" <<<"$suite_slugs"
    return
  fi
  if ! $history_loaded; then
    history_logins=$(gh pr list --state all --limit 10 --json comments --jq '.[].comments[].author.login') ||
      die "cannot read the recent PR comments"
    history_logins=$(while IFS= read -r login; do [[ -z $login ]] || bare_login "$login"; done <<<"$history_logins")
    history_loaded=true
  fi
  while IFS= read -r login; do
    [[ -n $login ]] || continue
    grep -qxF -- "$(bare_login "$login")" <<<"$history_logins" && return 0
  done < <(rjq "$name" '.github.logins // [] | .[]')
  return 1
}

# Sets gating to the reviewers this run waits for: gate always, or auto with the reviewer installed on the repo.
# A reviewer with no github signal this script reads cannot be waited for, so it never gates.
resolve_gates() {
  local name gate signal app_slug
  reviewers_json=$(bash "$reviewers_sh" list "$main_dir") || die "cannot resolve the reviewers with $reviewers_sh"
  gating=()
  while IFS=$'\t' read -r name gate signal app_slug; do
    if [[ $signal != summary_comment && $signal != check_run ]]; then
      # Fail closed: a reviewer the owner said must be waited for cannot be skipped because this script cannot read it.
      [[ $gate != always ]] || die "reviewer $name has gate always but its signal \"$signal\" is not one merge-prs reads"
      continue
    fi
    case $gate in
    never) continue ;;
    always) ;;
    *) infer_connected "$name" "$app_slug" || continue ;;
    esac
    gating+=("$name")
  done < <(jq -r '.[] | select(.github != null) | [.name, .gate, (.github.signal // "-"), (.github.app_slug // "")] | @tsv' <<<"$reviewers_json")
}

comments_json=""
# The PR's issue comments as one JSON object per line, for the unavailable patterns and CodeRabbit's summary marker.
load_comments() {
  comments_json=$(retry_gh api --paginate "repos/$slug/issues/$1/comments?per_page=100" \
    --jq '.[] | {login: (.user.login // ""), created_at, body} | tojson') || die "cannot read the comments of #$1"
}

commit_date() {
  retry_gh api "repos/$slug/commits/$1" --jq .commit.committer.date || die "cannot read the commit $1"
}

# Whether a comment by the reviewer, created at or after $2, holds one of its unavailable patterns (case-insensitive).
# The date cut keeps a quota comment about an older head from excusing a newer one.
unavailable_hit() {
  jq -ne --argjson r "$(rjq "$1" .)" --arg since "$2" '
    def bare: sub("^app/"; "") | sub("\\[bot\\]$"; "");
    ($r.github.logins // [] | map(bare)) as $logins
    | ($r.github.unavailable // [] | map(ascii_downcase)) as $patterns
    | [inputs | select((.login | bare) as $l | $logins | index($l) != null)
        | select(.created_at >= $since)
        | select((.body // "" | ascii_downcase) as $b | any($patterns[]; . as $p | $b | contains($p)))]
    | length > 0' <<<"$comments_json" >/dev/null
}

# The commit CodeRabbit's summary comment says it covered, or empty; the marker is CodeRabbit-internal, so it may be absent.
summary_covered_commit() {
  jq -nr '[inputs | select(.login | test("^(app/)?coderabbitai(\\[bot\\])?$")) | select(.body | contains("final_review_risk_coverage"))
    | .body | capture("coveredCommitId\\W{1,12}(?<c>[0-9a-f]{7,40})").c] | last // ""' <<<"$comments_json"
}

# Whether the reviewer posted a PR review of exactly this commit.
reviewed_head() {
  local number=$1 name=$2 head=$3 login commit login_pattern
  login_pattern=$(rjq "$name" '.github.logins // [] | map(sub("^app/"; "") | sub("\\[bot\\]$"; "")) | join(" ")')
  while IFS='|' read -r login commit; do
    [[ $commit == "$head" && " $login_pattern " == *" $(bare_login "$login") "* ]] && return 0
  done < <(retry_gh api --paginate "repos/$slug/pulls/$number/reviews?per_page=100" --jq '.[] | [(.user.login // ""), (.commit_id // "")] | join("|")')
  return 1
}

# When the head reached GitHub: the earliest check suite on it, since a push opens one for every installed app. The commit
# date is only when the commit was made, so it is the fallback and the floor.
head_push_time() {
  local committed suite
  committed=$(commit_date "$1") || exit 1
  suite=$(retry_gh api "repos/$slug/commits/$1/check-suites" --jq '[.check_suites[].created_at] | min // empty') ||
    die "cannot read the check suites of $1"
  if [[ -n $suite && $suite > $committed ]]; then echo "$suite"; else echo "$committed"; fi
}

epoch() {
  date -u -d "$1" +%s || die "cannot read the time $1"
}

# Sets cr_state (Pending, Running, Done, Failed, Unavailable or NotStarted), cr_msg (the reason, for notes and problems)
# and cr_final (true for a Failed that asking again cannot fix) from the reviewer's check run on the PR head.
# CodeRabbit posts findings as a PR review that can land minutes after its check turns success, and a clean pass posts
# none, so success alone is not done: it needs a review of the head, or the summary's coverage marker and then settle_s
# seconds for a review that is still coming. A cancelled run is a superseded one, so it is Pending until start_s passes.
eval_check_run() {
  local name=$1 number=$2 head=$3 start_s settle_s now head_epoch rname rstatus rconc rstart rdone run="" run_start=""
  local covered covers_head settled label age sort_key runs_out push_time since check_name is_check done_epoch
  local -a check_names=()
  label=$(rjq "$name" .label)
  start_s=${MERGE_PRS_REVIEW_START:-$(rjq "$name" '.github.start_s // 300')}
  settle_s=${MERGE_PRS_SETTLE:-$(rjq "$name" '.github.settle_s // 180')}
  cr_state="" cr_msg="" cr_final=false
  now=$(date +%s)
  # Assigned apart from the call that uses it: a failure inside "$(...)" in an argument would only end that subshell and
  # leave an empty time that matches every comment.
  push_time=$(head_push_time "$head") || exit 1
  head_epoch=$(epoch "$push_time") || exit 1
  since=$(date -u -d "@$head_epoch" +%FT%TZ) || exit 1
  mapfile -t check_names < <(rjq "$name" '.github.check_names // [] | .[]')
  # Read outside the loop's process substitution, which would hide a failed call as "no runs" and let the PR through.
  runs_out=$(retry_gh api --paginate "repos/$slug/commits/$head/check-runs?per_page=100" \
    --jq '.check_runs[] | [.name, .status, (.conclusion // ""), (.started_at // ""), (.completed_at // "")] | join("|")') ||
    die "cannot read the check runs of $head"
  while IFS='|' read -r rname rstatus rconc rstart rdone; do
    [[ -n $rname ]] || continue
    is_check=false
    for check_name in "${check_names[@]}"; do
      [[ $check_name != "$rname" ]] || is_check=true
    done
    $is_check || continue
    sort_key=${rstart:-9999}
    if [[ -z $run || $sort_key > $run_start ]]; then
      run="$rstatus|$rconc|$rdone"
      run_start=$sort_key
    fi
  done <<<"$runs_out"
  load_comments "$number"
  if [[ -z $run ]]; then
    age=$((now - head_epoch))
    if unavailable_hit "$name" "$since"; then
      cr_state=Unavailable cr_msg="$label posted that it is unavailable"
    elif ((age < start_s)); then
      cr_state=Pending cr_msg="no $label check on the head yet"
    else
      cr_state=NotStarted cr_msg="$label has no check on the head ${age}s after the push"
    fi
    return
  fi
  IFS='|' read -r rstatus rconc rdone <<<"$run"
  if [[ $rstatus != completed ]]; then
    if unavailable_hit "$name" "$since"; then
      cr_state=Unavailable cr_msg="$label posted that it is unavailable"
    else
      cr_state=Running cr_msg="the $label check is $rstatus"
    fi
    return
  fi
  if [[ -z $rdone ]]; then
    cr_state=Failed cr_msg="the $label check is completed ($rconc) but records no completion time"
    return
  fi
  done_epoch=$(epoch "$rdone") || exit 1
  # A cancelled or stale run can still have been followed by a review of the head, so it gets the done signal too.
  if [[ " $(rjq "$name" '(.github.done // []) | join(" ")') " == *" $rconc "* || $rconc == cancelled || $rconc == stale ]]; then
    if reviewed_head "$number" "$name" "$head"; then
      cr_state=Done
      return
    fi
    covered=$(summary_covered_commit)
    covers_head=false
    [[ -z $covered || ($head != "$covered"* && $covered != "$head"*) ]] || covers_head=true
    settled=false
    ((now < done_epoch + settle_s)) || settled=true
    if [[ $rconc == cancelled || $rconc == stale ]]; then
      if $covers_head && $settled; then
        cr_state=Done
        return
      fi
    elif [[ -n $covered ]] && ! $covers_head; then
      cr_state=Running cr_msg="$label's summary covers ${covered:0:7}, not the head ${head:0:7}"
      return
    elif $settled; then
      cr_state=Done
      return
    else
      cr_state=Running cr_msg="the $label check finished; waiting ${settle_s}s for a review that may still be coming"
      return
    fi
  fi
  if [[ " $(rjq "$name" '(.github.unavailable_conclusions // []) | join(" ")') " == *" $rconc "* ]]; then
    cr_state=Unavailable cr_msg="its check concluded $rconc"
  elif unavailable_hit "$name" "$since"; then
    cr_state=Unavailable cr_msg="$label posted that it is unavailable"
  else
    case $rconc in
    cancelled | stale)
      now=$(date +%s)
      age=$((now - done_epoch))
      ((age >= now - head_epoch)) || age=$((now - head_epoch))
      if ((age < start_s)); then
        cr_state=Pending cr_msg="the $label check was $rconc; a new run should replace it"
      else
        cr_state=Failed cr_msg="the $label check was $rconc and no new run replaced it"
      fi
      ;;
    action_required) cr_state=Failed cr_final=true cr_msg="the $label check needs owner action" ;;
    *) cr_state=Failed cr_msg="the $label check concluded $rconc" ;;
    esac
  fi
}

# A check_run reviewer's gate for one PR: waits (with --wait-review) while it is pending or running, asks once again after
# a failure, and records the problem or the note. The deadline is per reviewer, so a slow one cannot starve the next.
gate_check_run() {
  local name=$1 number=$2 label wait_s request started requested=false head announced=false
  label=$(rjq "$name" .label)
  wait_s=${MERGE_PRS_REVIEW_WAIT:-$(rjq "$name" '.github.wait_s // 1200')}
  request=$(rjq "$name" '.github.request // ""')
  started=$SECONDS
  while :; do
    head=$(gh pr view "$number" --json headRefOid --jq .headRefOid) || die "cannot read the head of #$number"
    eval_check_run "$name" "$number" "$head"
    # Once a wait has begun, every later read is reported, the last one too, so the end of the wait shows its final state.
    ! $announced || wait_note "#$number $label review" "$cr_state" "$((SECONDS - started))" "$wait_s"
    case $cr_state in
    Pending | Running)
      $wait_review || break
      $announced || echo "merge-prs: #$number waiting up to ${wait_s}s for the $label review: $cr_msg" >&2
      $announced || { wait_seen=$cr_state wait_beat=$SECONDS; }
      announced=true
      ;;
    Failed)
      if $requested; then
        :
      elif $wait_review && ! $cr_final && [[ -n $request ]] && { ! $check_only || $request_review; }; then
        echo "merge-prs: #$number's $label review failed ($cr_msg); requesting another and waiting up to ${wait_s}s" >&2
        gh pr comment "$number" --body "$request" >/dev/null || die "cannot request a $label review on #$number"
        requested=true
        started=$SECONDS
        continue
      else
        break
      fi
      ;;
    *) break ;;
    esac
    ((SECONDS - started < wait_s)) || break
    sleep "$review_poll_s"
  done
  case $cr_state in
  Done) ;;
  Unavailable | NotStarted) echo "note: #$number $cr_msg; not waiting for it" ;;
  Pending | Running)
    if $wait_review; then
      problems+=("#$number: $cr_msg after $((SECONDS - started))s; rerun with --wait-review once the $label review has finished")
    else
      problems+=("#$number: $cr_msg; wait for the $label review, or rerun with --wait-review")
    fi
    ;;
  Failed)
    if $cr_final; then
      problems+=("#$number: $cr_msg; resolve it on GitHub")
    else
      problems+=("#$number: $cr_msg; comment \"$request\" on the PR and wait for it")
    fi
    ;;
  esac
}

# A summary_comment reviewer (Codex) for one PR. Its summary comment holds a status and the reviewed commit, read by
# review_jq in the same query as the threads.
gate_summary_comment() {
  local name=$1 number=$2 info open status reviewed head waited reason rereview_why generated_skipped rerun_flags request push_time
  request=$(rjq "$name" '.github.request // "@codex review"')
  info=$(read_review "$number")
  IFS=$'\t' read -r open status reviewed head <<<"$info"
  waited=0
  if [[ $status == Running || $status == Pending ]] && $wait_review; then
    echo "merge-prs: waiting up to ${review_wait_s}s for #$number's Codex review" >&2
    poll_review "$number"
    echo "merge-prs: #$number's Codex review wait ended after ${waited}s (status: $status)" >&2
  fi
  # A summary that failed or reviewed nothing next to a usage-limit comment on this head is a reviewer that cannot run, not a failure.
  if [[ $status == Failed || $status == Unreviewed ]]; then
    load_comments "$number"
    push_time=$(head_push_time "$head") || exit 1
    if unavailable_hit "$name" "$push_time"; then
      echo "note: #$number Codex is unavailable (usage limit); not waiting for it. If no local review covered this head, run the Opus fallback review (review-fallback.md) before merging, and note the unavailable reviewer in the PR body."
      return
    fi
  fi
  if [[ $status == Failed ]] && $wait_review && { ! $check_only || $request_review; }; then
    echo "merge-prs: #$number's Codex review failed at $reviewed; requesting another and waiting up to ${review_wait_s}s" >&2
    gh pr comment "$number" --body "$request" >/dev/null || die "cannot request a Codex review on #$number"
    poll_review "$number" retry
  fi
  if [[ $status == Unreviewed ]]; then
    if $wait_review && { ! $check_only || $request_review; }; then
      echo "merge-prs: #$number has no Codex review (its summary records no commit); requesting one and waiting up to ${review_wait_s}s" >&2
      gh pr comment "$number" --body "$request" >/dev/null || die "cannot request a Codex review on #$number"
      poll_review "$number" head
      [[ $status != Unreviewed ]] ||
        problems+=("#$number: Codex has not reviewed the head ${head:0:7} after ${waited}s; rerun with --wait-review once it has")
    else
      rerun_flags="--wait-review"
      ! $check_only || rerun_flags="--check --wait-review --request-review"
      problems+=("#$number: Codex completed without a commit, so nothing was reviewed; comment @codex review, or rerun with $rerun_flags")
    fi
  fi
  # A fix that does what the review asked does not need another round; new work or new files after it do.
  if [[ $status == Completed && $head != "$reviewed"* ]]; then
    rereview_reason "$reviewed" "$head"
    reason=$rereview_why
    if [[ -z $reason ]]; then
      if $generated_skipped; then
        echo "note: #$number's Codex review covers $reviewed, not the head ${head:0:7}; the later commits are small changes to files it reviewed or touch generated paths"
      else
        echo "note: #$number's Codex review covers $reviewed, not the head ${head:0:7}; the later commits are small changes to files it reviewed"
      fi
    elif $wait_review && $request_review; then
      echo "merge-prs: #$number changed since Codex reviewed $reviewed ($reason); requesting a review and waiting up to ${review_wait_s}s" >&2
      gh pr comment "$number" --body "$request" >/dev/null || die "cannot request a Codex review on #$number"
      poll_review "$number" head
      [[ $status != Completed || $head == "$reviewed"* ]] ||
        problems+=("#$number: Codex has not reviewed the head ${head:0:7} after ${waited}s; rerun with --wait-review once it has")
    else
      # Past the small-fix limit a review is a material-fix decision, so it is never requested on --wait-review alone.
      rerun_flags="--wait-review --request-review"
      ! $check_only || rerun_flags="--check --wait-review --request-review"
      problems+=("#$number: commits since Codex reviewed $reviewed need their own review ($reason); rerun with $rerun_flags to request one and wait (a material fix), or with --skip-review-gate if the owner or the tier waives it (note the waiver in the PR)")
    fi
  fi
  case $status in
  Running)
    if ((waited)); then
      problems+=("#$number: the Codex review is still running after ${waited}s; rerun with --wait-review once it finishes")
    else
      problems+=("#$number: the Codex review is still running; wait for it to finish, or rerun with --wait-review")
    fi
    ;;
  Pending)
    if ((waited)); then
      problems+=("#$number: still no Codex review after ${waited}s; rerun with --wait-review once one has started")
    else
      problems+=("#$number: opened under ${review_start_s}s ago and Codex has not started on it; wait for its review, or rerun with --wait-review")
    fi
    ;;
  Failed) problems+=("#$number: the Codex review failed at $reviewed; comment \"$request\" on the PR and wait for it") ;;
  none) echo "note: #$number Codex has not started on it; not waiting for it" ;;
  esac
}

# A PR that is not based on the default branch or comes from a fork would merge somewhere this script does not follow up.
# A merged fork PR is refused too: local cleanup no longer knows forks and could delete a same-named local branch.
check_targets() {
  local pr info base state cross
  for pr in "${prs[@]}"; do
    info=$(gh pr view "$pr" --json baseRefName,state,isCrossRepository \
      --jq '[.baseRefName, .state, .isCrossRepository] | @tsv') || die "cannot read PR $pr"
    IFS=$'\t' read -r base state cross <<<"$info"
    [[ $state != OPEN || $base == "$default" ]] || die "#${pr#\#} is based on $base, not $default; merge-prs only merges PRs into $default"
    [[ $cross != true ]] || die "#${pr#\#} is from a fork; merge-prs only merges PRs from this repository"
  done
}

# Checks every PR before merging any, so a run never stops halfway through the list over a review it could have seen up front.
# Unresolved threads always block; --skip-review-gate drops only the reviewers' states. The waiver is for a reviewer
# that is down or slow, not for findings it already posted. Threads are read after the
# reviewers, since findings arrive while one is waited for.
check_reviews() {
  local pr number info open status reviewed head name gated_head mark attempts
  local -a problems=()
  ! $review_gate || resolve_gates
  for pr in "${prs[@]}"; do
    number=${pr#\#}
    # The reviewers are asked one after another, so a push in between would leave one of them on an older head; every
    # reviewer is asked again on the new head, and the merge is held to the head that passed.
    attempts=0
    while :; do
      gated_head=$(gh pr view "$number" --json headRefOid --jq .headRefOid) || die "cannot read the head of #$number"
      mark=${#problems[@]}
      for name in "${gating[@]}"; do
        case $(rjq "$name" .github.signal) in
        summary_comment)
          # Only Codex's summary format is parsed; reading another reviewer's as Codex's would let it pass unread.
          if [[ $name == codex ]]; then
            gate_summary_comment "$name" "$number"
          else
            problems+=("#$number: reviewer $name signals by summary_comment, a format this script reads only for codex")
          fi
          ;;
        check_run) gate_check_run "$name" "$number" ;;
        esac
      done
      [[ $(gh pr view "$number" --json headRefOid --jq .headRefOid) == "$gated_head" ]] && break
      problems=("${problems[@]:0:mark}")
      ((++attempts < 3)) || die "#$number: the head keeps changing while the reviewers are checked; rerun when the pushes stop"
      echo "merge-prs: #$number's head moved while its reviewers were checked; checking them again on the new head" >&2
    done
    gated_heads[$number]=$gated_head
    info=$(read_review "$number")
    IFS=$'\t' read -r open status reviewed head <<<"$info"
    ((open == 0)) || problems+=("#$number: $open unresolved review thread(s); answer and resolve them")
  done
  ((${#problems[@]} == 0)) && return 0
  if $check_only; then
    die "not ready:"$'\n'"$(printf '  %s\n' "${problems[@]}")"
  fi
  if $review_gate; then
    die "not merging:"$'\n'"$(printf '  %s\n' "${problems[@]}")"$'\n'"Rerun with --skip-review-gate only if the owner waived the reviewers; unresolved threads still block."
  fi
  die "not merging:"$'\n'"$(printf '  %s\n' "${problems[@]}")"
}

tmp_root=""
rebased_oid=""
merged_oid=""
updated_oid=""
wait_s=${MERGE_PRS_WAIT:-600}
poll_s=${MERGE_PRS_POLL:-10}
known_heads=()
# Head commits this run force-pushed, by branch. GitHub can keep reporting the old head for a moment after a push, so
# merging a PR rebased earlier in the run waits for this commit instead of trusting the first head GitHub reports.
declare -A pushed_heads=()
# The head each PR had when its reviewers passed. A head this run did not push must still be that one at merge time.
declare -A gated_heads=()
remove_tmp() {
  [[ -n $tmp_root ]] || return 0
  git worktree remove --force "$tmp_root/wt" >/dev/null 2>&1 || true
  rm -rf "$tmp_root"
  git worktree prune
  tmp_root=""
}
trap remove_tmp EXIT

fetch() {
  git fetch -q --prune origin || die "git fetch origin failed"
}

# A local branch is safe to drop when all its commits came from PR heads seen before this run rewrote them.
clean_local() {
  local pr=$1 head=$2 head_oid=$3 wt
  git worktree prune
  if git show-ref --verify -q "refs/heads/$head"; then
    local extra
    # A failed rev-list (a head commit missing locally) must keep the branch, not read as "no extra commits".
    if ! extra=$(git rev-list -n 1 "refs/heads/$head" --not "$head_oid" "${known_heads[@]}" 2>/dev/null); then
      echo "kept $head: cannot compare its commits with PR #$pr"
      return
    fi
    if [[ -n $extra ]]; then
      echo "kept $head: local commits not in PR #$pr"
      return
    fi
  fi
  wt=$(git worktree list --porcelain | awk -v line="branch refs/heads/$head" '/^worktree /{p=substr($0, 10)} !found && $0 == line {print p; found = 1}')
  if [[ $wt == "$main_dir" ]]; then
    if [[ -n $(git -C "$main_dir" status --porcelain --untracked-files=no) ]]; then
      echo "kept branch $head: checked out in the main checkout $wt, which has uncommitted changes"
      return
    fi
    # The PR is already merged here, so a failed switch (say, the default branch held by another worktree)
    # must not abort the PRs still queued in this run.
    local switch_err
    if ! switch_err=$(git -C "$main_dir" switch -q "$default" 2>&1); then
      echo "kept branch $head: the main checkout $wt could not switch to $default: ${switch_err##*$'\n'}"
      return
    fi
    echo "switched $main_dir to $default"
    wt=""
  fi
  if [[ -n $wt ]]; then
    if [[ -n $(git -C "$wt" status --porcelain) ]]; then
      echo "skipped dirty worktree $wt"
      return
    fi
    git worktree remove "$wt" || die "cannot remove worktree $wt"
    echo "removed worktree $wt"
  fi
  if git show-ref --verify -q "refs/heads/$head"; then
    git branch -q -D "$head"
    echo "deleted branch $head"
  fi
  git worktree prune
}

# A suffix that marks another attempt at the same work: feat/x-final2, feat/x-pr2b, feat/x-retry2. No -v2 and no bare
# -retry: repos use names like release-v2 for branches that are not attempts.
attempt_suffix='-(final[0-9]*|pr[0-9]+[a-z]?|retry[0-9]+)'

# Remote branches that are other attempts at the merged head's work: its stem (the head less one attempt suffix) plus one
# attempt suffix, and the stem itself when the head had a suffix (the first attempt). A shared word prefix does not
# count: feat/foo-bar is not a sibling of feat/foo. A head with no suffix is its own stem, so it has no bare-stem sibling.
sibling_branches() {
  local head=$1 stem=$1 ref branch rest
  [[ ! $head =~ ^(.+)${attempt_suffix}$ ]] || stem=${BASH_REMATCH[1]}
  while IFS= read -r ref; do
    branch=${ref#refs/remotes/origin/}
    [[ $branch != "$head" && $branch != "$default" && $branch != HEAD ]] || continue
    if [[ $branch == "$stem" ]]; then
      printf '%s\n' "$branch"
    elif [[ $branch == "$stem-"* ]]; then
      rest=${branch#"$stem"}
      [[ ! $rest =~ ^${attempt_suffix}$ ]] || printf '%s\n' "$branch"
    fi
  done < <(git for-each-ref --format='%(refname)' refs/remotes/origin/)
}

# Whether every file the sibling changed since it left the default branch has the default branch's content there, so
# deleting it loses nothing. Content, not ancestry: a rebase or squash merge gives the same change new commits. All
# sides are commit ids the caller read once, so a fetch during the run cannot swap what is checked from what is
# deleted. A sibling with no changes of its own before the merge (a pointer branch, a retry before any work) is kept.
# Its changes are the files it changed from two bases: the default branch before the merge, since a merge commit makes
# a copy of the merged head an ancestor, which reads as no changes from the current base; and the current base, since
# from the older one a file the sibling set back to its old content reads as unchanged, though the merge changed it.
# Sets sibling_why when it does not hold. A git failure counts as "not merged".
sibling_merged() {
  local default_oid=$1 before_oid=$2 oid=$3 base base_now differs changed changed_now file
  local -A differs_set=()
  sibling_why=""
  if ! base=$(git merge-base "$before_oid" "$oid" 2>/dev/null) || ! base_now=$(git merge-base "$default_oid" "$oid" 2>/dev/null); then
    sibling_why="it shares no history with $default"
    return 1
  fi
  # quotePath gives the lists the same quoting, so an odd file name cannot split into two lines. A diff.ignoreSubmodules
  # setting would hide a gitlink change, so it is overridden.
  if ! differs=$(git -c core.quotePath=true diff --name-only --no-renames --ignore-submodules=none "$default_oid" "$oid" --) ||
    ! changed=$(git -c core.quotePath=true diff --name-only --no-renames --ignore-submodules=none "$base" "$oid" --) ||
    ! changed_now=$(git -c core.quotePath=true diff --name-only --no-renames --ignore-submodules=none "$base_now" "$oid" --); then
    sibling_why="cannot compare it with $default"
    return 1
  fi
  if [[ -z $changed ]]; then
    sibling_why="it has no changes of its own"
    return 1
  fi
  while IFS= read -r file; do
    [[ -z $file ]] || differs_set[$file]=1
  done <<<"$differs"
  while IFS= read -r file; do
    if [[ -n $file && -n ${differs_set[$file]-} ]]; then
      sibling_why="its $file differs from $default"
      return 1
    fi
  done <<<"$changed"$'\n'"$changed_now"
}

# The local branch's tip when it holds no commits beyond the checked origin commit; fails otherwise.
local_tip_within() {
  local branch=$1 oid=$2 tip extra
  tip=$(git rev-parse -q --verify "refs/heads/$branch") || return 1
  extra=$(git rev-list -n 1 "$tip" --not "$oid" 2>/dev/null) && [[ -z $extra ]] && printf '%s\n' "$tip"
}

# Deletes one merged sibling on origin, leased to the commit the content check saw, then its local branch and worktree
# by clean_local's rules: a dirty worktree, or local commits beyond that commit, keep everything. The local side is
# checked again after the remote delete, so a commit made meanwhile keeps the local branch.
clean_sibling() {
  local branch=$1 oid=$2 wt err tip=""
  if git show-ref --verify -q "refs/heads/$branch" && ! tip=$(local_tip_within "$branch" "$oid"); then
    echo "kept sibling $branch: local commits not on origin/$branch"
    return
  fi
  git worktree prune
  wt=$(git worktree list --porcelain | awk -v line="branch refs/heads/$branch" '/^worktree /{p=substr($0, 10)} !found && $0 == line {print p; found = 1}')
  if [[ $wt == "$main_dir" ]]; then
    if [[ -n $(git -C "$main_dir" status --porcelain --untracked-files=no) ]]; then
      echo "kept sibling $branch: checked out in the main checkout $wt, which has uncommitted changes"
      return
    fi
  elif [[ -n $wt && -n $(git -C "$wt" status --porcelain) ]]; then
    echo "kept sibling $branch: skipped dirty worktree $wt"
    return
  fi
  if ! err=$(git push -q --force-with-lease="refs/heads/$branch:$oid" origin ":refs/heads/$branch" 2>&1); then
    echo "kept sibling $branch: cannot delete it on origin: ${err##*$'\n'}"
    return
  fi
  echo "deleted sibling branch $branch on origin (its changes are on $default)"
  [[ -n $tip ]] || return 0
  if [[ $(local_tip_within "$branch" "$oid") != "$tip" ]]; then
    echo "kept local branch $branch: it moved during the delete on origin"
    return
  fi
  if [[ $wt == "$main_dir" ]]; then
    if ! err=$(git -C "$main_dir" switch -q "$default" 2>&1); then
      echo "kept local branch $branch: the main checkout $wt could not switch to $default: ${err##*$'\n'}"
      return
    fi
    echo "switched $main_dir to $default"
  elif [[ -n $wt ]]; then
    if ! git worktree remove "$wt"; then
      echo "kept local branch $branch: cannot remove worktree $wt"
      return
    fi
    echo "removed worktree $wt"
  fi
  # Deleted only if still at the checked tip.
  if git update-ref -d "refs/heads/$branch" "$tip" 2>/dev/null; then
    echo "deleted branch $branch"
  else
    echo "kept local branch $branch: it moved during the cleanup"
  fi
  git worktree prune
}

# Open PRs with the branch as head or as base: deleting a stacked PR's base closes that PR. Fails when gh cannot say.
open_prs_on() {
  local branch=$1 side count total=0
  for side in head base; do
    count=$(retry_gh pr list --repo "$slug" --state open "--$side" "$branch" --json number --jq length) || return 1
    [[ $count =~ ^[0-9]+$ ]] || return 1
    total=$((total + count))
  done
  echo "$total"
}

# After a merge, deletes the merged head's siblings whose changes are all on the default branch. A sibling with an open
# PR is kept, and when gh cannot say, every sibling is: the open-PR reads all finish before the first delete.
clean_siblings_of() {
  local head=$1 before_oid=${2-} branch oid default_oid open i
  local -a merged=() merged_oids=() closed=() closed_oids=()
  default_oid=$(git rev-parse -q --verify "refs/remotes/origin/$default^{commit}") || {
    echo "kept every sibling of $head: cannot read origin/$default"
    return 0
  }
  while IFS= read -r branch; do
    [[ -n $branch ]] || continue
    # Fully qualified: a local branch named origin/<branch> would win over the remote-tracking ref.
    oid=$(git rev-parse -q --verify "refs/remotes/origin/$branch^{commit}") || continue
    if sibling_merged "$default_oid" "${before_oid:-$default_oid}" "$oid"; then
      merged+=("$branch")
      merged_oids+=("$oid")
    else
      echo "kept sibling $branch: $sibling_why"
    fi
  done < <(sibling_branches "$head")
  for i in "${!merged[@]}"; do
    if ! open=$(open_prs_on "${merged[i]}"); then
      echo "kept every sibling of $head: cannot read their open PRs"
      return 0
    fi
    if ((open)); then
      echo "kept sibling ${merged[i]}: it has an open PR"
      continue
    fi
    closed+=("${merged[i]}")
    closed_oids+=("${merged_oids[i]}")
  done
  for i in "${!closed[@]}"; do
    clean_sibling "${closed[i]}" "${closed_oids[i]}"
  done
}

# GitHub recomputes mergeability lazily after a push; merging before it settles fails with "Head branch was modified".
# Prints UNKNOWN unless GitHub reports the expected head with a settled state, since it can report the old head's state.
mergeable_wait_s=${MERGE_PRS_MERGEABLE_WAIT:-60}
await_mergeable() {
  local pr=$1 oid=$2 info="" deadline=$((SECONDS + mergeable_wait_s))
  while :; do
    info=$(gh pr view "$pr" --json headRefOid,mergeable --jq '[.headRefOid, .mergeable] | @tsv') ||
      die "cannot read the mergeability of $pr"
    [[ $info == "$oid"$'\t'@(MERGEABLE|CONFLICTING) ]] && break
    ((SECONDS < deadline)) || break
    sleep 2
  done
  [[ $info == "$oid"$'\t'@(MERGEABLE|CONFLICTING) ]] || info="$oid"$'\t'UNKNOWN
  printf '%s\n' "${info#*$'\t'}"
}

# Rebases the detached worktree's HEAD (at $old) onto origin/$base. With a pre-merge step, commits touching only generated
# paths are dropped first, since the step rebuilds that output and the old build would only conflict with the base's.
rebase_dropping_generated() {
  local old=$1 base=$2 commit file generated
  local -a prefixes=() skip=() files=()
  [[ -x $main_dir/.claude/pre-merge ]] && mapfile -t prefixes < <(generated_prefixes)
  for commit in $(git rev-list --reverse --no-merges "origin/$base..$old"); do
    ((${#prefixes[@]})) || break
    mapfile -t files < <(git diff-tree --root --no-commit-id --name-only -r "$commit")
    generated=${#files[@]}
    for file in "${files[@]}"; do
      under_prefix "$file" "${prefixes[@]}" || generated=0
    done
    ((generated == 0)) || skip+=("$commit")
  done
  generated_dropped=${#skip[@]}
  if ((${#skip[@]} == 0)); then
    git -C "$tmp_root/wt" rebase -q "origin/$base" >/dev/null 2>&1
  elif ((${#skip[@]} == $(git rev-list --count --no-merges "origin/$base..$old"))); then
    git -C "$tmp_root/wt" checkout -q --detach "origin/$base"
  else
    # Full ids in the todo list, so the filter cannot match a shorter abbreviation of another commit.
    GIT_SEQUENCE_EDITOR="sed -i -E '/^(pick|p) ($(IFS='|' && echo "${skip[*]}")) /d'" \
      git -c core.abbrev=40 -C "$tmp_root/wt" rebase -q -i "origin/$base" >/dev/null 2>&1
  fi
}

# Rebases a PR head onto origin/$base and force-pushes it, recording the new head in rebased_oid. With require_generated,
# a rebase that drops no generated-only commit means a real conflict, which stays with the owner.
rebase_head() {
  local pr=$1 head=$2 old=$3 base=$4 require_generated=$5 before after generated_dropped=0 msg
  tmp_root=$(mktemp -d "${TMPDIR:-/tmp}/merge-prs.XXXXXX")
  git worktree add -q --detach "$tmp_root/wt" "$old" || die "cannot create a worktree for $head"
  before=$(git rev-list --count "origin/$base..$old")
  if ! rebase_dropping_generated "$old" "$base"; then
    git -C "$tmp_root/wt" rebase --abort >/dev/null 2>&1 || true
    remove_tmp
    die "#$pr conflicts with $base; rebase $head onto origin/$base by hand, then rerun for the remaining PRs"
  fi
  after=$(git -C "$tmp_root/wt" rev-list --count "origin/$base..HEAD")
  if $require_generated && ((generated_dropped == 0)); then
    remove_tmp
    die "#$pr conflicts with $base and carries no generated-only commits to drop; resolve it by hand, then rerun for the remaining PRs"
  fi
  rebased_oid=$(git -C "$tmp_root/wt" rev-parse HEAD)
  git -C "$tmp_root/wt" push -q --force-with-lease="$head:$old" origin "HEAD:refs/heads/$head" ||
    die "cannot push the rebased $head"
  pushed_heads[$head]=$rebased_oid
  known_heads+=("$rebased_oid")
  remove_tmp
  msg="#$pr rebased onto $base"
  if ((before - after - generated_dropped)); then
    msg+=", dropping $((before - after - generated_dropped)) commit(s) already merged there"
    ((generated_dropped == 0)) || msg+=" and $generated_dropped generated-only commit(s) the pre-merge step rebuilds"
  elif ((generated_dropped)); then
    msg+=", dropping $generated_dropped generated-only commit(s) the pre-merge step rebuilds"
  fi
  echo "$msg"
}

# Squash and merge need no linear head, and fleet sessions cannot force-push, so the head is brought up to date by merging
# origin/$base into it and pushing without force: a head that moved meanwhile makes the push fail instead of losing a
# commit. Sets merged_oid. With a pre-merge step, a conflict only in generated paths takes the base's side of them (the
# step rebuilds them), as the rebase drops a generated-only commit; any other conflict stays with the owner.
merge_base_into_head() {
  local pr=$1 head=$2 old=$3 base=$4 err file wt conflicted
  local -a prefixes=() files=()
  tmp_root=$(mktemp -d "${TMPDIR:-/tmp}/merge-prs.XXXXXX")
  wt=$tmp_root/wt
  git worktree add -q --detach "$wt" "$old" || die "cannot create a worktree for $head"
  if ! err=$(git -C "$wt" merge -q --no-edit "origin/$base" 2>&1); then
    conflicted=$(git -C "$wt" ls-files -u)
    if [[ -z $conflicted ]]; then
      git -C "$wt" merge --abort >/dev/null 2>&1 || true
      remove_tmp
      die "cannot merge origin/$base into $head for #$pr: $err"
    fi
    [[ -x $main_dir/.claude/pre-merge ]] && mapfile -t prefixes < <(generated_prefixes)
    mapfile -t files < <(git -C "$wt" diff --name-only --diff-filter=U)
    for file in "${files[@]}"; do
      if ((${#prefixes[@]} == 0)) || ! within_path "$file" "${prefixes[@]}"; then
        git -C "$wt" merge --abort >/dev/null 2>&1 || true
        remove_tmp
        die "#$pr conflicts with $base; merge origin/$base into $head by hand, then rerun for #$pr and the PRs after it"
      fi
    done
    for file in "${files[@]}"; do
      git -C "$wt" checkout -q --theirs -- "$file" 2>/dev/null || git -C "$wt" rm -q -- "$file" >/dev/null 2>&1
      git -C "$wt" add -- "$file" >/dev/null 2>&1 || true
    done
    err=$(git -C "$wt" commit -q --no-edit 2>&1) || {
      git -C "$wt" merge --abort >/dev/null 2>&1 || true
      remove_tmp
      die "cannot finish the merge of origin/$base into $head for #$pr: $err"
    }
  fi
  merged_oid=$(git -C "$wt" rev-parse HEAD)
  git -C "$wt" push -q origin "HEAD:refs/heads/$head" || {
    remove_tmp
    die "cannot push the merge of $base into $head (it moved?); rerun for #$pr and the PRs after it"
  }
  pushed_heads[$head]=$merged_oid
  known_heads+=("$merged_oid")
  remove_tmp
  echo "#$pr merged $base into $head"
}

# Brings a PR head up to date with its base the way the merge method allows: a rebase and force-push for rebase, a merge
# of the base and a plain push for squash and merge. Sets updated_oid.
update_head() {
  local pr=$1 head=$2 old=$3 base=$4 require_generated=$5
  if [[ $method == rebase ]]; then
    rebase_head "$pr" "$head" "$old" "$base" "$require_generated"
    updated_oid=$rebased_oid
  else
    merge_base_into_head "$pr" "$head" "$old" "$base"
    updated_oid=$merged_oid
  fi
}

pr_state() {
  gh pr view "$1" --json state --jq .state || die "cannot read the state of $1"
}

not_merged() {
  die "#$1 is $2, not MERGED, after waiting ${wait_s}s; stopping"
}

# The default branch's commit from before a PR's merge commit (its first parent), or nothing when the PR did not merge by
# a merge commit or that commit is not on the default branch. With nothing, the sibling cleanup measures from the
# current default branch, which keeps a copy of the head rather than deleting it.
default_before_merge() {
  local merge_oid parents
  local -a ids=()
  merge_oid=$(gh pr view "$1" --json mergeCommit --jq '.mergeCommit.oid // ""' 2>/dev/null) || return 0
  [[ -n $merge_oid ]] || return 0
  git merge-base --is-ancestor "$merge_oid" "refs/remotes/origin/$default" 2>/dev/null || return 0
  parents=$(git rev-list --parents -n 1 "$merge_oid" 2>/dev/null) || return 0
  read -ra ids <<<"$parents"
  ((${#ids[@]} > 2)) || return 0
  printf '%s\n' "${ids[1]}"
}

# An interrupted earlier run already merged it; finish its local cleanup. Everything here needs the PR's head commit
# locally: without it the branch cannot be shown to hold nothing the PR lacks, so it is kept.
merge_pr_already_merged() {
  local pr=$1 head=$2 head_oid=$3
  echo "#$pr already merged"
  fetch
  # The content check needs only origin, so the siblings are cleaned even when the head is not available locally.
  $keep_branch || ! $clean_siblings || clean_siblings_of "$head" "$(default_before_merge "$pr")"
  if ! git cat-file -e "$head_oid^{commit}" 2>/dev/null; then
    echo "kept $head: the head of #$pr ($head_oid) is not available locally, so its local commits cannot be checked"
    return 0
  fi
  known_heads+=("$head_oid")
  $keep_branch || clean_local "$pr" "$head" "$head_oid"
}

# Runs the repo's .claude/pre-merge on a detached checkout of the PR head, so build output it commits lands in the PR and
# is merged with it. Sets head_oid to the head to merge: the script's commit, pushed and seen by GitHub, if it made one.
# The gate has already run by now, so a commit made here is never held to it. Not run by --check.
run_pre_merge() {
  local pr=$1 head=$2 base=$3 hook new_oid pre_merge_oid=$head_oid
  hook=$main_dir/.claude/pre-merge
  [[ -x $hook ]] || return 0
  # Output built on a head that is behind its base would conflict with what the base already built.
  if ! git merge-base --is-ancestor "origin/$base" "$head_oid"; then
    update_head "$pr" "$head" "$head_oid" "$base" false
    head_oid=$updated_oid
    pre_merge_oid=$head_oid
    [[ $(await_mergeable "$pr" "$head_oid") != UNKNOWN ]] ||
      die "GitHub has not caught up with the $([[ $method == rebase ]] && echo rebased || echo updated) $head on #$pr; rerun for #$pr and the PRs after it"
  fi
  tmp_root=$(mktemp -d "${TMPDIR:-/tmp}/merge-prs.XXXXXX")
  git worktree add -q --detach "$tmp_root/wt" "$head_oid" || die "cannot create a worktree for $head"
  echo "merge-prs: pre-merge #$pr"
  # The hook runs without the merge lock's descriptor: a hook that outlives a killed run must not keep the lock held.
  if ! (cd "$tmp_root/wt" && exec {lock_fd}>&- && MERGE_PRS_PR=$pr MERGE_PRS_BRANCH=$head MERGE_PRS_BASE=$base MERGE_PRS_REPO_ROOT=$main_dir "$hook"); then
    remove_tmp
    die "the pre-merge step failed on #$pr; fix it and rerun for #$pr and the PRs after it"
  fi
  if [[ -n $(git -C "$tmp_root/wt" status --porcelain) ]]; then
    echo "warning: the pre-merge step left uncommitted changes on #$pr; they are not merged"
  fi
  new_oid=$(git -C "$tmp_root/wt" rev-parse HEAD)
  if [[ $new_oid != "$head_oid" ]]; then
    git -C "$tmp_root/wt" push -q origin "HEAD:refs/heads/$head" || {
      remove_tmp
      die "cannot push the pre-merge commits to $head"
    }
    pushed_heads[$head]=$new_oid
    known_heads+=("$new_oid")
    head_oid=$new_oid
    echo "#$pr pre-merge committed ${new_oid:0:7}"
  fi
  remove_tmp
  [[ $new_oid != "$pre_merge_oid" ]] || return 0
  # GitHub reports the old head, and an unknown mergeable state, for a moment after a push.
  case $(await_mergeable "$pr" "$head_oid") in
  MERGEABLE) ;;
  CONFLICTING) die "the pre-merge commit ${head_oid:0:7} on #$pr conflicts with $base; $([[ $method == rebase ]] && echo rebase || echo merge) $([[ $method == rebase ]] && echo "$head onto origin/$base" || echo "origin/$base into $head") by hand, rerun its pre-merge step, then rerun for #$pr and the PRs after it" ;;
  *) die "GitHub has not caught up with the pre-merge commit $head_oid on #$pr; rerun for #$pr and the PRs after it" ;;
  esac
}

merge_pr() {
  local pr=$1 info head base state head_oid default_before
  info=$(gh pr view "$pr" --json headRefName,headRefOid,baseRefName,state \
    --jq '[.headRefName, .headRefOid, .baseRefName, .state] | @tsv') || die "cannot read PR $pr"
  IFS=$'\t' read -r head head_oid base state <<<"$info"
  if [[ $state == MERGED ]]; then
    merge_pr_already_merged "$pr" "$head" "$head_oid"
    return 0
  fi
  [[ $state == OPEN ]] || die "PR $pr is $state"
  # A retarget after check_targets (during the review wait or an earlier merge) would otherwise merge it into the new base.
  [[ $base == "$default" ]] || die "#${pr#\#} was retargeted to $base, not $default; merge-prs only merges PRs into $default"
  if [[ -z ${pushed_heads[$head]:-} && -n ${gated_heads[${pr#\#}]:-} && $head_oid != "${gated_heads[${pr#\#}]}" ]]; then
    die "PR $pr was pushed to (${head_oid:0:7}) after its reviewers passed on ${gated_heads[${pr#\#}]:0:7}; rerun to check the new head"
  fi
  head_oid=${pushed_heads[$head]:-$head_oid}

  fetch
  known_heads+=("$head_oid")
  git cat-file -e "$head_oid^{commit}" 2>/dev/null || die "PR $pr head $head_oid is not on origin/$head"
  # The sibling cleanup measures each sibling's own changes from here.
  default_before=$(git rev-parse -q --verify "refs/remotes/origin/$default^{commit}") || default_before=""

  # A stale build commit makes the PR conflict with the base's newer build; rebasing without it, then rebuilding, fixes that.
  if [[ $(await_mergeable "$pr" "$head_oid") == CONFLICTING ]]; then
    update_head "$pr" "$head" "$head_oid" "$base" true
    head_oid=$updated_oid
    known_heads+=("$head_oid")
    await_mergeable "$pr" "$head_oid" >/dev/null
  fi

  run_pre_merge "$pr" "$head" "$base"

  local merge_args=("--$method" --repo "$slug" --match-head-commit "$head_oid")
  $keep_branch || merge_args+=(--delete-branch)
  gh pr merge "$pr" "${merge_args[@]}" >/dev/null || die "merge of $pr failed"
  state=$(pr_state "$pr")
  if [[ $state == OPEN ]]; then
    echo "waiting for #$pr to merge (queued)"
    local deadline=$((SECONDS + wait_s))
    while [[ $state == OPEN ]] && ((SECONDS < deadline)); do
      sleep "$poll_s"
      state=$(pr_state "$pr")
    done
  fi
  [[ $state == MERGED ]] || not_merged "$pr" "$state"
  echo "$pr merged ($method)"

  fetch
  ! $keep_branch || return 0
  clean_local "$pr" "$head" "$head_oid"
  ! $clean_siblings || clean_siblings_of "$head" "$default_before"
}

check_targets

if $check_only; then
  check_reviews
  if $review_gate; then
    echo "ready: no unresolved review threads and no gating reviewer running or failed"
  else
    echo "ready: no unresolved review threads (reviewer states skipped)"
  fi
  exit 0
fi

check_reviews

# Once the lock is held, git and gh run without its descriptor: a detached child they leave behind (git's auto-gc) would
# otherwise keep the lock after this script ends.
lock_fd=""
git() { if [[ -n $lock_fd ]]; then command git "$@" {lock_fd}>&-; else command git "$@"; fi; }
gh() { if [[ -n $lock_fd ]]; then command gh "$@" {lock_fd}>&-; else command gh "$@"; fi; }

# One merge run at a time per repo: two runs would race the rebase force-pushes, the pre-merge commits and the local
# cleanup. It is a different file from any caller's own lock (a wrapper may hold its own while it calls this script), so a
# nested call cannot deadlock. The kernel drops the lock when this process ends, so every exit path and signal frees it,
# and no child holds it open.
waited_for_lock=false
lock_wait_s=${MERGE_PRS_LOCK_WAIT:-900}
[[ $lock_wait_s =~ ^[0-9]+$ ]] || die "MERGE_PRS_LOCK_WAIT must be a number of seconds, not $lock_wait_s"
lock_file=$(git rev-parse --path-format=absolute --git-common-dir)/merge-prs.lock
exec {lock_fd}>>"$lock_file" || die "cannot open the lock file $lock_file"
if ! flock -n "$lock_fd"; then
  waited_for_lock=true
  echo "merge-prs: waiting for the merge lock held by: $(head -n 1 "$lock_file" 2>/dev/null || true)" >&2
  flock -w "$lock_wait_s" "$lock_fd" ||
    die "gave up after ${lock_wait_s}s waiting for the merge lock $lock_file held by: $(head -n 1 "$lock_file" 2>/dev/null || true)"
fi
printf 'pid %s on %s, merging %s\n' "$$" "$HOSTNAME" "${prs[*]}" >"$lock_file"
# The first check ran before the wait; threads and reviewer states can have changed since, and the head gate follows
# the head this second check saw.
# It only reads: waiting or requesting a review here would hold the lock for up to 20 minutes per reviewer.
if $waited_for_lock; then
  wait_review=false
  request_review=false
  # A reviewer can have installed itself during the wait, so the discovery the first gate cached is read again.
  reset_discovery
  check_reviews
fi

for pr in "${prs[@]}"; do
  merge_pr "$pr"
done

branch=$(git -C "$main_dir" branch --show-current)
if [[ $branch != "$default" ]]; then
  echo "skipped pull: $main_dir is on ${branch:-a detached HEAD}, not $default"
elif [[ -n $(git -C "$main_dir" status --porcelain --untracked-files=no) ]]; then
  echo "skipped pull: $main_dir has uncommitted changes"
else
  git -C "$main_dir" pull -q --ff-only || die "git pull --ff-only failed in $main_dir"
  echo "pulled $main_dir"
fi
