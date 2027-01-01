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
    readonly property int grow: root.clear > 0 ? Math.max(0, Math.ceil((root.clear + 1) * Math.SQRT2 - 7.5)) : 0
    // Zoom edges the ring on both sides and doubles the edges, where 1px does not carry it over light content.
    readonly property int edge: root.clear > 0 ? 2 : 1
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
            x: root.cx + modelData[0] - root.edge
            y: root.cy + modelData[1] - root.edge
            width: modelData[2] + 2 * root.edge
            height: modelData[3] + 2 * root.edge
            color: Theme.bg_shadow
        }
    }

    Rectangle {
        visible: root.clear > 0
        x: root.cx - 8.5 - root.grow
        y: root.cy - 8.5 - root.grow
        width: 17 + 2 * root.grow
        height: width
        radius: width / 2
        color: "transparent"
        border.width: 1
        border.color: Theme.bg_shadow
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
        x: root.cx - 10.5 - root.edge - root.grow
        y: root.cy - 10.5 - root.edge - root.grow
        width: 21 + 2 * (root.edge + root.grow)
        height: width
        radius: width / 2
        color: "transparent"
        border.width: root.edge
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
