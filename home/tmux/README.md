# tmux

The tmux config, its menus and helper scripts, and the shipped tmuxifier layouts. Plugins come through TPM: `prefix + I` installs what `.tmux.conf` lists.

## Getting your sessions back

After a crash or reboot, open any tmux session the way you usually do: the session launcher (`SUPER + SHIFT + O`), the Projects picker or the Tmuxifier Config key. The terminal asks first:

```
Restore 9 sessions saved at 15:50? Restoring in 5, any key starts fresh.
```

Leave it and every session returns with its windows, panes and folders, editors and pagers restart, and each pane that had a Claude conversation resumes it. Claude waits at its prompt, though a `/loop`, scheduled task or `/goal` that was still active can act again. The terminal then shows the session you opened, from its layout if it was not in the save.

Press any key to start fresh instead. If you close the terminal, the question comes back at the next one. When tmux is already running, only sessions whose names are free are restored, and the running ones are left alone. The hidden background session and the `demo-*` sessions are never saved. A session with a colon in its name loses the window names you set. Saving and restoring need `jq`: without a working one, an opener says so, opens its session and keeps the offer.

A conversation stays closed, with a line in its pane saying why, when it is already open, its transcript or folder is gone, or it was open in two panes. When its pane is busy with a program, tmux names it in the status line until you press a key. A resumed Claude keeps its model and permission mode but not `--add-dir`, `--settings`, `--mcp-config` or `--allowedTools`.

### Saving

`tmux-save.timer` saves every 5 minutes. The `systemd` package ships it and `install.sh` enables it; by hand it is `systemctl --user enable --now tmux-save.timer`. `systemctl --user status tmux-save` shows the last save. `~/.tmux/scripts/restore.sh save` saves right now.

Saves are in `~/.local/share/tmux/restore`. One you restored or declined moves to `settled/` there, and still works by name:

```bash
~/.tmux/scripts/restore.sh restore ~/.local/share/tmux/restore/settled/<save>
```

`prefix + Ctrl-s` and `prefix + Ctrl-r` are tmux-resurrect's own keys. They use separate files, know nothing of Claude, and that restore can rename windows of running sessions.

## Code

- `.tmux.conf`: options, keys and the plugin list. `.tmux/menus.conf` and `.tmux/menus/` hold the menus.
- `.tmux/scripts/restore.sh`: saving, the question and the restore. Start at its header. tmux-resurrect only writes and rebuilds the layout.
- `.tmux/scripts/background.sh`: the hidden session for background jobs. The other scripts there each serve one menu entry or key.
- `.tmuxifier/layouts/`: the shipped layouts.
- `tests/restore.sh`: runs `restore.sh` against tmux servers of its own.
