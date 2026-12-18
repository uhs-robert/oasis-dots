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
// keyboard. The steps run in order through Sequencer.qml, and the events are saved to result.json under $XDG_STATE_HOME
// after the last step, then qs quits.
ShellRoot {
    id: root

    readonly property string scenario: Quickshell.env("SCENARIO")
    property var events: []

    function note(kind, extra) {
        const event = Object.assign({ t: sequencer.now(), kind: kind }, extra || {});
        root.events = root.events.concat([event]);
    }

    // Each plan is a list of Sequencer steps. Actions: open, open_hands_off, hover_open, pin, close, after_close,
    // closelayer, and for the warm cases enter, leave, probe (records the state of both popups) and those below in act().
    // The `until` names are in check(). A wait is a minimum, so each case keeps its original gaps, and the last wait
    // leaves the room in which nothing more may run.
    readonly property var plans: ({
        // Reopened during the fold, so Hyprland sends no closelayer. The fallback, 1000 ms after the call, finds A open and waits.
        reopen_in_fold: [["open", "a"], ["wait", 100], ["after_close", "x"], ["wait", 100], ["open", "a"], ["wait", 1500], ["close"], ["wait", 200], ["closelayer"], ["wait", 400]],
        // Close, reopen, close again: one run at the closelayer, none from the stray closelayer or the fallback.
        reopen_close_again: [["open", "a"], ["wait", 100], ["after_close", "x"], ["wait", 100], ["open", "a"], ["wait", 300], ["close"], ["wait", 200], ["closelayer"], ["wait", 100], ["closelayer"], ["wait", 1700]],
        // No closelayer ever arrives and nothing is open: the fallback runs the queue.
        fallback_nothing_open: [["open", "a"], ["wait", 100], ["after_close", "x"], ["until", "ran"], ["wait", 400]],
        // Calls made while the layer is still closing queue behind the first and run in order at one closelayer.
        several_queued: [["open", "a"], ["wait", 100], ["after_close", "x"], ["wait", 50], ["after_close", "y"], ["wait", 50], ["after_close", "z"], ["wait", 200], ["closelayer"], ["wait", 1400]],
        // B opens over A's fold with no closelayer at all: the fallback finds B open and waits for B's close.
        swap_no_closelayer: [["open", "a"], ["wait", 100], ["after_close", "x"], ["wait", 100], ["open", "b"], ["wait", 1300], ["close"], ["wait", 200], ["closelayer"], ["wait", 500]],
        // B opens over A's fold and A's window unmaps: that closelayer comes while B holds the keyboard, so it waits.
        swap_outgoing_closelayer: [["open", "a"], ["wait", 100], ["after_close", "x"], ["wait", 100], ["open", "b"], ["wait", 100], ["closelayer"], ["wait", 300], ["close"], ["wait", 200], ["closelayer"], ["wait", 1200]],
        // Reopened in the fold and closed after the first fallback lapsed, with no closelayer: the close re-arms the
        // fallback, so the action runs about 1000 ms after the close.
        rearm_late_close: [["open", "a"], ["wait", 100], ["after_close", "x"], ["wait", 100], ["open", "a"], ["wait", 1500], ["close"], ["until", "ran"], ["wait", 400]],
        // The same close before the first fallback fires: the re-arm moves it to about 1000 ms after the close.
        rearm_early_close: [["open", "a"], ["wait", 100], ["after_close", "x"], ["wait", 100], ["open", "a"], ["wait", 400], ["close"], ["until", "ran"], ["wait", 400]],
        // A hands-off popup opened over the fold takes no keyboard, so the outgoing window's closelayer runs the queue.
        hands_off_closelayer: [["open", "a"], ["wait", 100], ["after_close", "x"], ["wait", 100], ["open_hands_off", "b"], ["wait", 100], ["closelayer"], ["wait", 500]],
        // A hands-off popup over the fold with no closelayer at all: the fallback runs the queue with it open.
        hands_off_fallback: [["open", "a"], ["wait", 100], ["after_close", "x"], ["wait", 100], ["open_hands_off", "b"], ["until", "ran"], ["wait", 400]],
        // A keyboard popup reopened in the fold swaps to a hands-off one with no closelayer: letting go of the keyboard
        // re-arms the fallback, though open_name never clears.
        swap_to_hands_off: [["open", "a"], ["wait", 100], ["after_close", "x"], ["wait", 100], ["open", "a"], ["wait", 1300], ["open_hands_off", "b"], ["until", "ran"], ["wait", 400]],
        // A hover-opened popup over the fold takes no keyboard (keyboard_off), so the outgoing closelayer runs the queue.
        hover_closelayer: [["open", "a"], ["wait", 100], ["after_close", "x"], ["wait", 100], ["hover_open", "b"], ["wait", 100], ["closelayer"], ["wait", 500]],
        // The same popup pinned before the closelayer takes the keyboard back, so the queue waits for its close.
        hover_pinned: [["open", "a"], ["wait", 100], ["after_close", "x"], ["wait", 100], ["hover_open", "b"], ["wait", 50], ["pin"], ["wait", 50], ["closelayer"], ["wait", 300], ["close"], ["wait", 200], ["closelayer"], ["wait", 500]],
        // A keyboard popup reopened in the fold hover-swaps to another with no closelayer: keyboard_off going on re-arms
        // the fallback.
        swap_to_hover: [["open", "a"], ["wait", 100], ["after_close", "x"], ["wait", 100], ["open", "a"], ["wait", 1300], ["hover_open", "b"], ["until", "ran"], ["wait", 400]],
        // The hover early map, played through the real HoverPopup, Popups, LazyPopup and PopupWarm with a stand-in window
        // (StubPopup). `enter` and `leave` move the pointer on a module; `probe` records the state of both popups.
        // The open delay is 300 ms and the warm dwell 90 ms. A state that comes after a delay is waited for (`a_warm`:
        // a's warm is up and its window mapped); how soon it came is judged from the change events in run.py, and how
        // late from a `deadline` (`a_warmed`: the warm moved to a), set where main probed: 170 ms for the warm, 130 ms
        // for the drop after a leave, 50-80 ms after a switch or a close.
        // A sweep over two modules builds nothing.
        warm_sweep: [["enter", "a"], ["wait", 40], ["leave", "a"], ["wait", 20], ["enter", "b"], ["wait", 40], ["leave", "b"], ["wait", 150], ["probe"]],
        // Nothing before the dwell, a mapped window after it, and nothing again once the pointer leaves.
        warm_dwell: [["enter", "a"], ["deadline", "a_warmed", 170], ["until", "a_warm"], ["probe"], ["leave", "a"], ["deadline", "a_dropped", 130], ["until", "a_dropped"], ["probe"]],
        // The hover that turns into an open keeps the one mapped window.
        // The open comes the 300 ms open delay after the enter (the deadline counts from the enter, with 150 ms for the
        // frame and the map).
        warm_open: [["enter", "a"], ["deadline", "a_warmed", 170], ["deadline", "a_open", 450], ["until", "a_warm"], ["probe"], ["until", "a_open"], ["probe"]],
        // An open of the warmed popup on another screen takes the window over: one map, the new screen latched.
        warm_screen_change: [["enter", "a"], ["deadline", "a_warmed", 170], ["until", "a_warm"], ["open_other"], ["wait", 80], ["probe"]],
        warm_battery: [["enter", "a"], ["deadline", "a_warmed", 170], ["until", "a_warm"], ["probe"], ["battery"], ["deadline", "a_dropped", 80], ["until", "a_dropped"], ["probe"]],
        // A second warm of the popup from another module re-latches the placement and keeps the one window.
        warm_relatch: [["enter", "a"], ["deadline", "a_warmed", 170], ["until", "a_warm"], ["warm_b_anchor"], ["wait", 60], ["probe"]],
        // A second warm of the popup on another screen unmaps the window and maps it again on that screen.
        warm_relatch_screen: [["enter", "a"], ["deadline", "a_warmed", 170], ["until", "a_warm"], ["warm_b_other_screen"], ["wait", 60], ["probe"]],
        // A second warm on the same screen takes the new module's color with its anchor.
        warm_relatch_color: [["enter", "a"], ["deadline", "a_warmed", 170], ["until", "a_warm"], ["warm_b_anchor"], ["wait", 60], ["probe"]],
        // The warm of another popup unmaps this one, and LazyPopup drops it.
        warm_then_other_popup: [["enter", "a"], ["deadline", "a_warmed", 170], ["until", "a_warm"], ["open", "b"], ["wait", 60], ["probe"]],
        // The pointer moves on to b while a's warm is up: b's warm replaces it, and a's late leave keeps b's. Neither
        // popup opens here (long_open_delay), so a stall cannot let a hover open come first and change the case.
        warm_late_leave: [["enter", "a"], ["deadline", "a_warmed", 170], ["until", "a_warm"], ["enter", "b"], ["deadline", "b_warmed", 170], ["until", "b_warm", null, "a_open"], ["probe"], ["leave", "a"], ["wait", 50], ["probe"]],
        warm_disable: [["enter", "a"], ["deadline", "a_warmed", 170], ["until", "a_warm"], ["probe"], ["disable_a"], ["deadline", "a_dropped", 50], ["until", "a_dropped"], ["probe"]],
        // A queue waiting on a popup's close: a warm now would send its own closelayer when it unmaps. The wait is longer
        // than the dwell.
        warm_after_close: [["open", "a"], ["wait", 50], ["after_close", "x"], ["wait", 50], ["enter", "b"], ["wait", 150], ["probe"], ["closelayer"], ["wait", 300]],
        // A warm asked while the popup still folds shut (a hover that came back): the warm waits for the window to hide, then maps it.
        warm_in_fold: [["open", "b"], ["wait", 50], ["close"], ["wait", 10], ["warm_b_self"], ["deadline", "b_warm", 190], ["until", "b_warm"], ["probe"]],
        warm_floating: [["floating"], ["wait", 10], ["enter", "a"], ["wait", 160], ["probe"]],
        warm_over_open: [["open", "b"], ["wait", 10], ["enter", "a"], ["wait", 160], ["probe"]],
        warm_then_close: [["enter", "a"], ["deadline", "a_warmed", 170], ["until", "a_warm"], ["close"], ["deadline", "a_dropped", 60], ["until", "a_dropped"], ["probe"]],
        // With nothing open and nothing queued, the action runs at once.
        nothing_open: [["wait", 100], ["after_close", "x"], ["wait", 300]]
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
    // A case about the warm alone keeps the hover opens out of its way.
    readonly property bool long_open_delay: root.scenario === "warm_late_leave"
    HoverPopup { id: hp_a; popup_name: "a"; module: mod_a }
    HoverPopup { id: hp_b; popup_name: "b"; module: mod_b }
    Component.onCompleted: {
        if (!root.long_open_delay) return;
        hp_a.open_delay = 60000;
        hp_b.open_delay = 60000;
    }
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

    function act(name, arg) {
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

    function warm_up(lazy, name) {
        return Popups.warm_name === name && !!lazy.item && lazy.item.visible && lazy.item.warmed;
    }

    function check(name) {
        if (name === "ran") return root.events.some(e => e.kind === "ran");
        if (name === "a_warm") return root.warm_up(lazy_a, "a");
        if (name === "b_warm") return root.warm_up(lazy_b, "b");
        if (name === "a_open") return Popups.open_name === "a";
        if (name === "a_warmed") return Popups.warm_name === "a";
        if (name === "b_warmed") return Popups.warm_name === "b";
        if (name === "a_dropped") return Popups.warm_name === "" && !lazy_a.active;
        return false;
    }

    // Every change of the warm and of whether a popup is built, with its time, so run.py can tell how soon one came.
    Connections {
        target: Popups
        function onWarm_nameChanged() { root.note("warm", { value: Popups.warm_name }); }
    }
    Connections {
        target: lazy_a
        function onActiveChanged() { root.note("built", { name: "a", value: lazy_a.active }); }
    }
    Connections {
        target: lazy_b
        function onActiveChanged() { root.note("built", { name: "b", value: lazy_b.active }); }
    }

    Sequencer {
        id: sequencer
        steps: root.plan
        active: true
        act: root.act
        check: root.check
        onFinished: result => {
            root.note("end");
            result_file.setText(JSON.stringify(Object.assign(result, { events: root.events })));
        }
    }
}
