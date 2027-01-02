import QtQuick
import QtQuick.Shapes
import qs.theme

// NES's grid_tile_art: the DqWindow, a white double border on black. A calendar day is a light single muted border, and the picked day (today) the full window.
Item {
    id: root

    property var tile: null
    readonly property bool picked: root.tile ? root.tile.picked : false
    readonly property bool day: root.tile ? root.tile.kind === "day" : false
    // A caller's explicit line color (Power Off's red edge) wins over the style's own colors.
    readonly property bool overridden: root.tile ? !Qt.colorEqual(root.tile.line_color, root.tile.base_line) && root.tile.line_color.a > 0 : false

    // A dashed slot draws nothing of its own, so the art draws its muted dashed edge.
    Loader {
        active: !!root.tile && root.tile.dashed
        anchors.fill: parent

        sourceComponent: Shape {
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 1
                strokeColor: root.overridden ? root.tile.line_color : Style.text_muted
                fillColor: "transparent"
                strokeStyle: ShapePath.DashLine
                dashPattern: [4, 3]
                PathPolyline {
                    path: [Qt.point(0.5, 0.5), Qt.point(root.width - 0.5, 0.5), Qt.point(root.width - 0.5, root.height - 0.5), Qt.point(0.5, root.height - 0.5), Qt.point(0.5, 0.5)]
                }
            }
        }
    }

    DqWindow {
        visible: !(root.tile && root.tile.dashed) && !(root.day && !root.picked)
        anchors.fill: parent
        border.color: root.overridden ? root.tile.line_color : root.picked ? Style.text_accent : Theme.fg_strong
        ring_color: border.color
    }

    Rectangle {
        visible: root.day && !root.picked && !(root.tile && root.tile.dashed)
        anchors.fill: parent
        color: "transparent"
        border.width: 2
        border.color: root.overridden ? root.tile.line_color : Style.text_muted
    }
}
