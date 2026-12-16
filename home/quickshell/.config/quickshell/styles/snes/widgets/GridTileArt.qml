import QtQuick
import QtQuick.Shapes
import qs.theme

// SNES's grid_tile_art: the SnesWindow, a blue gradient window with a hard drop shadow, lit with the yellow border when picked. A calendar day drops the shadow.
Item {
    id: root

    property var tile: null
    readonly property bool picked: root.tile ? root.tile.picked : false
    readonly property bool day: root.tile ? root.tile.kind === "day" : false

    // A dashed slot draws nothing of its own, so the art draws its muted dashed edge.
    Shape {
        visible: root.tile && root.tile.dashed
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 1
            strokeColor: Style.text_muted
            fillColor: "transparent"
            strokeStyle: ShapePath.DashLine
            dashPattern: [4, 3]
            PathPolyline {
                path: [Qt.point(0.5, 0.5), Qt.point(root.width - 0.5, 0.5), Qt.point(root.width - 0.5, root.height - 0.5), Qt.point(0.5, root.height - 0.5), Qt.point(0.5, 0.5)]
            }
        }
    }

    SnesWindow {
        visible: !(root.tile && root.tile.dashed)
        anchors.fill: parent
        lit: root.picked
        drop: root.day ? 0 : 2
        radius: 4
    }
}
