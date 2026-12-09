# plans

`plans` reads and edits the front matter of the plan docs under `.plans/`. Each doc is one piece of active work, at `.plans/<project>/<id>.md` in the main checkout of a repo. `plans` replaces the tracker files, and `plans serve` shows every repo's docs on a web board.

Stow the package with `just stow plans` (it is in the core list). The command lands in `~/.local/bin/plans`. It needs Python 3 and nothing else.

## Usage

Run `plans` anywhere in a repo or one of its worktrees. It always reads the main checkout, because worktrees do not see the git-ignored `.plans/`.

```bash
plans ls [--owner S] [--project P] [--status a,b] [--all] [--json]   # one line per doc
plans next [--as S] [--skip ID]... [--all] [--json]   # issue ask lines, doc ask and blocked lines, then one work line; --all lists every free doc of this repo
plans waiting [--all] [--json]        # docs with a non-empty waiting_on
plans questions [--all] [--json]      # the unchecked "- [ ]" items under Open questions
plans show <id> [--section NAME] [--json]
plans set <id> key=value...           # e.g. plans set demo status=building depends_on=a,b
plans note <id> --section NAME "text"  # append a bullet to a body section; Decisions bullets get today's date
plans claim <id> [--as S] [--force]   # owner_session = S
plans handoff --to T <id>... [--as S] [--force]
plans new <project> <id> [--kind K] [--after ID | --before ID]   # writes .plans/<project>/<id>.md, kind feature by default
plans answer <id> <n> <text>          # tick the n-th open question and record the answer in Decisions
plans close <id> [--as S] [--force] [--dry-run]    # delete the doc, archive its log folder, drop it from depends_on
plans cancel <id> [--as S] [--force] [--dry-run]   # close, plus the PR, the issue and a clean worktree
plans lint [--gh] [--all]
plans reclaim                         # for a SessionStart hook: take back this session's docs
plans watch --project P --name N [--parent-pid PID] [--debounce S] [--poll S] [--remind H]   # wait for a handed piece to need you, print the events, exit; see Watch
plans serve [--port N]                # the web board, see below
plans backup [--init]                 # restic snapshot of every repo's .plans/ and .logs/, see Backup
plans restore --list | <snapshot> [--repo R] [--apply]   # see Backup
```

A line holds tab-separated columns: the repo (only with `--all`), id, status, owner, rank and waiting_on. `--json` prints the full front matter of each doc, plus its `path`.

On `ls`, `waiting`, `questions` and `lint`, `--all` reads every repo under the directories in `~/.config/plans/roots`, one per line. Without that file, the roots are `$GITHUB_DIR` (default `~/Development`) and the dotfiles checkout, found through the `~/.local/share/dotfiles/repos` link. A root that is a git repo counts as one repo. Any other root is searched three levels down, and the search stops at each repo it finds.

`--as` names the session, for example `dotfiles-56`. `$PLANS_SESSION` is the fallback. `claim` and `handoff` need one of the two.

Two live sessions can get the same name, so a doc also records the owner's `$CLAUDE_CODE_SESSION_ID` and `$CLAUDE_PID` in `owner_session_id` and `owner_session_pid`. A session with the owner's name owns the doc when either value matches its own. The id changes on `/clear` and the pid on `--resume`. When both stored values differ, another session holds the name: `claim` and `handoff` refuse the doc, and `next` skips it. A `claim` writes the caller's values. A `set` refreshes both when either one matches the caller's. So a `/clear` and then a resume never lock the owner out while it writes in between. A shell without the two variables matches by name only and leaves the values as they are.

A pid means something only on its own machine, so a doc also records the owner's host in `owner_host`, for docs that sync between machines. `claim` writes it from Python's `socket.gethostname()`. A doc whose `owner_host` names another host counts as owned and alive: no command and no board on this host frees it, and `next` skips it, even under the owner's name. `claim`, `handoff`, `set`, `note`, `close` and `cancel` refuse it without `--force`, and `close` and `cancel` leave its `depends_on` alone and say so in a `keep:` line. Only that host's board edits it. To move a doc to another host, hand it off from its own host, and the receiver's `claim` writes the new host. When the owner on the other host died, take the doc with `claim --force`. Host names compare without case and without a trailing dot. A short name and the full DNS name of one host count as two hosts, which does no harm, because each host always writes its own `gethostname()`. A doc without `owner_host` follows the local rules as before.

- `next` walks the docs with status planned, approved or building, lowest rank first. It skips each doc that another session owns. Each doc above the first free doc gets a line. A doc that waits on the owner gets an `ask` line, and a doc with an unfinished dependency gets a `blocked` line. Then it prints one `work` line for the first free doc. On `next`, `--all` does not scan other repos. It stays in the current repo and prints a `work` line for every free doc, in rank order, and a doc that depends on a free doc stays `blocked` until that doc is done. `--skip` leaves a doc out, for example one an agent already works on, but a skipped doc still blocks the docs that depend on it. A free doc has an empty `waiting_on` and no unfinished `depends_on` entry. A dependency is finished when its doc is done or gone, because a merged piece deletes its doc. A dependency whose doc cannot be read blocks, as `blocked by <id> (unreadable)`.
- `next` first prints an `ask` line for each open GitHub issue that no doc ranks, and one for each ranked issue that is closed. See [Issue ranks](#issue-ranks).
- A dead owner frees its doc. A doc whose `owner_session_pid` runs no Claude process (or no process at all; a `node` or `bun` that runs the `claude` launcher or a file of the `@anthropic-ai/claude-code` package counts as Claude, and so does a process whose executable path has a `claude` folder, such as `~/.local/share/claude/versions/<v>`) gets `owner_session: none`, with both values cleared, the moment any command reads it. The board checks each owner again every second, so it frees a doc even when no file changed. The CLI names each freed doc on stderr. A doc owned on another host keeps its owner, and so does a doc without a pid, and so does a pid whose `/proc` entry cannot be read. A re-claim that lands between the check and the write wins. The freed doc keeps the old owner in `last_owner_session` and `last_owner_session_id`, and any later write of `owner_session` clears both.
- `reclaim` is for a Claude Code SessionStart hook (`~/.claude/hooks/plans-reclaim.sh`, on startup, resume and clear). A resumed session keeps its session id but gets a new pid, and `/clear` keeps the pid but gives a new session id. `reclaim` reads the hook input on stdin and works in every repo under the roots, plus the current checkout. A doc whose `owner_session_id` is this session gets the new pid, and after a `/clear` only, a doc whose `owner_session_pid` is this session's pid gets the new id. On startup or resume that pid can be a dead owner's, reused after a reboot. A free doc whose `last_owner_session_id` is this session goes back to the last owner's name. Each of these writes also sets `owner_host` to this host. A doc another session holds stays with it, and so does a doc owned on another host, even when its id or pid matches. The pid is the nearest Claude process above the hook, else `$CLAUDE_PID` when that runs Claude. `reclaim` prints nothing and always exits 0.
- `claim` and `handoff` refuse a doc that another session owns, or one owned on another host. `--force` overrides that. A forced `claim` writes the caller's values and host. `handoff` checks every listed doc before it writes any of them. Every `handoff` clears both values and `owner_host`, forced or not, and the receiver's first `claim` writes its own.
- `close` is the cleanup after a merge. It drops the id from every other doc's `depends_on` (except in docs owned on another host), moves `.logs/<project>/<id>/` to `.logs/<project>/archive/<id>-<date>/`, then deletes the doc. A taken archive name gets `-2`, `-3` and on, and nothing is overwritten. A doc with id `archive` is refused when that archive folder exists, and an archive folder that is a link or a file stops the step. The doc goes last, so a failed step leaves it for a retry. It makes no GitHub or git change. Nothing archives the doc: git ignores it, and the issue keeps the record.
- `cancel` drops a card you no longer want. In order, it closes the doc's PR unmerged with a comment (only if open), closes the issue as not planned (only if open, and not when another doc names the same issue), removes the worktree that has the doc's branch checked out (only if it has no uncommitted changes, and never the main checkout), then runs the `close` cleanup. The branch stays, local and remote, so the PR can be reopened. A step that fails stops the run. The doc stays, and the output says what is `done`, `skipped`, `failed` and `not run`. A dirty worktree is `skipped`, and the run goes on.
- `close` and `cancel` refuse a doc that another session owns, as `claim` does, and a caller without a session name owns nothing. `--force` overrides that. `--dry-run` prints each `would:` line and changes nothing. They delete only the doc file and move only its own log folder, and refuse an id or project that is not a plain name. A `pr` or `issue` value that is no number or GitHub URL, and a branch that is no branch name, are refused.
- `set` refuses `id`, `project`, `updated`, `owner_session_id`, `owner_session_pid` and `owner_host`, a value with a line break, an unknown key, and a value outside a closed set. A list takes `a,b` or `[a, b]`.
- `new` gives the doc every key, `status: idea`, a rank 10 past the last-ranked doc (or beside the doc `--after` or `--before` names, see below), and the five empty sections. It never overwrites a doc. It refuses an id the repo already uses, the id `archive` (where `close` archives logs), and the project name `projects` of the old layout.
- `new --after <id>` and `new --before <id>` (not both) place the doc next to that doc, in any project, as a drop on the board does. The rank is the midpoint of the two neighbours. With no gap, `new` renumbers the other docs in steps of 10 first, then writes the doc. It skips a doc owned on another host and names it on stderr. After a renumber, `new` refuses when no rank fits between the anchor and its neighbour, when another session takes the id before the write, or when the anchor is deleted meanwhile. The rank changes already written stay, and a skipped doc keeps its old rank, so it can move relative to the renumbered docs. An unknown id or a doc without a whole-number rank is an error, and nothing is written.
- `lint` checks every rule below and prints `path:line: rule: message`. `lint --gh` also asks GitHub, through the `gh` CLI, for a merged or closed `pr`, a closed `issue` and a `branch` the remote no longer has.
- `answer <id> <n> <text>` ticks the n-th unchecked question, counted from 1 over the open questions of that one doc, in the order `plans questions` prints them (the other docs' rows do not count), and appends `- <date> Q: <question> A: <text>` to Decisions, in one write. Ticked items stop counting, so run `plans questions` again before the next answer. The question must still read as it did when the command loaded the doc, or the answer is refused. A bad `n`, an empty or multi-line text, or a doc without an Open questions or Decisions section is a usage error (exit 2) and writes nothing. A doc owned on another host is refused without `--force`. It leaves `waiting_on` alone.
- `lint` also reports `review-no-pr` (status review with `pr` unset or `none`) and `empty-goal` (no non-blank line under `## Goal`, except in status idea, so a fresh `plans new` doc lints clean, and fails only once it leaves idea with the Goal still empty). With `--gh`, `warn-waiting-pr` is a warning that `waiting_on` names a PR (`#12` or `PR 12`) that has merged. It has the same exit code as an error, stays quiet when `gh` is missing or fails, and ends the asking for the rest of that repo after the first timeout (`lint --gh --all` can wait once per repo). Name blockers as plan ids in `depends_on`, which `close` clears.
- `ls` and `lint` name each old layout and say "migrate this repo". The old layouts are `.planning/roadmap.md`, `.plans/roadmap.md` and `.plans/projects/`. A doc with the old `kind: plan`, `tracker` or `handoff` counts too, and `ls` skips it.

| Exit code | Meaning |
| --- | --- |
| 0 | done |
| 1 | lint findings, or a refused request |
| 2 | bad input, or a missing doc |
| 3 | the doc changed since it was read |

### Two writers

Every write reads the doc, locks `.plans/`, reads it again and compares the keys it changes. If another writer changed one of them in between, the write stops with exit code 3 and leaves the file as it was. Writes to different keys both land. A body edit counts as a change to the key `body`. The `updated` key never conflicts, because every write sets it to today. The write edits only the changed front matter lines and keeps the body bytes as they were.

## Issue ranks

Every open GitHub issue of a repo needs a rank. A doc ranks an issue when its `issue` key holds the number (`12`, `#12` or the issue URL), or its `## Plan` section names it as `#12`. Other sections hold history, so `#12` there does not count, and neither does `other/repo#12`. An issue that no doc covers gets its own doc, with `issue` set, status `parked` and a `- #12 title` line in its Plan. Its rank is its place in the order. No shared doc holds such issues.

`plans next` prints the gaps before its other lines:

```
ask	#1465	rank: plain-writing lint: rare shell forms still hide or invent PR bodies
ask	#94	closed: drop it from cursor-drag-reenter
```

A `rank` line is an open issue that no doc ranks. A `closed` line names the first doc by rank that still ranks a closed issue. With `--json`, these rows carry `"issue": N`, and `path` is the doc, or null. The check only reports. It never edits a doc.

The repo comes from the `origin` remote, so a repo without a GitHub origin gets no check and no network call. The answers from `gh` are cached in `$XDG_CACHE_HOME/plans/<owner>/<repo>.json` (default `~/.cache`, readable by you only) for 10 minutes, and a ranked number the cache does not know fetches again. Each `gh` call gets 5 seconds. When `gh` is missing or fails, `next` uses the old cache, and without one it prints no issue lines. After a failure, `next` waits a minute before it asks `gh` again, so an offline `next` pays the timeout once. Delete the file to fetch at once.

## Watch

An orchestrator that handed pieces to other sessions runs `plans watch` as a background task. The task ends when a piece needs the orchestrator, and its end wakes the session.

```bash
plans watch --project claude --name dotfiles-56 --parent-pid "$CLAUDE_PID"
```

It watches each doc, in any project, whose `handed_by` names `--name`. `handoff` writes the caller there when the receiver is named `ov-*` and the caller is not. Every other `handoff` keeps the value, so a piece stays with its orchestrator when it moves between overseers. A successor orchestrator runs `plans set <id> handed_by=<self>` for each piece that an overseer owns. The watch skips a doc that the `--name` session owns itself. It prints one batch of lines and exits 0:

| Line | Meaning |
| --- | --- |
| `ASK <id> <owner>: <text>` | `waiting_on` starts with `owner:`. The line repeats every 2 hours (`--remind`) while the wait stays, with `(still waiting 2h)`. |
| `HELD <id> <owner>: <text>` | any other `waiting_on` |
| `BLOCKED <id> <owner>` | the status became blocked or parked |
| `CLOSED <id> <owner>` | the doc is gone: merged or dropped |
| `ORPHAN <id>` | an unfinished doc has no owner, for example because its owner died |
| `UNREADABLE <path>` | the doc left the front matter subset |
| `NONE` | no doc is in scope at the start |

After a wake, start the same command again first, then handle the lines. After each handoff to an overseer, or each `plans set <id> handed_by=<self>`, start the watch if none runs. After `NONE`, start it again only if you did one of these since that run started. A wait that is cleared and set again to the same text while no watcher runs gives no event. After a `/clear` or a resume, also read the tail of `.logs/<project>/plans-watch.md`, because a run can have printed to a task that no longer wakes you.

The state file `.logs/<project>/plans-watch-<name>.state` holds what was printed. So a change between two runs shows once, and nothing repeats after a successful run. A run that fails during the print or the save repeats its batch. A new start with the same name and project stops the old one. Give each orchestrator its own name, and always the same `--project`.

A change counts after the doc stays the same for 20 seconds (`--debounce`). The batch then waits 20 seconds more for other events. SIGTERM, or the end of the `--parent-pid` process, ends the run with no output and exit 0. Exit 1 is a failure, such as a closed stdout or an old watcher that does not stop. `.logs/<project>/plans-watch.md` logs each start, takeover and event.

## Serve

`plans serve` runs a web board over the docs of every repo under the roots, the same repos as `--all`. Open http://127.0.0.1:8765 in a browser. It needs nothing beyond Python 3.

In Hyprland, `SUPER + A`, then `K` opens the board, starting the service first when the port is closed. With `remote.json` set and the tailnet address answering, it opens that address instead of 127.0.0.1, with the laptop key (see [The laptop key](#the-laptop-key)), so `e` (open in editor) and `x` (cancel) work there too.

To run it in the background with every graphical session, enable the user service. `just stow plans` installs it, but nothing enables it:

```bash
systemctl --user enable --now plans-serve
```

The service is wanted by `graphical-session.target`, so it starts and stops with that target. A text-only or SSH login does not start it.

The service does not see a `GITHUB_DIR` that only the shell exports. Without the roots file (`~/.config/plans/roots`, one directory per line) it uses the default roots and can miss repos that `plans ls --all` finds. The file replaces the defaults, so list every root in it, including the dotfiles checkout.

The board has a column per status and a lane per repo, then per project. The header starts with a compass icon and the word "plans" (the icon alone on the phone layout). A click on it scrolls the board back to its top left and leaves open panels alone. The header holds a search box for each of repo, owner, project, status and kind, and a Needs me checkbox. At its right end a readout says `live` while the board gets live updates from the server, and `reconnecting` while the browser retries a dropped connection. A click on a project's name folds its cards away and a second click opens them (a button, so Enter works on it too). A folded project shows its card count, the fold survives a reload (browser localStorage, key `plans-collapsed-lanes`), and `j` `k` `h` `l` skip its cards. The phone layout has no fold. Each column head counts the cards it shows, folded ones included. A card shows the id, kind, owner, rank, `waiting_on`, the PR link and a badge per `depends_on` entry. A doc outside the front matter subset shows as a red error card. The board refreshes within a second when an agent changes a doc, and it finds a new repo within 30 seconds.

The board uses the reticle look of Peak: hairline frames with corner brackets, outline controls and mono labels, in the colours of the chosen theme. Cards lock on when the board first loads, a card that appears later flickers in, and a building card shows a scan line on its left edge. A refresh never replays these, and none of them runs on the phone layout or when the system asks for reduced motion. The server serves the two fonts, Jura and Share Tech Mono, under `/fonts/`. Both are under the SIL Open Font License, whose texts sit beside the font files.

| Key | Action |
| --- | --- |
| `j` `k` | the next or previous card in the column; a move onto or past the first or last card scrolls to the very top or bottom, unless that hides the card, then it scrolls just far enough to show it |
| `gg` `G` | the first or last card in the column, and scroll to the very top or bottom (just far enough to show the card if it lies elsewhere); with no card selected, the first card of the first column that has cards (a lone `g` does nothing) |
| `h` `l` | the nearest card in the column to the left or right |
| `H` `L` | move the card one status column; a move to blocked or done asks `y` / `n` |
| `J` `K` | move the card one place down or up in its cell (its rank) |
| `o`, Enter | open the doc view of the card; Esc closes it |
| double-click a card | the same as `o` (not on the owner badge or a link) |
| `e` | open the doc in `$EDITOR` in a new terminal (not on a host without a Wayland session) |
| `a` | edit the owner: a session name or `none` |
| `x` | cancel the card: the prompt lists every change (PR, issue, worktree, files) and `y` runs it. A card that a session owns is refused: set the owner to none with `a` first. There is no board key for `close` |
| `/` | the repo search box |

The doc view is a side panel on the right. It shows the rendered doc and the phone sheet's status buttons, rank buttons and owner field. The panel slides in from the right and pushes the board aside, and the left edge glows as it settles (no motion on the phone layout or under reduced motion). The columns keep a minimum width, so the board scrolls sideways when they do not fit beside the panel. The board stays in view, and the panel follows the selection as the keys move it. Every key above works with the panel open. An unreadable doc shows its error and its raw text. The renderer covers the markdown that plan docs use: headings, nested lists, `- [ ]` items, code, bold, italic, http(s) links and `#12` issue links. It folds the front matter into one "Fields" line that opens on a click, and shows anything else as plain text. The doc text is escaped before any markup goes in, so HTML in a doc shows as text.

The doc view edits the body in two ways, on the laptop and the phone:

- Tick or clear a `- [ ]` box. The board finds the line in the doc as it is on disk, so an agent's note elsewhere in the doc since the view loaded does not get in the way. When that line is gone or already shows the new state, the board refuses the tap and reloads the doc.
- Press Edit beside a `##` heading to edit that section as plain text. A counter shows the size against the 16 KiB limit. Save writes the section, and Cancel asks first when you changed the text. The text cannot hold a `#` or `##` heading (use `###`) or an open code fence. Line breaks are saved as LF.

If the section changed since you opened it, the save is refused. Your text stays in the box, the section as it is now shows below it, and Save over it writes your text anyway. A board update never redraws an open editor. The unsaved text also lives in the browser's local storage, so it comes back after a page reload or a closed panel, until you save or cancel.

The repo, owner, project, status and kind boxes work the same way, built on one combobox. Each lists its choices with an "all" or "any" row first. The repo box lists the repos that have plan docs. Typing keeps the choices whose text holds the letters in order, best match first, and a hit at a word start or in a run ranks higher. The repo box also matches the folder name. The owner box leads with two rows that are not sessions. "(assigned)" shows cards that have an owner session. "(unassigned)" shows cards whose owner is empty, null, missing or the text `none`, the explicit unowned marker. A session literally named "(assigned)" stays its own row below them. An empty owner box shows every card. On the phone layout the status box is hidden, because the tabs replace it. Arrow keys move the highlight, Enter or a click picks, Esc closes the list, and Tab leaves without a pick. Pick the "all" row, or empty the box and press Esc, to clear the filter. The pick does not survive a page reload. The matcher has a node test: `node home/plans/tests/fuzzy.test.mjs`. `tests/test_board_fuzzy.py` runs it in the `plans` check step. The owner, project, status and kind boxes list only values found on cards that pass the other filters, the repo pick and the Needs me box. A box ignores its own pick, and the picked value stays listed so it can be cleared, unless no card has it any more, and then the pick resets. The repo box does not narrow, so a repo pick can still show no cards. The lists show no counts and the board columns do not change. The "Needs me" box shows only cards waiting on the owner. The `?` icon in the header (or the `?` key) opens a help modal that lists every key in groups. Esc, a click outside it or its X closes it, and it closes Settings when it opens. The gear next to it (or `,`) opens the Settings side panel (a bottom sheet on the phone), whose theme box picks one of the 16 dark Oasis themes, or Follow desktop (the default), which paints the theme in `$XDG_STATE_HOME/hypr/theme` and falls back to night when that file is missing. A desktop theme switch repaints an open board within a poll. The page caches the last desktop theme, so a reload paints it before the board loads. A pick is saved in the browser's localStorage. The theme colors are a generated block in `board.html`: run `home/plans/.local/lib/plans/gen_board_themes.py` after oasis.nvim changes.

A drag moves a card within its lane, to another status, another place or both. A drop takes the midpoint of the ranks around it. When there is no gap, the board renumbers the repo in steps of 10.

Each write goes through the same safe write path as `plans set`, and the board compares against the values it showed. If an agent changed one of those keys since the board last loaded, the write is refused. The card snaps back and a message names the keys. A renumber skips a doc that an agent re-ranked meanwhile, keeps the agent's rank and says which doc it skipped. Status and owner follow the rules of `plans set`, and an owner change clears `owner_host` as `handoff` does. The other keys are read-only on the board.

A card owned on another host (see `owner_host` under [Usage](#usage)) has a dashed border and an `on <host>, read-only` badge. The board refuses every write to it (drag, `H` `L` `J` `K`, owner, cancel, a checkbox, a section edit) and names the host, and a renumber skips it. Edit it on that host's board. A card with no `owner_host` stays editable on every board.

`e` uses the terminal launcher that the Hyprland config writes (`~/.local/state/hypr/bin/term`), else `$TERMINAL`. The editor is `$VISUAL`, then `$EDITOR`, then `nvim`. The user service does not see the shell's `$EDITOR`; if it should differ, run `systemctl --user set-environment EDITOR=...`, then `systemctl --user restart plans-serve`, because the setting reaches only processes that start later. `VISUAL` wins over `EDITOR`, so set `VISUAL` instead if the manager already has one.

`e` also opens a read-only card owned on another host. A save there writes the file outside the store lock and the host rule, so the other host's copy can clash in sync.

The board listens on 127.0.0.1 only and has no login. It refuses a request whose Host header is not `127.0.0.1` or `localhost` on its port, unless `remote.json` opens the phone host (see [On the phone](#on-the-phone)). A write also needs the board's own request header, so a page on another site cannot write.

### A second board on a headless host

An agent host (`./install.sh --agent-host`, see [the installer](../../lib/install/README.md#agent-host)) runs its own `plans serve` from boot: linger is on and a drop-in wants the unit from `default.target`. Write its `remote.json`, then run `systemctl --user restart plans-serve` (the board reads the file only at startup, and the installer has already started it) and `tailscale serve --bg --https=443 http://127.0.0.1:8765`, so the board has its own tailnet address. Each board edits only the docs owned on its own host and shows the others read-only. The host has no Wayland session, so the board reports that to the page and `e` is gone from the help modal and only says so when pressed.

### On the phone

The board opens on a phone over Tailscale. `tailscale serve` takes HTTPS on the laptop's MagicDNS name and passes each request to the board on 127.0.0.1. Setup, once:

1. In the [Tailscale admin console](https://login.tailscale.com/admin/dns), turn on MagicDNS and HTTPS certificates.
2. Write `~/.config/plans/remote.json` with the laptop's MagicDNS name and your tailnet login. `tailscale status --json` shows both, under `Self.DNSName` and `User.<id>.LoginName`:

   ```json
   {"host": "laptop.tail1234.ts.net", "login": "you@github"}
   ```

3. Restart the board: `systemctl --user restart plans-serve`. It reads the file at start and prints the phone address.
4. Run `tailscale serve --bg --https=443 http://127.0.0.1:8765`. The setting survives reboots. `tailscale serve reset` removes it.
5. Open `https://<host>` on the phone, with Tailscale on.

Without `remote.json` the board answers on 127.0.0.1 and `localhost` only, as before. A broken file keeps it that way and says so in the journal.

The board serves the phone host only when the request carries a `Tailscale-User-Login` header equal to `login`. `tailscale serve` sets that header itself and drops any copy the client sent, and it sends none for a tagged device or a Funnel request. So another tailnet user, a shared device or the open internet gets a 403. The board still listens on 127.0.0.1 only, so nothing but `tailscale serve` and local programs reach it. A local program can send any header, as it can already use the board today. A write from the phone needs the same board header, with the phone page's own origin.

Below 600 pixels wide, the board shows one status at a time. A tab per status holds a count, and a sideways swipe moves to the next or previous tab. It opens on building. A tap on a card opens a sheet with the status buttons, rank up and down, the owner field, and the rendered doc with its checkboxes and section editor. Each button writes through the same path as the desktop keys, with the same refusals and the same question before blocked or done. The phone has no cancel and cannot open a doc in the editor (`e`), and the server refuses both from the phone host.

### The laptop key

The laptop and the phone reach the board through the same `tailscale serve` address with the same login, so the server cannot tell them apart by the request. A secret does: the laptop key. With `remote.json` set, `plans serve` creates it once at `$XDG_STATE_HOME/plans/laptop-key` (mode 0600, directory 0700) and keeps it across restarts. The launcher reads it and opens `https://<host>/#laptop-key=<key>`. A browser never sends the fragment. The page strips it from the address at once, saves the key in localStorage and sends it as `X-Plans-Laptop-Key` on every write. From the tailnet address, `/api/open` and `/api/cancel` need that header to match the key. Requests to 127.0.0.1 need no key. Without a key the board refuses both and says to open it from the laptop launcher. An unreadable or malformed key file, or one that others can read, turns the key off and says so in the journal. The board keeps serving. To change the key, delete the file and restart `plans serve`.

The key passes through `xdg-open`'s command line and the browser's, where local programs can read it. That gives them nothing new: they can already reach 127.0.0.1. The browser's history keeps the address it opened, fragment included, so a history sync to the phone would carry the key there.

## Backup

`.plans/` and `.logs/` are git-ignored, so git holds no copy. `.logs/` goes in whole, so the archives that `close` and `cancel` make are backed up and restored with it. Nothing prunes them. `plans backup` snapshots both folders of every repo under the roots (the same repos as `--all`) with restic, encrypted, into the rclone remote `gdrive:backups/plans`. It skips the caches of Firefox profiles that agent rigs leave under `.logs/`: `cache2`, `startupCache` and `storage/default/*/cache`, each only directly under a `profiles/<name>/` folder. Before each snapshot it clears stale locks (`restic unlock`, which leaves a live run's lock alone). After it, it prunes with keep-hourly 48 and keep-daily 30. Set `PLANS_BACKUP_REPO` or `PLANS_BACKUP_PASSWORD_FILE` to use another restic repo or password file.

One-time setup:

1. `rclone config`: make a Google Drive remote named `gdrive`.
2. `plans backup --init`: writes a random password to `~/.config/plans/backup-password` (mode 600, never tracked) and creates the restic repo. It never overwrites an existing password file.
3. Copy that password into the password manager. Without it the backups cannot be read.
4. `systemctl --user enable --now plans-backup.timer`. `just stow plans` installs the units, but nothing enables them. The timer runs `plans-backup.service` hourly and catches up after a missed run (`Persistent=true`). The service reads the roots like the board service does, so list every root in `~/.config/plans/roots`.

A failed run sends a desktop notification and exits 1. A run that exceeds 30 minutes is killed by systemd, and `plans-backup-notify.service` (via `OnFailure=`) sends the notification instead. Restic exit 3 (some files unreadable, snapshot made) is a warning, not a failure. `journalctl --user -u plans-backup` has the restic error.

Restore, for example on a new machine after you clone the repos:

```bash
plans restore --list                         # snapshot id, time, host, repo count
plans restore latest                         # dry run: restores to a temp folder, lists new and differing files
plans restore latest --repo dotfiles         # only one repo: a path under the roots, or its folder name
plans restore latest --apply                 # copy the restored files into place
```

Without `--apply` nothing changes. `--apply` overwrites differing files and adds missing ones, and it never deletes a file the snapshot lacks. It skips and reports (exit 1) a snapshot repo that is not under the roots or not cloned here, and refuses a `--repo` path outside the roots. It never writes outside a repo's `.plans/` or `.logs/`, even through a symlink.

## Front matter

```yaml
---
id: agent-workflow-plans-cli
project: agent-workflow
kind: feature
status: building
owner_session: dotfiles-56
rank: 10
depends_on: [other-id]
waiting_on: "owner: pick a colour"
issue: none
pr: 12
branch: feat/plans-cli
fix_rounds: 0
updated: "2026-11-05"
---
```

| Key | Value |
| --- | --- |
| `id` | the file name without `.md`, unique in the repo |
| `project` | the folder under `.plans/` |
| `kind` | feature, bug, refactor, docs, chore, research or design |
| `status` | idea, planned, approved, building, review, blocked, parked or done |
| `owner_session` | a session name, or `none` (an empty or missing value counts as `none`, and lint flags it) |
| `owner_session_id`, `owner_session_pid` | the owner's session id and pid, `""` when unknown; optional, and a new owner name clears them |
| `owner_host` | the host the owner session runs on, written by `claim`, `""` when unset; optional, and a new owner name clears it |
| `last_owner_session`, `last_owner_session_id` | the dead owner that a release freed the doc from, `""` once anyone writes `owner_session`; optional |
| `handed_by` | the orchestrator that handed the piece to an overseer (a session named `ov-*`), `""` or `none` when unset; optional, see Watch |
| `rank` | one order per repo, lowest first, in steps of 10 |
| `depends_on` | the ids that must be finished first |
| `waiting_on` | what the doc waits on the owner for, else `""` |
| `issue`, `pr`, `branch` | a number, a URL or a name, else `none` |
| `fix_rounds` | the review fix rounds the piece has had; a doc without the key holds 0 |
| `updated` | the date of the last write, set by every write |

`kind` is the Conventional Commits type of the PR that ships the piece. A test-only fix is a bug, and a rename is a refactor.

The front matter is a strict subset of YAML: flat `key: value` lines, one-line `[a, b]` lists and double-quoted strings. A quoted string takes only the escapes `\"` and `\\`. Comments, blank lines, nested keys and single quotes are errors. A bare value that YAML reads as a bool, null, float or date (`yes`, `null`, `1.5`, `2026-11-05`) must be quoted. So must a value that holds `: ` or ` #`.

The body has five `##` sections: Goal, Decisions, Plan, Open questions and Owner checks. Open questions holds only `- [ ]` and `- [x]` items. An indented line continues the item above it.

## Code

`.local/bin/plans` is the entry point. It finds the library from its own real path and calls `cli.main()`. The library is the package in `.local/lib/plans/plans/`:

- `parse.py`: the front matter subset and the body sections, read into a `Doc`. `Doc.render` writes changes back line by line, and `toggle_line` and `replace_section` edit the body for the board and `plans note`. Start here.
- `store.py`: the safe write path (`update`, `update_body`, `create`). Both the CLI and the board write only through it.
- `answer.py`: `plans answer`, the tick and the Decisions line in one write.
- `validate.py`: the lint rules, the old-layout detection and the finding for each Syncthing conflict copy.
- `query.py`: a repo's docs by glob (there is no index file; a `*.sync-conflict-*` copy is no doc, and `conflict_paths` lists the copies), and the `ls`, `next`, `waiting` and `questions` queries.
- `roots.py`: the main checkout from a worktree or a submodule, and the repos for `--all`.
- `backup.py`: `plans backup` and `plans restore`: the restic calls, the path selection from `roots.py`, the restore diff and the guarded copy.
- `gh.py`: the `lint --gh` checks, the merged-PR warning on `waiting_on`, and the `gh` runner.
- `retire.py`: `close` and `cancel`: the step list (the dry run and the board's prompt), the log archive and the ordered apply.
- `issues.py`: the issue check of `next`: the ranking rule, the GitHub calls and the cache.
- `liveness.py`: the dead-owner check on the stored pid and host, the release write every read runs, and the take-back that `reclaim` runs.
- `watch.py`: `plans watch`: the event rules, the poll loop, the state file and the takeover between two starts. `watched_by` decides the scope.
- `cli.py`: argument parsing and output only.
- `server.py`: `plans serve`, the board's HTTP API (the body edits are `toggle_task` and `edit_section`), the mtime watcher and the event stream, and the phone check (`remote.json`, `Handler.is_remote`) with the laptop key (`load_laptop_key`, `Handler.has_laptop_key`). `board.html` is the whole page, plain JavaScript with no build step. Its phone layout starts at `render_phone`, and the sheet there is also the desktop doc view. The markdown renderer sits between the `markdown:start` and `markdown:end` markers, and the rule for which cards animate between `lock-on:start` and `lock-on:end`. `fonts/` holds the two woff2 fonts that `/fonts/` serves, converted from the TTFs in google/fonts, with their licence texts.

`.config/systemd/user/plans-serve.service` runs `plans serve`. `plans` is stowed unfolded (see [stowing](../../lib/install/README.md#stowing)), so the unit links in beside the other packages' units.
`.config/systemd/user/plans-backup.service` and `plans-backup.timer` run `plans backup` hourly, and `plans-backup-notify.service` notifies when systemd kills a run. `test_backup.py` drives backup and restore with a stub `restic` on PATH.

`tests/` holds the unittest suite, which the `plans` check step runs (see [the check runner](../../lib/check/README.md)). `test_issues.py` drives the issue check with a stub `gh`. `test_store.py` races forked writers on one doc. `test_watch.py` runs the poll loop on a fake clock, and the takeover, stop and kill paths on real processes. `test_liveness.py` judges processes it spawns and a fake `/proc`, which the other tests use too. `markdown.test.mjs` feeds the renderer hostile and random docs and checks that only its own tags and attributes come out, and `test_board_markdown.py` runs it, as `test_board_fuzzy.py` runs `fuzzy.test.mjs`. `help_keys.test.mjs` fails when the help modal and the board's key map list different keys, and `card_motion.test.mjs` checks that a re-render never replays a card's motion. `test_board_fuzzy.py` runs both. `test_server.py` covers the board's reads, the font route, the phone host and login check, the doc text, the watcher and shutdown, and `test_server_writes.py` its writes and conflicts, from the laptop and the phone, the body edits included. `test_server_laptop_key.py` covers the key file and the gate it opens, and runs `laptop_key.test.mjs`, which checks that the page takes the key from the fragment and strips it. `test_board_themes.py` checks the generated theme block (contrast, and a regenerate-and-diff when `repos/oasis.nvim` exists), that the look takes every colour from the theme roles, and the desktop theme read, and runs `theme.test.mjs` for the choice logic. `test_retire.py` drives `close` and `cancel` with a fake `gh` and a `git` wrapper on PATH, so no test reaches GitHub or a real repo.
