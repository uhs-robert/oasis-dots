import QtQuick
import Quickshell
import "Retained.js" as Retained

// A Repeater's model of `keys` (workspace keys, or the window addresses of one workspace) that keeps a key for
// `leave_ms` after it goes, so its delegate can animate out. Surviving delegates are never rebuilt. In a delegate,
// `modelData` is the key, `is_leaving(modelData)` says which way to animate, and `live` at creation says whether to
// animate in at all.
//
// The leave-time rule: a workspace's `leave_ms` must be longer than its icons', by a margin such as the 50 ms in
// tests/retained_keys.js. The cell holds the icons' list, so a cell that goes first cuts their leave short, and with
// equal times its timer can fire a frame before theirs.
//
// A look holds its own workspace list. One that outlived a change of look would have `live` set already, and every cell
// of the new look would play its entrance.
Scope {
    id: root

    property var keys: []
    // 0 drops a key at once.
    property int leave_ms: 0
    // A compare function that places a leaving key among the others: `Retained.workspace_order` for workspaces, so one
    // that appears lands on the right side of one still leaving. Null for windows, which have no order of their own.
    property var order: null
    readonly property alias model: key_model
    // False while the lists are still filling after creation: keys then come and go without animation or `added`.
    property bool live: false

    property var entries: []

    // Sent once the model has the key. A key that returns while leaving is not added again.
    signal added(string key)
    // Sent at the end of a leave, not at its start.
    signal removed(string key)

    function is_leaving(key) {
        return Retained.is_leaving(root.entries, key);
    }

    function sync() {
        settle.stop();
        const now = Date.now();
        const next = Retained.retain(root.entries, root.keys, root.live ? root.leave_ms : 0, now, root.order);
        if (next.changed) root.entries = next.entries;
        if (next.next_deadline > 0) {
            expiry.interval = Math.max(1, next.next_deadline - now);
            expiry.restart();
        } else {
            expiry.stop();
        }
        next.removed.forEach(key => root.removed(key));
        if (root.live) next.added.forEach(key => root.added(key));
    }

    onKeysChanged: settle.restart()
    onLeave_msChanged: settle.restart()
    Component.onCompleted: root.sync()

    ScriptModel {
        id: key_model
        values: root.entries.map(entry => entry.key)
    }

    // Deferred so that one action's several updates (a window moved to a workspace it creates) land as one step. Not
    // Qt.callLater, which would still run after a change of look had destroyed this.
    Timer {
        id: settle
        interval: 0
        onTriggered: root.sync()
    }

    // May fire early; sync then drops nothing and sets it again.
    Timer {
        id: expiry
        onTriggered: root.sync()
    }

    // Hyprland's lists arrive in pieces after a start. An empty list cannot be told from one still to come, so this
    // waits a fixed time instead of for a first key. Runs once.
    Timer {
        interval: 250
        running: true
        onTriggered: {
            root.sync();
            root.live = true;
        }
    }
}
