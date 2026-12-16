import QtQuick
import qs.theme

// Goldeneye's grid_gauge_countdown art: the "No calendar" bar, slanted segments that stay dim. A live countdown lights its progress
// in the armor blue.
Item {
    id: root

    property var gauge: null

    readonly property int count: gauge ? gauge.blocks : 15
    readonly property real level: gauge ? Math.max(0, Math.min(1, gauge.value)) : 0
    readonly property real lean: Style.meter_slant * root.height
    readonly property real gap: Style.meter_gap
    readonly property real segment_width: Math.max(2, (root.width - root.lean - root.gap * (root.count - 1)) / root.count)

    Row {
        spacing: root.gap

        Repeater {
            model: root.count

            Rectangle {
                required property int index
                readonly property color tone: StyleArt.bezel_heat(0.75)

                width: root.segment_width
                height: root.height
                antialiasing: true
                color: index < Math.round(root.level * root.count) ? tone : Qt.alpha(tone, 0.2)
                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(1, -Style.meter_slant, 0, Style.meter_slant * height, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                }
            }
        }
    }
}
