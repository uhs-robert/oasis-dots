#!/usr/bin/env python3
"""A fake voxtype for the shadow bar's PATH shim dir.

`voxtype status --follow` prints the states appended to $XDG_RUNTIME_DIR/voxtype-state as voxtype status JSON, the
last one first. Any other call is only logged. It is one process and leaves when the process that started it (the
shadow's Quickshell) is gone, so a killed bar never leaves it behind.
"""

import json
import os
import sys
import time
from datetime import datetime

POLL_S = 0.05


def log_call(args):
    log = os.environ.get("SHADOW_SHIM_LOG", "/dev/null")
    with open(log, "a") as out:
        out.write(f"{datetime.now():%H:%M:%S} voxtype {' '.join(args)}\n")


def emit(state):
    print(
        json.dumps(
            {"alt": state, "class": state, "tooltip": ""}, separators=(",", ":")
        ),
        flush=True,
    )


def follow(path, parent):
    with open(path, "a"):
        pass
    with open(path) as state_file:
        lines = state_file.read().splitlines()
        if lines:
            emit(lines[-1])
        pending = ""
        while os.getppid() == parent:
            chunk = state_file.readline()
            if not chunk:
                time.sleep(POLL_S)
                continue
            pending += chunk
            if pending.endswith("\n"):
                emit(pending.strip())
                pending = ""


def main():
    parent = os.getppid()
    log_call(sys.argv[1:])
    if sys.argv[1:2] != ["status"]:
        return
    try:
        follow(os.path.join(os.environ["XDG_RUNTIME_DIR"], "voxtype-state"), parent)
    except BrokenPipeError:
        pass


main()
