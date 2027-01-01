<p align="center">
  <img
    src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/logo.png"
    width="auto" height="128" alt="Oasis logo" />
</p>
<h1 align="center">oasis-dots</h1>
<p align="center">
  <a href="https://github.com/uhs-robert/oasis-dots/stargazers"><img src="https://img.shields.io/github/stars/uhs-robert/oasis-dots?colorA=192330&colorB=khaki&style=for-the-badge&cacheSeconds=4300" alt="Stargazers"></a>
  <a href="https://github.com/uhs-robert/oasis-dots/issues"><img src="https://img.shields.io/github/issues/uhs-robert/oasis-dots?colorA=192330&colorB=skyblue&style=for-the-badge&cacheSeconds=4300" alt="Issues"></a>
  <a href="https://github.com/uhs-robert/oasis-dots/graphs/contributors"><img src="https://img.shields.io/github/contributors/uhs-robert/oasis-dots?colorA=192330&colorB=8FD1C7&style=for-the-badge&cacheSeconds=4300" alt="Contributors"></a>
  <a href="https://github.com/uhs-robert/oasis-dots/network/members"><img src="https://img.shields.io/github/forks/uhs-robert/oasis-dots?colorA=192330&colorB=C799FF&style=for-the-badge&cacheSeconds=4300" alt="Forks"></a>
  <a href="https://discord.gg/b7y5CGVGTB"><img src="https://img.shields.io/discord/1554625284068741140?label=discord&logo=discord&logoColor=white&colorA=192330&colorB=5865F2&style=for-the-badge&cacheSeconds=4300" alt="Discord"></a>
</p>
<p align="center">Oasis-themed dotfiles for Arch Linux and Hyprland using Quickshell.</p>

<p align="center">
  <a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/hero-v4.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/hero-v4.webp" width="100%" alt="Switching palettes, then the FF7, GoldenEye and Game Boy styles opening the same calendar, weather and volume popups"></a>
  <br>
  <a href="https://github.com/uhs-robert/oasis-dots/releases/tag/v1.0.0">Watch the full showcase with sound</a>
</p>

## 🖥️ Overview

An Arch Linux desktop on Hyprland, driven from the keyboard with vim binds and modes; no need for a mouse.

- [Hyprland](home/hypr/.config/hypr/README.md), configured in Lua, with [HyprVim](https://github.com/uhs-robert/hyprvim) for Vim-modal window management and which-key hints.
- A [Quickshell](home/quickshell/.config/quickshell/README.md) desktop shell: per-monitor bars, popups, notifications, pickers, a workspace overview, a Settings panel and the lock screen.
  - It comes in swappable styles, from a clean modern look to multiple different retro gaming eras.
- [Oasis](https://github.com/uhs-robert/oasis.nvim) color themes across everything.
- A greetd login screen that reuses the lock screen's look, with tuigreet as a fallback.

> [!NOTE]
> Managed with [GNU Stow](https://www.gnu.org/software/stow/); packages live under `home/`.

**Requirements:** Arch Linux and a Hyprland build with the Lua config API (the `hl` global) and the `start-hyprland` launcher. The current `hyprland` package from the Arch repos, which the installer pulls in, provides both. The Quickshell config is tested with Quickshell 0.3.2; the installer warns when `qs` is older.

## 🎹 Keyboard First, for Vim Users

> Manage your GUI, TUI, and everything in-between with just a keyboard and vim modes/motions.

Oasis brings Vim to Hyprland with [HyprVim](https://github.com/uhs-robert/hyprvim) and takes it even further beyond with virtual cursors, mouse emulation, and full keyboard navigation. Every menu, picker, and setting is accessed and controlled by vim modes/binds.

### Screenshot, Video Recorder, Color Picker

Even the screenshot/video recorder/color picker can be steered with nothing but your keyboard.

<p align="center">
  <a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/region-ps1.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/region-ps1.webp" width="100%" alt="The PS1 region selector, steered with hjkl, with its zoom scope"></a>
  <br><em><strong>Screenshot region selector:</strong> move, anchor and resize with <code>hjkl</code>, zoom with <code>i</code>/<code>o</code></em>
</p>

### Which-key and keybind search/run

Learn the keybinds like you do in NeoVim with which-key upon submap entry. Search/run any keybind with `SUPER + /`:

<table>
  <tr>
    <td align="center" width="34%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01-framed/whichkey-leader.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01-framed/whichkey-leader.webp" width="100%" alt="Which-key"></a><br><strong>Which-key</strong><br><em>Submaps list their keys (PSX style)</em></td>
    <td align="center" width="66%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/picker-keybinds.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/picker-keybinds.webp" width="100%" alt="Keybind executor"></a><br><strong>Keybind Search/Run</strong><br><em><code>SUPER + /</code> fuzzy-searches binds in the mode you are in and runs the one you pick</em></td>
  </tr>
</table>

### HyprVim Command Mode

And control Hyprland via `:`, like Vim's **Command Mode**:

<table>
  <tr>
    <td><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/prompt-menu.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/prompt-menu.webp" width="100%" alt="HyprVim command prompt with fuzzy menu"></a><br/><p align="center">HyprVim Command Mode with fuzzy completion</p></td>
  </tr>
  <tr>
    <td><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/prompt-args.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/prompt-args.webp" width="100%" alt="HyprVim command prompt with argument hints"></a><br/><p align="center">Includes flag hints to teach arguments as you use</p></td>
  </tr>
</table>

### And Even More

- **Mouse from the keyboard:** `SUPER + C` enters the Cursor submap: `hjkl` moves the pointer (`SHIFT` for fast, `CTRL` for single pixels; `wasd` or both under Settings > Mouse & touchpad > Pointer keys), `SPACE`, `r` and `m` left, right and middle click (`CTRL` with one clicks and leaves), `e`/`y` scroll, and `f` or `t` drop [wl-kbptr](https://github.com/moverest/wl-kbptr) hint labels on screen to click anything in a couple of keystrokes, and `g` halves the screen toward the target with the movement keys. `v` grabs the item under the pointer to drag (move with the movement keys, `SPACE` drops, `ESC` cancels), and `SHIFT`, `CTRL` or `ALT` with `v` picks the drop spot with find, tile or split and drags there (needs `ydotool`, whose daemon runs while the Cursor or Quick Click submap is open, and write access to `/dev/uinput`, which the installer's udev rule gives the logged-in seat user at once).
- **Screen sharing:** the share picker opens the workspace overview with only shareable windows, so you pick a window, a whole monitor (`s`) or a region (`r`) by keyboard.
- **Scrolling capture:** grab a page longer than the screen and OCR it to text in one pass.
- **Displays:** arrange monitors in Settings with `hjkl`, with a countdown that reverts anything you don't confirm.

## 🎨 Styles

> Pick from over 15 different styles including `Oasis`, `Modern`, `NeoVim`, and more.

Powered by the [Oasis](https://github.com/uhs-robert/oasis.nvim) colorscheme palettes from NeoVim, also includes over 15 different styles to choose from in combination.

Styles transform the appearance of the bar, popups, menus, pickers, fonts, sounds, transitions, and the lock screen too. Every sound can be swapped for your own: see [Custom sounds and music](docs/sounds.md).

Pick a style in `Settings > Style` (`SUPER + SPACE` then `S`) and it swaps live.

More guides, including the bar, styles and the lock screen, are listed in [docs/README.md](docs/README.md).

> [!NOTE]
> **Styles include:** Oasis, Modern, Neovim, Terminal, CRT, NES, Game Boy, SNES, PSX, FF7, GoldenEye, PS2, TIE Fighter, Half-Life, Metroid and Reticle.

### 🍫 Bar Style Examples

Just a few example bars:

<table>
  <tr>
    <td width="15%" align="center"><strong>Oasis</strong><br><em>Default</em></td>
    <td><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/bar-oasis.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/bar-oasis.webp" width="100%" alt="Oasis bar"></a></td>
  </tr>
  <tr>
    <td width="15%" align="center"><strong>Modern</strong><br><em>Rounded</em></td>
    <td><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2026-12/bar-modern.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2026-12/bar-modern.webp" width="100%" alt="Modern bar"></a></td>
  </tr>
  <tr>
    <td width="15%" align="center"><strong>Neovim</strong><br><em>Lualine-style</em></td>
    <td><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/bar-neovim.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/bar-neovim.webp" width="100%" alt="Neovim bar"></a></td>
  </tr>
  <tr>
    <td width="15%" align="center"><strong>Metroid</strong><br><em>Combat visor</em></td>
    <td><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2026-12/bar-metroid.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2026-12/bar-metroid.webp" width="100%" alt="Metroid bar"></a></td>
  </tr>
  <tr>
    <td width="15%" align="center"><strong>PSX</strong><br><em>Retro PSX</em></td>
    <td><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/bar-ps1.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/bar-ps1.webp" width="100%" alt="PSX bar"></a></td>
  </tr>
  <tr>
    <td width="15%" align="center"><strong>Reticle</strong><br><em>Quiet instrument</em></td>
    <td><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/bar-reticle.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/bar-reticle.webp" width="100%" alt="Reticle bar"></a></td>
  </tr>
</table>

### 🌦️ Weather Module Examples

Just a few example weather modules:

<table>
  <tr>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-nes.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-nes.webp" width="100%" alt="NES weather"></a><br><strong>NES</strong><br><em>Dragon Quest bars</em></td>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-ff7.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-ff7.webp" width="100%" alt="FF7 weather"></a><br><strong>FF7</strong><br><em>Materia orbs</em></td>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-halflife.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-halflife.webp" width="100%" alt="Half-Life weather"></a><br><strong>Half-Life</strong><br><em>HEV suit readout</em></td>
  </tr>
</table>

<details>
<summary>🌤️ The weather popup in every other style</summary>

<table>
  <tr>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-oasis.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-oasis.webp" width="100%" alt="Oasis"></a><br><strong>Oasis</strong></td>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-modern.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-modern.webp" width="100%" alt="Modern"></a><br><strong>Modern</strong></td>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-neovim.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-neovim.webp" width="100%" alt="Neovim"></a><br><strong>Neovim</strong></td>
  </tr>
  <tr>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-terminal.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-terminal.webp" width="100%" alt="Terminal"></a><br><strong>Terminal</strong></td>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01-framed/weather-crt.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01-framed/weather-crt.webp" width="100%" alt="CRT"></a><br><strong>CRT</strong></td>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-gameboy.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-gameboy.webp" width="100%" alt="Game Boy"></a><br><strong>Game Boy</strong></td>
  </tr>
  <tr>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-snes.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-snes.webp" width="100%" alt="SNES"></a><br><strong>SNES</strong></td>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01-framed/weather-ps1.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01-framed/weather-ps1.webp" width="100%" alt="PSX"></a><br><strong>PSX</strong></td>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-goldeneye.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-goldeneye.webp" width="100%" alt="GoldenEye"></a><br><strong>GoldenEye</strong></td>
  </tr>
  <tr>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-ps2.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-ps2.webp" width="100%" alt="PS2"></a><br><strong>PS2</strong></td>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-tie.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-tie.webp" width="100%" alt="TIE Fighter"></a><br><strong>TIE Fighter</strong></td>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-metroid.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/weather-metroid.webp" width="100%" alt="Metroid"></a><br><strong>Metroid</strong></td>
  </tr>
  <tr>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01-framed/weather-reticle.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01-framed/weather-reticle.webp" width="100%" alt="Reticle"></a><br><strong>Reticle</strong></td>
  </tr>
</table>

</details>

### 🔊 Volume Mixer Examples

The volume mixer in three styles:

<table>
  <tr>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/volume-oasis.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/volume-oasis.webp" width="100%" alt="Oasis"></a><br><strong>Oasis</strong></td>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01-framed/volume-crt.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01-framed/volume-crt.webp" width="100%" alt="CRT"></a><br><strong>CRT</strong></td>
    <td align="center" width="33%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01-framed/volume-ps1.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01-framed/volume-ps1.webp" width="100%" alt="PSX"></a><br><strong>PSX</strong></td>
  </tr>
</table>

### 📸 Tour of Some Other Modules

Styles influence every popup. Each card below shows a different popup and a different style.

<table>
  <tr>
    <td align="center" width="50%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01-framed/tour-settings-crt.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01-framed/tour-settings-crt.webp" width="100%" alt="Settings"></a><br><strong>Settings (CRT)</strong><br><em>Settings menu: styles, colors, bar, displays, apps, power, etc</em></td>
    <td align="center" width="50%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/tour-overview-ps1.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/tour-overview-ps1.webp" width="100%" alt="Workspace overview"></a><br><strong>Workspace Overview (PSX)</strong><br><em>Monitors and workspaces selected via Metal Gear scope</em></td>
  </tr>
  <tr>
    <td align="center" width="50%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/tour-calendar-gameboy.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01/tour-calendar-gameboy.webp" width="100%" alt="Calendar"></a><br><strong>Calendar (Gameboy)</strong><br><em>Calendar inside a Game Boy screen with time zones</em></td>
    <td align="center" width="50%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01-framed/tour-notifications-ps1.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2027-01-framed/tour-notifications-ps1.webp" width="100%" alt="Notifications"></a><br><strong>Notifications (PSX)</strong><br><em>History with Do Not Disturb, filters and inline actions like Join, Open and Focus</em></td>
  </tr>
</table>

## 🔒 Lock screens

Each style can bring its own lock screen, and the login screen reuses it. The skins are Oasis Gear Solid 2, The Legend of Oasis, Final Fantasy VII, GoldenEye 007 (the pause watch), CRT terminal, TIE Fighter and Reticle.

Password entry works like Vim. While nothing is typed you are in NORMAL mode, where `h`/`j`/`k`/`l` move through a skin's menus. `i` or any other printable key starts typing and shows `-- INSERT --` bottom-left; `Esc` on an empty password goes back to NORMAL.

<table>
  <tr>
    <td align="center" width="50%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/lock-mgs2-anim.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/lock-mgs2-anim.webp" width="100%" alt="Oasis Gear Solid 2"></a><br><strong>Oasis Gear Solid 2</strong><br><em>Title, menu, options, memory card load, then a wrong password and a retry</em></td>
    <td align="center" width="50%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/lock-ocarina-anim.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/lock-ocarina-anim.webp" width="100%" alt="The Legend of Oasis"></a><br><strong>The Legend of Oasis</strong><br><em>The sky runs from night to dawn, then file select, options, and a wrong password before the retry</em></td>
  </tr>
</table>

<details>
<summary>🍭 More lock screens</summary>

<table>
  <tr>
    <td align="center" width="50%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/lock-ff7.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/lock-ff7.webp" width="100%" alt="Final Fantasy VII"></a><br><strong>Final Fantasy VII</strong><br><em>New Game, Continue?</em></td>
    <td align="center" width="50%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/lock-crt.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/lock-crt.webp" width="100%" alt="CRT terminal"></a><br><strong>CRT terminal</strong><br><em>A phosphor system lock</em></td>
  </tr>
  <tr>
    <td align="center" width="50%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/lock-tie.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/lock-tie.webp" width="100%" alt="TIE Fighter"></a><br><strong>TIE Fighter</strong><br><em>Targeting computer and clearance code</em></td>
    <td align="center" width="50%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/lock-goldeneye.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/lock-goldeneye.webp" width="100%" alt="GoldenEye 007"></a><br><strong>GoldenEye 007</strong><br><em>The pause watch, raised on the arm before you type</em></td>
  </tr>
  <tr>
    <td align="center" width="50%"><a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2026-12/lock-reticle.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/2026-12/lock-reticle.webp" width="100%" alt="Reticle"></a><br><strong>Reticle</strong><br><em>A quiet instrument panel</em></td>
  </tr>
</table>

</details>

## 🌅 Wallpapers That Follow the World Outside

The wallpaper picks itself by the season, the time of day and the current weather from the bar. Sort your own art into `<Season>/<Period>/<Weather>/` folders, such as `Fall/Evening/Rain`, and on a rainy fall evening each monitor has a 60% chance (`weather_chance`) of a rainy fall evening scene. No images ship with this repo; see the [wallpaper extension](home/hypr/.config/hypr/extensions/wallpaper/README.md) to set up a collection.

<p align="center">
  <a href="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/wallpaper-fall-day.webp"><img src="https://raw.githubusercontent.com/uhs-robert/oasis-dots/assets/docs/wallpaper-fall-day.webp" width="100%" alt="One pixel-art scene of forest ruins through a fall day: dawn in rain, day, evening and night"></a>
  <br>
  <sub>Haunted Ruins by <a href="https://www.markferrari.com/image-archives">Mark Ferrari</a></sub>
</p>

## 📦 Full Install (Automated)

Clone the repo to `~/dotfiles`. `~/.config/hypr` and `~/.config/quickshell` are symlinks into this checkout, so keep it in place and do not move or delete it after installing.

```bash
git clone https://github.com/uhs-robert/oasis-dots.git ~/dotfiles
cd ~/dotfiles
./install.sh        # full install (Arch only)
./install.sh -m     # minimal (skip AUR, Rust, system files and services)
./install.sh --server # headless: shell/CLI/dev packages and configs only
./install.sh -y     # auto-confirm all prompts
./uninstall.sh      # remove symlinks
```

Installs system packages, AUR packages, fonts, and dev tools, then stows dotfiles into `~/`. On a terminal a real run goes under `script` and keeps a log in `~/.local/state/dotfiles/install-<time>.log` (newest five). A failed or interrupted install prints the step, the command, the exit code and that log path once. Prompts for optional components (greetd, Steam, Nvidia, dev runtimes). It also installs the DesertFox native hosts (not on `--server`; a missing network only warns, and `just desertfox-host` retries). The Firefox permission click on `:native.install` stays manual. When the local DesertFox checkout (`$DESERTFOX_DIR`, default `repos/desertfox`) has `browser_module/install.sh`, `install.sh` also runs it with sudo (as root) to install the DesertFox browser module into `chrome.d`; `uninstall.sh` runs it with `--uninstall`. The module step is skipped with `--no-system-files` and on `--server`. The module stays off: turn it on with the `desertfox.browser_module.enabled` pref in `about:config` plus DesertFox's `browser_module` setting.

The dev runtimes picker also offers the CodeRabbit CLI (official installer, unpinned). Update it with `coderabbit update`. To remove it, run `rm ~/.local/bin/{coderabbit,cr}` and `rm -r ~/.coderabbit`. The reviewer list is in `home/claude/.claude/skills/orchestrator/reviewers.md`.

If you installed before the systemd package was stowed unfolded (voxtype never enabled, `systemctl --user enable` writing into the checkout), run `just migrate-systemd --dry-run` and then `just migrate-systemd` once after pulling. If the pull is blocked by a local change to `home/systemd/.config/systemd/user/voxtype.service`, discard it first with `git checkout -- home/systemd/.config/systemd/user/voxtype.service`; voxtype now writes that unit itself.

When it finishes, reboot. Without greetd you can instead log out and run `start-hyprland` from a TTY, unless you installed Nvidia drivers or xone.

<details>
<summary>What the installer touches outside your home directory</summary>

It uses `sudo` for these; the flags in brackets skip them.

- Packages through pacman and paru [`--no-aur` for paru], the `rustup` toolchain with both stable and nightly [`--no-cargo`] and the latest Maple Mono NF release, unpinned, in `/usr/local/share/fonts`.
- `/etc`: `vtrgb-oasis`, `keyd/default.conf` (a running keyd reloads when it changed and `keyd check` passes), the `70-dotfiles-uinput.rules` udev rule (write access to `/dev/uinput` for the logged-in user, for ydotool), the `99-ignore-usb-audio-media-keys.rules` udev rule (ignores the false media keys of a JMTek USB audio adapter, after a replug or a reboot), the `user@.service.d/50-cpuweight.conf` systemd drop-in (a lower CPU weight for the user manager, so Hyprland wins contended CPU) and a pacman hook; `/usr/local/bin` for the voxtype GPU helper; and the Firefox autoconfig in `/usr/lib/firefox` when Firefox is installed and either a profile has `chrome/bigicons.uc.js` or the DesertFox checkout has the browser module (`mozilla.cfg` loads the scripts in `chrome.d`, which holds that file and the DesertFox module files) [`--no-system-files`].
- `/root`: links root's `.zshrc`, `.zsh_plugins.txt`, Neovim and Yazi config to yours, and adds `yazi-root` and a `/usr/local/sbin/yazi` wrapper, after a prompt [`--no-system-files`].
- greetd, after a prompt: `/etc/greetd`, `/etc/tuigreet`, `/usr/local/bin/tuigreet-oasis`, the Quickshell greeter in `/etc/greetd/quickshell`, `/usr/local/bin/qs-greeter` and `/var/lib/qs-greeter`, then enables `greetd` [`--no-services`]. Save a picture as `~/.face` first and it becomes your avatar on the login screen.
- After a prompt: `pacman.conf` gets `Color`, `ILoveCandy`, `VerbosePkgLists` and `ParallelDownloads = 10` inside `[options]` only (a higher value is kept), `pacman-contrib` is installed with `paccache.timer` enabled, and `/etc/makepkg.conf.d/oasis.conf` sets `MAKEFLAGS` to all cores and turns off debug packages [`--no-system-files`; the timer also `--no-services`]. Run it later with `just pacman-tweaks`.
- snapper, after a prompt and only when `/` is btrfs: installs `snapper` and `snap-pac`, creates the `root` config (keeping a `/.snapshots` that is already its own subvolume mount), sets the limits (20 pacman snapshots, 10 hourly, 10 daily, 2 monthly, 5 yearly) and you as an allowed user, turns btrfs quotas off and enables the timeline and cleanup timers [`--no-services`]. Quotas stay off because each snapshot deletion with them on can stall disk writes for minutes. Run it later with `just snapper`.
- Your login shell is changed to zsh, and `keyd` and `power-profiles-daemon` are enabled [`--no-services`].
- Steam, after a prompt: native Steam enables `[multilib]` in `/etc/pacman.conf` and runs a full `pacman -Syu`, Flatpak Steam installs `flatpak` and adds a system-wide Flathub remote; the optional xone driver builds a DKMS kernel module [`--no-services`].
- Nvidia drivers, after a prompt [`--no-services`].
- voxtype adds you to the `input` group [`--no-services`].
- An SSH server, after a prompt that `-y` never answers: installs `tailscale` and `openssh`, adds `/etc/ssh/sshd_config.d/10-tailnet-only.conf` (key login only, no root, Tailscale addresses only) and enables `tailscaled` and `sshd` [`--no-services`]. Run it later with `just ssh-server`.

</details>

If stow reports a conflict with an existing file, the installer shows stow's error and carries on; move the conflicting files aside and run `just stow <package>`. Never use `stow --adopt`, which moves your files into the repo.

Flags: `--no-aur`, `--no-cargo`, `--no-system-files`, `--no-services`, `--dev`, `--server`, `--agent-host`, `-m` (minimal) and `-y` (no prompts: most yes/no questions get yes, menus take a default or select nothing, and interactive setup steps are skipped).

`--server` is for headless machines: it installs the `[CORE] [SYSTEM] [CLI] [DEV]` sections of `packages/arch.ini` plus `[SHELL] [CLI]` from `packages/arch-aur.ini`, stows the `[SERVER]` list from `packages/stow.ini`, and skips fonts, Rust, greetd, and the desktop services.

### Updating

```bash
just update
```

Run from `~/dotfiles`, it pulls `main` (fast-forward only, so local commits stop it) and applies what changed since the last update: it links new files and drops removed ones, reloads the user units, runs the install migrations, rebuilds voxcmd, and reloads Hyprland and restarts the bar. Steps for parts you didn't install, such as the greeter or the voxcmd wake listener, are skipped, and from a TTY or SSH, with no Hyprland session running, the new config loads at your next login instead. topgrade runs it as its "Dotfiles" step. If a step fails, fix what it names and rerun `just update`; it repeats everything since the last update that finished. A plain `git pull` applies nothing, so follow it with `just post-merge`.

## ⌨️ Getting Started, Your First Five Keys

| Key             | Does                                                                              |
| --------------- | --------------------------------------------------------------------------------- |
| `SUPER + SPACE` | Leader: a which-key menu of everything; `S` then opens Settings, `SHIFT + S` Start |
| `SUPER + /`     | Search and run the keybinds of the mode you are in                                |
| `SUPER + O`     | Apps picker                                                                       |
| `ALT + TAB`     | Workspace overview, move around with `hjkl`. Press `?` for help.                  |
| `SUPER + V`     | HyprVim NORMAL mode for moving windows and workspaces; `SUPER + ESCAPE` leaves it |

The [Hyprland README](home/hypr/.config/hypr/README.md) and the [Quickshell README](home/quickshell/.config/quickshell/README.md) have the rest. To rebind anything, see [Changing keybinds](docs/keybinds.md).

## 🔗 External Repos

Some configs live in their own repositories, listed in `packages/repos.ini`: Oasis themes (`oasis.nvim`), HyprVim, keeptabs, rob-bin, the qutebrowser site styles, and the Neovim config. The installer clones them into `repos/` inside this checkout (gitignored) and the dotfiles reference them from there, so nothing depends on where you keep your code.

```bash
./install.sh           # clone read-only copies into repos/ over HTTPS
./install.sh --dev     # clone into ~/Development over SSH and link repos/ to them, for editing
just repos             # set up repos/ only, without the full install (accepts --dev)
just update-repos      # pull the copies in repos/ (linked dev clones are skipped)
```

topgrade runs `just update-repos` as a custom command, so a normal `topgrade` keeps the repos current. HyprVim's own updater is turned off because its clone tracks `main` and is pulled the same way.

After an upgrade, topgrade's post command `aur-rebuild-broken` (`home/topgrade/.local/bin`) rebuilds every AUR package that `checkrebuild` (from `rebuild-detector`) flags, without asking. It skips `-bin` packages and packages whose library is missing rather than replaced, because a rebuild cannot fix those. A failed rebuild fails the topgrade step.

Forks can change the dev directory (default `~/Development`) and the GitHub owner that `--dev` clones over SSH (default `uhs-robert`) with `GITHUB_DIR` and `GITHUB_ORG`, either in the environment (`GITHUB_DIR=~/src ./install.sh --dev`) or in an ignored `install.local` at the repo root holding plain `GITHUB_DIR=...` and `GITHUB_ORG=...` lines. The environment wins over the file.

A repo that already exists under `~/Development/<section>/<name>` is always linked rather than cloned again. `~/.local/share/dotfiles/repos` points at `repos/` for shell and Hyprland configs that need a fixed path.

To use your own Neovim config, set `NVIM_CONFIG_REPO` to `owner/name` or a git URL before installing. An existing `~/.config/nvim` is never replaced.

```bash
NVIM_CONFIG_REPO=you/nvim ./install.sh
```

## 🧩 Partial Install (Manual Stow)

If you don't want to install the full dotfiles then you may also manually stow the individual packages that you want. Theme files, HyprVim and the qutebrowser styles are symlinks into `repos/`, so run `just repos` first to set those up (see [External Repos](#-external-repos)).

```bash
just stow <package>     # deploy a package
just unstow <package>   # remove a package
```

Use `just` rather than plain `stow`: it stows `systemd` and `calendar` with `--no-folding`, since systemd ignores drop-in and `.wants` directories that are symlinks.

The `git` package reads your `[user]` block from `~/.config/git/identity`, which is gitignored so each machine can use its own address. `./install.sh` prompts for it when missing; to write it by hand:

```bash
printf '[user]\n\tname = NAME\n\temail = EMAIL\n' > ~/.config/git/identity
```

## 📁 Yazi

Plugin management with `ya pkg` and a root Yazi that stays in sync with your keymap. See [home/yazi/.config/yazi/README.md](home/yazi/.config/yazi/README.md).

## 🪟 Tmux

Your tmux sessions come back after a crash or reboot, each Claude conversation in its own pane. They are saved every 5 minutes, and the first session you open offers to restore them. See [home/tmux/README.md](home/tmux/README.md).

## 🎙️ Voice Commands

`voxcmd` turns a voxtype recording into a command: `SUPER + COMMA` starts listening and runs what you said, like "next track" or "volume to 40", once you pause. `SUPER + PERIOD` is plain Speech to Text, and either key stops whichever recording is running and cancels one that is being transcribed (except a reply or session turn still waiting for its transcript, which Stop Voice cancels); `SUPER + SHIFT + COMMA` cancels all voice activity. Commands come from drop-in TOML integrations, with media and volume shipped as the example. See [home/voxcmd/.config/voxcmd/README.md](home/voxcmd/.config/voxcmd/README.md). Live Firefox tabs need DesertFox with its bridge and `bridge_share_tabs` on.

## 📅 Calendar

The optional `calendar` package ships `calendar-sync`, which copies your Google Calendar into a local cache every 5 minutes through a systemd user timer, from the calendar's private iCal address, which a password manager command prints (rbw by default), for the bar and voice commands to read. Connect it with `calendar-sync setup`; the installer offers to. See [home/calendar/README.md](home/calendar/README.md).

## 🤖 Agent Workflow

Claude sessions plan and ship work through plan docs, which the `plans` command edits and a local web board shows. Run `systemctl --user enable --now plans-serve` and open http://127.0.0.1:8765 for the board. See [docs/agent-workflow.md](docs/agent-workflow.md) and [home/plans/README.md](home/plans/README.md).

## 🛠️ Justfile

Common tasks are wrapped in a `justfile` (run with [`just`](https://github.com/casey/just)). With `just`, you can just run:

```bash
just                  # at a terminal in zsh: pick a recipe (see below); in a script or pipe: list recipes
just stow <package>   # symlink one package
just unstow <package> # remove one package's symlinks
just install          # run install.sh
just uninstall        # run uninstall.sh
just sync-root-yazi   # regenerate root's Yazi keymap from the user's
just update-repos     # pull the external repos cloned into repos/
just desertfox-host   # install or update the DesertFox native hosts
just ssh-server       # opt in to an SSH server reachable only over Tailscale
```

In zsh, a bare `just` (or `j`, or `jg` for the global justfile) typed at a terminal opens an fzf chooser of the recipes; q or Ctrl-C leaves quietly (Esc switches fzf's vim mode). With any argument, or with stdin or stdout piped, it is plain `just`. `JUST_CHOOSER` (set in `home/zsh/.zshenv`) makes the chooser single-select, so one Enter runs one recipe.

Recipes that deploy, delete or change the system carry `[confirm]` and ask first (`system-apply`, `unstow-all`, `greeter-keyring`, `retire-firefox-extension`). Without a terminal they fail unless you pass `--yes`, e.g. `just --yes system-apply`.

## 🦊 Firefox autoconfig

`system/usr/lib/firefox/` holds `defaults/pref/autoconfig.js` and `mozilla.cfg`. `mozilla.cfg` loads every `*.js` file in `/usr/lib/firefox/chrome.d/` into each browser window, in name order, once per window. It never reads the profile. It skips unsafe files and logs the skip to the browser console, and `mozilla.cfg` states the rules. The folder holds `bigicons.uc.js`, which draws the pinned tab icons at their full size, and the DesertFox module files (`desertfox-*.js`) when that module is installed. It is root-owned, so edit your profile copy and rerun `install.sh` to deploy it. Firefox does not package these paths, so upgrades keep them and there is no pacman hook. `install.sh` creates `chrome.d` (root, 0755) and installs the three files only when Firefox is installed and either a profile under `~/.config/mozilla/firefox` or `~/.mozilla/firefox` has `chrome/bigicons.uc.js` (symlinks count) or the DesertFox checkout has `browser_module/install.sh`. After that, `install.sh` runs DesertFox's `browser_module/install.sh` as root (sudo), which installs the module files into `chrome.d`. It leaves the `desertfox.browser_module.enabled` pref off: set it to true in `about:config`, turn on DesertFox's `browser_module` setting and restart Firefox. `uninstall.sh` runs that script with `--uninstall` before it removes `chrome.d`. When no profile has the script any more, `install.sh` removes the `chrome.d` copy and leaves the other two files. `uninstall.sh` removes `chrome.d` whole and keeps `mozilla.cfg` while `autoconfig.js` stays. `just system-apply` skips them. Install by hand with `sudo install -d -o root -g root -m755` for `chrome.d` and `sudo install -Dm644` for each file. Undo with `sudo rm -r` on `chrome.d` and `sudo rm` on the other two paths.

## 🍭 Extras

Configs you import into other apps by hand, and companion setups that live in their own repositories. None of them are stowed.

| Tool      | Extra                                                                                                  |
| --------- | ------------------------------------------------------------------------------------------------------ |
| HeliBoard | [oasis-termux/extras/heliboard](https://github.com/uhs-robert/oasis-termux/tree/main/extras/heliboard) |
| Tabliss   | [extras/tabliss](extras/tabliss)                                                                       |
| Termux    | [oasis-termux](https://github.com/uhs-robert/oasis-termux)                                             |
| Vimium    | [extras/vimium](extras/vimium)                                                                         |

## 📜 License

[GPL-3.0](LICENSE). Bundled third-party pieces keep their own licenses: the fonts in the Quickshell config (SIL Open Font License, see its `assets/fonts/README.md`), the weather icons (MIT, see `features/weather/icons/LICENSE`), the Bibata cursor themes (GPL-3.0), and the vendored tmux and Yazi plugins and flavors (see each one's own files).
