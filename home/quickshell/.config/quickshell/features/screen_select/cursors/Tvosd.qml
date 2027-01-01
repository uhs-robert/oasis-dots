pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.features.screenshot

// CRT TV on-screen-display reticle: a chunky green phosphor crosshair with a soft
// glow and a dark outline, matching the picture-menu look of the OSD loupe.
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
    // Zoom moves the arms out until their glow starts past the cleared square.
    readonly property int grow: root.clear > 0 ? Math.max(0, root.clear - 3) : 0
    // Thicker in zoom, where 1px does not carry the arms over light content.
    readonly property int edge: root.clear > 0 ? 2 : 1
    // Arms run from 7px to 17px off-center on each axis, 3px thick.
    readonly property var arms: [
        [-17 - root.grow, -1, 10, 3],
        [7 + root.grow, -1, 10, 3],
        [-1, -17 - root.grow, 3, 10],
        [-1, 7 + root.grow, 3, 10]
    ]

    visible: Style.picker_skin === "tvosd" && root.shown && !root.target_mode

    Repeater {
        model: root.arms

        Rectangle {
            required property var modelData
            x: root.cx + modelData[0] - 3
            y: root.cy + modelData[1] - 3
            width: modelData[2] + 6
            height: modelData[3] + 6
            color: Qt.alpha(Theme.green, 0.35)
        }
    }

    Repeater {
        model: root.arms

        Rectangle {
            required property var modelData
            x: root.cx + modelData[0] - root.edge
            y: root.cy + modelData[1] - root.edge
            width: modelData[2] + 2 * root.edge
            height: modelData[3] + 2 * root.edge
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
            color: Theme.green
        }
    }
}
