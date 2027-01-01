import QtQuick
import QtQuick.Shapes

// GoldenEye's cut-corner tile outline; `dashed` marks an empty slot.
Shape {
    id: root

    property color line: "transparent"
    property color fill: "transparent"
    property bool dashed: false
    readonly property real cut: 6
    // The outline's size, for a caller that draws to something other than its own box.
    property real w: root.width
    property real h: root.height

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        strokeWidth: 1
        strokeColor: root.line
        strokeStyle: root.dashed ? ShapePath.DashLine : ShapePath.SolidLine
        dashPattern: [3, 3]
        fillColor: root.fill
        PathPolyline {
            path: [Qt.point(root.cut, 0.5), Qt.point(root.w - root.cut, 0.5), Qt.point(root.w - 0.5, root.cut), Qt.point(root.w - 0.5, root.h - root.cut), Qt.point(root.w - root.cut, root.h - 0.5), Qt.point(root.cut, root.h - 0.5), Qt.point(0.5, root.h - root.cut), Qt.point(0.5, root.cut), Qt.point(root.cut, 0.5)]
        }
    }
}
