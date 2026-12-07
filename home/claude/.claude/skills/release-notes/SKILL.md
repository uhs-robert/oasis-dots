---
name: release-notes
description: >-
  Write GitHub release notes that tell a user of the last stable release what changed. Use when drafting or editing a GitHub release body (`gh release create`, `gh release edit`), a changelog section for a release, or before running a release command.
---

# Release Notes

A GitHub release body is for someone on the last stable release who wants to know what they get by upgrading. They skim the headings, then read the bullets under the ones they care about.

Write every sentence by the `plain-writing` skill. The `release-notes` skill sets the baseline, the checks, the structure and the length.

## Baseline

The notes describe what changed between two points. The target is the tag of the release being written, or the commit it will tag. The baseline is the newest stable release older than the target. List candidates with `gh release list --exclude-pre-releases --exclude-drafts`. GitHub marks alphas, betas and release candidates as pre-releases, so the command skips them. When you edit an existing release, the list includes that release. Skip it and take the one before. If the repo has no GitHub releases, use `git tag --sort=-creatordate` and skip pre-release tags.

Do not write the notes since the last pre-release. Do not paste the commit log, the merged PR list or GitHub's generated notes as the body. Those record the work. They do not tell a user what changed for them.

## Check every entry against the baseline

Before publishing, test each entry against the code at both ends: `git show <baseline>:<path>`, `git show <target>:<path>` and `git log <baseline>..<target>`. Use `HEAD` as the target only when the release will tag `HEAD`.

- A feature absent at the baseline is new. Describe it as new, even if it changed many times between pre-releases.
- Drop churn between pre-releases, such as a renamed option or a moved command. No user of the baseline saw the old form.
- Keep a breaking change only if a user of the baseline had the old behavior. State the action the user must take.
- Keep a fix only if the bug existed at the baseline.

## Length

Scale the notes to the release. A patch with two fixes takes a title, one intro line and a short list. A feature release runs 500 to 800 words. Past 800 words, move detail to the docs and link it.

Every bullet earns its place by naming something the user can now do or no longer hits. Cut bullets about internals the user never sees.

## Structure

List the last three stable releases with `gh release list --exclude-pre-releases --exclude-drafts --limit 3 --json tagName -q '.[].tagName'`. Read each with `gh release view <tag>` and match their layout: title form, headings and emoji, section order, bullet form, install and link sections. Where they differ, follow the newest. Take only the layout from them. Their wording still follows `plain-writing`, and their entries say nothing about this release.

With no earlier releases, use this order and skip any section with nothing in it:

1. `# <Project> <version>`, or a short headline for a major release.
2. Intro: one paragraph that says what the release brings and the baseline it compares to. A second paragraph names the two or three biggest changes in one sentence each.
3. A `> [!WARNING]` callout for a breaking release. It says what breaks and where to stay if the user is not ready, such as a legacy branch or the last tag.
4. `## 📋 Requirements`, when they changed.
5. `## 🚀 Upgrading from vX`: numbered steps for a breaking release, each with a link to the guide.
6. `## ⚠️ Breaking changes`: each one with its remedy.
7. `## ✨ New features`, grouped by topic under `###` headings for a large release.
8. `## 🔧 Improvements` and `## ⚡ Performance`, when they hold changes the user notices.
9. `## 🐛 Bug fixes`, each in the form "<area>: <what no longer goes wrong>".
10. `## 📦 Install`: how to get or update this release.
11. `## 🔗 Links`, or a `**Full changelog**:` line with the compare URL `https://github.com/<owner>/<repo>/compare/<baseline>...<new-tag>`.

## Bullets

- Lead each bullet with the key, command or feature name, in bold or code. Then say what it does for the user.
- Name keys, commands, options and paths in code spans, so the user can copy them.
- Keep one idea per bullet. Split a bullet that needs a semicolon.
- Link the guide for anything that takes more than two sentences to explain.

## Style

- Describe behavior the user sees, not files, commits or PR numbers.
- Use one emoji per `##` heading, as in the structure above, and none in the body.
- No attribution lines and no contributor shout-outs unless the repo's earlier releases have them.

## Draft file

Write the body to `RELEASE.md` at the repo root, so the owner can edit it before publishing. Keep the file local and untracked:

- If the repo tracks `RELEASE.md` (`git ls-files --error-unmatch RELEASE.md` succeeds), use `RELEASE.draft.md` instead. The rules below then apply to that name.
- If `git check-ignore -q RELEASE.md` fails, append `RELEASE.md` to the file `git rev-parse --git-path info/exclude` prints. In a linked worktree `.git` is a file, so do not write to `.git/info/exclude` directly. Do not add it to `.gitignore`, because that changes a tracked file.
- If `RELEASE.md` already exists, read it first. It holds the owner's edits. Update it in place and keep their wording unless the baseline check rules an entry out.
- Never commit or stage it.

## Publish

Publish from the draft file: `gh release create <tag> --notes-file RELEASE.md`, or `gh release edit <tag> --notes-file RELEASE.md` for an existing release. The file keeps Markdown and backticks safe from the shell. If the tag does not exist yet, pass `--target <commit>` with the commit the checks used. Without it, GitHub tags the tip of the default branch. Add `--prerelease` for a pre-release, and `--draft` when the owner has not approved the text yet.

## Example

```
# Acme 2.1.0

This release brings everything since 2.0.0. It adds tab-group sync and a search panel, and renames the `theme` setting.

## ⚠️ Breaking changes

- **`theme` is now `appearance`**: open Settings and pick your theme again.

## ✨ New features

### 🔄 Sync

- **Tab groups** follow you across devices. Turn it on with `:set sync_groups true`.

### 🔍 Search

- **Toolbar button**: opens the search panel. `Ctrl+K` still works.

## 🐛 Bug fixes

- Panel: no longer flickers on open.

## 📦 Install

Download an asset below, or update through your package manager.

**Full changelog**: https://github.com/acme/acme/compare/v2.0.0...v2.1.0
```
