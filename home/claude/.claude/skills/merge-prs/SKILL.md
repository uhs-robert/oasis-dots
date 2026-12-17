---
name: merge-prs
description: Merge approved GitHub PRs into the default branch in order, then remove their clean local worktrees and branches and fast-forward the main checkout. Use in any repo once the owner has approved merging.
---

# Merge PRs

Merge only after the owner has approved it. Run it from anywhere inside the repo, with the PRs in merge order:

```bash
~/.claude/skills/merge-prs/merge-prs.sh [options] <pr>...
~/.claude/skills/merge-prs/merge-prs.sh --check [options] <pr>...   # only the review gate, merges nothing
```

The script checks every PR, merges them one by one, and cleans up worktrees and branches itself. It stops at the first problem and says why. Fix that, then rerun with the PRs that are left. `merge-prs.sh --help` explains the options, the review gate, conflicts, repo hooks and cleanup, so read it when a message isn't clear.

## Rules

- Run `--check` before you tell the owner a PR is ready.
- If the gate says a reviewer is still running, rerun with `--wait-review`. If it says a later change needs its own review, add `--request-review` as well.
- Use `--skip-review-gate` only when the owner or the piece's review tier waived the reviewers, and note that in the PR. Unresolved threads still block.
- If the script refuses because the repo merges through its own tool, use that tool. Never bypass the refusal.
- Never chain cleanup (`git branch -D`, `git push origin --delete`) after the script, and never put the script before `;` or a `| tail`, which hides its exit code. A failed merge followed by a remote branch delete closes the PR for good.
- Tell the owner about each `note:` and each output line that needs them: skipped worktrees, a skipped pull, kept branches.

## Review threads

Reply and resolve with `~/.claude/skills/merge-prs/resolve-thread.sh <PRRT_id> "<reply>"` (`-` reads the reply from stdin). `--list <pr>` shows the unresolved threads. Run it bare, with no `VAR=x` prefix, or the allow rule no longer matches. A hook denies the raw `gh api graphql` mutations.

## What is left

As the last step, and whenever the owner asks what is left, run `~/.claude/skills/merge-prs/status.sh`. Its own checks only read: open PRs, other worktrees, unmerged branches, untracked files and the main checkout. It also runs the repo's executable `.claude/status.d/*.sh` scripts, which can do more than read.

After changing `merge-prs.sh`, run `tests/run.sh`.
