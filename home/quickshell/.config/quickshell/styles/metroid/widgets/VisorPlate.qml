import QtQuick
import QtQuick.Shapes
import qs.theme
import "Visor.js" as Visor

// The chamfered plate behind a button. `look` is "on" (blue) or "" (quiet). Children are drawn on it; `activated` is
// a click.
Item {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property var colors: Visor.colors(root.st.pal)
    readonly property real u: Visor.unit(root.st.font_size)

    property string look: ""
    property real cut: 6 * root.u

    signal activated()

    readonly property color fill_color: root.look === "on" ? root.colors.on : Qt.alpha(root.colors.ink, 0.8)
    readonly property color rim_color: root.look === "on" ? root.colors.mid : root.colors.hair

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: root.fill_color
            strokeColor: root.rim_color
            strokeWidth: root.look === "" ? 1 : 1.4
            joinStyle: ShapePath.MiterJoin
            PathPolyline {
                path: {
                    const w = root.width, h = root.height, c = root.cut;
                    return [Qt.point(c, 0), Qt.point(w - c, 0), Qt.point(w, c), Qt.point(w, h - c), Qt.point(w - c, h), Qt.point(c, h), Qt.point(0, h - c), Qt.point(0, c), Qt.point(c, 0)];
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.activated()
    }
}
