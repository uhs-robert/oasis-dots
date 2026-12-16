import QtQuick

// A float window drops in empty, then its buffer paints in from the top as one soft wipe while the border cools from
// a light tint to its resting colour. The wipe is rows of frame colour cover whose opacity fades out in overlapped
// turns. Plain Rectangles, no shader: every row reads the one progress value and its own index.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The corner radii of the area inside `inset`; the first and last cover rows and the border take them.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // Part of the host contract; the cover is a plain fill and reads no picture.
    property Item source_item: null
    // The panel grows upward from a bottom bar, so the buffer paints in from the bottom row.
    property bool rises: false
    // The width of the frame border just outside the area; the host passes 0 where there is none (a drawer).
    property real border_width: 0

    readonly property real run_ms: 280
    readonly property real row_height: 26
    readonly property int row_count: Math.max(1, Math.ceil(area.height / row_height))
    readonly property real now_ms: root.progress * root.run_ms
    readonly property color cover_color: root.st ? root.st.frame_color : "black"
    readonly property color rest_border: root.st ? root.st.frame_border_color : "white"
    readonly property color hot_border: root.st ? Qt.tint(root.st.accent_color, Qt.alpha("white", 0.45)) : "white"
    // 0 at the start, 1 once cooled; it finishes before the buffer does.
    readonly property real cool: root.smooth(root.now_ms / 150)

    function smooth(x) {
        const c = Math.max(0, Math.min(1, x));
        return c * c * (3 - 2 * c);
    }

    // Opacity of the cover on row i: 1 until its turn starts, 0 once its fade ends. Turns start 100 ms apart across
    // the rows, and each lasts 110 ms, so neighbours overlap and the wipe has no visible steps.
    function cover_opacity(i) {
        const order = root.rises ? root.row_count - 1 - i : i;
        return 1 - root.smooth((root.now_ms - (70 + order / root.row_count * 100)) / 110);
    }

    Item {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset

        Repeater {
            model: root.row_count

            Rectangle {
                id: band
                required property int index
                readonly property real y0: Math.round(index * area.height / root.row_count)
                readonly property real y1: Math.round((index + 1) * area.height / root.row_count)
                readonly property bool first_row: index === 0
                readonly property bool last_row: index === root.row_count - 1

                y: y0
                width: area.width
                height: y1 - y0
                color: root.cover_color
                opacity: root.cover_opacity(index)
                visible: opacity > 0
                topLeftRadius: first_row ? root.top_left_radius : 0
                topRightRadius: first_row ? root.top_right_radius : 0
                bottomLeftRadius: last_row ? root.bottom_left_radius : 0
                bottomRightRadius: last_row ? root.bottom_right_radius : 0
            }
        }
    }

    // The cooling border is drawn over the frame's own border, which lies just outside this item's area: the host
    // insets the area by the border width. Each corner keeps its own radius, so a corner that is square stays square.
    Rectangle {
        readonly property real grow: root.border_width + root.inset
        x: area.x - grow
        y: area.y - grow
        width: area.width + 2 * grow
        height: area.height + 2 * grow
        color: "transparent"
        topLeftRadius: root.top_left_radius > 0 ? root.top_left_radius + grow : 0
        topRightRadius: root.top_right_radius > 0 ? root.top_right_radius + grow : 0
        bottomLeftRadius: root.bottom_left_radius > 0 ? root.bottom_left_radius + grow : 0
        bottomRightRadius: root.bottom_right_radius > 0 ? root.bottom_right_radius + grow : 0
        border.width: root.border_width
        border.color: Qt.tint(root.rest_border, Qt.alpha(root.hot_border, 1 - root.cool))
        visible: root.border_width > 0 && root.progress > 0 && root.progress < 1
    }
}
