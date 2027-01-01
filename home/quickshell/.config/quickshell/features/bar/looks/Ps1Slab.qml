import QtQuick
import QtQuick.Shapes
import qs.theme

// The isometric slab of Ps1Tiles, drawn in stages. Wide, or turned on end for a side bar with pointed ends to its top
// face.
Item {
    id: root

    property bool upright: false
    property bool empty: false
    property bool hovered: false
    // Depth and side of the top face, the room above it for the climb, and the height of an upright slab's points.
    property int depth: 3
    property int face: 10
    property int rise: 3
    property int point: 7
    // How far the top face is raised, and how much is drawn: 0 wireframe, 1 the top face, 2 the sides too.
    property int lift: 0
    property int built: 2
    // How far the grid has run out from the middle.
    property real spread: 0
    property color grid: Theme.blue
    property color grid_line: Theme.bright_blue
    property real grid_alpha: 0.42
    // Where the joins between units fall, along the slab from its start.
    property var seams: []

    readonly property real w: root.width
    readonly property real f: root.face
    readonly property real h2: root.face / 2
    readonly property real d: root.depth + root.lift
    readonly property real q: root.point
    // An upright top face between its two points.
    readonly property real len: Math.max(0, root.height - 2 * root.point - root.depth - root.rise)
    readonly property real ty: root.rise - root.lift

    readonly property color top_fill: root.built < 1 ? "transparent" : root.empty ? Qt.alpha(Theme.bg_surface, root.hovered ? 0.55 : 0.35) : Qt.tint(Qt.tint(Theme.bg_surface, Qt.alpha(Theme.fg_inlay, 0.35)), Qt.alpha(Theme.fg_core, root.hovered ? 0.1 : 0))
    readonly property color left_fill: root.built < 2 ? "transparent" : root.empty ? Qt.alpha(Theme.bg_shadow, 0.45) : Qt.tint(Theme.bg_mantle, Qt.alpha(Theme.fg_inlay, 0.3))
    readonly property color front_fill: root.built < 2 ? "transparent" : root.empty ? Qt.alpha(Theme.bg_shadow, 0.55) : Qt.tint(Theme.bg_mantle, Qt.alpha(Theme.fg_inlay, 0.16))
    readonly property color right_fill: root.built < 2 ? "transparent" : root.empty ? Qt.alpha(Theme.bg_shadow, 0.65) : Qt.tint(Theme.bg_crust, Qt.alpha(Theme.fg_inlay, 0.16))
    readonly property color outline: root.built < 2 ? Qt.alpha(Theme.theme_primary_light, 0.8) : root.empty ? Qt.alpha(Theme.fg_dim, 0.3) : Qt.alpha(Theme.bg_shadow, 0.7)
    readonly property color wire: root.built < 2 ? root.outline : "transparent"
    readonly property color rim: root.empty || root.built < 2 ? "transparent" : Qt.alpha(Theme.fg_core, 0.2)

    readonly property string top_path: root.upright
        ? "M" + root.w / 2 + " " + root.ty + "L" + root.w + " " + (root.ty + root.q) + "V" + (root.ty + root.q + root.len) + "L" + root.w / 2 + " " + (root.ty + 2 * root.q + root.len) + "L0 " + (root.ty + root.q + root.len) + "V" + (root.ty + root.q) + "Z"
        : "M0 " + (root.ty + root.h2) + "L" + root.f + " " + root.ty + "H" + (root.w - root.f) + "L" + root.w + " " + (root.ty + root.h2) + "L" + (root.w - root.f) + " " + (root.ty + root.f) + "H" + root.f + "Z"
    readonly property string left_path: root.upright
        ? "M0 " + (root.ty + root.q + root.len) + "L" + root.w / 2 + " " + (root.ty + 2 * root.q + root.len) + "v" + root.d + "L0 " + (root.ty + root.q + root.len + root.d) + "Z"
        : "M0 " + (root.ty + root.h2) + "L" + root.f + " " + (root.ty + root.f) + "v" + root.d + "L0 " + (root.ty + root.h2 + root.d) + "Z"
    readonly property string front_path: root.upright ? "M0 0" : "M" + root.f + " " + (root.ty + root.f) + "H" + (root.w - root.f) + "v" + root.d + "H" + root.f + "Z"
    readonly property string right_path: root.upright
        ? "M" + root.w + " " + (root.ty + root.q + root.len) + "L" + root.w / 2 + " " + (root.ty + 2 * root.q + root.len) + "v" + root.d + "L" + root.w + " " + (root.ty + root.q + root.len + root.d) + "Z"
        : "M" + (root.w - root.f) + " " + (root.ty + root.f) + "L" + root.w + " " + (root.ty + root.h2) + "v" + root.d + "L" + (root.w - root.f) + " " + (root.ty + root.f + root.d) + "Z"
    readonly property string rim_path: root.upright
        ? "M1 " + (root.ty + root.q + root.len) + "V" + (root.ty + root.q + 0.5) + "L" + root.w / 2 + " " + (root.ty + 1)
        : "M1 " + (root.ty + root.h2) + "L" + root.f + " " + (root.ty + 1) + "H" + (root.w - root.f)
    // The panel inset from the top face, cut to `spread` about the middle.
    readonly property string grid_path: {
        const s = root.spread;
        if (s <= 0) return "M0 0";
        if (root.upright) {
            const mid = root.ty + root.q + root.len / 2, reach = (root.len / 2 + root.q - 3) * s, tip = Math.min(root.q - 2, reach);
            const a = mid - reach, b = mid + reach;
            return "M" + root.w / 2 + " " + a + "L" + (root.w - 3) + " " + (a + tip) + "V" + (b - tip) + "L" + root.w / 2 + " " + b + "L3 " + (b - tip) + "V" + (a + tip) + "Z";
        }
        const mid = root.w / 2, reach = (root.w / 2 - 4) * s, tip = Math.min(root.f - 4, reach);
        const a = mid - reach, b = mid + reach, y = root.ty;
        return "M" + a + " " + (y + root.h2) + "L" + (a + tip) + " " + (y + 2) + "H" + (b - tip) + "L" + b + " " + (y + root.h2) + "L" + (b - tip) + " " + (y + root.f - 2) + "H" + (a + tip) + "Z";
    }
    readonly property string seam_path: {
        let d = "";
        for (const at of root.seams) {
            d += root.upright
                ? "M2 " + (root.ty + at - root.q / 2 + 1) + "L" + root.w / 2 + " " + (root.ty + at + root.q / 2) + "L" + (root.w - 2) + " " + (root.ty + at - root.q / 2 + 1)
                : "M" + (at - root.f + 2) + " " + (root.ty + root.f - 1) + "L" + (at + root.f - 2) + " " + (root.ty + 1);
        }
        return d || "M0 0";
    }

    Shape {
        anchors.fill: parent

        ShapePath { strokeColor: root.wire; strokeWidth: 1; fillColor: root.left_fill; PathSvg { path: root.left_path } }
        ShapePath { strokeColor: root.wire; strokeWidth: 1; fillColor: root.front_fill; PathSvg { path: root.front_path } }
        ShapePath { strokeColor: root.wire; strokeWidth: 1; fillColor: root.right_fill; PathSvg { path: root.right_path } }
        ShapePath { strokeColor: root.outline; strokeWidth: 1; fillColor: root.top_fill; PathSvg { path: root.top_path } }
        ShapePath { strokeColor: root.rim; strokeWidth: 1; fillColor: "transparent"; PathSvg { path: root.rim_path } }
        ShapePath { strokeColor: Qt.alpha(Theme.bg_shadow, root.empty || root.built < 2 ? 0 : 0.45); strokeWidth: 1; fillColor: "transparent"; PathSvg { path: root.seam_path } }
        ShapePath { strokeColor: root.spread > 0 ? root.grid_line : "transparent"; strokeWidth: 1; fillColor: Qt.alpha(root.grid, root.spread > 0 ? root.grid_alpha : 0); PathSvg { path: root.grid_path } }
    }
}
