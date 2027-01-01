---
name: readme-captures
description: Script screenshots and short videos of the desktop for the oasis-dots README (the assets branch), and re-shoot the style gallery's pictures. Use when making or redoing README images or recordings, when releasing, or when a style's bar, Weather menu or volume OSD has changed.
---

# README captures

Start with `demo/stills.sh`: it takes nearly every README still in a shadow bar and builds a contact sheet ([how](../../../demo/README.md#stills)). The notes below are for shots it does not cover and for recordings.

README images live on the `assets` branch under `docs/`, and the README links their raw URLs. Bar, popup and lock-screen shots can come from the `shadow` skill, which never shows a private window: `.claude/skills/shadow/shadow.sh up <name> [--size WxH]`, then `ipc <name> ...` and `shot <name> [<layer>]`. For a lock skin, `.claude/skills/lock-preview/lock-preview.sh show <skin>` does the same in its own shadow and prints the screenshot path. A shadow shows canned weather, so for a published shot set `SHADOW_REAL_WEATHER=1` on the command that brings the shadow up (`shadow.sh up`, or the first `lock-preview.sh show`). Use the live desktop only for shots that need real windows or the wallpaper, and only when the owner says they've stepped away.

- **Privacy:** never show real SSIDs or the real location. A shadow bar already shows a spoofed place (`shadow.sh` seeds its own `weather.local.json` with fixed public coordinates and the name "Kokiri Forest" and never copies the owner's). For a live-desktop shot, spoof it with latitude, longitude and `location_name` in `weather.local.json` in the Quickshell state dir (`~/.local/state/quickshell/`), and restore it afterwards.
- **Submaps:** Hyprland binds ignore `wtype` modifier combos. Enter submaps with `hyprctl eval 'hl.dispatch(hl.dsp.submap("Leader"))'` and reset with `hyprctl eval 'hl.dispatch(hl.dsp.submap("reset"))'`. Call HyprVim directly, e.g. `hyprctl eval 'require("hyprvim.vim").command.prompt()'`. Any `wtype` key drops Hyprland out of a submap entered that way, so submap binds can't be driven by simulated keys; ask the owner to press them if required.
- **Lock preview keys:** Esc and `q` close; digits 1-5 switch the fake phases; Enter fails; Shift+Enter unlocks. Go back through a menu's own "Back" item, never Esc, and type letter-only passwords without `q`. Ocarina: the first Enter only ignites the logo, a second opens file select. MGS2 menus use j/k.
- **Region selector:** wait for the `quickshell-region` layer, then about 1 s more, before `wtype`, or keys leak into the window below. Its zoom persists between opens, so reset it with `o` four times. The loupe follows the moving end, so end a selection on text.
- **Recording:** `wf-recorder -o <output> -r 30`, then convert to animated WebP with ffmpeg `libwebp` (fps 12, width 1000-1200, quality 40-55). Paired videos must match exactly; check frame counts with PIL.
- **Hero background:** nvim on README.md at `35G$` (topline 1), in a separate `tmux -L demo` session "Config" (windows yazi and zsh, automatic-rename off), inside `kitty --class kitty-tmux-config` on an empty workspace. The separate tmux server leaves the owner's sessions alone. `:e!` changes the view, so redo `gg35G$`.

## Style gallery pictures

Settings shows one picture per style: the right end of the bar, the upper part of the Weather menu, and the volume OSD moved in beside it from where it really shows. Each shows the style with its default options and palette, and every user sees the same ones: they do not follow a user's options. The forecast is the made-up one of the weather fixture. The pictures are tracked in `home/quickshell/.config/quickshell/assets/style-previews/<style>.webp`.

```sh
demo/style-pictures.sh                  # every style, into the repo
demo/style-pictures.sh metroid ps1      # only these
demo/style-pictures.sh --out DIR        # into DIR, leaving the shipped ones alone
```

**At each release**, run `demo/style-pictures.sh`, look at every picture that changed and commit them. The run shoots the checkout the script is in, from tracked files only, so it needs no tidying of your own config first; a picture is replaced only after a good shot.

A run fails when the menu or the OSD does not show, or the OSD does not fit beside the menu. It cannot tell whether a picture looks right or shows something private, so look for both: art cut off, a half-drawn menu, a host or user name, a path, a place.
