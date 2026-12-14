import QtQml
import QtQuick
import Quickshell
import Quickshell.Io
import qs.core

// Harness shell for run.py: plays the scenario named by $SCENARIO against the real features/popups/frames/LockOn.qml.
// It samples lockon, lockon_content and running at the times the scenario names, saves the samples to result.json
// under $XDG_STATE_HOME at the end, then quits.
ShellRoot {
    id: root

    readonly property string scenario: Quickshell.env("SCENARIO")
    property var samples: []

    // Style tokens as Reticle sets them, scaled to run fast: 400 ms brackets, 100 ms content delay, 200 ms content fade.
    QtObject {
        id: st
        property string frame_lockon: root.plan.frame_lockon === undefined ? "contract" : root.plan.frame_lockon
        property int lockon_ms: 400
        property int lockon_content_delay: 100
        property int lockon_content_ms: 200
    }

    LockOn {
        id: lockon
        st: st
        eligible: root.plan.eligible === undefined ? true : root.plan.eligible
        anim_scale: root.plan.anim_scale === undefined ? 1 : root.plan.anim_scale
    }

    // Each plan: `actions` as [ms from start, name] (start, start_visible, finish, lose_ac, regain_ac) and `sample`
    // times, `end` last.
    readonly property var plans: ({
        // Runs on mains power: in its content delay at 80 ms, settled after the brackets and the content fade are done.
        runs: { actions: [[0, "start"]], sample: [80, 700], end: 750 },
        // Content already on screen keeps its opacity while the brackets replay.
        keeps_content: { actions: [[0, "start_visible"]], sample: [50], end: 100 },
        battery: { actions: [[0, "lose_ac"], [50, "start"]], sample: [100, 300], end: 350 },
        scale_zero: { anim_scale: 0, actions: [[0, "start"]], sample: [50, 300], end: 350 },
        ineligible: { eligible: false, actions: [[0, "start"]], sample: [100, 300], end: 350 },
        no_token: { frame_lockon: "", actions: [[0, "start"]], sample: [100, 300], end: 350 },
        // Losing mains power partway settles at once and the animation does not carry on.
        ac_lost: { actions: [[0, "start"], [100, "lose_ac"]], sample: [60, 150, 500], end: 550 },
        // Regaining mains power never restarts it.
        ac_regained: { actions: [[0, "start"], [100, "lose_ac"], [200, "regain_ac"]], sample: [150, 400], end: 450 },
        // hide_now, onClosed and a reopen during it all call finish.
        finish_mid: { actions: [[0, "start"], [100, "finish"]], sample: [60, 150, 500], end: 550 },
        // A restart after an interruption plays from the start again.
        restart: { actions: [[0, "start"], [100, "finish"], [200, "start"]], sample: [150, 250, 800], end: 850 }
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
                if (name === "start") lockon.start(false);
                else if (name === "start_visible") { lockon.lockon_content = 0.7; lockon.start(true); }
                else if (name === "finish") lockon.finish();
                else if (name === "lose_ac") PowerSource.on_ac = false;
                else if (name === "regain_ac") PowerSource.on_ac = true;
            }
        }
    }

    Instantiator {
        model: root.plan.sample
        delegate: Timer {
            required property var modelData
            interval: modelData
            running: true
            onTriggered: root.samples = root.samples.concat([{ t: modelData, lockon: lockon.lockon, content: lockon.lockon_content, running: lockon.running }])
        }
    }

    Timer {
        interval: root.plan.end
        running: true
        onTriggered: result_file.setText(JSON.stringify(root.samples))
    }
}
