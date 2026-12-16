import QtQuick
import QtQuick.Shapes
import "../PanelCuts.js" as Cuts

// Two bright vector heads leave the top-centre of the panel, trace its outline both ways and meet at the bottom
// while a scan edge sweeps down and uncovers the content above it. Plain items and one Shape, no shader: every
// piece reads the one progress value. A rising panel runs the same picture upside down.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The corner radii of the area inside `inset`; the outline and the cover follow them where there is no cut.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // Part of the host contract; the cover is a plain fill and reads no picture.
    property Item source_item: null
    // The panel grows upward from a bottom bar, so the heads start at the bottom and the edge sweeps up.
    property bool rises: false
    // An octagon frame's corner cut inside `inset` (negative when the inset is deeper than the cut) and the corners that stay square (PanelCuts.js).
    property real cut: 0
    property var square: Cuts.none

    readonly property color vec_color: root.st ? root.st.accent_color : "white"
    readonly property color head_color: root.st ? root.st.text_strong : "white"
    readonly property color cover_color: root.st ? root.st.frame_color : "black"

    // The outline runs this far inside the area, so a 2 px line stays clear of the frame's own border.
    readonly property real trace_inset: 1
    readonly property real line_width: 2
    readonly property real glow_height: 14
    readonly property bool cut_on: root.cut > 0

    function clamp01(v) {
        return Math.max(0, Math.min(1, v));
    }

    function ease_out(v) {
        return 1 - Math.pow(1 - v, 3);
    }

    // The scan edge and the two heads share one eased fraction, done at 85 percent; the rest fades the lines out.
    readonly property real sweep: root.ease_out(root.clamp01(root.progress / 0.85))
    readonly property real line_alpha: 1 - root.clamp01((root.progress - 0.85) / 0.15)

    // The corner's points from its horizontal-side end to its vertical-side end. (x, y) is the corner, (dx, dy)
    // points inward on each axis, k the cut and r the radius.
    function corner(x, y, dx, dy, k, r) {
        if (k > 0) return [[x + dx * k, y], [x, y + dy * k]];
        if (r > 0) {
            const pts = [];
            for (let i = 0; i <= 4; i++) {
                const a = i / 4 * Math.PI / 2;
                pts.push([x + dx * r - dx * r * Math.sin(a), y + dy * r - dy * r * Math.cos(a)]);
            }
            return pts;
        }
        return [[x, y]];
    }

    // The outline of the area as a closed point list that starts and ends at the top centre and runs clockwise.
    // A rising panel is built the other way up and flipped, so its heads start at the bottom centre.
    function outline(w, h) {
        const flip = root.rises;
        const sq = root.square || Cuts.none;
        const pick = (top, bottom) => flip ? bottom : top;
        const cuts = {
            tl: pick(sq.top_left, sq.bottom_left) ? 0 : root.edge_cut,
            tr: pick(sq.top_right, sq.bottom_right) ? 0 : root.edge_cut,
            br: pick(sq.bottom_right, sq.top_right) ? 0 : root.edge_cut,
            bl: pick(sq.bottom_left, sq.top_left) ? 0 : root.edge_cut
        };
        const i = root.trace_inset;
        // The radii are the area's; the host's edge is `inset` further out. A square corner (radius 0) stays square.
        const rad = v => v > 0 ? v + root.inset - i : 0;
        const rtl = rad(pick(root.top_left_radius, root.bottom_left_radius)), rtr = rad(pick(root.top_right_radius, root.bottom_right_radius));
        const rbr = rad(pick(root.bottom_right_radius, root.top_right_radius)), rbl = rad(pick(root.bottom_left_radius, root.top_left_radius));
        const l = i, t = i, r = w - i, b = h - i;
        let pts = [[w / 2, t]];
        pts = pts.concat(root.corner(r, t, -1, 1, cuts.tr, rtr));
        pts = pts.concat(root.corner(r, b, -1, -1, cuts.br, rbr).reverse());
        pts = pts.concat(root.corner(l, b, 1, -1, cuts.bl, rbl));
        pts = pts.concat(root.corner(l, t, 1, 1, cuts.tl, rtl).reverse());
        pts.push([w / 2, t]);
        return flip ? pts.map(p => [p[0], h - p[1]]) : pts;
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

    // The octagon of the area clipped to the rows from y0 to y1, as a point list.
    function band_polygon(w, h, y0, y1) {
        const poly = Cuts.octagon(w, h, 0, root.cut, root.square || Cuts.none);
        const clip = (pts, inside, cross) => {
            const res = [];
            for (let i = 0; i < pts.length; i++) {
                const a = pts[i], b = pts[(i + 1) % pts.length];
                if (inside(a)) res.push(a);
                if (inside(a) !== inside(b)) res.push(cross(a, b));
            }
            return res;
        };
        const at_y = y => (a, b) => [a[0] + (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]), y];
        let pts = poly.slice(0, poly.length - 1);
        pts = clip(pts, p => p[1] >= y0, at_y(y0));
        pts = clip(pts, p => p[1] <= y1, at_y(y1));
        return pts.map(p => Qt.point(p[0], p[1]));
    }

    // The area's own cut; the trims below read it.
    readonly property real area_cut: Math.max(0, root.cut)
    // The trace runs out at the host's edge, just inside the frame's border, not along the inset screen. The cut
    // there is the area's cut plus 2 * inset. A frame with no octagon passes exactly 0, which stays 0.
    readonly property real edge_cut: root.cut === 0 ? 0 : Math.max(0, root.cut + 2 * root.inset)

    Item {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset
        // The glow and the edge start above and end below the area while the edge is near either side.
        clip: true

        // The scan edge's distance from the top; the covered side is below it, or above it for a rising panel.
        readonly property real edge_y: root.rises ? area.height * (1 - root.sweep) : area.height * root.sweep
        readonly property var sq: root.square || Cuts.none
        // The cut corners' reach at the edge line and at the far end of its glow, for the widest of the two.
        readonly property real glow_y: root.rises ? area.edge_y + root.glow_height : area.edge_y - root.glow_height
        readonly property real trim_left: Math.max(Cuts.corner_cut(area.sq, true, area.edge_y, root.area_cut, 0, area.height), Cuts.corner_cut(area.sq, true, area.glow_y, root.area_cut, 0, area.height))
        readonly property real trim_right: Math.max(Cuts.corner_cut(area.sq, false, area.edge_y, root.area_cut, 0, area.height), Cuts.corner_cut(area.sq, false, area.glow_y, root.area_cut, 0, area.height))
        readonly property real cover_start: root.rises ? 0 : Math.floor(area.edge_y)
        readonly property real cover_end: root.rises ? Math.ceil(area.edge_y) : area.height

        Rectangle {
            y: area.cover_start
            width: parent.width
            height: Math.max(0, area.cover_end - area.cover_start)
            color: root.cover_color
            visible: height > 0 && !root.cut_on
            topLeftRadius: root.rises ? root.top_left_radius : 0
            topRightRadius: root.rises ? root.top_right_radius : 0
            bottomLeftRadius: root.rises ? 0 : root.bottom_left_radius
            bottomRightRadius: root.rises ? 0 : root.bottom_right_radius
        }

        // The same cover, shaped to the octagon where the area still has cut corners.
        Shape {
            anchors.fill: parent
            visible: root.cut_on && area.cover_end > area.cover_start
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillColor: root.cover_color
                PathPolyline { path: root.band_polygon(area.width, area.height, area.cover_start - 1, area.cover_end + 1) }
            }
        }

        // The glow behind the scan edge, on the uncovered side, and the edge itself.
        Rectangle {
            objectName: "scan_glow"
            visible: root.sweep > 0 && root.sweep < 1
            x: area.trim_left
            width: Math.max(0, area.width - area.trim_left - area.trim_right)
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
            x: area.trim_left
            width: Math.max(0, area.width - area.trim_left - area.trim_right)
            y: area.edge_y - 1
            height: 2
            color: root.vec_color
        }
    }

    // The two vector lines: the same outline run clockwise and against it, each to half its length. They are
    // drawn over the whole host, so they follow the frame's own octagon and not the inset screen.
    Shape {
        id: lines
        anchors.fill: parent
        visible: root.progress > 0 && root.line_alpha > 0
        opacity: root.line_alpha
        preferredRendererType: Shape.CurveRenderer
        readonly property var loop: root.outline(root.width, root.height)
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
