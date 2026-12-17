---
name: work-report
description: Write a report of finished development work that goes to the client with their billing and doubles as internal notes, from GitHub pull requests or from the commits of a session or timeframe. Use when the user asks for a session, activity, commit or PR report, including a report for only part of a PR's work (e.g. "just today's work").
argument-hint: "[<pr-number-or-url>... | <timeframe>] [description] [--split <date>[,<date>...]] [--since <date>] [--until <date>]"
arguments:
  - args
---

# Work Report

Argument string (optional): `$args`.

The report goes to the client with their bill, so they can see what was wrong and what changed for them. They know their business but not the code, and they skim. Colleagues read the same file as internal notes, and their detail goes in a short Technical Notes section at the end. Put nothing in it that you wouldn't show a client.

## Pick the source

- **PRs**, when `$args` or the user names any (number, `#123` or URL): one report file per PR.
- **Commits**, otherwise: use the timeframe given, in any form git accepts ("today", "3 days ago", "2026-10-20"). With none, start at the modification time of the newest `session-report*.md` (`stat -c %y`), or 24 hours ago if there is none.

## Gather the record

For PRs:

- Commits: `gh pr view <pr> --json commits --jq '.commits[] | "\(.authoredDate) \(.oid[0:7]) \(.messageHeadline)\n\(.messageBody)\n"'`.
- Diff: `gh pr diff <pr>`, or `git diff --stat <from>..<to>` in a local clone.
- Related work outside the PR: `git log origin/<base> --grep '#<pr>' --grep '#<issue>'`, leaving out the PR's own merged commits. Include it with short SHAs, marked as going straight to the base branch.

For a timeframe:

- Commits: `git log --all --author="$(git config user.name)" --since="<timeframe minus a margin>" --reverse --format='%aI %h %D%n%s%n%b'`, then keep those whose authored date falls in the timeframe. Drop duplicates of one change on several branches (`git patch-id` confirms). Note the branch when it helps.
- Uncommitted work (`git status --short`, `git diff --stat`): include it when it belongs to the work being reported, and tell the user in chat that it's uncommitted.

For both:

- Go by **authored** date, never committed date. A rebase or merge resets the committed date, so old work looks new.
- Read the commit bodies, because they carry the why. Then check every claim against the final diff: messages, PR bodies and review comments can describe code that was later replaced. Describe a replaced approach only as the requirement the final code meets.
- Line counts (`git diff --shortstat <from>..<to>`, `git show --shortstat <sha>`) cover source only. Leave out paths listed in `.claude/generated-paths`, minified output and build commits.
- If the work happened in this conversation, include what left no commit: research, design work, decisions and their reasons, checks against live systems, configuration changes outside the repo, merges and deploys. Research that ended without a code change is still work.

## Separate the work from the conversation

The conversation is a source of facts, not the story. The user's exchange with you is private, and your own misunderstandings are not part of the investigation.

Before writing, list the facts for each piece of work. The list is for you: the report uses only the facts the client needs to understand the problem and the result.

- the problem, as the client or their users experienced it
- what was checked, and what each check showed about the system
- the actual cause
- the decisions made, with the reason and any real alternative
- what changed, and the result

When the user corrected you, use the corrected fact as if it had been known from the start. Leave out the wrong idea, the correction and any work that only followed from the wrong idea.

Include a ruled-out cause only when both are true: it was a reasonable suspicion about the system, not a misreading of the request, and a real check ruled it out. "I checked the user's stored time zone, and it was correct" belongs in the report. "The problem was not the Contact Us time zone but the Communication one" does not, when only you thought it was Contact Us.

Look again at every "not X, but Y", "turned out to be" and "actually" in the draft. If the client never believed X, state Y alone.

## Splitting by date

When the user asks for part of the work, or passes `--split`, `--since` or `--until`, partition the commits by authored date. A split date starts the later period. Write one report per period, each with its own title and line counts, and never refer to the other period ("initial", "previously").

## Output

- Timeframe: `session-report-<start date>.md` at the repo root.
- PR: `pr-report-<pr>.md`, or `pr-report-<pr>-1-<label>.md`, `pr-report-<pr>-2-<label>.md` for a split. Save it at the repo root when `origin` is the PR's repo, otherwise under `~/Documents/Notes/work/` (create it if missing).
- Overwrite an existing file of that name. If `git check-ignore` shows the file isn't ignored, tell the user.

```
[Title: what the work achieved, in plain words]

## Problem

[What was going wrong or missing, who it affected, and why it matters to them. One sentence is often enough.]

## Work Done

- [What was done, in plain words]

## Result

[What the client and their users have now, in one or two sentences. Then anything the client has to do themselves.]

### Technical Notes

[PR and issue numbers, main files, source lines added and removed, and anything a colleague could trip over.]
```

Use `-` for bullets, a blank line after each heading, and no `#` on the title, so it pastes cleanly into a document or spreadsheet cell.

## Write from the finished state

The user often asks for the report while the work is being wrapped up, and the client reads it after that. Write as if everything the task still has to go through (commit, review, merge, release, final checks) is done.

- Never report progress: no "not live yet", "still needs testing", "the PR is open" or "will ship with the next release".
- Don't invent what hasn't happened either. Describe what the work does, and name a test, a release or a date only if it took place.
- Tell the user in chat what is still outstanding, so they can finish it before the report goes out.
- If the user says part of the work is being dropped or left for later, leave that part out of the report.

## Length

Length follows the number of separate problems solved, not the number of commits, files or hours.

- One problem usually takes under 150 words without the technical notes, with two to four bullets. A feature built in several steps is still one problem.
- Several unrelated problems share the same sections. Give each its own sentence under Problem and Result, and its own `###` heading under Work Done, in the order the work started.
- An investigation earns a few more bullets when finding the cause was the work: what was checked, what it showed, and the cause.

## Example

One feature, seven commits, 376 lines:

```
Long Tab Bars Now Stay on One Row

## Problem

Long tab bars wrapped onto several rows on phones and in narrow windows. On the account page, 14 tabs filled the top of a phone screen, so users had to scroll past the menu to reach their account.

## Work Done

- Kept long tab bars on one row that scrolls sideways, at every screen size.
- Added a fade and an arrow button on each side that has more tabs.
- Centered the current tab when a page opens, and kept it in view when the phone is rotated or the window is resized.

## Result

Page content now starts near the top of the screen, and users can see when there are more tabs and reach them with a tap or a swipe. Tab bars that already fit look the same.

### Technical Notes

PR #80, issue #64. `tab-scroll.js` (new) and `index.css`, 376 lines added. The bar's parent is now `position: relative`.
```

It leaves out the screen reader labels, why the arrows sit beside the bar and how each step was tested. All of that was real work, but the PR records it and the client doesn't need it to understand the result.

## Writing

- State each fact once. Result says what the work means for the people who use it, and doesn't repeat the Work Done bullets.
- Describe the finished result, not the steps that led to it. Fold fix-ups, renames and review follow-ups into the work they adjust.
- Give a reason only when the client couldn't guess it. The Problem section usually covers every bullet.
- List what changed. Mention something left alone only when the client would worry about it.
- Keep identifiers, file names and mechanisms in the technical notes, and explain or drop technical terms elsewhere.
- Write in the first person, as the person who did the work. Start bullets with a past-tense verb ("Added", "Moved") and keep each to one or two lines.
- Keep it neutral and professional. Don't praise or criticize the work ("overengineered", "mistake", "broken by us").
- Leave out credentials, other clients, internal opinions, and who directed the work ("the owner said", "as requested").
- Leave out a security or privacy weakness that remains, and make no claim it contradicts. Report it in chat at hand-over, so the user decides what the client hears.
- If an estimate of human time is asked for, use the `time-estimates` skill.

Before you finish, try deleting each sentence. If the client would still understand the problem and the result, and a colleague wouldn't trip, leave it out.

When you hand the report over, tell the user in chat which ruled-out causes you kept, what you left out as your own misunderstanding, what is still outstanding, any claim the sources disagree on, and any security or privacy weakness that remains, so they can overrule you. Keep that out of the file.
