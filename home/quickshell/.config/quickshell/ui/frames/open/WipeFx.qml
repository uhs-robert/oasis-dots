import QtQuick

// A cover in the frame colour that a thin line pulls off the panel, uncovering the content behind it. It runs the way
// the panel opens: down from a top bar, up for a panel that rises from a bottom bar. Two Rectangles, no shader.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The corner radii of the area inside `inset`; the cover and the line stay inside them.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // Part of the host contract; the cover is a plain fill and reads no picture.
    property Item source_item: null
    // The panel grows upward from a bottom bar, so the line travels up.
    property bool rises: false
    // Part of the host contract (an octagon frame's corner cut and square corners); this effect does not read them.
    property real cut: 0
    property var square: null

    // InOutCubic of the host's linear progress: slow, fast, slow.
    readonly property real eased: root.progress < 0.5 ? 4 * root.progress * root.progress * root.progress : 1 - Math.pow(-2 * root.progress + 2, 3) / 2
    readonly property real line_height: 2
    // The line's top edge, as a distance from the area's top.
    readonly property real line_y: root.rises ? (area.height - root.line_height) * (1 - root.eased) : (area.height - root.line_height) * root.eased
    readonly property color line_color: !root.st ? "white" : root.st.shade_2.a > 0 ? root.st.shade_2 : root.st.accent_color
    readonly property color cover_color: root.st ? root.st.frame_color : "black"

    // How far a corner of radius r cuts in at distance d from its edge.
    function chord(r, d) {
        return d >= r ? 0 : r - Math.sqrt(r * r - (r - d) * (r - d));
    }

    // The host is a Loader that exists only while the effect plays, so these layers cost nothing at rest.
    Item {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset

        // The side of the line still to be uncovered: below it going down, above it rising. At progress 0 the line is
        // hidden, so the cover takes the line's strip too and the first frame shows no sliver of content.
        Rectangle {
            readonly property bool started: root.progress > 0
            y: root.rises ? 0 : started ? root.line_y + root.line_height : 0
            width: parent.width
            height: root.rises ? (started ? root.line_y : parent.height) : parent.height - y
            color: root.cover_color
            topLeftRadius: root.rises ? root.top_left_radius : 0
            topRightRadius: root.rises ? root.top_right_radius : 0
            bottomLeftRadius: root.rises ? 0 : root.bottom_left_radius
            bottomRightRadius: root.rises ? 0 : root.bottom_right_radius
        }

        Rectangle {
            readonly property real mid: root.line_y + root.line_height / 2
            readonly property real left_cut: Math.max(root.chord(root.top_left_radius, mid), root.chord(root.bottom_left_radius, parent.height - mid))
            readonly property real right_cut: Math.max(root.chord(root.top_right_radius, mid), root.chord(root.bottom_right_radius, parent.height - mid))
            x: left_cut
            y: root.line_y
            width: Math.max(0, parent.width - left_cut - right_cut)
            height: root.line_height
            color: root.line_color
            // The line is part of the wipe only while it moves; the ends hold nothing.
            visible: root.progress > 0 && root.progress < 1
        }
    }
}
