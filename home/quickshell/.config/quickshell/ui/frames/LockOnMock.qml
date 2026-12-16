import QtQuick
import qs.theme

// Mock A, lock-on: four corner brackets close in from outside the edge, snap with a bright flash, then pulse while
// the item loads. Same bracket language as a hovered module chip and the targeting open effect.
Item {
    id: root

    property color color: Style.scan_color
    readonly property color flash: Style.pal.fg_strong

    // 0 to 1 over one acquire cycle.
    property real t: 0
    readonly property real close_end: 0.22
    readonly property real flash_end: 0.32
    readonly property real closing: Math.min(1, root.t / root.close_end)
    readonly property real reach: (1 - Math.pow(1 - root.closing, 3)) // eased in
    readonly property real away: 8 * (1 - root.reach)
    readonly property bool snapped: root.t >= root.close_end && root.t < root.flash_end
    readonly property real pulse: root.t < root.flash_end ? 1 : 0.3 + 0.7 * (0.5 + 0.5 * Math.sin((root.t - root.flash_end) / (1 - root.flash_end) * Math.PI * 4 - Math.PI / 2))
    readonly property real fade: root.t > 0.94 ? (1 - root.t) / 0.06 : 1
    readonly property int arm: Math.max(3, Math.min(8, Math.floor(Math.min(root.width, root.height) / 3)))
    readonly property real grow: root.snapped ? 1 : 0

    NumberAnimation on t {
        from: 0
        to: 1
        duration: 2400
        loops: Animation.Infinite
    }

    Repeater {
        model: [[0, 0], [1, 0], [0, 1], [1, 1]]

        Item {
            id: bracket
            required property var modelData
            readonly property bool at_right: modelData[0] === 1
            readonly property bool at_bottom: modelData[1] === 1
            readonly property color ink: root.snapped ? root.flash : root.color
            opacity: (root.closing > 0 ? 1 : 0) * root.pulse * root.fade * Math.min(1, root.closing * 3)

            x: at_right ? root.width - root.arm + root.away : -root.away
            y: at_bottom ? root.height - root.arm + root.away : -root.away
            width: root.arm
            height: root.arm

            Rectangle {
                x: 0
                y: bracket.at_bottom ? parent.height - height : 0
                width: parent.width
                height: 2
                color: bracket.ink
            }
            Rectangle {
                x: bracket.at_right ? parent.width - width : 0
                y: 0
                width: 2
                height: parent.height
                color: bracket.ink
            }
        }
    }
}
