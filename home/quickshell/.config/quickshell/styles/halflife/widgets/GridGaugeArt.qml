import QtQuick
import qs.theme

// Halflife's grid_gauge art: the SkewBar of outlined leaning cells, drawn from the GridGauge that loaded it.
SkewBar {
    id: root

    property var gauge: null

    anchors.fill: parent
    value: root.gauge ? root.gauge.value : 0
    cells: root.gauge ? (root.gauge.mode === "blocks" ? root.gauge.blocks : root.gauge.ticks) : 10
    // The accent a caller sets (Bluetooth's green, an alert) wins over the style's meter color.
    on_color: root.gauge && !Qt.colorEqual(root.gauge.accent, Theme.theme_primary_light) ? root.gauge.accent : Style.meter_on
}
