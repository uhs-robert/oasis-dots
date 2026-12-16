import QtQuick

// A cover in the frame colour that shrinks away behind a bright cursor bar, so the content appears under a sweeping
// bar. It runs the way the panel opens: down from a top bar, up for a panel that rises from a bottom bar. The bar sits
// inside the cover on its moving edge. Two Rectangles, no shader.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The corner radii of the area inside `inset`; the cover and the bar stay inside them.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // Part of the host contract; the cover is a plain fill and reads no picture.
    property Item source_item: null
    // The panel grows upward from a bottom bar, so the cover keeps the top and the bar travels up.
    property bool rises: false
    // Part of the host contract (an octagon frame's corner cut and square corners); this effect does not read them.
    property real cut: 0
    property var square: null

    // OutCubic of the host's linear progress: fast start, soft landing.
    readonly property real eased: 1 - Math.pow(1 - root.progress, 3)
    readonly property real bar_height: 4
    // How much of the area the cover still hides.
    readonly property real cover_height: area.height * (1 - root.eased)
    readonly property color bar_color: root.st ? root.st.text_strong : "white"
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
        clip: true

        Rectangle {
            y: root.rises ? 0 : area.height - root.cover_height
            width: parent.width
            height: root.cover_height
            color: root.cover_color
            topLeftRadius: root.rises ? root.top_left_radius : 0
            topRightRadius: root.rises ? root.top_right_radius : 0
            bottomLeftRadius: root.rises ? 0 : root.bottom_left_radius
            bottomRightRadius: root.rises ? 0 : root.bottom_right_radius
        }

        Rectangle {
            readonly property real top_y: root.rises ? root.cover_height - root.bar_height : area.height - root.cover_height
            // Clamped: near the end the bar leaves the area, and chord() takes a root that a negative distance makes NaN.
            readonly property real mid: Math.max(0, Math.min(area.height, top_y + root.bar_height / 2))
            readonly property real left_cut: Math.max(root.chord(root.top_left_radius, mid), root.chord(root.bottom_left_radius, parent.height - mid))
            readonly property real right_cut: Math.max(root.chord(root.top_right_radius, mid), root.chord(root.bottom_right_radius, parent.height - mid))
            x: left_cut
            y: top_y
            width: Math.max(0, parent.width - left_cut - right_cut)
            height: root.bar_height
            color: root.bar_color
            // The bar is part of the sweep only while the cover is still shrinking.
            visible: root.progress < 1
        }
    }
}
