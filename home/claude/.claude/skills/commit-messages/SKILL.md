---
name: commit-messages
description: >-
  Write git commit messages with a Conventional Commits subject and a short body that explains why. Use when creating commits, drafting commit messages, or when the user asks for help writing a commit message.
---

# Commit Messages

The diff shows what changed. The message tells the story of why, the way you'd explain it to a colleague who wasn't there: how things stood, what went wrong, and what you decided to do about it.

If the commit changes code and the `hierarchical-documentation` pass hasn't run on it yet, run that first. Its notes are raw material for the body, not text to paste.

## Subject

`type(scope): imperative summary`

- Types: `feat`, `fix`, `refactor`, `perf`, `docs`, `test`, `chore`, `build`, `ci`, `style`, `revert`. Pick by intent, not by which files changed. Use scope names the repo's history already uses.
- Aim for 50 characters, 72 at most. Lowercase after the colon, no trailing period.
- Breaking change: `!` before the colon, plus a `BREAKING CHANGE:` footer that says how to migrate.

## Body

Skip it when the subject says everything. Otherwise aim for under 150 words, and go longer only for a redesign or a bug that took real investigation.

Tell it in this order, each part leading into the next:

1. How it worked before, in enough detail that someone reading a year from now can follow.
2. What was wrong or missing, who hit it, and the mechanism behind it.
3. The approach, and why this one over the obvious alternative.
4. Only if it matters: something you discovered along the way, what is deliberately left out or comes next, what a later developer has to do differently, and how you checked anything the tests can't show.

When an earlier commit caused the bug, trace the chain: what that commit set out to do, what it broke, and how this one settles it. Cite the SHAs.

- Write in the first person, in connected sentences. Never hard-wrap a paragraph. Put identifiers in backticks.
- Don't walk through files or list every edge case. A trap that belongs to the code goes in a comment beside it.
- Reference only things that last: commits, issues, PRs, documentation. Plan docs, review rounds and phase labels mean nothing later.

Footers go last, one per line: `Closes #42`, `Refs: PROJ-123`. Ticket ids never go in the subject.

## Examples

```
test(contacts): fix flaky contact search spec

The spec fails now and then because the generated names for the "match" and "non-match" contacts can overlap. I hard-coded both names in this test.

Refs: PROJ-456
```

```
fix(cleanup): stop selecting active records for deletion

The cleanup job used to skip archived records, so they piled up. In abc1234 I removed the default scope to include them, but that scope also kept active records out, and the job began to pick those up too. This commit selects archived records by name instead of relying on the scope, and the new tests cover both directions.
```

```
feat(api)!: rename /v1/orders to /v1/checkout

The orders endpoint now handles payment as well as the cart, and the old name kept sending integrators to the wrong docs. I left a 410 response on the old route, so clients that haven't moved fail loudly instead of posting to nothing.

BREAKING CHANGE: clients on /v1/orders must move to /v1/checkout.
```
