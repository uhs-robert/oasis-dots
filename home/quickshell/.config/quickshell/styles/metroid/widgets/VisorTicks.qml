import QtQuick
import QtQuick.Shapes
import qs.theme
import "Visor.js" as Visor

// The tick meter down one side of a visor: a tick every 6 px, the run from `from` to `to` (0 at the bottom) longer and
// lit. It runs from (top_x, 0) to (bottom_x, height) in its own coordinates, so it can follow a leaning edge.
Shape {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property var colors: Visor.colors(root.st.pal)
    readonly property real u: Visor.unit(root.st.font_size)

    // 1 points the ticks right (a left edge), -1 left (a right edge).
    property int inward: 1
    property real top_x: 0
    property real bottom_x: 0
    property real from: 0
    property real to: 0
    property bool hot: false

    readonly property int count: Math.max(8, Math.floor(root.height / (6 * root.u)))

    preferredRendererType: Shape.CurveRenderer

    function ticks(lit) {
        const out = [], step = root.height / root.count;
        for (let i = 0; i < root.count; i++) {
            if (Visor.tick_lit(i, root.count, root.from, root.to) !== lit) continue;
            const y = root.height - (i + 0.5) * step;
            const x = root.top_x + (root.bottom_x - root.top_x) * y / root.height;
            out.push([Qt.point(x, y), Qt.point(x + root.inward * (lit ? 8 : 4) * root.u, y)]);
        }
        return out;
    }

    ShapePath {
        strokeWidth: 2.2 * root.u
        strokeColor: root.hot ? root.colors.red : root.colors.mid
        fillColor: "transparent"
        capStyle: ShapePath.FlatCap
        PathMultiline { paths: root.ticks(true) }
    }

    ShapePath {
        strokeWidth: 1.2 * root.u
        strokeColor: root.colors.hair
        fillColor: "transparent"
        capStyle: ShapePath.FlatCap
        PathMultiline { paths: root.ticks(false) }
    }
}
