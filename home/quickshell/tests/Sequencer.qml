import QtQuick

// Plays a test shell's scenario as one ordered list of steps on one clock. QML Timers that come due together fire in
// registration order, not by due time, so a stalled event loop can run separate action, sample and end timers backwards;
// here a stall only delays the next step. run.py copies this file next to the harness shell.qml.
//
// A step is an array:
//   ["wait", ms]          go on at least ms after the previous step ended (a minimum, so a delay it proves still holds)
//   ["until", name, ms]   go on once check(name) is true; after ms (limit_ms by default) the run ends with `missed`
//   ["sample", label]     record take(label) with its label and t
//   [name, arg]           anything else is the shell's act(name, arg)
// The shell saves `finished`'s result, which comes once: after the last step, or at the first missed wait.
Item {
    id: root

    property var steps: []
    // Set by the shell when its clock should start; t counts from here.
    property bool active: false
    property var act: (name, arg) => {}
    property var check: name => false
    property var take: label => ({})
    // Generous, so a busy machine only slows a case down; a product that never gets there still fails, by name.
    property int limit_ms: 5000

    signal finished(var result)

    property real started: 0
    property int index: 0
    property real step_started: 0
    property bool done: false
    property var samples: []
    // [t, step] for every step taken, for the failure output.
    property var log: []

    function now(): real {
        return root.started > 0 ? Date.now() - root.started : 0;
    }

    // From both, since a shell that sets active: true at creation gets no change signal.
    onActiveChanged: root.begin()
    Component.onCompleted: root.begin()
    function begin(): void {
        if (!root.active || root.started > 0) return;
        root.started = Date.now();
        Qt.callLater(root.advance);
    }

    function advance(): void {
        while (root.index < root.steps.length) {
            const step = root.steps[root.index];
            const waited = root.now() - root.step_started;
            if (step[0] === "wait") {
                if (waited < step[1]) return;
            } else if (step[0] === "until") {
                if (!root.check(step[1])) {
                    const limit = step[2] === undefined ? root.limit_ms : step[2];
                    if (waited < limit) return;
                    root.end({ step: root.index, until: step[1], limit_ms: limit });
                    return;
                }
            } else if (step[0] === "sample") {
                root.samples.push(Object.assign(root.take(step[1]), { label: step[1], t: root.now() }));
            } else {
                root.act(step[0], step[1]);
            }
            root.log.push([root.now()].concat(step));
            root.index++;
            root.step_started = root.now();
        }
        root.end(null);
    }

    function end(missed): void {
        if (root.done) return;
        root.done = true;
        root.finished({ samples: root.samples, log: root.log, missed: missed });
    }

    Timer {
        interval: 1
        repeat: true
        running: root.active && !root.done
        onTriggered: root.advance()
    }
}
