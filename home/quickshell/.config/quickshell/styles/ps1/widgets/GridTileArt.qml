import QtQuick
import QtQuick.Shapes
import qs.theme

// PS1's grid_tile_art: the BiosPanel, deep blue with a glossy upper half, lit when picked. A calendar day is the MemBlock, a dark card with a grey border.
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

    BiosPanel {
        visible: !(root.tile && root.tile.dashed) && !root.day
        anchors.fill: parent
        lit: root.picked
    }

    MemBlock {
        visible: root.day && !(root.tile && root.tile.dashed)
        anchors.fill: parent
        lit: root.picked
    }
}
