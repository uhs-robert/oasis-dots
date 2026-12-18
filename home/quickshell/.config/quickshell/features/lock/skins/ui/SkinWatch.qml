import QtQuick
import Quickshell
import Quickshell.Io
import "SkinWatch.js" as SkinRules

// Follows this instance's own log while a lock skin shows and reports the skin's first runtime script error. QML has no
// signal for an error inside loaded content, so the log is the only place a host can see one.
// A watcher that cannot run leaves the skin up: it never swaps on its own death and never restarts in a loop.
Scope {
    id: root

    property bool active: false
    // The active skin's file in skins/, e.g. "Goldeneye.qml"; its folder and the shared folders count too.
    property string skin_file: ""
    // Names this watcher in its marker and log lines ("Lock", "LockPreview", "Greeter").
    property string owner: ""

    signal failed(string first_line)

    property var scan_state: null
    property int runs: 0
    property double started_at: 0
    // Set when `active` turned true while the last run's process was still exiting.
    property bool start_pending: false
    property bool stopping: false

    onActiveChanged: root.active ? root.start() : root.stop()
    // `active` may already have turned true (and started) before completion.
    Component.onCompleted: if (root.active && root.runs === 0) root.start()

    function start() {
        root.runs += 1;
        // The marker goes into the log before the process starts, so the tail prints it and every line after it is new.
        const marker = "SkinWatch " + root.owner + " start " + Quickshell.processId + "-" + root.runs + "-" + Date.now();
        root.scan_state = SkinRules.new_state(marker);
        console.info(marker);
        // A process that was never asked to stop keeps running and sees the new marker live.
        if (watch_process.running && !root.stopping) return;
        if (watch_process.running) {
            root.start_pending = true;
            return;
        }
        root.launch();
    }

    function launch() {
        root.start_pending = false;
        root.stopping = false;
        root.started_at = Date.now();
        watch_process.running = true;
    }

    function stop() {
        root.start_pending = false;
        root.scan_state = null;
        root.stopping = watch_process.running;
        watch_process.running = false;
    }

    Process {
        id: watch_process
        // `qs log` takes about 70 ms to start, and the skin loads meanwhile. A noisy broken skin can log hundreds of lines
        // in that time, so the tail is big enough that the marker stays in it. The marker, not the tail, decides what counts.
        // setpriv ends the log follower with the bar even when the bar is killed without a clean exit (see RestartingStream).
        command: ["setpriv", "--pdeathsig", "TERM", "qs", "log", "--pid", String(Quickshell.processId), "-f", "-t", "5000", "--no-color"]

        stdout: SplitParser {
            onRead: line => {
                if (!root.active || root.scan_state === null) return;
                const result = SkinRules.scan(root.scan_state, line, { skin_file: root.skin_file });
                root.scan_state = result.state;
                if (result.hit) root.failed(result.first_line);
            }
        }

        onRunningChanged: {
            if (watch_process.running) return;
            root.stopping = false;
            if (root.active && root.start_pending) root.launch();
        }

        onExited: (code, status) => {
            // A restart may already run the next process by the time the old one reports its exit.
            if (!root.active || root.start_pending || watch_process.running) return;
            if (Date.now() - root.started_at < 2000) console.warn("SkinWatch: qs log unavailable (" + code + "), staying on the skin");
            else console.warn("SkinWatch: qs log ended (" + code + "), staying on the skin");
        }
    }
}
