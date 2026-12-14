import QtQml
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.features.popups

// Harness shell for run.py: plays the scenario named by $SCENARIO against the real features/popups/Popups.qml. No
// Hyprland runs here, so `closelayer` stands for the event Hyprland sends when a popup window unmaps. Every queued
// action notes its tag, its time in ms from start, the popup open when it ran and whether that popup held the
// keyboard. The events are saved to result.json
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

    // Each plan: `actions` as [ms from start, name, argument] (open, open_hands_off, hover_open, pin,
    // close, after_close, closelayer) and `end`.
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
        // Reopened in the fold and closed after the first fallback lapsed, with no closelayer: the close re-arms the
        // fallback, so the action runs about 1000 ms after the close.
        rearm_late_close: { actions: [[0, "open", "a"], [100, "after_close", "x"], [200, "open", "a"], [1700, "close"]], end: 3300 },
        // The same close before the first fallback fires: the re-arm moves it to about 1000 ms after the close.
        rearm_early_close: { actions: [[0, "open", "a"], [100, "after_close", "x"], [200, "open", "a"], [600, "close"]], end: 2300 },
        // A hands-off popup opened over the fold takes no keyboard, so the outgoing window's closelayer runs the queue.
        hands_off_closelayer: {
            actions: [[0, "open", "a"], [100, "after_close", "x"], [200, "open_hands_off", "b"], [300, "closelayer"]],
            end: 800
        },
        // A hands-off popup over the fold with no closelayer at all: the fallback runs the queue with it open.
        hands_off_fallback: { actions: [[0, "open", "a"], [100, "after_close", "x"], [200, "open_hands_off", "b"]], end: 1800 },
        // A keyboard popup reopened in the fold swaps to a hands-off one with no closelayer: letting go of the keyboard
        // re-arms the fallback, though open_name never clears.
        swap_to_hands_off: { actions: [[0, "open", "a"], [100, "after_close", "x"], [200, "open", "a"], [1500, "open_hands_off", "b"]], end: 3200 },
        // A hover-opened popup over the fold takes no keyboard (keyboard_off), so the outgoing closelayer runs the queue.
        hover_closelayer: {
            actions: [[0, "open", "a"], [100, "after_close", "x"], [200, "hover_open", "b"], [300, "closelayer"]],
            end: 800
        },
        // The same popup pinned before the closelayer takes the keyboard back, so the queue waits for its close.
        hover_pinned: {
            actions: [[0, "open", "a"], [100, "after_close", "x"], [200, "hover_open", "b"], [250, "pin"], [300, "closelayer"], [600, "close"], [800, "closelayer"]],
            end: 1300
        },
        // A keyboard popup reopened in the fold hover-swaps to another with no closelayer: keyboard_off going on re-arms
        // the fallback.
        swap_to_hover: { actions: [[0, "open", "a"], [100, "after_close", "x"], [200, "open", "a"], [1500, "hover_open", "b"]], end: 3200 },
        // The hover early map (Popups.warm): `warm` asks as helper A or B, `probe` records warm_name and open_name.
        // The popup is a stand-in: the real window's side is covered in the shadow and the order test of the host.
        warm_then_leave: { actions: [[0, "warm_a", "a"], [50, "probe"], [100, "unwarm_a"], [150, "probe"]], end: 400 },
        warm_then_open_same: { actions: [[0, "warm_a", "a"], [50, "open", "a"], [100, "probe"]], end: 400 },
        warm_then_open_other: { actions: [[0, "warm_a", "a"], [50, "open", "b"], [100, "probe"]], end: 400 },
        warm_then_close: { actions: [[0, "warm_a", "a"], [50, "close"], [100, "probe"]], end: 400 },
        warm_rapid: { actions: [[0, "warm_a", "a"], [20, "warm_b", "b"], [40, "unwarm_a"], [60, "probe"], [80, "unwarm_b"], [100, "probe"]], end: 400 },
        warm_on_battery: { actions: [[0, "battery"], [20, "warm_a", "a"], [60, "probe"]], end: 400 },
        warm_over_open: { actions: [[0, "open", "b"], [20, "warm_a", "a"], [60, "probe"]], end: 400 },
        // With nothing open and nothing queued, the action runs at once.
        nothing_open: { actions: [[100, "after_close", "x"]], end: 400 }
    })
    QtObject { id: owner_a }
    QtObject { id: owner_b }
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
                // A popup with no screen takes no keyboard, so each open names one.
                if (name === "open") Popups.open(arg, undefined, undefined, "TEST-1");
                else if (name === "open_hands_off") Popups.open(arg, undefined, undefined, "TEST-1", "", true);
                // As HoverPopup does: a hover open drops the keyboard after the open, a pin hands it back.
                else if (name === "hover_open") { Popups.open(arg, undefined, undefined, "TEST-1"); Popups.keyboard_off = true; }
                else if (name === "pin") Popups.keyboard_off = false;
                else if (name === "close") Popups.close();
                else if (name === "warm_a") Popups.warm(owner_a, arg, root, undefined, "TEST-1");
                else if (name === "warm_b") Popups.warm(owner_b, arg, root, undefined, "TEST-1");
                else if (name === "unwarm_a") Popups.unwarm(owner_a);
                else if (name === "unwarm_b") Popups.unwarm(owner_b);
                else if (name === "battery") PowerSource.on_ac = false;
                else if (name === "probe") root.note("probe", { warm: Popups.warm_name, open: Popups.open_name });
                else if (name === "after_close") Popups.after_close(() => root.note("ran", { tag: arg, open_name: Popups.open_name, holds_keyboard: Popups.holds_after_close }));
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
