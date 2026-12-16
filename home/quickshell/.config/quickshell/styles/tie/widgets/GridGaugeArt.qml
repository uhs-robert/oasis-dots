import QtQuick
import qs.theme

// Tie's grid_gauge art: the TickGauge targeting scale, marked at the value for a level like brightness, drawn from the GridGauge that loaded it.
TickGauge {
    id: root

    property var gauge: null

    anchors.verticalCenter: parent.verticalCenter
    value: root.gauge ? root.gauge.value : 0
    // A level tile (brightness) is a point in a range: ReadingTile says so with `adjustable`.
    readonly property bool level_tile: {
        for (let p = root.gauge ? root.gauge.parent : null; p; p = p.parent) {
            if (p.adjustable !== undefined) return p.adjustable;
        }
        return false;
    }
    marked: root.level_tile || (root.gauge ? root.gauge.mark_last : false)
    color: root.gauge && root.gauge.hot ? Style.meter_hot : root.gauge && !Qt.colorEqual(root.gauge.accent, Theme.theme_primary_light) ? root.gauge.accent : Style.text_accent
}
