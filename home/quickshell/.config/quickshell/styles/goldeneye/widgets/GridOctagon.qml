import QtQuick
import QtQuick.Shapes
import qs.theme

// Goldeneye's grid_tile_art: a small octagon (6 px cut corners) in place of the tile's box, filled when picked. An empty slot draws
// the same octagon dashed.
Shape {
    id: root

    property var tile: null

    readonly property real cut: 6
    readonly property real w: root.tile ? root.tile.width : 0
    readonly property real h: root.tile ? root.tile.height : 0

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        strokeWidth: 1
        strokeColor: root.tile ? root.tile.line_color : "transparent"
        strokeStyle: root.tile && root.tile.dashed ? ShapePath.DashLine : ShapePath.SolidLine
        dashPattern: [3, 3]
        fillColor: root.tile && root.tile.picked ? Style.selection_bg : "transparent"
        PathPolyline {
            path: [Qt.point(root.cut, 0.5), Qt.point(root.w - root.cut, 0.5), Qt.point(root.w - 0.5, root.cut), Qt.point(root.w - 0.5, root.h - root.cut), Qt.point(root.w - root.cut, root.h - 0.5), Qt.point(root.cut, root.h - 0.5), Qt.point(0.5, root.h - root.cut), Qt.point(0.5, root.cut), Qt.point(root.cut, 0.5)]
        }
    }
}
