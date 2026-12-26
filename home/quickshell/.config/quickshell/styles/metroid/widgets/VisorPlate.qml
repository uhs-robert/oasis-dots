import QtQuick
import QtQuick.Shapes
import qs.theme
import "Visor.js" as Visor

// The chamfered plate behind a button, row or cell. `look` is "cursor" (sand, in lock-on brackets that reach 6 px
// past the plate), "on" (blue), "danger" (red rim) or "" (quiet). Children are drawn on it; `activated` is a click.
Item {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property var colors: Visor.colors(root.st.pal)
    readonly property real u: Visor.unit(root.st.font_size)

    property string look: ""
    property real cut: 6 * root.u

    signal activated()

    readonly property bool cursor: root.look === "cursor"
    readonly property color fill_color: root.cursor ? root.colors.cursor : root.look === "on" ? root.colors.on : root.look === "danger" ? root.colors.danger : Qt.alpha(root.colors.ink, 0.8)
    readonly property color rim_color: root.cursor ? root.colors.text_strong : root.look === "on" ? root.colors.mid : root.look === "danger" ? root.colors.red : root.colors.hair

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: root.fill_color
            strokeColor: root.rim_color
            strokeWidth: root.cursor ? 1.8 : root.look === "" ? 1 : 1.4
            joinStyle: ShapePath.MiterJoin
            PathPolyline {
                path: {
                    const w = root.width, h = root.height, c = root.cut;
                    return [Qt.point(c, 0), Qt.point(w - c, 0), Qt.point(w, c), Qt.point(w, h - c), Qt.point(w - c, h), Qt.point(c, h), Qt.point(0, h - c), Qt.point(0, c), Qt.point(c, 0)];
                }
            }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.cursor ? root.colors.cursor : "transparent"
            strokeWidth: 2
            PathMultiline {
                paths: {
                    const o = 6 * root.u, a = 9 * root.u, w = root.width, h = root.height;
                    return [
                        [Qt.point(a - o, -o), Qt.point(-o, -o), Qt.point(-o, h + o), Qt.point(a - o, h + o)],
                        [Qt.point(w + o - a, -o), Qt.point(w + o, -o), Qt.point(w + o, h + o), Qt.point(w + o - a, h + o)]
                    ];
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.activated()
    }
}
