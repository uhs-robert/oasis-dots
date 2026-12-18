# lib/update

How a machine with these dotfiles takes a new `main`. `just update` runs `update.sh`, which pulls `main` and then runs `post-merge.sh`. ship-batch runs `post-merge.sh` after its own pull.

`post-merge.sh` applies only what changed since the last run that finished: restows, user unit reloads, the voxcmd rebuild, install migrations, the greeter sync, the Hyprland reload and the bar restart. It skips a step whose part isn't on the machine (no greeter, no wake listener, no Hyprland session). A package that a merge adds to `packages/stow.ini` is stowed only when it's new in the section this machine was installed from: `[CORE]` on a desktop, `[SERVER]` on a `--server` or `--agent-host` install. Nothing records which install a machine had, so `stowed_section` works it out from what is stowed. It records the applied commit in `.git/post-merge-applied` only after every step succeeds, so a failed run is fixed by rerunning it.

Both scripts hold the ship lock (`.git/ship-batch.lock`, shared with ship-batch) while they touch the main checkout, so a topgrade run cannot pull in the middle of a merge. `shared.sh` holds that lock, the applied record and the restow and rebuild helpers; `live-hypr.sh` finds the owner's running Hyprland. The tests are in `.claude/skills/ship-batch/tests/run.sh`, alongside ship-batch's.
