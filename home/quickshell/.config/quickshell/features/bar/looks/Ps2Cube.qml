import QtQuick
import QtQuick.Shapes
import qs.theme

// The save cube of Ps2Blocks, seen from above and turned by `turn` degrees about its upright axis.
Item {
    id: root

    property real turn: 0
    property color tone: Theme.theme_primary
    property bool lit: false
    readonly property real s: root.width
    readonly property var ring: [root.corner(0), root.corner(1), root.corner(2), root.corner(3)]

    function corner(k) {
        const a = (root.turn + 90 * k) * Math.PI / 180;
        return Qt.point(root.s / 2 + Math.cos(a) * root.s / 2, root.s / 4 + Math.sin(a) * root.s / 4);
    }

    // A side face hangs under an edge of the top face that looks toward the viewer.
    function side(k) {
        const a = root.ring[k], b = root.ring[(k + 1) % 4];
        if ((a.y + b.y) / 2 <= root.s / 4 + 0.01) return [Qt.point(0, 0)];
        return [a, b, Qt.point(b.x, b.y + root.s / 2), Qt.point(a.x, a.y + root.s / 2), a];
    }

    // Faces turned to the left catch the light.
    function shade(k) {
        const a = root.ring[k], b = root.ring[(k + 1) % 4];
        const t = root.s > 0 ? Math.max(0, Math.min(1, ((a.x + b.x) / 2 - root.s * 0.15) / (root.s * 0.7))) : 0;
        return Qt.alpha(Qt.darker(root.tone, 1 + 0.6 * t), root.lit ? 0.78 : 0.42);
    }

    height: root.width

    component Side: ShapePath {
        id: face
        required property int k
        strokeWidth: 1
        strokeColor: Qt.alpha(Theme.fg_strong, root.lit ? 0.3 : 0.12)
        joinStyle: ShapePath.RoundJoin
        fillColor: root.shade(face.k)
        PathPolyline { path: root.side(face.k) }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        Side { k: 0 }
        Side { k: 1 }
        Side { k: 2 }
        Side { k: 3 }
        ShapePath {
            strokeWidth: 1
            strokeColor: Qt.alpha(Theme.fg_strong, root.lit ? 0.5 : 0.2)
            joinStyle: ShapePath.RoundJoin
            fillColor: Qt.alpha(Qt.lighter(root.tone, 1.35), root.lit ? 0.85 : 0.5)
            PathPolyline { path: [root.ring[0], root.ring[1], root.ring[2], root.ring[3], root.ring[0]] }
        }
    }
}
