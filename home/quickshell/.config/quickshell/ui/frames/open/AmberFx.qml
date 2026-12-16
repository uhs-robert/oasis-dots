import QtQuick

// A cover in the frame colour that shrinks away behind one thin amber scan line with a soft glow on the revealed
// side, so the content appears under the line. It runs the way the panel opens: down from a top bar, up for a panel
// that rises from a bottom bar. Three Rectangles masked to the frame's outline, no shader of its own.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The frame's outline in the area inside `inset` (OpenFx); CornerMask masks the layers to it.
    property var frame_outline: []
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
    readonly property real line_y: root.rises ? area.height - root.revealed : root.revealed
    readonly property real glow_height: Math.min(root.glow_max, root.revealed)
    // The line is the style's second colour (key_fg); the cover is its frame colour.
    readonly property color line_color: root.st ? root.st.key_fg : "white"
    readonly property color cover_color: root.st ? root.st.frame_color : "black"

    // The host is a Loader that exists only while the effect plays, so these layers cost nothing at rest.
    CornerMask {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset
        outline: root.frame_outline

        Rectangle {
            y: root.rises ? 0 : root.revealed
            width: parent.width
            height: parent.height - root.revealed
            color: root.cover_color
        }

        Rectangle {
            y: root.line_y - root.line_height / 2
            width: parent.width
            height: root.line_height
            color: root.line_color
            // The line is part of the scan only while the cover is still shrinking.
            visible: root.progress < 1
        }

        Rectangle {
            // On the revealed side of the line: above it going down, below it going up.
            y: root.rises ? root.line_y : root.line_y - root.glow_height
            width: parent.width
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
