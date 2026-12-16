import QtQuick
import QtQuick.Shapes
import qs.theme

// Oasis's grid_gauge art: the thin slant level of CapsuleSlider (slanted ends, a sand mark at the level), drawn from the GridGauge that loaded it.
Item {
    id: root

    property var gauge: null

    readonly property real level: root.gauge ? Math.max(0, Math.min(1, root.gauge.value)) : 0
    readonly property real band: Math.min(root.height, Math.round(Style.px(6)))
    readonly property real slant: root.band / 2
    // A caller that passes its own accent (Bluetooth's green) keeps it, else the style's meter color.
    readonly property bool own_accent: root.gauge && !Qt.colorEqual(root.gauge.accent, Theme.theme_primary_light)
    readonly property color fill: root.gauge && root.gauge.hot ? Style.meter_hot : root.own_accent ? root.gauge.accent : Style.meter_on
    readonly property real reach: Math.max(root.slant, root.width * root.level)

    Shape {
        y: (root.height - root.band) / 2
        width: root.width
        height: root.band
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 1
            strokeColor: Style.frame_border_color
            fillColor: Style.meter_off
            PathPolyline { path: [Qt.point(0, 0), Qt.point(root.width, 0), Qt.point(root.width - root.slant, root.band), Qt.point(root.slant, root.band), Qt.point(0, 0)] }
        }

        ShapePath {
            strokeWidth: -1
            fillColor: root.fill
            PathPolyline { path: root.level > 0 ? [Qt.point(0, 0), Qt.point(root.reach, 0), Qt.point(Math.max(root.slant, root.reach - root.slant), root.band), Qt.point(root.slant, root.band), Qt.point(0, 0)] : [] }
        }
    }

    Rectangle {
        visible: root.level > 0
        x: Math.min(root.width - 2, root.reach - 1)
        y: (root.height - root.band) / 2 - 1
        width: 2
        height: root.band + 2
        color: Style.text_accent
    }
}
