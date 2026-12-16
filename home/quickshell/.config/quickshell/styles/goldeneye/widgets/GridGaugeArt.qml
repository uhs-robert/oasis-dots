import QtQuick
import qs.theme

// Goldeneye's grid_gauge art: the slanted segments of the native volume and brightness meter, colored by place along the bar with
// the bezel ramp (StyleArt.bezel_heat). The first half is the health ramp (yellow to red), the second half the body-armor ramp
// (blue). Unlit segments keep their color at 20 percent. A caller's own accent is not used: the colors are the style's.
Item {
    id: root

    property var gauge: null

    readonly property int count: gauge ? (gauge.mode === "blocks" ? gauge.blocks : gauge.ticks) : 10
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
                readonly property bool lit: index < Math.round(root.level * root.count)
                readonly property color tone: StyleArt.bezel_heat((index + 0.5) / root.count)

                width: root.segment_width
                height: root.height
                antialiasing: true
                color: lit ? tone : Qt.alpha(tone, 0.2)
                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(1, -Style.meter_slant, 0, Style.meter_slant * height, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                }
            }
        }
    }
}
