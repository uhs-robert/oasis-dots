---
name: lock-preview
description: Preview a lock-screen skin in a shadow bar and screenshot it, including the GoldenEye drawn version without the footage frames. Use when testing lock skins, the greeter look or lock input.
---

# Lock preview

Runs the preview inside a `shadow` bar (invisible nested Hyprland), so it is safe at any time and never touches the owner's screen or input.

```
.claude/skills/lock-preview/lock-preview.sh show <skin> [--no-frames]   # open it, wait for the layer, print the PNG path
.claude/skills/lock-preview/lock-preview.sh shot                       # another screenshot of the open preview
.claude/skills/lock-preview/lock-preview.sh keys <wtype args>          # e.g. `keys 3`, `keys -M shift -k Return -m shift`
.claude/skills/lock-preview/lock-preview.sh close                      # preview_close
.claude/skills/lock-preview/lock-preview.sh down                       # stop the shadows
```

Skins: `simple`, `crt`, `tie`, `ff7`, `mgs2`, `ocarina`, `goldeneye`. Read the PNG that `show` prints and delete it when done.

`show` starts the shadow `lockprev` when it is not running and reuses it otherwise; run `down` when finished. `--no-frames` uses a second shadow, `lockbare`, whose throwaway HOME has no GoldenEye footage frames, so the drawn GoldenEye shows. Shadows seed the frames only when `SHADOW_GOLDENEYE_FRAMES=1`, which `lockprev` sets. The bar comes from the checkout you run it in, so to preview a branch use `shadow.sh up <name> <branch>` and drive it with `shadow.sh ipc <name> lock preview <skin>` and `shadow.sh shot <name> quickshell-lock-preview`.

In the preview: Esc and `q` close it, digits 1-5 switch fake phases (5 is the screensaver), Enter fails, Shift+Enter unlocks. The preview does not draw the `-- INSERT --` indicator; a real lock does. Lock input follows the vim model: NORMAL with nothing typed (h/j/k/l navigate menus, h/l do nothing on vertical lists), `i` or any other printable key enters INSERT, Esc on an empty buffer returns to NORMAL.

## Greeter through the real-hardware path

`just greeter-preview` opens one `FloatingWindow`, which skips the per-screen `PanelWindow` path the login screen takes on hardware; that hid the G3b font-order bug (#1028). To exercise the real path:

```
.claude/skills/lock-preview/greeter-preview.sh [--name greeter] [--scale 1.6] [--size 2560x1600] [--out PATH] [--extra-skin FILE] [--style NAME] [--wait SECS] [--check-log]
```

It stages the greeter from this checkout, brings up a shadow (`--name`, default `greeter`) at that size and scale (Hyprland rejects a scale that does not divide the size), and runs the staged greeter with `env -i`, a throwaway HOME and no `FONTCONFIG_FILE`, so only the bundled fonts can supply Barlow. `QS_GREETER_SCREENS=1` makes the preview build its screens instead of the window; it is opt-in because those windows are an exclusive-keyboard overlay. It prints the `greeter: fonts_ready=<bool> at screen build` log line and the `qs-greeter` layer PNG, then takes the shadow down. `fonts_ready=true` and a Barlow title is a pass; `false` or a wide fallback title is the G3b bug. Never set `QS_GREETER_SCREENS` outside a shadow.

`--extra-skin FILE` copies a skin into the staged tree and `--style NAME` makes the staged greeter show it (it reads a temp data dir instead of `/var/lib/qs-greeter`). Neither touches the repo or `/etc/greetd`. `--wait SECS` waits that long before the screenshot (default 2). `--check-log` prints the greeter's pid and its skin and watcher log lines, and exits 3 on any WARN line from a skin file.

## Skin fallback tests

A skin that hits a script error at run time is swapped for the generic screen (the lock README's skin contract). Two scripts test it, both in their own shadows:

```
.claude/skills/lock-preview/skin-walk.sh [--name SHADOW] [--with-fixture] [skin...]   # pre-merge: fails on any skin warning
.claude/skills/lock-preview/fallback-test.sh [--name fbtest] [--out DIR] [--keep] [test...]   # the swap's risky paths
```

`skin-walk.sh` is a manual pre-merge check for any change to a skin or the lock: it is not in `lib/check.sh` yet (the lock README says why). Without `--name` it picks unused shadow names per run, so parallel walks never stop each other's shadows. Per skin it opens the preview, walks phases 1-5, then `i`, a letter, Return and Shift+Return, and fails on any new WARN line from `features/lock/skins/` (a missing avatar and the known bugs in `skin-walk.baseline` excepted; delete a baseline line in the PR that fixes it). Then it runs `greeter-preview.sh --style <skin> --check-log`. `--with-fixture` adds the broken fixture, so the walk must fail. It takes a few minutes.

`fallback-test.sh` locks the shadow's own Hyprland, never the owner's screen, and never sends Return to a lock (that starts real PAM, and wrong tries count towards `pam_faillock`). It patches a test IPC target `lock_test` into the shadow's copy of `Lock.qml` only (snapshot, grant, checking, typing, style) and refuses to write outside the shadow's config copy. Tests: `lifecycle` (one `qs log` watcher per lock or preview, none after unlock, a quick relock or a reload), `noisy` (a skin that logs 200 lines while loading still swaps), `checking` (a swap keeps the buffer and the PAM state), `unlock` (a failure around the grant never stops the unlock), `monitors` (a second output: one screen's failure swaps both, moving focus is no theft), `other` (another skin's errors), `late` (an ended lock's errors), `keys` and `guards` (the key and focus guards), `dead` (no working `qs`: nothing swaps, nothing retries) and `greeter`. It prints one `ok` or `FAIL` line per check and the shots to read. About 6 minutes.

`fixtures/Broken.qml` is the skin both use. It lives outside every skin folder, so the live system never sees it. The first word of `$XDG_RUNTIME_DIR/broken-skin-mode` picks its failure when it loads (see the file's header); without the file it throws while loading.
