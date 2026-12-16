import QtQuick
import qs.theme
import qs.ui.gauges

// FF7's grid_gauge art: the AtbBar, which turns yellow once full like a ready ATB gauge, drawn from the GridGauge that loaded it.
AtbBar {
    id: root

    property var gauge: null

    readonly property bool own_accent: root.gauge && !Qt.colorEqual(root.gauge.accent, Theme.theme_primary_light)
    readonly property bool ready: root.v >= 0.999

    anchors.fill: parent
    value: root.gauge ? root.gauge.value : 0
    hot_from: root.gauge && root.gauge.hot ? 0 : 1
    fill_color: root.own_accent ? root.gauge.accent : root.ready ? Theme.theme_secondary : Style.meter_on
    shade_color: root.own_accent ? root.gauge.accent : root.ready ? Qt.lighter(Theme.theme_secondary, 1.3) : Style.meter_shade
}
