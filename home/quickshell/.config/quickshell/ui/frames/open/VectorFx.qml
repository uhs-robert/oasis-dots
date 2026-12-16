import QtQuick
import QtQuick.Shapes

// Two bright vector heads leave the top-centre of the panel, trace its outline both ways and meet at the bottom
// while a scan edge sweeps down and uncovers the content above it. Plain items and one Shape, no shader: every
// piece reads the one progress value. A rising panel runs the same picture upside down.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The frame's outline in the area inside `inset` (OpenFx); the cover stays inside it.
    property var frame_outline: []
    // The frame's outline 1 px inside the host's edge, in this item's coordinates (OpenFx): the path the two heads trace.
    property var edge_outline: []
    // Part of the host contract; the cover is a plain fill and reads no picture.
    property Item source_item: null
    // The panel grows upward from a bottom bar, so the heads start at the bottom and the edge sweeps up.
    property bool rises: false
    readonly property color vec_color: root.st ? root.st.accent_color : "white"
    readonly property color head_color: root.st ? root.st.text_strong : "white"
    readonly property color cover_color: root.st ? root.st.frame_color : "black"

    readonly property real line_width: 2
    readonly property real glow_height: 14

    function clamp01(v) {
        return Math.max(0, Math.min(1, v));
    }

    function ease_out(v) {
        return 1 - Math.pow(1 - v, 3);
    }

    // The scan edge and the two heads share one eased fraction, done at 85 percent; the rest fades the lines out.
    readonly property real sweep: root.ease_out(root.clamp01(root.progress / 0.85))
    readonly property real line_alpha: 1 - root.clamp01((root.progress - 0.85) / 0.15)

    // The edge outline as a closed point list that starts and ends where the bar-side edge crosses the centre line: the
    // top for a panel that drops, the bottom for one that rises. The loop is rotated, never mirrored, so square corners
    // on the bar side stay there. It runs clockwise.
    function trace_loop(w, h) {
        const pts = root.edge_outline;
        if (pts.length < 3) return [[w / 2, 0], [w / 2, 0]];
        const cx = w / 2, sign = root.rises ? -1 : 1;
        let at = -1, best_y = Infinity;
        for (let i = 0; i < pts.length - 1; i++) {
            const a = pts[i], b = pts[i + 1];
            if (a[0] === b[0] || cx < Math.min(a[0], b[0]) || cx > Math.max(a[0], b[0])) continue;
            const y = a[1] + (b[1] - a[1]) * (cx - a[0]) / (b[0] - a[0]);
            if (sign * y < best_y) { best_y = sign * y; at = i; }
        }
        if (at < 0) return pts;
        const body = pts.slice(0, pts.length - 1);
        const start = [cx, sign * best_y];
        return [start].concat(body.slice(at + 1), body.slice(0, at + 1), [start]);
    }

    // The first fraction f of a polyline as points, and its head last.
    function partial(pts, f) {
        let total = 0;
        const lens = [];
        for (let i = 1; i < pts.length; i++) {
            const d = Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]);
            lens.push(d);
            total += d;
        }
        let left = total * f;
        const out = [Qt.point(pts[0][0], pts[0][1])];
        for (let i = 0; i < lens.length; i++) {
            if (left >= lens[i]) {
                out.push(Qt.point(pts[i + 1][0], pts[i + 1][1]));
                left -= lens[i];
            } else {
                const q = lens[i] > 0 ? left / lens[i] : 0;
                out.push(Qt.point(pts[i][0] + (pts[i + 1][0] - pts[i][0]) * q, pts[i][1] + (pts[i + 1][1] - pts[i][1]) * q));
                break;
            }
        }
        return out;
    }

    Item {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset
        // The glow and the edge start above and end below the area while the edge is near either side.
        clip: true

        // The scan edge's distance from the top; the covered side is below it, or above it for a rising panel.
        readonly property real edge_y: root.rises ? area.height * (1 - root.sweep) : area.height * root.sweep
        readonly property real cover_start: root.rises ? 0 : Math.floor(area.edge_y)
        readonly property real cover_end: root.rises ? Math.ceil(area.edge_y) : area.height

        // The cover, the glow behind the scan edge (on the uncovered side) and the edge itself, all masked to the frame's outline.
        CornerMask {
            anchors.fill: parent
            outline: root.frame_outline
            Rectangle {
                y: area.cover_start
                width: parent.width
                height: Math.max(0, area.cover_end - area.cover_start)
                color: root.cover_color
                visible: height > 0
            }
            Rectangle {
                objectName: "scan_glow"
                visible: root.sweep > 0 && root.sweep < 1
                width: parent.width
                y: root.rises ? area.edge_y : area.edge_y - root.glow_height
                height: root.glow_height
                gradient: Gradient {
                    GradientStop { position: 0; color: root.rises ? Qt.alpha(root.vec_color, 0.3) : Qt.alpha(root.vec_color, 0) }
                    GradientStop { position: 1; color: root.rises ? Qt.alpha(root.vec_color, 0) : Qt.alpha(root.vec_color, 0.3) }
                }
            }
            Rectangle {
                objectName: "scan_edge"
                visible: root.sweep > 0 && root.sweep < 1
                width: parent.width
                y: area.edge_y - 1
                height: 2
                color: root.vec_color
            }
        }
    }

    // The two vector lines: the same outline run clockwise and against it, each to half its length. They are
    // drawn over the whole host, so they follow the frame's edge outline and not the inset screen.
    Shape {
        id: lines
        anchors.fill: parent
        visible: root.progress > 0 && root.line_alpha > 0
        opacity: root.line_alpha
        preferredRendererType: Shape.CurveRenderer
        readonly property var loop: root.trace_loop(root.width, root.height)
        readonly property var forward: root.partial(lines.loop, root.sweep * 0.5)
        readonly property var backward: root.partial(lines.loop.slice().reverse(), root.sweep * 0.5)
        ShapePath {
            strokeWidth: root.line_width
            strokeColor: root.vec_color
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathPolyline { path: lines.forward }
        }
        ShapePath {
            strokeWidth: root.line_width
            strokeColor: root.vec_color
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathPolyline { path: lines.backward }
        }
    }

    // A bright dot rides each head until the lines meet.
    Rectangle {
        readonly property point head: lines.forward[lines.forward.length - 1]
        visible: lines.visible && root.sweep < 1
        width: 6
        height: 6
        radius: 3
        x: head.x - 3
        y: head.y - 3
        color: root.head_color
        opacity: root.line_alpha
    }
    Rectangle {
        readonly property point head: lines.backward[lines.backward.length - 1]
        visible: lines.visible && root.sweep < 1
        width: 6
        height: 6
        radius: 3
        x: head.x - 3
        y: head.y - 3
        color: root.head_color
        opacity: root.line_alpha
    }
}
