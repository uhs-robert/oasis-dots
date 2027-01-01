pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.ui.frames
import qs.features.screen_select
import qs.features.screenshot
import "../../../styles/goldeneye/Watch.js" as W

// Perfect Dark reticle for the Goldeneye picker skin: a four-tick crosshair with a center dot,
// plus red corner brackets that step inward once the cursor has held still for ~220ms.
Item {
    id: root

    required property string screen_name
    required property point origin
    required property bool target_mode

    property point at: Screenshot.cursor_point
    property bool shown: Screenshot.phase === "select" && Screenshot.cursor_screen === root.screen_name
    readonly property int cx: Math.round(root.at.x)
    readonly property int cy: Math.round(root.at.y)
    // Half-size of the square round the aim that zoom mode magnifies, 0 for none; draw nothing inside it.
    property int clear: 0
    // Zoom grows the crosshair until its circle passes the cleared square's corners, and the lock brackets by as much.
    readonly property int cross_size: root.clear > 0 ? Math.max(30, Math.ceil((root.clear + 1) * Math.SQRT2 + 2.5) * 2) : 30
    // At 2x the square is widest, so the lines stop short and the brackets pull in; the circle is already as small as the square allows.
    readonly property bool tight: root.clear > 0 && Screenshot.zoom === 2
    readonly property var lock_sizes: [86, 68, 56]
    property int lock_step: -1

    visible: Style.picker_skin === "goldeneye" && root.shown && !root.target_mode

    function reset_lock() {
        root.lock_step = -1;
        step_timer.stop();
        if (root.visible) hold_timer.restart();
        else hold_timer.stop();
    }

    onAtChanged: root.reset_lock()
    onVisibleChanged: root.reset_lock()
    Component.onCompleted: root.reset_lock()

    Timer {
        id: hold_timer
        interval: 220
        onTriggered: {
            root.lock_step = 0;
            step_timer.restart();
        }
    }

    Timer {
        id: step_timer
        interval: 70
        repeat: true
        onTriggered: {
            if (root.lock_step < root.lock_sizes.length - 1) root.lock_step += 1;
            else step_timer.stop();
        }
    }

    LockCrosshair {
        cx: root.cx
        cy: root.cy
        size: root.cross_size
        reach: root.cross_size / 2 + (root.tight ? 10 : root.cross_size * 0.4)
        stroke: 1.25
        gap: root.clear > 0 ? root.clear + 2 : 2
    }

    Item {
        id: lock_box
        readonly property int base_size: root.lock_step >= 0 ? root.lock_sizes[root.lock_step] : 0
        // The brackets step in by the same amounts either way.
        readonly property int size: lock_box.base_size - 56 + (root.tight ? 2 * (root.clear + 14) : 26 + root.cross_size)
        visible: root.lock_step >= 0
        x: root.cx - lock_box.size / 2
        y: root.cy - lock_box.size / 2
        width: lock_box.size
        height: lock_box.size

        CornerBrackets {
            anchors.fill: parent
            color: Qt.alpha(W.reticle, 0.85)
            inset: 0
            arm: Math.max(4, Math.round(lock_box.base_size / 4))
            thickness: 2
            all_corners: true
        }
    }
}
