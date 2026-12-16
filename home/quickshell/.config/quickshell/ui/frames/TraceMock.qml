import QtQuick
import QtQuick.Shapes
import qs.theme

// Mock B, vector trace: a bright head with a fading tail runs round the chip's chamfered outline in a loop, the
// line the vector-draw open effect traces along a frame's octagon.
Item {
    id: root

    property color color: Style.scan_color
    readonly property color head_color: Style.pal.fg_strong
    readonly property real cut: Math.max(2, Math.min(5, Math.floor(Math.min(root.width, root.height) / 4)))
    readonly property real inset: 1
    readonly property int pieces: 8

    property real t: 0
    NumberAnimation on t {
        from: 0
        to: 1
        duration: 1800
        loops: Animation.Infinite
    }

    readonly property var loop: {
        const w = root.width, h = root.height, k = root.cut, i = root.inset;
        const l = i, r = w - i, tp = i, b = h - i;
        return [[l + k, tp], [r - k, tp], [r, tp + k], [r, b - k], [r - k, b], [l + k, b], [l, b - k], [l, tp + k], [l + k, tp]];
    }
    readonly property real total: {
        let s = 0;
        for (let n = 1; n < root.loop.length; n++) s += Math.hypot(root.loop[n][0] - root.loop[n - 1][0], root.loop[n][1] - root.loop[n - 1][1]);
        return s;
    }

    function point_at(d) {
        let left = ((d % root.total) + root.total) % root.total;
        for (let n = 1; n < root.loop.length; n++) {
            const a = root.loop[n - 1], b = root.loop[n];
            const len = Math.hypot(b[0] - a[0], b[1] - a[1]);
            if (left <= len) {
                const q = len > 0 ? left / len : 0;
                return [a[0] + (b[0] - a[0]) * q, a[1] + (b[1] - a[1]) * q];
            }
            left -= len;
        }
        return root.loop[0];
    }

    // The outline between two distances along it, with the corners it passes.
    function slice(d0, d1) {
        const pts = [Qt.point(root.point_at(d0)[0], root.point_at(d0)[1])];
        let acc = 0;
        for (let n = 1; n < root.loop.length - 1; n++) {
            acc += Math.hypot(root.loop[n][0] - root.loop[n - 1][0], root.loop[n][1] - root.loop[n - 1][1]);
            for (const wrap of [-root.total, 0, root.total]) {
                if (acc + wrap > d0 && acc + wrap < d1) pts.push(Qt.point(root.loop[n][0], root.loop[n][1]));
            }
        }
        const e = root.point_at(d1);
        pts.push(Qt.point(e[0], e[1]));
        return pts;
    }

    readonly property real head: root.t * root.total
    readonly property real tail_len: root.total * 0.4

    // A faint full outline under the run, so the target's shape reads.
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 1
            strokeColor: Qt.alpha(root.color, 0.18)
            fillColor: "transparent"
            PathPolyline { path: root.slice(0, root.total) }
        }
    }

    Repeater {
        model: root.pieces

        Shape {
            id: piece
            required property int index
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            readonly property real d1: root.head - root.tail_len * (root.pieces - 1 - index) / root.pieces
            readonly property real d0: piece.d1 - root.tail_len / root.pieces - 0.5
            ShapePath {
                strokeWidth: 2
                strokeColor: Qt.alpha(root.color, 0.15 + 0.85 * (piece.index + 1) / root.pieces)
                fillColor: "transparent"
                capStyle: ShapePath.FlatCap
                joinStyle: ShapePath.RoundJoin
                PathPolyline { path: root.slice(piece.d0, piece.d1) }
            }
        }
    }

    Rectangle {
        readonly property var p: root.point_at(root.head)
        x: p[0] - 3
        y: p[1] - 3
        width: 6
        height: 6
        radius: 3
        color: root.head_color
    }
}
