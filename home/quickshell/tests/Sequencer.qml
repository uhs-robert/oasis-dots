import QtQuick

// Plays a test shell's scenario as one ordered list of steps on one clock. QML Timers that come due together fire in
// registration order, not by due time, so a stalled event loop can run separate action, sample and end timers backwards;
// here a stall only delays the next step. run.py copies this file next to the harness shell.qml.
//
// A step is an array:
//   ["wait", ms]                go on at least ms after the previous step ended (a minimum, so a delay it proves still
//                               holds)
//   ["until", name, ms, past]   go on once check(name) is true; after ms (limit_ms by default) the run ends with
//                               `missed`, and so does check(past) turning true first (a window the run went past)
//   ["deadline", name, ms]      check(name) must hold within ms from now, or the result lists it in `late`; ms may
//                               be a name the shell's limit(name) turns into ms when the step runs
//   ["sample", label]           record take(label) with its label and t
//   [name, arg]                 anything else is the shell's act(name, arg)
// The shell saves `finished`'s result, which comes once: after the last step, or at the first missed wait.
//
// A deadline is a QML Timer started right after the action before it. QML Timers and animations share one clock that
// advances them in the order they started, so after a stall the product's own timer or animation, started by that
// action, has moved before the deadline is looked at. That makes it an upper bound a stall cannot break, which a
// comparison of wall-clock times is not.
Item {
    id: root

    property var steps: []
    // Set by the shell when its clock should start; t counts from here.
    property bool active: false
    property var act: (name, arg) => {}
    property var check: name => false
    property var take: label => ({})
    property var limit: name => 0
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
    // Deadlines not met yet, and those that passed unmet.
    property var pending: []
    property var late: []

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

    // A deadline is met once its condition held at any look before it fired, so a later step may undo that state.
    function settle_deadlines(): void {
        root.pending = root.pending.filter(d => !root.check(d.until));
    }

    // By step, since a property var hands back copies of the objects stored in it.
    function deadline_fired(step): void {
        root.settle_deadlines();
        const unmet = root.pending.filter(d => d.step === step);
        if (unmet.length === 0) return;
        root.pending = root.pending.filter(d => d.step !== step);
        root.late = root.late.concat([{ step: step, until: unmet[0].until, within_ms: unmet[0].within_ms }]);
    }

    function advance(): void {
        root.settle_deadlines();
        while (root.index < root.steps.length) {
            const step = root.steps[root.index];
            const waited = root.now() - root.step_started;
            if (step[0] === "wait") {
                if (waited < step[1]) return;
            } else if (step[0] === "until") {
                if (!root.check(step[1])) {
                    if (step[3] !== undefined && root.check(step[3])) {
                        root.end({ step: root.index, until: step[1], past: step[3] });
                        return;
                    }
                    const limit = step[2] === undefined || step[2] === null ? root.limit_ms : step[2];
                    if (waited < limit) return;
                    root.end({ step: root.index, until: step[1], limit_ms: limit });
                    return;
                }
            } else if (step[0] === "deadline") {
                const within = typeof step[2] === "string" ? root.limit(step[2]) : step[2];
                root.pending = root.pending.concat([{ step: root.index, until: step[1], within_ms: within }]);
                deadline_timer.createObject(root, { interval: within, step: root.index });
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
        root.settle_deadlines();
        // One still pending here never saw its condition hold.
        root.late = root.late.concat(root.pending.map(d => ({ step: d.step, until: d.until, within_ms: d.within_ms })));
        root.finished({ samples: root.samples, log: root.log, missed: missed, late: root.late });
    }

    Component {
        id: deadline_timer
        Timer {
            property int step
            running: true
            onTriggered: {
                root.deadline_fired(step);
                destroy();
            }
        }
    }

    Timer {
        interval: 1
        repeat: true
        running: root.active && !root.done
        onTriggered: root.advance()
    }
}
