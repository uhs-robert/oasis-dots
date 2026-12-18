---
name: issue-descriptions
description: >-
  Write GitHub issue titles and bodies that state a problem and its impact, short and human. Use when opening an issue (`gh issue create`), editing one, filing a follow-up or tracking issue, or when the user asks for help writing one.
---

# Issue Descriptions

An issue says what is wrong or missing and why it matters, so whoever picks it up can choose the fix. It is not an implementation plan: the approach is decided in the PR, where the code is. Aim for under 150 words.

## Title

`Area: the problem`, in plain words, not Conventional Commits. Name the symptom or the missing capability, not the fix.

- `Login: logging out leaves the session cookie, so a shared browser stays signed in`
- `Export: pin a report to a date range and toggle automatic refresh`

## Body

Plain paragraphs:

1. **The problem.** The current state and what goes wrong, concretely: who hits it, when, and what it costs them. Name the mechanism if it is known ("the logout handler clears the server session but not the cookie, so the next request signs in again").
2. **Evidence**, when there is any: exact error text, a repro command, the PR or session where it showed up. Keep logs to the lines that matter.
3. **The outcome wanted.** One or two sentences in "must" form that describe behavior, not code: "Logging out must end the session in the browser as well." Constraints that any fix must respect go here too ("survive hotplug", "apply without restarting anything").

## Style

- First person where it helps, plain and specific.
- No headings, no bold-label bullets, no checklists of steps to implement.
- Do not name files to edit or functions to add unless the problem is in them. Describe behavior.
- No attribution lines.

## Ranking a new issue

When the repo has plan docs (a `.plans/` folder read by the `plans` CLI), every new issue gets a rank on the day it is filed. In the same turn as `gh issue create`, propose where the issue goes in the order and ask the owner. The rank goes in the `## Plan` of the doc whose piece covers the issue, or else as a `- #N title` item in the `## Plan` of a new doc for that issue. Edit the doc only when you own it or nobody does. When another session owns it, send that session the rank and the line instead. With no covering doc, make one with `plans new <project> <id> --kind <kind> --after <anchor-id>` (or `--before <anchor-id>`) at the place you proposed, and tell the owner "Assumed: placed after X" or "Assumed: placed before X" to match the flag, then `plans set <id> issue=N status=parked`, and leave it unowned. Never gather issues in a shared doc. `plans next` reports every open issue that no doc ranks.

## Tracking issues

When work splits into several PRs, one issue states the overall problem and outcome, and each PR says `Part of #N` until the last one, which says `Closes #N`. Only break the outcome into a list when the parts can land independently, and phrase each item as an outcome, not a task.

## Example

```
Login: logging out leaves the session cookie, so a shared browser stays signed in

The logout handler deletes the server-side session but leaves the `sid` cookie in place, and the next request recreates a session from it. On a shared computer, the next person who opens the site is signed in as the previous user, and nothing on the page shows it.

Logging out must clear the cookie, and a request made after logging out must arrive signed out.
```
