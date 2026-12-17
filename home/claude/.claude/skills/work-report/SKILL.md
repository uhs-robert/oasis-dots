---
name: work-report
description: Write a report of finished development work that goes to the client with their billing and doubles as internal notes, from GitHub pull requests or from the commits of a session or timeframe. Use when the user asks for a session, activity, commit or PR report, including a report for only part of a PR's work (e.g. "just today's work").
argument-hint: "[<pr-number-or-url>... | <timeframe>] [description] [--split <date>[,<date>...]] [--since <date>] [--until <date>]"
arguments:
  - args
---

# Work Report

Argument string (optional): `$args`.

The report goes to the client with their bill, so they can see what was done, why it was done and how the work unfolded. Colleagues read the same file as internal notes. Write it for the client first: someone who knows their business but not the code must be able to follow the whole story. Add the technical detail a colleague needs without getting in the client's way, and put nothing in it that you wouldn't show a client.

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
- Uncommitted work (`git status --short`, `git diff --stat`): mention it only if it's substantial, and label it as uncommitted.

For both:

- Go by **authored** date, never committed date. A rebase or merge resets the committed date, so old work looks new.
- Read the commit bodies, because they carry the why. Then check every claim against the final diff: messages, PR bodies and review comments can describe code that was later replaced. Describe a replaced approach only as the requirement the final code meets.
- Line counts (`git diff --shortstat <from>..<to>`, `git show --shortstat <sha>`) cover source only. Leave out paths listed in `.claude/generated-paths`, minified output and build commits.
- If the work happened in this conversation, include what left no commit: research, design work, decisions and their reasons, checks against live systems, configuration changes outside the repo, merges and deploys. Research that ended without a code change is still work.

## Separate the work from the conversation

The conversation is a source of facts, not the story. The user's exchange with you is private, and your own misunderstandings are not part of the investigation.

Before writing, list the facts for each piece of work, and write the report from that list:

- the problem, as the client or their users experienced it
- what was checked, and what each check showed about the system
- the actual cause
- the decisions made, with the reason and any real alternative
- what changed, and the result

When the user corrected you, use the corrected fact as if it had been known from the start. Leave out the wrong idea, the correction and any work that only followed from the wrong idea.

Include a ruled-out cause only when both are true: it was a reasonable suspicion about the system, not a misreading of the request, and a real check ruled it out. "I checked the user's stored time zone, and it was correct" belongs in the report. "The problem was not the Contact Us time zone but the Communication one" does not, when only you thought it was Contact Us.

Look again at every "not X, but Y", "turned out to be" and "actually" in the draft. If the client never believed X, state Y alone.

## Splitting by date

When the user asks for part of the work, or passes `--split`, `--since` or `--until`, partition the commits by authored date. A split date starts the later period. Write one report per period, each with its own title, impact and line counts, and never refer to the other period ("initial", "previously").

## Output

- Timeframe: `session-report-<start date>.md` at the repo root.
- PR: `pr-report-<pr>.md`, or `pr-report-<pr>-1-<label>.md`, `pr-report-<pr>-2-<label>.md` for a split. Save it at the repo root when `origin` is the PR's repo, otherwise under `~/Documents/Notes/work/` (create it if missing).
- Overwrite an existing file of that name. If `git check-ignore` shows the file isn't ignored, tell the user.

```
[Title: Area or Theme: What This Work Achieved]

## [Section named after the work, e.g. "Recall Check Using the Right Data Source"]

[What was going wrong or missing, who it affected, and what led to the work.]

- [What was done and what it fixes or allows, in plain words, then the file, view, field or setting]

## Impact

[What the client and their users can do now that they couldn't before, and what risk is gone. Then anything still needed from the client or outside the repo. Last, for internal reference, lines added and removed across N files.]
```

Use `-` for bullets, a blank line after each heading, and no `#` on the title, so it pastes cleanly into a document or spreadsheet cell.

## Grouping

- Group commits by the problem they solve, not by type: "Reviewer Race Conditions Found in Testing", not "Bug Fixes".
- Order sections by when the work started, and bullets by time within a section.
- Fold fix-ups, renames and review follow-ups into the work they adjust. Unrelated work streams get their own sections.

## Writing

- Tell it as a story: what prompted the work, what you found, what you did about it, and where that leaves the client. Each section leads into the next.
- Give the reason for every piece of work. Where the reason isn't obvious to the client (a refactor, a test, an investigation), say what it protects or makes possible for them.
- Say it in plain words first, then the identifier: "Reviewers can now see who picked up a message (`view_1234`)", not "Added `field_88` to `view_1234`". A sentence must still make sense to someone who skips the identifiers.
- Explain a technical term in a few words, or leave it out.
- State the concrete problem and its cause: "The text message page only listed messages that were already reviewed, so the check could never see one being picked up", not "the check didn't work properly".
- Say how something was found when that was real work: "I checked every page against the live database".
- Write in the first person, as the person who did the work. Start bullets with a past-tense verb ("Added", "Moved") and keep each to one or two lines.
- Keep it neutral and professional. Don't praise or criticize the work ("overengineered", "mistake", "broken by us"), and state a change of direction as the requirement it met: "Rebuilt the window on Knack's own layout so it matches the rest of the app".
- Leave out credentials, other clients, internal opinions, and who directed the work ("the owner said", "as requested").
- If an estimate of human time is asked for, use the `time-estimates` skill.

Before you finish, read it once as the client: is it clear what they paid for and why, and does any sentence answer a question they never asked?

When you hand the report over, tell the user in chat which ruled-out causes you kept and what you left out as your own misunderstanding, so they can overrule either. Keep that out of the file.
