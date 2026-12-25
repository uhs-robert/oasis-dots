import QtQuick
import QtQuick.Shapes

// An annular sector about the parent's origin, pointing up: from radius `r0` to `r1`, `sweep` degrees wide and turned `angle` clockwise.
Shape {
    id: root

    property real r0: 0
    property real r1: 0
    property real sweep: 0
    property real angle: 0
    property color color: "white"

    rotation: root.angle
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        strokeWidth: -1
        fillColor: root.color

        PathAngleArc {
            radiusX: root.r1
            radiusY: root.r1
            startAngle: -90 - root.sweep / 2
            sweepAngle: root.sweep
        }
        PathAngleArc {
            moveToStart: false
            radiusX: root.r0
            radiusY: root.r0
            startAngle: -90 + root.sweep / 2
            sweepAngle: -root.sweep
        }
    }
}
