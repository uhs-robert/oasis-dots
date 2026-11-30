---
name: orchestrator-status
description: Give the owner a session status report: what is done, what is outstanding, judgment calls to revisit and recommendations. Use when the owner asks for a status, a session summary or a wind-down report. The orchestrator also gives it at every handoff and at the end of full auto.
---

# Orchestrator status

One format for every report to the owner. The orchestrator gives it at every handoff (after the doc update), at wind-down (end of day), at the end of full auto and when the owner asks. Four parts, one short line per item:

- **Done:** what shipped this session. Read it from the session log `<main checkout>/.logs/session-<session>.md`, because `plans close` deletes a merged doc and its `.logs` folder. Before a merged doc is deleted, append one line to the log: id, PR, what shipped, and its judgment calls and settled forks from Decisions and Open questions. A successor adds the logs its predecessors name in their batons. Add the session log of every overseer listed in `<main checkout>/.logs/<project>/overseers.md`, and of its predecessors, because the overseer closes its own docs and logs each merge there.
- **Outstanding:** `plans ls --owner <your session>` and the same for each overseer in `overseers.md`, then `plans waiting` and `gh pr list`. Say what each waits on. For each piece in flight with an overseer, add the last line of `<main checkout>/.logs/<project>/<id>/progress.md` with its time, and say the status is as new as that line. The line records a step and is no heartbeat. A silent overseer is the job of the fleet watchdog.
- **Judgment calls and forks to revisit:** choices you made for the owner and forks you settled, each with its reason, so the owner can overrule it. Read them from the Decisions and Open questions of your docs and of each overseer's docs, and from the session log lines. An overseer records its own choices in its doc as "Assumed: X".
- **Recommendations:** what to do next, from those sections and `plans next --all`.

For more detail on one piece, read the doc section by section (`plans show --section`) and the tail of its `progress.md`. For more than that, name the files under `.logs/<project>/<id>/` by absolute path and have an agent read them. Send the overseer no message for a status. The owner can also switch to the overseer's window and ask there.
