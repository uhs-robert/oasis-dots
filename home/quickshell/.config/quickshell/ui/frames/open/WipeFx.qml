import QtQuick

// A cover in the frame colour that a thin line pulls off the panel, uncovering the content behind it. It runs the way
// the panel opens: down from a top bar, up for a panel that rises from a bottom bar. Two Rectangles, no shader.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The frame's outline in the area inside `inset` (OpenFx); the cover and the line stay inside it.
    property var frame_outline: []
    // Part of the host contract; the cover is a plain fill and reads no picture.
    property Item source_item: null
    // The panel grows upward from a bottom bar, so the line travels up.
    property bool rises: false

    // InOutCubic of the host's linear progress: slow, fast, slow.
    readonly property real eased: root.progress < 0.5 ? 4 * root.progress * root.progress * root.progress : 1 - Math.pow(-2 * root.progress + 2, 3) / 2
    readonly property real line_height: 2
    // The line's top edge, as a distance from the area's top.
    readonly property real line_y: root.rises ? (area.height - root.line_height) * (1 - root.eased) : (area.height - root.line_height) * root.eased
    readonly property color line_color: !root.st ? "white" : root.st.shade_2.a > 0 ? root.st.shade_2 : root.st.accent_color
    readonly property color cover_color: root.st ? root.st.frame_color : "black"

    // The host is a Loader that exists only while the effect plays, so these layers cost nothing at rest.
    CornerMask {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset
        outline: root.frame_outline

        // The side of the line still to be uncovered: below it going down, above it rising. At progress 0 the line is
        // hidden, so the cover takes the line's strip too and the first frame shows no sliver of content.
        Rectangle {
            readonly property bool started: root.progress > 0
            y: root.rises ? 0 : started ? root.line_y + root.line_height : 0
            width: parent.width
            height: root.rises ? (started ? root.line_y : parent.height) : parent.height - y
            color: root.cover_color
        }

        Rectangle {
            y: root.line_y
            width: parent.width
            height: root.line_height
            color: root.line_color
            // The line is part of the wipe only while it moves; the ends hold nothing.
            visible: root.progress > 0 && root.progress < 1
        }
    }
}
