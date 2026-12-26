import QtQuick
import QtQuick.Shapes
import qs.theme
import "PanelCuts.js" as Cuts

// The pane of a Metroid popup menu's visor view: glass in the brow visor's outline, a rim, a second hairline under the
// brow and along the chin, and three teeth in the notch. VisorGlass stays the pane of every other visor surface.
Item {
    id: root

    property var st: Style.for_item(root)
    // { unit, side, flip }, the arguments of PanelCuts.brow; null draws nothing.
    property var shape: null

    readonly property real u: root.shape ? root.shape.unit : 1
    readonly property string side: root.shape ? root.shape.side : ""
    readonly property bool flip: !!root.shape && root.shape.flip
    readonly property var metrics: Cuts.brow_metrics(root.height, root.u, root.side)
    readonly property color crust: root.st.pal.bg_crust
    readonly property color hairline: Qt.tint(root.crust, Qt.alpha(root.st.pal.primary, 0.55))

    function outline(i) {
        return root.shape ? Cuts.brow(root.width, root.height, i, root.u, root.side, root.flip).map(p => Qt.point(p[0], p[1])) : [];
    }

    // A y of the unflipped pane, mirrored over a bottom bar.
    function at(y) {
        return root.flip ? root.height - y : y;
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: -1
            fillGradient: LinearGradient {
                x1: 0
                y1: root.at(0)
                x2: 0
                y2: root.at(root.height)
                GradientStop { position: 0; color: Qt.alpha(Qt.tint(root.crust, Qt.alpha(root.st.pal.primary_strong, 0.28)), 0.97) }
                GradientStop { position: 0.75; color: Qt.alpha(Qt.tint(root.crust, Qt.alpha(root.st.pal.primary_strong, 0.06)), 0.97) }
                GradientStop { position: 1; color: Qt.alpha(Qt.tint(root.crust, Qt.alpha(root.st.pal.primary_strong, 0.19)), 0.97) }
            }
            PathPolyline { path: root.outline(0) }
        }

        ShapePath {
            strokeWidth: 1.5
            strokeColor: root.st.pal.primary_strong
            fillColor: "transparent"
            joinStyle: ShapePath.MiterJoin
            PathPolyline { path: root.outline(0.75) }
        }

        // Under the brow.
        ShapePath {
            id: brow_line
            readonly property real x0: root.side === "left" ? 6 * root.u : root.metrics.cut + 6 * root.u
            readonly property real x1: root.width - (root.side === "right" ? 6 * root.u : root.metrics.cut + 6 * root.u)
            readonly property real y: root.metrics.t + 4.5 * root.u
            strokeWidth: 1
            strokeColor: root.hairline
            fillColor: "transparent"
            startX: brow_line.x0
            startY: root.at(brow_line.y)
            PathQuad {
                x: brow_line.x1
                y: root.at(brow_line.y)
                controlX: (brow_line.x0 + brow_line.x1) / 2
                controlY: root.at(brow_line.y - root.metrics.arch)
            }
        }

        // Along the chin, either side of the notch.
        ShapePath {
            id: chin_lines
            readonly property real y: root.at(root.height - 4 * root.u)
            readonly property real end: root.metrics.lean + root.metrics.chin + 4 * root.u
            readonly property real left: root.side === "left" ? 6 * root.u : chin_lines.end
            readonly property real right: root.width - (root.side === "right" ? 6 * root.u : chin_lines.end)
            strokeWidth: 1
            strokeColor: root.hairline
            fillColor: "transparent"
            PathMultiline {
                paths: [
                    [Qt.point(chin_lines.left, chin_lines.y), Qt.point(root.width / 2 - 50 * root.u, chin_lines.y)],
                    [Qt.point(root.width / 2 + 50 * root.u, chin_lines.y), Qt.point(chin_lines.right, chin_lines.y)]
                ]
            }
        }
    }

    Repeater {
        model: 3

        Rectangle {
            required property int index
            x: root.width / 2 + (index - 1) * 10 * root.u - width / 2
            y: root.flip ? root.at(root.height - 8.5 * root.u) : root.height - 11 * root.u
            width: 6 * root.u
            height: 2.5 * root.u
            color: root.st.pal.primary
        }
    }
}
