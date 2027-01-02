import QtQuick
import QtQuick.Shapes

// A 1px dashed box, each edge's dashes starting from the top or left corner. One Shape rather than an item per dash, as a
// selection outline is rebuilt on every move and a wide row has hundreds of dashes. The curve renderer would smooth them.
Shape {
    id: root

    property color color: "transparent"
    readonly property int dash: 4
    readonly property int gap: 3

    ShapePath {
        strokeColor: root.color
        strokeWidth: 1
        fillColor: "transparent"
        capStyle: ShapePath.FlatCap
        strokeStyle: ShapePath.DashLine
        dashPattern: [root.dash, root.gap]

        PathMultiline {
            paths: [
                [Qt.point(0, 0.5), Qt.point(root.width, 0.5)],
                [Qt.point(0, root.height - 0.5), Qt.point(root.width, root.height - 0.5)],
                [Qt.point(0.5, 0), Qt.point(0.5, root.height)],
                [Qt.point(root.width - 0.5, 0), Qt.point(root.width - 0.5, root.height)]
            ]
        }
    }
}
