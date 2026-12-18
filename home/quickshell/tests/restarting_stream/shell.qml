import QtQml
import QtQuick
import Quickshell
import Quickshell.Io

// Harness shell for run.py: runs the scenario named by $SCENARIO against core/RestartingStream.qml. The stream
// command writes its pid to $WORK/pid, prints "up" and sleeps; the probe command appends to $WORK/probes and
// succeeds while $WORK/present exists, then appends to $WORK/probes_done (run.py creates it, or not, before qs starts). Every `line`, `exited` and
// action is noted with its time in ms from start. The steps run in order through Sequencer.qml, and the events are
// saved to result.json under $XDG_STATE_HOME after the last step, then qs quits.
ShellRoot {
    id: root

    readonly property string scenario: Quickshell.env("SCENARIO")
    readonly property string work: Quickshell.env("WORK")
    property var events: []

    function note(kind, extra) {
        const event = Object.assign({ t: sequencer.now(), kind: kind }, extra || {});
        root.events = root.events.concat([event]);
    }

    // A Process, not execDetached, so a step can wait for the command to finish (`sh_done`): a kill or rm that lands
    // late would otherwise race the next step.
    function sh(script) {
        helper.command = ["sh", "-c", script];
        helper.running = true;
    }

    // A slow stop takes 300 ms to exit after TERM, so `wanted` can change while the old process is still ending.
    readonly property string stream_script: "echo $$ > " + root.work + "/pid; echo $$ >> " + root.work + "/pids; "
        + (root.cfg.slow_stop ? "" : "echo up; ")
        + (root.cfg.slow_stop ? "exec " + root.slow_stop_program : "exec sleep 30")
    // One process like every real stream, so a survivor after qs ends is a stream the bar failed to stop. It takes
    // 300 ms to exit after TERM and prints "up" only once its handler is in place.
    readonly property string slow_stop_program: "python3 -c \"import signal, sys, time\n"
        + "signal.signal(signal.SIGTERM, lambda *_: (time.sleep(0.3), sys.exit(0)))\n"
        + "print('up', flush=True)\n"
        + "time.sleep(30)\""
    // While $WORK/hold exists a probe also waits for $WORK/release (at most 10 s), so a case can keep one in flight.
    readonly property string probe_script: "echo x >> " + root.work + "/probes; sleep " + root.cfg.probe_sleep + "; "
        + "n=0; while [ -e " + root.work + "/hold ] && [ ! -e " + root.work + "/release ] && [ $n -lt 1000 ]; do sleep 0.01; n=$((n + 1)); done; "
        + "test -e " + root.work + "/present; passed=$?; echo x >> " + root.work + "/probes_done; exit $passed"
    readonly property string kill_script: "kill $(cat " + root.work + "/pid)"
    // Exits with the number of stream processes, of every start so far, that are still alive.
    readonly property string count_alive_script: "n=0; for p in $(cat " + root.work + "/pids); do kill -0 $p 2>/dev/null && n=$((n + 1)); done; exit $n"

    // Each plan: the stream's settings and its Sequencer `steps`. Actions: expect_exit, kill, reprobe, absent, present,
    // hold, release, wanted_false, wanted_true, check_alive, count_alive; kill, absent, present, hold and release run a
    // shell command, and `sh_done` waits for it to finish. Conditions are in check(): `up2` holds once the stream printed
    // "up" twice, `exited1` once it exited once. A wait is a minimum. Delays are scaled down from production.
    readonly property var plans: ({
        // A planned exit restarts after the initial delay, with no warning and no doubling.
        planned: { settings: { probe: false }, steps: [["until", "up1"], ["wait", 300], ["expect_exit"], ["wait", 10], ["kill"], ["until", "sh_done"], ["until", "up2"], ["wait", 500]] },
        // The control: the same kill without the mark is a quick failure.
        unplanned: { settings: { probe: false }, steps: [["until", "up1"], ["wait", 300], ["kill"], ["until", "sh_done"], ["until", "up2"], ["wait", 200]] },
        // A mark whose exit never came lapses, so a later crash counts.
        stale_mark: { settings: { probe: false, ttl: 200 }, steps: [["until", "up1"], ["wait", 100], ["expect_exit"], ["wait", 500], ["kill"], ["until", "sh_done"], ["until", "exited1"]] },
        // The mark is refused while the stream is down, so it cannot swallow the next crash.
        mark_after_exit: { settings: { probe: false }, steps: [["until", "up1"], ["wait", 1000], ["kill"], ["until", "sh_done"], ["until", "exited1"], ["expect_exit"], ["until", "up2"], ["kill"], ["until", "sh_done"], ["until", "exited2"]] },
        // Repeated right-clicks make one planned exit; the next crash counts again.
        repeated_marks: { settings: { probe: false }, steps: [["until", "up1"], ["wait", 300], ["expect_exit"], ["wait", 5], ["expect_exit"], ["wait", 5], ["expect_exit"], ["wait", 5], ["kill"], ["until", "sh_done"], ["until", "up2"], ["kill"], ["until", "sh_done"], ["until", "exited2"]] },
        // The tool is missing at start: one warning, no stream; installed later, the re-probe starts it.
        missing_then_installed: { settings: {}, steps: [["wait", 700], ["present"], ["until", "sh_done"], ["until", "up1"], ["wait", 500]] },
        // The re-probe timer ticks faster than a probe takes: still one probe at a time.
        probe_in_flight: { settings: { probe_sleep: "0.5", reprobe: 100 }, steps: [["wait", 1300]] },
        // A restart re-probes; the tool is gone, so no stream comes back, until it is installed again.
        removed_then_back: { settings: {}, steps: [["until", "up1"], ["wait", 300], ["absent"], ["until", "sh_done"], ["kill"], ["until", "sh_done"], ["until", "exited1"], ["wait", 900], ["present"], ["until", "sh_done"], ["until", "up2"], ["wait", 300]] },
        // A probe failing while the stream runs leaves that stream alone; it is not restarted once it ends. The probe
        // runs once the file is gone, so it cannot pass on a late rm.
        probe_flips_while_running: { settings: {}, steps: [["until", "up1"], ["wait", 1000], ["absent"], ["until", "sh_done"], ["reprobe"], ["until", "unavailable"], ["wait", 700], ["kill"], ["until", "sh_done"], ["until", "exited1"], ["wait", 1500]] },
        // wanted dropping during backoff: the pending restart must not start it.
        wanted_off_in_backoff: { settings: { probe: false }, steps: [["until", "up1"], ["wait", 300], ["kill"], ["until", "sh_done"], ["until", "exited1"], ["wanted_false"], ["wait", 850]] },
        // wanted flapping during backoff starts it once, at the flap, and the old timer adds no second start.
        wanted_flap_in_backoff: { settings: { probe: false }, steps: [["until", "up1"], ["wait", 300], ["kill"], ["until", "sh_done"], ["until", "exited1"], ["wanted_false"], ["wait", 100], ["wanted_true"], ["until", "up2"], ["wait", 1000]] },
        // wanted false stops the stream and leaves no process behind.
        stop_leaves_nothing: { settings: { probe: false }, steps: [["until", "up1"], ["wait", 300], ["wanted_false"], ["until", "exited1"], ["check_alive"], ["until", "alive_reported"]] },
        // A probe passing while the stream runs leaves the backoff of its next exit in place. The kill waits for that
        // probe to finish.
        reprobe_while_running: { settings: {}, steps: [["until", "up1"], ["wait", 300], ["reprobe"], ["until", "reprobe_done"], ["wait", 100], ["kill"], ["until", "sh_done"], ["until", "up2"], ["wait", 200]] },
        // wanted flapping while the restart's probe runs starts the stream before that probe passes; the pass must
        // not cost the next exit its backoff. The restart's probe is held (`hold`) until the flap has started the stream,
        // so the flap lands inside it however slow the machine is, and the kill waits for that probe to pass.
        wanted_flap_during_restart_probe: {
            settings: { probe_sleep: "0.3" },
            steps: [["until", "up1"], ["wait", 500], ["hold"], ["until", "sh_done"], ["kill"], ["until", "sh_done"], ["until", "exited1"], ["until", "restart_probe"], ["wanted_false"], ["wait", 50], ["wanted_true"], ["until", "up2"], ["release"], ["until", "sh_done"], ["until", "reprobe_done"], ["wait", 100], ["kill"], ["until", "sh_done"], ["until", "up3"], ["wait", 200]]
        },
        // wanted back on while the stopped stream is still ending: it comes back once, at the exit, which is no failure.
        wanted_flap_while_stopping: {
            settings: { probe: false, slow_stop: true },
            steps: [["until", "up1"], ["wait", 300], ["wanted_false"], ["wait", 50], ["wanted_true"], ["until", "up2"], ["wait", 300], ["count_alive"], ["until", "count_reported"]]
        },
        // The same with a probe passing during the stop.
        wanted_flap_and_probe_while_stopping: {
            settings: { slow_stop: true },
            steps: [["until", "up1"], ["wait", 300], ["wanted_false"], ["wait", 50], ["wanted_true"], ["wait", 10], ["reprobe"], ["until", "up2"], ["wait", 300], ["count_alive"], ["until", "count_reported"]]
        },
        // wanted off, on and off again while the stream is ending: it stays down and nothing is left running.
        wanted_flap_back_off_while_stopping: {
            settings: { probe: false, slow_stop: true },
            steps: [["until", "up1"], ["wait", 300], ["wanted_false"], ["wait", 50], ["wanted_true"], ["wait", 50], ["wanted_false"], ["until", "exited1"], ["wait", 500], ["count_alive"], ["until", "count_reported"]]
        },
        // qs quits in order (Quickshell ends its direct children): run.py checks that no stream survives it.
        quit_leaves_nothing: { settings: { probe: false }, steps: [["until", "up1"], ["wait", 300]] },
        // qs is sent TERM, which it has no handler for: it dies without running a destructor, and the stream must
        // follow it. The case ends with qs, so there is no result to judge.
        sigterm_leaves_nothing: { settings: { probe: false }, steps: [["until", "up1"], ["wait", 300], ["term_qs"], ["wait", 20000]] }
    })
    readonly property var plan: root.plans[root.scenario]
    readonly property var cfg: Object.assign({ probe: true, ttl: 10000, reprobe: 400, probe_sleep: "0", slow_stop: false }, root.plan.settings)

    FileView {
        id: result_file
        path: Quickshell.env("XDG_STATE_HOME") + "/result.json"
        atomicWrites: true
        printErrors: false
        onSaved: Qt.quit()
        onSaveFailed: Qt.quit()
    }

    Process {
        id: helper
        onExited: root.note("sh_done")
    }

    Process {
        id: alive_check
        command: ["sh", "-c", "kill -0 $(cat " + root.work + "/pid)"]
        onExited: code => root.note("alive", { alive: code === 0 })
    }

    Process {
        id: alive_count
        command: ["sh", "-c", root.count_alive_script]
        onExited: code => root.note("alive_count", { count: code })
    }

    RestartingStream {
        id: stream
        command: ["sh", "-c", root.stream_script]
        probe_command: root.cfg.probe ? ["sh", "-c", root.probe_script] : []
        initial_delay_ms: 200
        max_delay_ms: 5000
        quick_exit_ms: 100000
        reprobe_interval_ms: root.cfg.reprobe
        expect_exit_ttl_ms: root.cfg.ttl
        warn_text: "TEST-WARN-QUICK"
        missing_text: "TEST-WARN-MISSING"
        onLine: text => root.note("line", { text: text })
        // `exited` is emitted before the backoff is updated, so the delay is read once the handler is done.
        onExited: Qt.callLater(() => root.note("exited", { delay: stream.restart_delay_ms }))
    }

    function count(kind, test) {
        return root.events.filter(e => e.kind === kind && (!test || test(e))).length;
    }

    function check(name) {
        const ups = root.count("line", e => e.text === "up");
        if (name === "up1") return ups >= 1;
        if (name === "up2") return ups >= 2;
        if (name === "up3") return ups >= 3;
        if (name === "exited1") return root.count("exited") >= 1;
        if (name === "exited2") return root.count("exited") >= 2;
        if (name === "sh_done") return !helper.running && root.count("sh_done") === root.count("action", e => ["kill", "absent", "present", "hold", "release", "term_qs"].indexOf(e.name) >= 0);
        if (name === "unavailable") return !stream.available;
        if (name === "restart_probe") return root.probes_started() >= 2;
        if (name === "reprobe_done") return root.lines_in("probes_done") >= 2;
        if (name === "alive_reported") return root.count("alive") >= 1;
        if (name === "count_reported") return root.count("alive_count") >= 1;
        return false;
    }

    // Each probe appends a line to $WORK/probes as it starts; the first is the one at load.
    function probes_started() {
        return root.lines_in("probes");
    }
    function lines_in(name) {
        const file = name === "probes" ? probes_file : probes_done_file;
        file.reload();
        // reload() starts the read; without the wait, text() can still hold the last contents.
        file.waitForJob();
        return file.text().split("\n").filter(line => line !== "").length;
    }
    FileView {
        id: probes_file
        path: root.work + "/probes"
        blockLoading: true
        printErrors: false
    }
    FileView {
        id: probes_done_file
        path: root.work + "/probes_done"
        blockLoading: true
        printErrors: false
    }

    // Each action notes what its case relies on: whether the stream ran, and how many probes had started and finished.
    function act(name) {
        root.note("action", { name: name, running: stream.running, probes: root.lines_in("probes"), probes_done: root.lines_in("probes_done") });
        if (name === "expect_exit") stream.expect_exit();
        else if (name === "kill") root.sh(root.kill_script);
        else if (name === "reprobe") stream.reprobe();
        else if (name === "absent") root.sh("rm -f " + root.work + "/present");
        else if (name === "present") root.sh("touch " + root.work + "/present");
        else if (name === "hold") root.sh("touch " + root.work + "/hold");
        else if (name === "release") root.sh("touch " + root.work + "/release");
        else if (name === "term_qs") root.sh("touch " + root.work + "/term_sent; kill -TERM $PPID");
        else if (name === "wanted_false") stream.wanted = false;
        else if (name === "wanted_true") stream.wanted = true;
        else if (name === "check_alive") alive_check.running = true;
        else if (name === "count_alive") alive_count.running = true;
    }

    Sequencer {
        id: sequencer
        steps: root.plan.steps
        active: true
        act: (name, arg) => root.act(name)
        check: root.check
        onFinished: result => {
            root.note("end", { running: stream.running, available: stream.available, delay: stream.restart_delay_ms });
            result_file.setText(JSON.stringify(Object.assign(result, { events: root.events })));
        }
    }
}
