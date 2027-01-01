import QtQuick

// A 0 to 1 value that runs on a clock: `run()` toward an end from wherever it is, so a change halfway reverses, or
// `replay()` from 0 for a one-shot, which rests at 1. Linear unless `easing` is set, so a look can cut it into stages.
// Start it from a change handler. A Behavior whose `enabled` or `duration` reads the state that changes the value may
// still see the old state, and shows a wrong first frame.
NumberAnimation {
    id: root

    property real value: 1
    // The gate, e.g. a look's `live`. While false every run lands at once, one under way too.
    property bool live: true

    target: root
    property: "value"

    // `full_ms` is for the whole way; a shorter way takes its share.
    function run(goal, full_ms) {
        root.stop();
        const ms = Math.round(full_ms * Math.abs(goal - root.value));
        if (!root.live || ms <= 0) {
            root.value = goal;
            return;
        }
        root.from = root.value;
        root.to = goal;
        root.duration = ms;
        root.start();
    }

    function replay(full_ms) {
        root.stop();
        root.value = 0;
        root.run(1, full_ms);
    }

    // For the value a cell starts with, set as it is created: `empty` and the like may have a run under way by then, which
    // would carry on over a plain assignment.
    function rest_at(goal) {
        root.stop();
        root.value = goal;
    }

    function land() {
        if (root.running) root.complete();
    }

    onLiveChanged: if (!root.live) root.land()
}
