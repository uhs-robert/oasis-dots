pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.features.screenshot

// NES Zapper reticle: a white ring with four white arms, each outlined in black.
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
    // Zoom moves the ring and arms out until the ring's inner edge passes the square's corners.
    readonly property int grow: root.clear > 0 ? Math.max(0, Math.ceil((root.clear + 1) * Math.SQRT2 - 8.5)) : 0
    // Arms run from 6px to 15px off-center on each axis, 3px thick.
    readonly property var arms: [
        [-15 - root.grow, -1, 9, 3],
        [6 + root.grow, -1, 9, 3],
        [-1, -15 - root.grow, 3, 9],
        [-1, 6 + root.grow, 3, 9]
    ]

    visible: Style.picker_skin === "duckhunt" && root.shown && !root.target_mode

    Repeater {
        model: root.arms

        Rectangle {
            required property var modelData
            x: root.cx + modelData[0] - 1
            y: root.cy + modelData[1] - 1
            width: modelData[2] + 2
            height: modelData[3] + 2
            color: Theme.bg_shadow
        }
    }

    Repeater {
        model: root.arms

        Rectangle {
            required property var modelData
            x: root.cx + modelData[0]
            y: root.cy + modelData[1]
            width: modelData[2]
            height: modelData[3]
            color: Theme.fg_strong
        }
    }

    Rectangle {
        x: root.cx - 11.5 - root.grow
        y: root.cy - 11.5 - root.grow
        width: 23 + 2 * root.grow
        height: width
        radius: width / 2
        color: "transparent"
        border.width: 1
        border.color: Theme.bg_shadow
    }

    Rectangle {
        x: root.cx - 10.5 - root.grow
        y: root.cy - 10.5 - root.grow
        width: 21 + 2 * root.grow
        height: width
        radius: width / 2
        color: "transparent"
        border.width: 2
        border.color: Theme.fg_strong
    }
}
