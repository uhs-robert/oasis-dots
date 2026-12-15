import QtQml
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.features.bar
import qs.features.popups
import qs.features.popups.frames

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
        // The hover early map, played through the real HoverPopup, Popups, LazyPopup and PopupWarm with a stand-in window
        // (StubPopup). `enter` and `leave` move the pointer on a module; `probe` records the state of both popups.
        // The open delay is 300 ms and the warm dwell 90 ms.
        // A sweep over two modules builds nothing.
        warm_sweep: { actions: [[0, "enter", "a"], [40, "leave", "a"], [60, "enter", "b"], [100, "leave", "b"], [250, "probe"]], end: 400 },
        // Nothing before the dwell, a mapped window after it, and nothing again once the pointer leaves.
        warm_dwell: { actions: [[0, "enter", "a"], [50, "probe"], [170, "probe"], [200, "leave", "a"], [330, "probe"]], end: 500 },
        // The hover that turns into an open keeps the one mapped window.
        warm_open: { actions: [[0, "enter", "a"], [170, "probe"], [450, "probe"]], end: 600 },
        // An open of the warmed popup on another screen takes the window over: one map, the new screen latched.
        warm_screen_change: { actions: [[0, "enter", "a"], [170, "open_other"], [250, "probe"]], end: 500 },
        warm_battery: { actions: [[0, "enter", "a"], [170, "probe"], [180, "battery"], [260, "probe"]], end: 500 },
        // A second warm of the popup from another module re-latches the placement and keeps the one window.
        warm_relatch: { actions: [[0, "enter", "a"], [170, "warm_b_anchor"], [230, "probe"]], end: 500 },
        // A second warm of the popup on another screen unmaps the window and maps it again on that screen.
        warm_relatch_screen: { actions: [[0, "enter", "a"], [170, "warm_b_other_screen"], [230, "probe"]], end: 500 },
        // A second warm on the same screen takes the new module's color with its anchor.
        warm_relatch_color: { actions: [[0, "enter", "a"], [170, "warm_b_anchor"], [230, "probe"]], end: 500 },
        // The warm of another popup unmaps this one, and LazyPopup drops it.
        warm_then_other_popup: { actions: [[0, "enter", "a"], [170, "open", "b"], [230, "probe"]], end: 400 },
        // The pointer moves on to b while a's warm is up: b's warm replaces it, and a's late leave keeps b's.
        warm_late_leave: { actions: [[0, "enter", "a"], [100, "enter", "b"], [200, "probe"], [250, "leave", "a"], [300, "probe"]], end: 400 },
        warm_disable: { actions: [[0, "enter", "a"], [170, "probe"], [180, "disable_a"], [230, "probe"]], end: 400 },
        // A queue waiting on a popup's close: a warm now would send its own closelayer when it unmaps.
        warm_after_close: { actions: [[0, "open", "a"], [50, "after_close", "x"], [100, "enter", "b"], [250, "probe"], [300, "closelayer"]], end: 600 },
        // A warm asked while the popup still folds shut (a hover that came back): the warm waits for the window to hide, then maps it.
        warm_in_fold: { actions: [[0, "open", "b"], [50, "close"], [60, "warm_b_self"], [250, "probe"]], end: 330 },
        warm_floating: { actions: [[0, "floating"], [10, "enter", "a"], [170, "probe"]], end: 400 },
        warm_over_open: { actions: [[0, "open", "b"], [10, "enter", "a"], [170, "probe"]], end: 400 },
        warm_then_close: { actions: [[0, "enter", "a"], [170, "close"], [230, "probe"]], end: 400 },
        // With nothing open and nothing queued, the action runs at once.
        nothing_open: { actions: [[100, "after_close", "x"]], end: 400 }
    })
    readonly property string screen_name: "TEST-1"
    QtObject { id: owner_b }

    // A module stand-in for HoverPopup: the pointer, the island it anchors a popup to and its screen.
    component Module: Item {
        property bool hovered: false
        property Item island: Item {}
        property color island_color: "#000000"
        property string screen_name: root.screen_name
    }
    Module { id: mod_a }
    Module { id: mod_b }
    HoverPopup { id: hp_a; popup_name: "a"; module: mod_a }
    HoverPopup { popup_name: "b"; module: mod_b }
    LazyPopup { id: lazy_a; name: "a"; StubPopup { popup_name: "a" } }
    LazyPopup { id: lazy_b; name: "b"; StubPopup { popup_name: "b"; fold_ms: 150 } }

    function state_of(lazy, mod) {
        const item = lazy.item;
        return { active: lazy.active, built: !!item, visible: !!item && item.visible, warmed: !!item && item.warmed, maps: item ? item.maps : 0, unmaps: item ? item.unmaps : 0, latches: item ? item.latches : 0, held_screen: item ? item.held_screen_name : "", color: item ? String(item.held_color) : "", anchor_is: item ? (item.held_anchor === mod_a.island ? "a" : item.held_anchor === mod_b.island ? "b" : "") : "" };
    }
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
                else if (name === "enter") (arg === "a" ? mod_a : mod_b).hovered = true;
                else if (name === "leave") (arg === "a" ? mod_a : mod_b).hovered = false;
                else if (name === "open_other") Popups.open("a", mod_a.island, undefined, "TEST-9");
                else if (name === "warm_b_anchor") Popups.warm(owner_b, "a", mod_b.island, "#ff0000", root.screen_name);
                else if (name === "warm_b_other_screen") Popups.warm(owner_b, "a", mod_b.island, undefined, "TEST-9");
                else if (name === "warm_b_self") Popups.warm(owner_b, "b", mod_b.island, undefined, root.screen_name);
                else if (name === "disable_a") hp_a.enabled = false;
                else if (name === "floating") ScreenFrames.framed = false;
                else if (name === "battery") PowerSource.on_ac = false;
                else if (name === "probe") root.note("probe", { warm: Popups.warm_name, open: Popups.open_name, a: root.state_of(lazy_a, mod_a), b: root.state_of(lazy_b, mod_b) });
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
