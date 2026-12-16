import QtQuick
import QtQuick.Shapes

// A float window drops in empty, then its buffer paints in from the top as one soft wipe while the border cools from
// a light tint to its resting colour. The wipe is rows of frame colour cover whose opacity fades out in overlapped
// turns. Plain Rectangles, no shader: every row reads the one progress value and its own index.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The frame's outline in the area inside `inset` (OpenFx); the cover rows stay inside it.
    property var frame_outline: []
    // The centre line of the frame's border ring in this item's coordinates (OpenFx), the shape the frame's own border
    // draws, so the cooling border matches it on every frame kind and its outer radii.
    property var border_outline: []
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

    CornerMask {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset
        outline: root.frame_outline

        Repeater {
            model: root.row_count

            Rectangle {
                id: band
                required property int index
                readonly property real y0: Math.round(index * area.height / root.row_count)
                readonly property real y1: Math.round((index + 1) * area.height / root.row_count)

                y: y0
                width: area.width
                height: y1 - y0
                color: root.cover_color
                opacity: root.cover_opacity(index)
                visible: opacity > 0
            }
        }
    }

    // The cooling border is drawn over the frame's own border, which lies just outside this item's area.
    Shape {
        anchors.fill: parent
        visible: root.border_width > 0 && root.border_outline.length > 0 && root.progress > 0 && root.progress < 1
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: root.border_width
            strokeColor: Qt.tint(root.rest_border, Qt.alpha(root.hot_border, 1 - root.cool))
            fillColor: "transparent"
            joinStyle: ShapePath.MiterJoin
            PathPolyline { path: root.border_outline.map(p => Qt.point(p[0], p[1])) }
        }
    }
}
