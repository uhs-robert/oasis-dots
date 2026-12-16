import QtQuick
import qs.theme

// Modern's grid_gauge art: the thin round capsule of CapsuleSlider, a tab_well track with a meter_on to meter_shade fill, drawn from the GridGauge that loaded it.
Item {
    id: root

    property var gauge: null

    readonly property real level: root.gauge ? Math.max(0, Math.min(1, root.gauge.value)) : 0
    readonly property real band: Math.min(root.height, Math.round(Style.px(6)))
    readonly property bool own_accent: root.gauge && !Qt.colorEqual(root.gauge.accent, Theme.theme_primary_light)
    readonly property bool on_selection: root.gauge && root.gauge.on_selection && Style.selection_inverse
    readonly property color fill: root.gauge && root.gauge.hot ? Style.meter_hot : root.on_selection ? Style.selection_fg : root.own_accent ? root.gauge.accent : Style.meter_on

    Rectangle {
        y: (root.height - root.band) / 2
        width: root.width
        height: root.band
        radius: root.band / 2
        color: root.on_selection ? Qt.alpha(Style.selection_fg, 0.25) : Style.tab_well
    }

    Rectangle {
        visible: root.level > 0
        y: (root.height - root.band) / 2
        width: Math.max(root.band, root.width * root.level)
        height: root.band
        radius: root.band / 2
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: root.fill }
            GradientStop { position: 1; color: root.own_accent || root.on_selection || Style.meter_shade.a === 0 ? root.fill : Style.meter_shade }
        }
    }
}
