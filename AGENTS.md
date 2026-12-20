# AGENTS.md

Guidance for coding agents working in this repository. `CLAUDE.md` is a pointer to this file; keep the content here.

## Overview

Personal Arch Linux dotfiles deployed with GNU Stow. Two deployment targets, each independent, plus extras that are never deployed:

- `home/<package>/` — Stow packages symlinked into `~`. Directory layout under a package mirrors `$HOME` exactly (`home/kitty/.config/kitty/` becomes `~/.config/kitty/`).
- `system/` — files copied into `/` (`/etc`, `/usr`). Not stowed. Every file needs a row in `lib/common/system-files.sh`, which says who installs, copies and removes it.
- `extras/` — configs imported by hand into other apps (browser extensions). Never stowed or copied; keep anything Stow-shaped in `home/`.

Use `just stow`/`restow`, not a bare `stow`, for `systemd` and `calendar` ([why](lib/install/README.md#stowing)). Tracked files reach external repos only through `repos/` (or `~/.local/share/dotfiles/repos` at runtime); never hardcode `~/Development` ([how](lib/install/README.md#external-repos)).

## Where to look

Before editing an area, read its README's code map: the `## Code` section of a feature README, or the layout and structure sections of the larger developer READMEs (Quickshell, the check runner). It says which file does what and where to start. When you add, rename or remove a file there, update that map in the same PR.

| Area | README |
| --- | --- |
| Hyprland config, actions, keys | [`home/hypr/.config/hypr/README.md`](home/hypr/.config/hypr/README.md) |
| Quickshell (bar, popups, pickers, lock) | [`home/quickshell/.config/quickshell/README.md`](home/quickshell/.config/quickshell/README.md); its key conventions and structure rules apply to every Quickshell diff, and reviewers check against them |
| voxcmd | [`home/voxcmd/.config/voxcmd/README.md`](home/voxcmd/.config/voxcmd/README.md) |
| Installer, stow, external repos | [`lib/install/README.md`](lib/install/README.md) |
| Updating a machine (`just update`, `post-merge`) | [`lib/update/README.md`](lib/update/README.md) |
| Package manifests | [`packages/README.md`](packages/README.md) |
| The check runner | [`lib/check/README.md`](lib/check/README.md) |
| Yazi | [`home/yazi/.config/yazi/README.md`](home/yazi/.config/yazi/README.md) |
| Agent cgroup (`agents.slice`, `agent-run`) | [`home/agents/README.md`](home/agents/README.md) |
| The `plans` CLI for plan docs | [`home/plans/README.md`](home/plans/README.md) |
| The agent workflow (plan docs, ownership, handoff, board) | [`docs/agent-workflow.md`](docs/agent-workflow.md) |

## Commands

```bash
just                    # list recipes
just check              # full validation (run before committing)
lib/check.sh --changed origin/main   # only the steps the changed files can affect; every run reruns its steps
lib/check.sh --only voxcmd-click,voxcmd-rust   # just those steps
just lint               # the shellcheck and shfmt steps of just check, over every script in SHELL_GROUPS; fails if either tool is missing
just shaders            # rebuild every Quickshell .frag.qsb from its .frag (qsb); the shaders check step fails on a stale one
just stow <pkg>         # symlink one package into ~
just restow <pkg>       # fix stale/broken links
just unstow <pkg>
just stow-core          # packages under [CORE] in packages/stow.ini
just stow-optional      # packages under [OPTIONAL]
just system-diff        # list the files system-apply would copy (no sudo)
just --yes system-apply # copy the files of system/ that differ into / (sudo) and reload udev, systemd and keyd; the `apply` column of lib/common/system-files.sh says which, and it prints what it skips and the command that installs it
just sync-root-yazi     # regenerate root's Yazi keymap
just repos [--dev]      # set up repos/ without a full install
just update-repos       # pull non-linked clones in repos/
./install.sh -m         # minimal install, skips AUR/rust/system files/services
./install.sh --server   # headless install, no desktop packages/configs/services
```

A new check step, or a path that should reach one, goes in the tables of `lib/check/scopes.py`; keep step docs in `lib/check/README.md`, not in `lib/check.sh` (an edit to the shim reruns every step).

Formatting scope is deliberately narrow.

- Whitespace and stylua checks cover only `install.sh`, `uninstall.sh`, `justfile`, `lib/`, `packages/` and `home/hypr/`.
- shfmt with `-i 2` covers every script listed in a `SHELL_GROUPS` list in `lib/check/scopes.py`. Some of those scripts are under `home/`, and the lists also cover the Quickshell audio importers.
- shfmt also covers the agent tooling's tracked shell scripts under `.claude/` and `home/claude/.claude/` (skills, hooks, `status.d`), which are written here, not vendored.
- A script you register in a shell group must pass `shfmt -i 2`, so reformat it when you add it. Every tracked file with a `.sh` name or an sh/bash/zsh shebang is in a group (or the agent group) or in the `SHELL_EXCEPTIONS` table in `lib/check/scopes.py` (path glob plus reason); `lib/check/tests/test_shell_scope.py` fails on a script that is in neither, so a new script goes in a group, or in the table when it cannot yet pass shellcheck and shfmt.
- Other `home/` files are vendored or hand-maintained upstream config, so do not reformat them.

New install behaviour goes in the matching `lib/install/` function, and a new package in a `packages/` manifest, never inline in `install.sh`.

## Git config

`home/git/.config/git/config` is tracked and ends up at `~/.config/git/config`. It includes `identity`, a gitignored file holding only `[user]`; `setup_git_identity` writes it on install when absent and never overwrites one. Keep name and email out of the tracked config, the repo is public.

## Merging

Every PR merge goes through `.claude/skills/ship-batch/ship-batch.sh <n>...` (PRs in merge order), whether the owner said "merge N" or a standing approval covers it. `merge-prs.sh` is for `--check` only here: the committed `.claude/merge-prs-refuse` makes it refuse to merge this repo's PRs unless ship-batch calls it, and `permissions.deny` rules in `.claude/settings.json` block the `gh` merge command and the variable ship-batch sets. Other repos merge as usual unless they hold `.claude/merge-prs-refuse` on their default branch. After a PR was merged on GitHub by hand, run `ship-batch.sh` with no arguments for the post-merge steps.

## The live desktop

These apply whenever you touch the running session, from any part of the repo:

- Hyprland runs a Lua config, so drive it with the Lua API: `hyprctl keyword` fails, and `hyprctl dispatch` takes an `hl.dsp.*` expression (`hyprctl dispatch "hl.dsp.exec_cmd('qs -n')"`), not a dispatcher name like `exec` or `movecursor`. Use `hyprctl eval '...'` for anything else, including `hl.config({ ... })` in place of `keyword`.
- Before you write a Hyprland call, search `/usr/share/hypr/stubs/hl.meta.lua`, the Lua API of the installed version. For explanations, read the wiki of the installed version: `Hyprland --version` prints it, and the address is `https://wiki.hypr.land/<major>.<minor>.0/`.
- After a re-login `HYPRLAND_INSTANCE_SIGNATURE` in long-lived shells is stale. Run `hypr-live` for the live signature (the newest socket under `$XDG_RUNTIME_DIR/hypr` that answers `hyprctl version`), or use `hypr-act` and the scripts that already call it.
- Kill `qs` by PID rather than relying on `hyprctl`.
- Test voxcmd through `home/voxcmd/tests/sandbox.sh`, never against the live desktop. Regenerate the voxcmd goldens only with the owner's sign-off.

## Interaction conventions

How the owner expects anything interactive to behave, in Quickshell, voxcmd or a script. Agree a new surface's keys, look and first run with the owner before building it.

- Keyboard first. Every action has a key; the mouse is a shortcut, never the only way.
- vim semantics: `hjkl` move, Shift+`HJKL` the bigger step (month, year), `n`/`N` next and previous match, `gg`/`t` the start or today, `c` create, `o` open, `e` edit, `x` remove, Enter the main action, Esc or `h` back one level, `q` close.
- Bar markers stay small (a dot, a count, a few characters); the detail goes in the tooltip or the popup.
- A link opens in the default browser (`xdg-open`, Settings > Default apps) and the browser window is focused, not left behind.
- Public features work for anyone: never assume the owner's tools (rbw, Firefox, a particular terminal). Offer a guided setup for the common case and a config key for the rest.

## Docs

A README is for users first: what the feature does and how to use it, leading with what to do. It ends with a short `## Code` map for whoever changes it (which file does what, where to start), not a tour of every function. A trap or the reason behind a choice goes in a comment at the code it explains, never in a central log. `docs/` holds user guides that span features. None of these repeats a rule from this file; link to it.

`.plans/<project>/<id>.md` holds one plan doc per piece of active work, read and edited with [`plans`](home/plans/README.md); `.logs/<project>/<id>/` holds its evidence (check output, review notes, PR bodies). Whoever owns a piece runs `plans close` once it is merged or dropped, which deletes the doc and archives the logs under `.logs/<project>/archive/`, after moving anything durable into the repo in the last PR: a status into the feature's README or an issue, a decision's reason beside the code it explains. They exist in the main checkout only (both are gitignored, so worktrees do not see them); briefs give their absolute paths. An agent without a path finds the main checkout as the parent of `git rev-parse --path-format=absolute --git-common-dir`.

## Global agent files

Everything tracked under `home/claude/.claude/` (skills, agents, commands, hooks, `status.d`) is symlinked to `~/.claude/` and loaded in every project, so each line must hold in an unrelated repository (a Python web app, a Rust CLI). Project-specific guidance goes in this file or in `.claude/skills/`. Reviewers of any diff touching `home/claude/.claude/` flag every line that fails this test, whatever its subject.

## Gitignore

`.gitignore` ignores credentials, AI assistant state and generated config by default. `home/claude/**`, `home/gemini/**`, `home/codex/**` are ignored except for negated subpaths; a new tracked file there needs a `!` rule covering its path. `CLAUDE.md`, `GEMINI.md` and `AGENTS.md` are tracked only at the repository root.
