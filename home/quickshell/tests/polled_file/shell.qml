import QtQml
import QtQuick
import Quickshell
import Quickshell.Io

// Harness shell for run.py: runs the scenario named by $SCENARIO against core/PolledFile.qml, reading files from
// $DATA (a.txt and b.txt exist, missing.txt does not), and writes every `loaded`, `load_failed` and action, with its
// time in ms from start, to result.json under $XDG_STATE_HOME after the plan's last step, then quits.
// The plan's clock starts when FileView's own first read arrives (that event is t = 0), not when the shell is built, so
// a slow boot cannot move that read into the plan.
ShellRoot {
    id: root

    readonly property string scenario: Quickshell.env("SCENARIO")
    readonly property string data: Quickshell.env("DATA")
    property bool ready: false
    property var events: []
    // Reads since the last action, and reads after startup: run.py's STARTUP_MS, since the timer's own first tick may
    // follow FileView's startup read.
    property int reads_since_action: 0
    property int reads: 0
    readonly property int startup_ms: 100

    function note(kind, extra) {
        if (kind === "loaded" || kind === "load_failed") {
            if (root.ready) root.reads_since_action++;
            if (root.ready && sequencer.now() >= root.startup_ms) root.reads++;
            root.ready = true;
        }
        const event = Object.assign({ t: sequencer.now(), kind: kind }, extra || {});
        root.events = root.events.concat([event]);
    }

    function act(action) {
        root.note("action", { name: action });
        root.reads_since_action = 0;
        if (action === "poll") poller.poll();
        else if (action === "enable") poller.enabled = true;
        else if (action === "disable") poller.enabled = false;
        else poller.path = root.data + "/" + action;
    }

    // Each plan: the poller's `settings` (path is a file name under $DATA) and the Sequencer `steps`. Actions are "poll",
    // "enable", "disable" or a file name to switch the path to. `read` holds once a read arrived since the last action,
    // `third_read` once three reads came after startup; the result is saved after the last step.
    readonly property var plans: ({
        loaded: { settings: { path: "a.txt" }, steps: [["wait", 100], ["poll"], ["wait", 400], ["until", "read"]] },
        loaded_blocking: { settings: { path: "a.txt", block_loading: true }, steps: [["wait", 100], ["poll"], ["wait", 400], ["until", "read"]] },
        missing: { settings: { path: "missing.txt" }, steps: [["wait", 100], ["poll"], ["wait", 400], ["until", "read"]] },
        missing_blocking: { settings: { path: "missing.txt", block_loading: true }, steps: [["wait", 100], ["poll"], ["wait", 400], ["until", "read"]] },
        // Each read after a path change must give the new file, also while blocking.
        path_change: { settings: { path: "a.txt" }, steps: root.path_change_steps },
        path_change_blocking: { settings: { path: "a.txt", block_loading: true }, steps: root.path_change_steps },
        // Disabled gates the timer, not poll(). The wait after the poll leaves room for four ticks that must not come.
        disabled: { settings: { path: "a.txt", enabled: false, interval_ms: 100 }, steps: [["wait", 500], ["poll"], ["until", "read"], ["wait", 400]] },
        // Switched on, the timer starts then and reads at once (run_on_start): within 150 ms, where a 250 ms tick cannot
        // be, and blocking so the read lands in the tick itself. Switched off after its third read, it stops: the wait
        // leaves room for two more ticks.
        enabled_late: { settings: { path: "a.txt", enabled: false, interval_ms: 250, block_loading: true }, steps: [["wait", 400], ["enable"], ["deadline", "read", 150], ["until", "third_read"], ["disable"], ["wait", 600]] },
        // The third tick by 700 ms, as main's fixed end had it. The deadline holds under load (see Sequencer.qml) only
        // for a read made in the tick itself, so these read blocking rather than on FileView's reader thread.
        interval_start: { settings: { path: "a.txt", interval_ms: 200, block_loading: true }, steps: [["deadline", "third_read", 700], ["until", "third_read"]] },
        // The first tick comes after one interval and well before two, the third by 700 ms.
        interval_no_start: { settings: { path: "a.txt", interval_ms: 200, run_on_start: false, block_loading: true }, steps: [["deadline", "read", 380], ["deadline", "third_read", 700], ["until", "third_read"]] },
        no_interval: { settings: { path: "a.txt" }, steps: [["wait", 500]] }
    })
    readonly property var path_change_steps: [["wait", 100], ["poll"], ["until", "read"], ["wait", 200], ["b.txt"], ["wait", 200], ["poll"], ["until", "read"], ["wait", 200], ["missing.txt"], ["wait", 200], ["poll"], ["until", "read"], ["wait", 200], ["a.txt"], ["wait", 200], ["poll"], ["until", "read"], ["wait", 300]]
    readonly property var plan: root.plans[root.scenario]

    FileView {
        id: result_file
        path: Quickshell.env("XDG_STATE_HOME") + "/result.json"
        atomicWrites: true
        printErrors: false
        onSaved: Qt.quit()
        onSaveFailed: Qt.quit()
    }

    PolledFile {
        id: poller
        path: root.data + "/" + root.plan.settings.path
        enabled: root.plan.settings.enabled !== false
        interval_ms: root.plan.settings.interval_ms || 0
        run_on_start: root.plan.settings.run_on_start !== false
        block_loading: root.plan.settings.block_loading === true
        onLoaded: text => root.note("loaded", { text: text, path: poller.path.split("/").pop() })
        onLoad_failed: error => root.note("load_failed", { not_found: error === FileViewError.FileNotFound, path: poller.path.split("/").pop() })
    }

    Sequencer {
        id: sequencer
        steps: root.plan.steps
        active: root.ready
        act: (name, arg) => root.act(name)
        check: name => name === "read" ? root.reads_since_action > 0 : name === "third_read" ? root.reads >= 3 : false
        onFinished: result => result_file.setText(JSON.stringify(Object.assign(result, { events: root.events })))
    }
}
