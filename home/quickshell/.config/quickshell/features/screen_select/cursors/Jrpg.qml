pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.ui.menu
import qs.features.screenshot

// JRPG battle targeting: a bobbing white glove points at the target pixel, which blinks.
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
    readonly property real glove_w: 54
    readonly property real glove_h: Math.round(root.glove_w * 14 / 22)
    readonly property int gap: root.clear > 0 ? root.clear + 2 : 4
    // Zoom pushes the glove out far enough to leave the screen, so there it points in from the right instead.
    readonly property bool flipped: root.clear > 0 && root.cx < root.gap + root.glove_w + 3

    visible: Style.picker_skin === "jrpg" && root.shown && !root.target_mode

    Timer {
        id: bob_timer
        running: root.visible
        interval: 250
        repeat: true
        property bool left: false
        onTriggered: bob_timer.left = !bob_timer.left
    }

    HandCursor {
        readonly property int bob: bob_timer.left ? 3 : 0
        x: root.flipped ? root.cx + root.gap + 1 + bob : root.cx - root.glove_w - root.gap - bob
        y: root.cy - root.glove_h / 2
        width: root.glove_w
        height: root.glove_h
        transform: Scale {
            origin.x: root.glove_w / 2
            xScale: root.flipped ? -1 : 1
        }
    }

    Timer {
        id: blink_timer
        running: root.visible
        interval: 400
        repeat: true
        property bool alt: false
        onTriggered: blink_timer.alt = !blink_timer.alt
    }

    Rectangle {
        visible: root.clear === 0
        x: root.cx - 2
        y: root.cy - 2
        width: 4
        height: 4
        color: "transparent"
        border.width: 1
        border.color: blink_timer.alt ? Theme.theme_secondary : Theme.fg_strong
    }
}
