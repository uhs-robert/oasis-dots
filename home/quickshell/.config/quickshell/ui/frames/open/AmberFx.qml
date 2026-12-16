import QtQuick

// A cover in the frame colour that shrinks away behind one thin amber scan line with a soft glow on the revealed
// side, so the content appears under the line. It runs the way the panel opens: down from a top bar, up for a panel
// that rises from a bottom bar. Three Rectangles, no shader.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The corner radii of the area inside `inset`; the cover, line and glow stay inside them.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // Part of the host contract; the cover is a plain fill and reads no picture.
    property Item source_item: null
    // The panel grows upward from a bottom bar, so the line starts at the bottom and travels up.
    property bool rises: false

    // InOutQuad of the host's linear progress: the line leaves and lands softly.
    readonly property real eased: root.progress < 0.5 ? 2 * root.progress * root.progress : 1 - Math.pow(-2 * root.progress + 2, 2) / 2
    readonly property real line_height: 2
    readonly property real glow_max: 60
    // How much of the area the line has already uncovered.
    readonly property real revealed: area.height * root.eased
    readonly property real glow_height: Math.min(root.glow_max, root.revealed)
    // The line is the style's second colour (key_fg); the cover is its frame colour.
    readonly property color line_color: root.st ? root.st.key_fg : "white"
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
            y: root.rises ? 0 : root.revealed
            width: parent.width
            height: area.height - root.revealed
            color: root.cover_color
            // The cover's far edge is the line; its other edge is the area's own, which keeps the corner radii.
            topLeftRadius: root.rises || root.revealed < 1 ? root.top_left_radius : 0
            topRightRadius: root.rises || root.revealed < 1 ? root.top_right_radius : 0
            bottomLeftRadius: root.rises ? 0 : root.bottom_left_radius
            bottomRightRadius: root.rises ? 0 : root.bottom_right_radius
        }

        Rectangle {
            readonly property real line_y: root.rises ? area.height - root.revealed : root.revealed
            // Clamped: at the ends the line sits on the area's edge, and chord() takes a root that a negative distance makes NaN.
            readonly property real mid: Math.max(0, Math.min(area.height, line_y))
            readonly property real left_cut: Math.max(root.chord(root.top_left_radius, mid), root.chord(root.bottom_left_radius, area.height - mid))
            readonly property real right_cut: Math.max(root.chord(root.top_right_radius, mid), root.chord(root.bottom_right_radius, area.height - mid))
            x: left_cut
            y: line_y - root.line_height / 2
            width: Math.max(0, area.width - left_cut - right_cut)
            height: root.line_height
            color: root.line_color
            // The line is part of the scan only while the cover is still shrinking.
            visible: root.progress < 1
        }

        Rectangle {
            readonly property real edge_y: root.rises ? area.height - root.revealed : root.revealed
            readonly property real mid: Math.max(0, Math.min(area.height, edge_y))
            readonly property real left_cut: Math.max(root.chord(root.top_left_radius, mid), root.chord(root.bottom_left_radius, area.height - mid))
            readonly property real right_cut: Math.max(root.chord(root.top_right_radius, mid), root.chord(root.bottom_right_radius, area.height - mid))
            x: left_cut
            // On the revealed side of the line: above it going down, below it going up.
            y: root.rises ? edge_y : edge_y - root.glow_height
            width: Math.max(0, area.width - left_cut - right_cut)
            height: root.glow_height
            visible: root.progress < 1 && root.glow_height > 0
            gradient: Gradient {
                // Brightest at the line, so the stops swap when the line travels up.
                GradientStop { position: 0; color: Qt.alpha(root.line_color, root.rises ? 0.34 : 0) }
                GradientStop { position: 1; color: Qt.alpha(root.line_color, root.rises ? 0 : 0.34) }
            }
        }
    }
}
