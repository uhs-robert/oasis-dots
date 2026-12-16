import QtQuick
import QtQuick.Shapes
import "../PanelCuts.js" as Cuts

// A targeting computer locking on: a crosshair and a faint grid appear, four red brackets grow from a centre
// diamond to the corners and turn yellow, and the content resolves outward from the centre behind two covers in
// the frame colour. Rectangles and polygon Shapes, no shader: every piece reads the one progress value.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The corner radii of the area inside `inset`; the covers take them on their outer corners.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // Part of the host contract; the covers are plain fills and read no picture.
    property Item source_item: null
    // The resolve runs from the centre both ways, so a panel that rises needs nothing different.
    property bool rises: false
    // An octagon frame's corner cut inside `inset` and the corners that stay square (PanelCuts.js). Every layer stays inside the cut.
    property real cut: 0
    property var square: Cuts.none

    readonly property color vec_color: root.st ? root.st.accent_color : "white"
    readonly property color acquire_color: root.st ? root.st.selection_brackets : "red"
    readonly property color locked_color: root.st ? root.st.text_accent : "yellow"
    readonly property color mark_color: root.st ? root.st.text_strong : "white"
    readonly property color cover_color: root.st ? root.st.frame_color : "black"

    readonly property real grid_cell: 36
    readonly property real bracket_arm: 22
    // A bracket corner sits at least this far in from each side, so it clears the diagonal of a cut corner.
    readonly property real bracket_edge: Math.max(8, root.cut / 2 + 4)
    readonly property bool cut_on: root.cut > 0
    readonly property var corner_cuts: root.square ? ({
            top_left: root.square.top_left ? 0 : root.cut,
            top_right: root.square.top_right ? 0 : root.cut,
            bottom_left: root.square.bottom_left ? 0 : root.cut,
            bottom_right: root.square.bottom_right ? 0 : root.cut
        }) : ({ top_left: root.cut, top_right: root.cut, bottom_left: root.cut, bottom_right: root.cut })

    function clamp01(v) {
        return Math.max(0, Math.min(1, v));
    }

    // The octagon of the area (w by h) clipped to the rows from y0 to y1, as a point list.
    function band_polygon(w, h, y0, y1) {
        const poly = Cuts.octagon(w, h, 0, root.cut, root.square || Cuts.none);
        const out = [];
        // Sutherland-Hodgman against y >= y0, then y <= y1.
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

    // How far the cut corners reach in at distance d from the top (or left) edge, for the two ends of a line.
    function reach(c_start, c_end, d, length) {
        return Math.max(0, c_start - d, c_end - (length - d));
    }

    function ease_out(v) {
        return 1 - Math.pow(1 - v, 3);
    }

    // The content band: closed until a quarter of the run, then open to the full height by 90 percent.
    readonly property real band: root.ease_out(root.clamp01((root.progress - 0.25) / 0.65))
    // The grid fades in over the first quarter, holds, and fades out over the last 30 percent.
    readonly property real grid_alpha: root.progress < 0.25 ? root.progress / 0.25 : root.progress < 0.7 ? 1 : 1 - (root.progress - 0.7) / 0.3
    readonly property real cross_grow: root.ease_out(root.clamp01(root.progress / 0.35))
    readonly property real bracket_grow: root.ease_out(root.clamp01(root.progress / 0.62))
    readonly property real bracket_alpha: root.progress < 0.8 ? 1 : 1 - (root.progress - 0.8) / 0.2
    // 0 while red, 1 once yellow; the blend runs from 45 to 65 percent.
    readonly property real lock_mix: root.clamp01((root.progress - 0.45) / 0.2)
    readonly property real diamond_radius: 10 * (1 - root.progress / 0.5 * 0.4)

    Item {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset
        readonly property real cx: width / 2
        readonly property real cy: height / 2
        readonly property real band_height: area.height * root.band

        // Two covers; they overlap at progress 0 so the first frame shows no seam, and at 1 both are empty.
        Rectangle {
            readonly property real h: Math.ceil((area.height - area.band_height) / 2)
            width: parent.width
            height: h
            color: root.cover_color
            visible: h > 0 && !root.cut_on
            topLeftRadius: root.top_left_radius
            topRightRadius: root.top_right_radius
        }
        Rectangle {
            readonly property real top_edge: Math.floor((area.height + area.band_height) / 2)
            y: top_edge
            width: parent.width
            height: area.height - top_edge
            color: root.cover_color
            visible: height > 0 && !root.cut_on
            bottomLeftRadius: root.bottom_left_radius
            bottomRightRadius: root.bottom_right_radius
        }

        // The same two covers, shaped to the octagon where the frame has cut corners.
        Shape {
            anchors.fill: parent
            visible: root.cut_on
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillColor: root.cover_color
                PathPolyline { path: root.band_polygon(area.width, area.height, -1, Math.ceil((area.height - area.band_height) / 2)) }
            }
            ShapePath {
                strokeWidth: -1
                fillColor: root.cover_color
                PathPolyline { path: root.band_polygon(area.width, area.height, Math.floor((area.height + area.band_height) / 2), area.height + 1) }
            }
        }

        Item {
            anchors.fill: parent
            visible: root.grid_alpha > 0 && root.progress < 1
            opacity: 0.18 * root.grid_alpha

            Repeater {
                model: Math.ceil(area.width / root.grid_cell) + 1
                Rectangle {
                    required property int index
                    x: Math.round(area.cx % root.grid_cell + index * root.grid_cell)
                    readonly property real trim_top: root.reach(root.corner_cuts.top_left, root.corner_cuts.top_right, x, area.width)
                    readonly property real trim_bottom: root.reach(root.corner_cuts.bottom_left, root.corner_cuts.bottom_right, x, area.width)
                    y: trim_top
                    width: 1
                    height: Math.max(0, area.height - trim_top - trim_bottom)
                    color: root.vec_color
                    visible: x < area.width
                }
            }
            Repeater {
                model: Math.ceil(area.height / root.grid_cell) + 1
                Rectangle {
                    required property int index
                    y: Math.round(area.cy % root.grid_cell + index * root.grid_cell)
                    readonly property real trim_left: root.reach(root.corner_cuts.top_left, root.corner_cuts.bottom_left, y, area.height)
                    readonly property real trim_right: root.reach(root.corner_cuts.top_right, root.corner_cuts.bottom_right, y, area.height)
                    x: trim_left
                    width: Math.max(0, area.width - trim_left - trim_right)
                    height: 1
                    color: root.vec_color
                    visible: y < area.height
                }
            }
        }

        // The crosshair draws out from the centre to the edges and is gone by 85 percent.
        Item {
            anchors.fill: parent
            visible: root.progress > 0 && root.progress < 0.85
            Rectangle {
                width: area.width * root.cross_grow
                height: 1
                x: area.cx - width / 2
                y: Math.round(area.cy)
                color: root.vec_color
            }
            Rectangle {
                width: 1
                height: area.height * root.cross_grow
                x: Math.round(area.cx)
                y: area.cy - height / 2
                color: root.vec_color
            }
        }

        Item {
            id: brackets
            anchors.fill: parent
            visible: root.progress > 0 && root.bracket_alpha > 0
            opacity: root.bracket_alpha
            readonly property real half_w: 24 + Math.max(0, area.width / 2 - root.bracket_edge - 24) * root.bracket_grow
            readonly property real half_h: 24 + Math.max(0, area.height / 2 - root.bracket_edge - 24) * root.bracket_grow
            readonly property real arm: Math.min(root.bracket_arm, half_w, half_h)
            readonly property color tone: Qt.tint(root.acquire_color, Qt.alpha(root.locked_color, root.lock_mix))

            Repeater {
                model: [[-1, -1], [1, -1], [-1, 1], [1, 1]]
                Item {
                    id: corner
                    required property var modelData
                    readonly property real sx: modelData[0]
                    readonly property real sy: modelData[1]
                    readonly property real corner_x: area.cx + sx * brackets.half_w
                    readonly property real corner_y: area.cy + sy * brackets.half_h
                    // One arm runs along the horizontal side and one along the vertical, both inward from the corner.
                    Rectangle {
                        x: corner.sx > 0 ? corner.corner_x - brackets.arm : corner.corner_x - 1
                        y: corner.corner_y - 1
                        width: brackets.arm + 1
                        height: 2
                        color: brackets.tone
                    }
                    Rectangle {
                        x: corner.corner_x - 1
                        y: corner.sy > 0 ? corner.corner_y - brackets.arm : corner.corner_y - 1
                        width: 2
                        height: brackets.arm + 1
                        color: brackets.tone
                    }
                }
            }
        }

        // The centre diamond shrinks a little and is gone by half-way.
        Rectangle {
            visible: root.progress > 0 && root.progress < 0.5
            width: root.diamond_radius * Math.SQRT2
            height: width
            x: area.cx - width / 2
            y: area.cy - height / 2
            rotation: 45
            color: "transparent"
            border.width: 1.5
            border.color: root.mark_color
        }
    }
}
