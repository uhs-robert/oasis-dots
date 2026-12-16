import QtQuick
import qs.theme

// CRT's grid_gauge art: rounded lit cells like the WeatherStar temp, hum and rain rows. VT323 has no block characters, so the cells are drawn.
Item {
    id: root

    property var gauge: null

    readonly property int cells: root.gauge ? (root.gauge.mode === "blocks" ? root.gauge.blocks : root.gauge.ticks) : 10
    readonly property real gap: Math.max(2, Math.round(Style.px(3)))
    readonly property real level: root.gauge ? Math.max(0, Math.min(1, root.gauge.value)) : 0
    readonly property bool own_accent: root.gauge && !Qt.colorEqual(root.gauge.accent, Theme.theme_primary_light)
    readonly property color lit: root.gauge && root.gauge.hot ? Style.meter_hot : root.own_accent ? root.gauge.accent : Style.meter_on

    Row {
        spacing: root.gap

        Repeater {
            model: root.cells

            Rectangle {
                required property int index

                width: Math.max(2, (root.width - root.gap * (root.cells - 1)) / root.cells)
                height: root.height - 2
                y: 1
                radius: height / 2.5
                color: (index + 0.5) / root.cells <= root.level ? root.lit : Style.meter_off
            }
        }
    }
}
