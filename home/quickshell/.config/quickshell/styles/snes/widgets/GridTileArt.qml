import QtQuick
import QtQuick.Shapes
import qs.theme

// SNES's grid_tile_art: the SnesWindow, a blue gradient window with a hard drop shadow, lit with the yellow border when picked. A calendar day drops the shadow.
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

    SnesWindow {
        visible: !(root.tile && root.tile.dashed)
        anchors.fill: parent
        lit: root.picked
        line_color: root.overridden ? root.tile.line_color : lit ? Theme.theme_secondary : Theme.fg_strong
        drop: root.day ? 0 : 2
        radius: 4
    }
}
