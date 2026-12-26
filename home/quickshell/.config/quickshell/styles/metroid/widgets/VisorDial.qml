import QtQuick
import QtQuick.Shapes
import qs.theme
import "Visor.js" as Visor

// A ring of cells lit clockwise up to `value` (0 to 1), centred in the item. Angles run clockwise from 12 o'clock.
// Children are drawn over it.
Item {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property var colors: Visor.colors(root.st.pal)
    readonly property real u: Visor.unit(root.st.font_size)

    property real value: 0
    property bool hot: false
    property real inner: 38 * root.u
    property real outer: 48 * root.u
    property int cells: 26
    property real from_deg: -130
    property real to_deg: 130

    implicitWidth: 2 * root.outer
    implicitHeight: 2 * root.outer

    function cell_paths(lit) {
        const out = [], step = (root.to_deg - root.from_deg) / root.cells;
        const at = (r, deg) => Qt.point(root.width / 2 + r * Math.sin(deg * Math.PI / 180), root.height / 2 - r * Math.cos(deg * Math.PI / 180));
        for (let i = 0; i < root.cells; i++) {
            if (((i + 0.5) / root.cells <= root.value + 0.001) !== lit) continue;
            const a = root.from_deg + i * step, b = a + step * 0.72;
            out.push([at(root.outer, a), at(root.outer, b), at(root.inner, b), at(root.inner, a), at(root.outer, a)]);
        }
        return out;
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: -1
            fillColor: root.hot ? root.colors.red : root.colors.mid
            PathMultiline { paths: root.cell_paths(true) }
        }

        ShapePath {
            strokeWidth: -1
            fillColor: root.colors.unlit
            PathMultiline { paths: root.cell_paths(false) }
        }
    }
}
