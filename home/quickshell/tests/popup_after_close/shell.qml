import QtQml
import QtQuick
import Quickshell
import Quickshell.Io
import qs.features.popups

// Harness shell for run.py: plays the scenario named by $SCENARIO against the real features/popups/Popups.qml. No
// Hyprland runs here, so `closelayer` stands for the event Hyprland sends when a popup window unmaps. Every queued
// action notes its tag, its time in ms from start and the popup open when it ran. The events are saved to result.json
// under $XDG_STATE_HOME at the scenario's `end`, then qs quits.
ShellRoot {
    id: root

    readonly property string scenario: Quickshell.env("SCENARIO")
    property real started: Date.now()
    property var events: []

    function note(kind, extra) {
        const event = Object.assign({ t: Date.now() - root.started, kind: kind }, extra || {});
        root.events = root.events.concat([event]);
    }

    // Each plan: `actions` as [ms from start, name, argument] (open, close, after_close, closelayer) and `end`.
    readonly property var plans: ({
        // Reopened during the fold, so Hyprland sends no closelayer. The fallback at 1100 finds A open and waits.
        reopen_in_fold: {
            actions: [[0, "open", "a"], [100, "after_close", "x"], [200, "open", "a"], [1700, "close"], [1900, "closelayer"]],
            end: 2300
        },
        // Close, reopen, close again: one run at the closelayer, none from the stray closelayer or the fallback.
        reopen_close_again: {
            actions: [[0, "open", "a"], [100, "after_close", "x"], [200, "open", "a"], [500, "close"], [700, "closelayer"], [800, "closelayer"]],
            end: 2500
        },
        // No closelayer ever arrives and nothing is open: the fallback runs the queue.
        fallback_nothing_open: { actions: [[0, "open", "a"], [100, "after_close", "x"]], end: 1500 },
        // Calls made while the layer is still closing queue behind the first and run in order at one closelayer.
        several_queued: {
            actions: [[0, "open", "a"], [100, "after_close", "x"], [150, "after_close", "y"], [200, "after_close", "z"], [400, "closelayer"]],
            end: 1800
        },
        // B opens over A's fold with no closelayer at all: the fallback finds B open and waits for B's close.
        swap_no_closelayer: {
            actions: [[0, "open", "a"], [100, "after_close", "x"], [200, "open", "b"], [1500, "close"], [1700, "closelayer"]],
            end: 2200
        },
        // B opens over A's fold and A's window unmaps: that closelayer comes while B holds the keyboard, so it waits.
        swap_outgoing_closelayer: {
            actions: [[0, "open", "a"], [100, "after_close", "x"], [200, "open", "b"], [300, "closelayer"], [600, "close"], [800, "closelayer"]],
            end: 2000
        },
        // With nothing open and nothing queued, the action runs at once.
        nothing_open: { actions: [[100, "after_close", "x"]], end: 400 }
    })
    readonly property var plan: root.plans[root.scenario]

    FileView {
        id: result_file
        path: Quickshell.env("XDG_STATE_HOME") + "/result.json"
        atomicWrites: true
        printErrors: false
        onSaved: Qt.quit()
        onSaveFailed: Qt.quit()
    }

    Instantiator {
        model: root.plan.actions
        delegate: Timer {
            required property var modelData
            interval: modelData[0]
            running: true
            onTriggered: {
                const name = modelData[1];
                const arg = modelData[2];
                root.note("action", { name: name, arg: arg || "" });
                if (name === "open") Popups.open(arg, undefined);
                else if (name === "close") Popups.close();
                else if (name === "after_close") Popups.after_close(() => root.note("ran", { tag: arg, open_name: Popups.open_name }));
                // Before the fix the handler ran the queue directly; calling that keeps the test able to show the bug.
                else if (name === "closelayer") Popups.layer_closed ? Popups.layer_closed() : Popups.run_after_close_queue();
            }
        }
    }

    Timer {
        interval: root.plan.end
        running: true
        onTriggered: {
            root.note("end");
            result_file.setText(JSON.stringify(root.events));
        }
    }
}
