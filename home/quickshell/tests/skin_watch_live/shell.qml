import QtQml
import QtQuick
import Quickshell
import Quickshell.Io

// Harness shell for run.py: runs the scenario named by $SCENARIO against the real SkinWatch.qml, copied next to this
// file with its SkinWatch.js. The watcher is the lock's own, so the test follows the bar's real log. Events are noted
// with their time and saved to result.json under $XDG_STATE_HOME after the last step, then qs quits. A scenario that
// reloads the config runs this file twice: run.py writes 1 to $WORK/generation, the reload step writes 2, and only
// the second run saves.
ShellRoot {
    id: root

    readonly property string scenario: Quickshell.env("SCENARIO")
    readonly property string work: Quickshell.env("WORK")
    readonly property string log_file: Quickshell.env("XDG_RUNTIME_DIR") + "/quickshell/by-pid/" + Quickshell.processId + "/log.log"
    property var events: []
    property int failures: 0
    property int tails: -1

    function note(kind, extra) {
        root.events = root.events.concat([Object.assign({ t: sequencer.now(), kind: kind }, extra || {})]);
    }

    function sh(script) {
        helper.command = ["sh", "-c", script];
        helper.running = true;
    }

    // Both the old `qs log --pid N` and the new `tail --pid=N` command lines match, so a run on old code fails by
    // its behaviour and not because the probe looks for the wrong process.
    readonly property string count_script: "exit $(pgrep -fc '[-]-pid[ =]" + Quickshell.processId + " ')"

    readonly property var plans: ({
        // Heavy logging, then a skin error: the watch must still be alive and report it, once.
        noisy: { owner: "Lock", noise: true, steps: [["until", "tails1"], ["wait", 6000], ["load_skin"], ["until", "failed1"], ["wait", 300], ["stop"], ["until", "tails0"]] },
        // Half of a record is appended to the binary log, which is what `qs log -f` aborts on. The text log is untouched.
        partial_record: { owner: "Lock", steps: [["until", "tails1"], ["half_record"], ["until", "sh_done"], ["wait", 1500], ["load_skin"], ["until", "failed1"], ["wait", 300], ["stop"], ["until", "tails0"]] },
        // A multi-line message whose second line looks like a script error is no error.
        multi_line: { owner: "Lock", steps: [["until", "tails1"], ["fake_multi"], ["wait", 800], ["stop"], ["until", "tails0"]] },
        // No log file: the watch ends on its own, with its warning, and leaves nothing behind.
        missing_file: { owner: "Lock", start_off: true, steps: [["rm_log"], ["until", "sh_done"], ["start"], ["wait", 800], ["tails"], ["until", "tails0"]] },
        // Stopping ends the follower; starting again runs exactly one.
        stop_start: { owner: "Lock", steps: [["until", "tails1"], ["stop"], ["until", "tails0"], ["start"], ["until", "tails1"], ["wait", 300], ["tails"], ["until", "tails1"], ["stop"], ["until", "tails0"]] },
        // The log is replaced while locked (a relaunch writes a new file at the path): one follower, which follows the new
        // file and ends cleanly. The bar keeps writing to the old file, so detection on the new one is not judged here.
        new_log: { owner: "Lock", steps: [["until", "tails1"], ["stop"], ["until", "tails0"], ["new_log"], ["until", "sh_done"], ["start"], ["until", "tails1"], ["wait", 800], ["tails"], ["until", "tails1"], ["stop"], ["until", "tails0"]] },
        // A config reload while locked: the new shell's watcher runs, and the old follower is gone.
        reload: { owner: "Lock", steps: [["until", "tails1"], ["reload"], ["wait", 20000]], second: [["until", "tails1"], ["wait", 800], ["tails"], ["until", "tails1"], ["stop"], ["until", "tails0"]] },
        // qs is killed without a destructor: the follower must follow it.
        kill_qs: { owner: "Lock", steps: [["until", "tails1"], ["kill_qs"], ["wait", 20000]] }
    })
    readonly property var plan: root.plans[root.scenario]
    readonly property bool second_run: generation_file.text().trim() === "2"

    FileView {
        id: result_file
        path: Quickshell.env("XDG_STATE_HOME") + "/result.json"
        atomicWrites: true
        printErrors: false
        onSaved: Qt.quit()
        onSaveFailed: Qt.quit()
    }

    FileView {
        id: generation_file
        path: root.work + "/generation"
        blockLoading: true
        printErrors: false
    }

    Process {
        id: helper
        onExited: root.note("sh_done")
    }

    Process {
        id: counter
        command: ["sh", "-c", root.count_script]
        onExited: code => {
            root.tails = code;
            root.note("tails", { count: code });
        }
    }

    Timer {
        interval: 100
        running: true
        repeat: true
        onTriggered: if (!counter.running) counter.running = true
    }

    SkinWatch {
        id: watch
        active: !root.plan.start_off
        skin_file: "Broken.qml"
        owner: root.plan.owner
        onFailed: first_line => {
            root.failures += 1;
            root.note("failed", { first_line: first_line });
        }
    }

    // 20 lines of about 1,000 characters every 20 ms: the volume that made `qs log -f` lose the marker or abort.
    Timer {
        interval: 20
        running: root.plan.noise === true
        repeat: true
        onTriggered: {
            const filler = "x".repeat(1000);
            for (let i = 0; i < 20; i++) console.info("noise " + i + " " + filler);
        }
    }

    Loader {
        id: skin
        active: false
        source: "features/lock/skins/Broken.qml"
    }

    function check(name) {
        if (name === "tails0") return root.tails === 0;
        if (name === "tails1") return root.tails === 1;
        if (name === "failed1") return root.failures >= 1;
        if (name === "sh_done") return !helper.running && root.count("sh_done") >= root.shells;
        return false;
    }

    property int shells: 0
    function count(kind) {
        return root.events.filter(e => e.kind === kind).length;
    }

    function act(name) {
        root.note("action", { name: name });
        if (name === "load_skin") skin.active = true;
        else if (name === "stop") watch.active = false;
        else if (name === "start") watch.active = true;
        else if (name === "tails") root.tails = -1;
        else if (name === "fake_multi") console.info("first line\n  WARN scene: @features/lock/skins/Broken.qml[3:-1]: TypeError: forged by a second line");
        else if (name === "half_record") root.run_sh("printf '\\001\\002' >> '" + root.log_file.replace(/log.log$/, "log.qslog") + "'");
        else if (name === "rm_log") root.run_sh("rm -f '" + root.log_file + "'");
        else if (name === "new_log") root.run_sh("rm -f '" + root.log_file + "'; : > '" + root.log_file + "'");
        else if (name === "kill_qs") root.run_sh("touch " + root.work + "/term_sent; kill -KILL $PPID");
        else if (name === "reload") root.run_sh("echo 2 > " + root.work + "/generation; echo >> " + Quickshell.env("CFG") + "/shell.qml");
    }

    function run_sh(script) {
        root.shells += 1;
        root.sh(script);
    }

    Sequencer {
        id: sequencer
        steps: root.second_run ? root.plan.second : root.plan.steps
        active: true
        act: (name, arg) => root.act(name)
        check: root.check
        onFinished: result => {
            if (!root.second_run && root.plan.second) return;
            result_file.setText(JSON.stringify(Object.assign(result, { events: root.events })));
        }
    }
}
