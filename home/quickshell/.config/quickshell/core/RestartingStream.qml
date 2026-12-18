import QtQuick
import Quickshell
import Quickshell.Io

// A long-running command whose stdout lines are streamed out, restarted with doubling backoff
// when it exits. Starts itself once loaded: with `wanted` true and no `probe_command` that is
// at load, so a caller that must not run yet sets `wanted` false.
//
// The command runs under `setpriv --pdeathsig TERM`, which execs it: quickshell has no SIGTERM handler, so a
// bar killed that way ends with no destructors and its streams would live on. The kernel signals the stream
// instead when the bar's thread ends. This only holds for a command that is one process (a wrapper must `exec`
// its program), since the signal reaches no further than the command. Without `setpriv` the stream does not start
// (`available` stays false and one warning is logged), as in MpvProcess.
//
// The probe is re-run before every restart and, while the tool is missing, every
// `reprobe_interval_ms`, so installing or removing the tool needs no shell restart.
Scope {
    id: root

    property list<string> command: []
    // Empty means no probe. Otherwise exit 0 makes the stream `available`.
    property list<string> probe_command: []
    property bool wanted: true
    property int initial_delay_ms: 1000
    property int max_delay_ms: 60000
    // A run shorter than this doubles the delay; a longer one resets it.
    property int quick_exit_ms: 30000
    // Logged once per streak of quick exits.
    property string warn_text: ""
    // Logged once per streak of failed probes; empty for tools that are fine to lack.
    property string missing_text: ""
    property int reprobe_interval_ms: 60000
    // How long `expect_exit()` stays armed.
    property int expect_exit_ttl_ms: 10000

    readonly property bool available: root.setpriv_found === true && (root.probe_command.length === 0 || root.probed)
    readonly property bool running: stream.running
    readonly property int restart_delay_ms: root.delay_ms

    signal line(string text)
    // Emitted first on every exit, before the `wanted` check and the backoff, so the caller
    // resets its state even when the stream is not coming back.
    signal exited()

    property bool probed: false
    // Null until the one-time check for setpriv answers.
    property var setpriv_found: null
    property int delay_ms: root.initial_delay_ms
    property double started_ms: 0
    property bool warned: false
    property bool warned_missing: false
    property bool exit_expected: false
    // Set when `wanted` stops a running stream, so its exit is not counted as a failure.
    property bool stop_requested: false

    function sync() {
        if (!root.wanted) {
            if (stream.running) root.stop_requested = true;
            stream.running = false;
            restart_timer.stop();
        } else if (root.available) {
            restart_timer.stop();
            // Process keeps a start asked for while it still runs and starts again the moment it exits,
            // which would skip the backoff. A stream that is stopping comes back from onExited instead.
            if (!stream.running) stream.running = true;
        }
    }

    // Marks the next exit as planned (the caller is about to restart the command's service):
    // it restarts after `initial_delay_ms` without counting as a failure. Armed only while the
    // stream runs, so a mark cannot outlive an exit it was not meant for, and it lapses after
    // `expect_exit_ttl_ms` so a restart that never happens cannot hide a later crash.
    function expect_exit() {
        if (!stream.running) return;
        root.exit_expected = true;
        expect_exit_timer.restart();
    }

    // Setting `running` on a probe already in flight is a no-op, so the timer and a restart cannot overlap probes.
    function reprobe() {
        if (root.probe_command.length > 0) probe.running = true;
    }

    onWantedChanged: root.sync()
    // Deferred so the caller's own bindings (`wanted`, `command`) are settled before the first start.
    Component.onCompleted: Qt.callLater(() => {
        root.reprobe();
        root.sync();
    })

    Process {
        id: setpriv_probe
        command: ["sh", "-c", "command -v setpriv >/dev/null"]
        running: true
        onExited: code => {
            root.setpriv_found = code === 0;
            if (code !== 0) console.warn("RestartingStream: setpriv missing, not starting " + (root.command[0] || "the stream"));
            root.sync();
        }
    }

    Process {
        id: probe
        command: root.probe_command
        onExited: code => {
            root.probed = code === 0;
            if (root.probed) {
                root.warned_missing = false;
            } else if (root.missing_text !== "" && !root.warned_missing) {
                console.warn(root.missing_text);
                root.warned_missing = true;
            }
            root.sync();
        }
    }

    Timer {
        interval: root.reprobe_interval_ms
        repeat: true
        running: root.probe_command.length > 0 && !root.probed
        onTriggered: root.reprobe()
    }

    Timer {
        id: expect_exit_timer
        interval: root.expect_exit_ttl_ms
        onTriggered: root.exit_expected = false
    }

    Process {
        id: stream
        command: root.command.length === 0 ? [] : ["setpriv", "--pdeathsig", "TERM"].concat(root.command)
        onStarted: {
            root.started_ms = Date.now();
            // A stop whose process never exited (a failed start emits no `exited`) must not mark this run's exit.
            root.stop_requested = false;
        }
        stdout: SplitParser {
            onRead: text => root.line(text)
        }
        onExited: {
            root.exited();
            const planned = root.exit_expected;
            const stopped = root.stop_requested;
            root.exit_expected = false;
            root.stop_requested = false;
            expect_exit_timer.stop();
            if (!root.wanted) return;
            // `wanted` came back while the stop was under way: no failure, so no backoff.
            if (stopped) {
                root.sync();
                return;
            }
            if (planned) {
                root.delay_ms = root.initial_delay_ms;
            } else if (Date.now() - root.started_ms < root.quick_exit_ms) {
                if (!root.warned) console.warn(root.warn_text);
                root.warned = true;
                root.delay_ms = Math.min(root.delay_ms * 2, root.max_delay_ms);
            } else {
                root.delay_ms = root.initial_delay_ms;
                root.warned = false;
            }
            restart_timer.restart();
        }
    }

    Timer {
        id: restart_timer
        interval: root.delay_ms
        onTriggered: {
            if (!root.wanted) return;
            // The tool may have been removed since; an unavailable result is picked up by the re-probe timer.
            if (root.probe_command.length > 0) root.reprobe();
            else stream.running = true;
        }
    }
}
