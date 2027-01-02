# README media kit

Two scripts make the images and videos in the main README: `stills.sh` for the screenshots, `showcase.sh` for the video. A third, `style-pictures.sh`, shoots the pictures Settings shows of each style (its bar, Weather menu and volume OSD, with its default options and palette, re-shot at each release) ([how](../.claude/skills/readme-captures/SKILL.md#style-gallery-pictures)). None publishes anything.

## Stills

`stills.sh` takes the README screenshots in a [shadow bar](../.claude/skills/shadow/SKILL.md), an invisible copy of the desktop, so it is safe to run while you work. It fills that desktop with a fake location, calendar, notifications and audio, and writes WebP files plus `contact-sheet.png` into `~/Pictures/oasis-stills/<time>/`.

```sh
demo/stills.sh                      # everything
demo/stills.sh weather bars         # only these groups
STILLS_WALLPAPER=~/some.png demo/stills.sh bars   # a wallpaper behind the bar
```

The groups are `bars`, `weather`, `volume`, `settings`, `calendar`, `notifications`, `region`, `lock`, `whichkey`, `keybinds`, `prompt` and `overview`. Take all weather shots in one run, so their forecasts match. To save time, run groups side by side with a different `STILLS_SHADOW` name (8 characters at most) and `STILLS_OUT_DIR` each.

`whichkey` replays the last menu HyprVim drew, so open the Leader menu once first. `keybinds` lists your live binds, and `prompt` builds its data from the HyprVim checkout through `prompt-spec.lua`. The animated lock screens and the wallpaper grid are not covered.

## Showcase video

A scripted take for the README video: `showcase.sh` drives the real desktop, and a standalone overlay (`overlay/`, run with `qs -p`) shows each keybind as key caps before it fires. It is separate from the live bar and never loaded by it. Run everything from a terminal on another output than `DEMO_OUTPUT` (default: the landscape 1920x1080 output, so nothing is scaled; set it to a connector name to choose); the script refuses to type into that terminal or to start while it sits on the output.

Needs `hyprctl`, `jq`, `wtype`, `qs`, `tmux`, `grim`, `wpctl`, `python3` with PIL, plus `wf-recorder`, `ffmpeg` and `pactl` to record. Plug in first: style transitions and the keeptabs pulse are skipped on battery, so the script aborts there.

### The stage

The video opens on an empty `DEMO_OUTPUT` and launches a session named "Demo" from the session picker. That session is personal config, not part of this repo: add it in your `custom/sessions.lua` with Neovim beside yazi on the output's first workspace, the agent on its second, btop and lazygit on its third, and the repo page on its fifth (the overview beat carries the two onto it for the `:layout` beat):

```lua
local demo_stage = os.getenv("HOME") .. "/dotfiles/demo/stage-tmux.sh"
local function demo_term(ws, session, delay)
  return Sessions.term({ monitor = 2, ws = ws, exec = demo_stage .. " " .. session, class_suffix = "tmux-" .. session, delay = delay })
end
Sessions.add("🌵 Demo", {
  demo_term(1, "dotfiles"),
  demo_term(1, "files", 1000),
  demo_term(2, "agent", 1500),
  demo_term(3, "monitor", 2000),
  demo_term(3, "git", 2500),
  { monitor = 2, ws = 5, cmd = "firefox --private-window https://github.com/uhs-robert/oasis-dots", class = "firefox", delay = 3000 },
})
```

`stage-tmux.sh` builds one-pane tmux sessions in this repo: `dotfiles` (Neovim's dashboard), `files` (yazi on `home/`), `agent` (Claude Code on Sonnet, `DEMO_AGENT_CMD`), `monitor` (btop) and `git` (lazygit). On the default tmux server they are named `demo-dotfiles`, `demo-files` and so on, so they stay clear of your own sessions: the script refuses to attach a session of one of those names that it did not create, and `kill` leaves it running. The names also lead the kitty titles, which the overview beat searches.

### Usage

```sh
demo/showcase.sh list               # beat names
demo/showcase.sh stage              # no mail or notification module, weather, DND, Moonlight with Sync Neovim, follow-style sounds, a pinned wallpaper, Neovim style, overlay
demo/showcase.sh beat palettes      # rehearse one beat, with its off-camera setup
demo/showcase.sh all                # every beat, no recording
demo/showcase.sh record             # stage, one continuous take into ~/Videos/Recordings/showcase-<time>/, restore, edit
demo/showcase.sh edit <dir>         # loudness-normalise the take into showcase.mp4
demo/showcase.sh hero <dir> [s-e ...] # the README hero as hero.webp: palettes through styles, or the given second ranges
demo/showcase.sh restore            # put back style, palette, Sync Neovim, DND, sounds, volume, weather, bar layout and the wallpaper rotator
demo/showcase.sh reset              # end the stage's tmux sessions and close its windows
demo/showcase.sh --dry-run record   # print every step without running it
```

`stage` hides the bar's mail and notification modules on every monitor, so neither the unread mail count nor the notification badge is filmed, and `restore` puts `bars.json` back. The copy it restores from is kept in `~/.local/state/oasis-demo/` (under `$XDG_STATE_HOME` if set), so `restore` still works after a logout or reboot. The MGS2 lock screen in the unlock beat still draws the unread notification count (`MSG 001`).

Beats after `session` expect its windows, and `keeptabs` waits for the agent that `kickoff` started. Rehearse a beat on its own, then `restore` and `reset` to start the take from an empty output. The styles beat steps the volume to show its OSD (down when it starts above 70%), and a rehearsal puts it back when it exits.

The region beat finds the dashboard logo in a screenshot of the output and steers the selector onto its exact edges (`DEMO_REGION_RECT="x y w h"` overrides the detection; the screenshot is kept in `$XDG_RUNTIME_DIR/oasis-demo/`).

The take is one continuous recording with the default sink's monitor as audio (`DEMO_AUDIO=none` for silence): background music plays throughout, so nothing is cut or sped up and every step runs on camera. `record` notes when each beat starts in `marks.txt`, which `hero` uses to cut its loop.

### Tuning

Everything is an environment variable with a default at the top of the script: `DEMO_OUTPUT`, `DEMO_PASSWORD` (letters only, no `q`), `DEMO_FPS`, `DEMO_OUT_DIR`, `DEMO_AUDIO`, `DEMO_LOCATION`, `DEMO_SESSION_QUERY`, `DEMO_SEARCH_TEXT`, `DEMO_AGENT_PROMPT`, `DEMO_START_STYLE`, `DEMO_PALETTES`, `DEMO_STYLES` (`id:filter` pairs), `DEMO_WALLPAPER` (one image for the whole take; empty pins whatever the output shows at `stage`), `DEMO_MUSIC_PLAYER` and `DEMO_MUSIC_AT` (background music started when the unlock ends, for the cava bar), and one `T_*` variable per delay, for example `T_SURFACE_HOLD=2 demo/showcase.sh beat styles`.

The protected terminal is `DEMO_PROTECT_PID` (default `$KITTY_PID`). kitty shares one pid across its windows, so only the stage's own terminals (`kitty-tmux-dotfiles`, `kitty-tmux-agent`) are excluded, by class, and `DEMO_PROTECT_ADDR` pins exact window addresses.
