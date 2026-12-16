import QtQuick

// A block cursor runs once round the body's edge and draws the pane border behind it, bright at the cursor and
// cooling to the resting border colour. The frame-colour cover fades out on one smooth ramp as the cursor runs, then
// the cursor slides toward the title and fades. Plain Rectangles and one opacity, no shader and no clock of its own.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The corner radii of the area inside `inset`; the cover keeps inside them. The border and cursor are square,
    // as the terminal style's frame is.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // Part of the host contract; the cover is a plain fill and reads no picture.
    property Item source_item: null
    // The panel grows upward from a bottom bar, so the cursor starts at the bottom left and runs the border mirrored.
    property bool rises: false
    // The width of the frame border just outside the area; the host passes 0 where there is none (a drawer). With none
    // the effect draws no border line, only the cover and the cursor.
    property real border_width: 0

    // The cursor runs on the host's own border line, which lies `inset` plus the border width outside the area, and
    // the cover reaches over that line too, so the border reads as drawn by the cursor and not doubled.
    readonly property real grow: root.border_width + root.inset
    readonly property real ring_w: area.width + 2 * root.grow
    readonly property real ring_h: area.height + 2 * root.grow

    // The motion's own 290 ms, as fractions of it: the cursor run, the cover fade, the slide to the title and the fade out.
    readonly property var run_span: [30 / 290, 190 / 290]
    readonly property var fade_span: [110 / 290, 260 / 290]
    readonly property var park_span: [190 / 290, 235 / 290]
    readonly property var gone_span: [235 / 290, 285 / 290]
    // How much of the border behind the cursor is still bright, as a fraction of the run.
    readonly property real trail: 70 / 160

    readonly property real cursor_w: 8
    readonly property real cursor_h: 16
    // The cursor parks near where a title sits, at most this far from the left edge.
    readonly property real park_x: Math.min(100, root.ring_w / 2)
    readonly property real park_y: 6

    readonly property color rest_color: root.st ? root.st.frame_border_color : "gray"
    readonly property color hot_color: root.st ? root.st.accent_color : "white"
    readonly property color cover_color: root.st ? root.st.frame_color : "black"

    readonly property real perimeter: 2 * (root.ring_w + root.ring_h)
    readonly property real run: root.clamp01((root.progress - root.run_span[0]) / (root.run_span[1] - root.run_span[0]))
    readonly property real head: root.run * root.perimeter
    readonly property real tail: Math.max(0, root.head - root.trail * root.perimeter)
    readonly property real cover_alpha: 1 - root.smooth_step((root.progress - root.fade_span[0]) / (root.fade_span[1] - root.fade_span[0]))
    readonly property real park: root.smooth_step((root.progress - root.park_span[0]) / (root.park_span[1] - root.park_span[0]))
    readonly property real cursor_alpha: 1 - root.smooth_step((root.progress - root.gone_span[0]) / (root.gone_span[1] - root.gone_span[0]))

    function clamp01(x) {
        return Math.max(0, Math.min(1, x));
    }

    function smooth_step(x) {
        const c = root.clamp01(x);
        return c * c * (3 - 2 * c);
    }

    // The point `d` along the border from the top left, clockwise: top, right, bottom, left.
    function point_at(d) {
        const w = root.ring_w, h = root.ring_h;
        if (d <= w) return Qt.point(d, 0);
        if (d <= w + h) return Qt.point(w, d - w);
        if (d <= 2 * w + h) return Qt.point(w - (d - w - h), h);
        return Qt.point(0, Math.max(0, h - (d - 2 * w - h)));
    }

    // The part of the border between `from_d` and `to_d` along it, as four Rectangles, one per side.
    component Stroke: Item {
        id: stroke
        property real from_d: 0
        property real to_d: 0
        property color line_color: "white"
        readonly property real w: root.ring_w
        readonly property real h: root.ring_h
        // The part of [from_d, to_d] inside the side that runs from `start` for `len`, as a start offset and a length.
        function from_side(start, len) {
            const s = Math.max(stroke.from_d, start), e = Math.max(s, Math.min(stroke.to_d, start + len));
            return { off: s - start, len: e - s };
        }
        readonly property var side_top: stroke.from_side(0, stroke.w)
        readonly property var side_right: stroke.from_side(stroke.w, stroke.h)
        readonly property var side_bottom: stroke.from_side(stroke.w + stroke.h, stroke.w)
        readonly property var side_left: stroke.from_side(2 * stroke.w + stroke.h, stroke.h)

        Rectangle {
            x: stroke.side_top.off
            width: stroke.side_top.len
            height: root.border_width
            color: stroke.line_color
        }
        Rectangle {
            x: stroke.w - root.border_width
            y: stroke.side_right.off
            width: root.border_width
            height: stroke.side_right.len
            color: stroke.line_color
        }
        Rectangle {
            x: stroke.w - stroke.side_bottom.off - stroke.side_bottom.len
            y: stroke.h - root.border_width
            width: stroke.side_bottom.len
            height: root.border_width
            color: stroke.line_color
        }
        Rectangle {
            y: stroke.h - stroke.side_left.off - stroke.side_left.len
            width: root.border_width
            height: stroke.side_left.len
            color: stroke.line_color
        }
    }

    // The host is a Loader that exists only while the effect plays, so these layers cost nothing at rest.
    Item {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset

        // The cover takes the border's place too, so it grows by the inset and border width and each corner keeps its radius.
        Rectangle {
            x: -root.grow
            y: -root.grow
            width: area.width + 2 * root.grow
            height: area.height + 2 * root.grow
            color: root.cover_color
            opacity: root.cover_alpha
            visible: root.cover_alpha > 0
            topLeftRadius: root.top_left_radius > 0 ? root.top_left_radius + root.grow : 0
            topRightRadius: root.top_right_radius > 0 ? root.top_right_radius + root.grow : 0
            bottomLeftRadius: root.bottom_left_radius > 0 ? root.bottom_left_radius + root.grow : 0
            bottomRightRadius: root.bottom_right_radius > 0 ? root.bottom_right_radius + root.grow : 0
        }

        // The border line's own box, as FloatFx draws its ring.
        Item {
            x: -root.grow
            y: -root.grow
            width: root.ring_w
            height: root.ring_h

            // Mirrored for a rising panel, so the run starts at the bottom left. No line where the host has none.
            Item {
                anchors.fill: parent
                visible: root.border_width > 0
                transform: Scale {
                    origin.y: root.ring_h / 2
                    yScale: root.rises ? -1 : 1
                }

                // The stroke fades out with the cursor: it hands over to the host's own border as the effect unloads.
                Stroke { from_d: 0; to_d: root.tail; line_color: root.rest_color; opacity: root.cursor_alpha }
                Stroke { from_d: root.tail; to_d: root.head; line_color: root.hot_color; opacity: root.cursor_alpha }
            }

            // Outside the mirror: the run point is mirrored by hand, so the park spot by the title stays at the top.
            Rectangle {
                readonly property point run_at: root.point_at(root.head)
                readonly property real run_y: root.rises ? root.ring_h - run_at.y : run_at.y
                // Centre of the cursor, then clamped so the block stays inside the frame.
                readonly property real centre_x: run_at.x + (root.park_x - run_at.x) * root.park
                readonly property real centre_y: run_y + (root.park_y - run_y) * root.park
                x: Math.max(0, Math.min(root.ring_w - root.cursor_w, centre_x - root.cursor_w / 2))
                y: Math.max(0, Math.min(root.ring_h - root.cursor_h, centre_y - root.cursor_h / 2))
                width: root.cursor_w
                height: root.cursor_h
                color: root.hot_color
                opacity: root.cursor_alpha
                visible: root.cursor_alpha > 0
            }
        }
    }
}
