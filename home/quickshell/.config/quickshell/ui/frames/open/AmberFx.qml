import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../PanelCuts.js" as Cuts

// A cover in the frame colour that shrinks away behind one thin amber scan line with a soft glow on the revealed
// side, so the content appears under the line. It runs the way the panel opens: down from a top bar, up for a panel
// that rises from a bottom bar. Three Rectangles masked to the corner radii, or to the octagon where the frame has
// cut corners, no shader of its own.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The corner radii of the area inside `inset`; the layers are masked to them, so nothing paints a rounded outside corner.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // An octagon frame's corner cut inside `inset` (negative when the inset is deeper than the cut) and the corners that stay square (PanelCuts.js).
    property real cut: 0
    property var square: Cuts.none
    // Part of the host contract; the cover is a plain fill and reads no picture.
    property Item source_item: null
    // The panel grows upward from a bottom bar, so the line starts at the bottom and travels up.
    property bool rises: false

    readonly property bool cut_on: root.cut > 0
    readonly property bool rounded: root.cut_on || root.top_left_radius > 0 || root.top_right_radius > 0 || root.bottom_left_radius > 0 || root.bottom_right_radius > 0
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
    Item {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset

        Item {
            id: scan_layer
            anchors.fill: parent
            clip: true
            // Drawn directly when nothing masks it; with rounded corners scan_source hides it and the masked copy draws.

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

        Item {
            id: shape
            anchors.fill: parent

            Rectangle {
                anchors.fill: parent
                visible: !root.cut_on
                topLeftRadius: root.top_left_radius
                topRightRadius: root.top_right_radius
                bottomLeftRadius: root.bottom_left_radius
                bottomRightRadius: root.bottom_right_radius
            }

            // A cut corner is a straight chamfer, so a round mask would leave the tips painted.
            Shape {
                anchors.fill: parent
                visible: root.cut_on
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: -1
                    fillColor: "white"
                    PathPolyline { path: root.cut_on ? Cuts.octagon(shape.width, shape.height, 0, root.cut, root.square || Cuts.none).map(p => Qt.point(p[0], p[1])) : [] }
                }
            }
        }

        // hideSource keeps drawing the hidden item into the texture; an item set `visible: false` itself is not
        // drawn at all, and the mask came out empty.
        ShaderEffectSource {
            id: scan_source
            anchors.fill: parent
            sourceItem: scan_layer
            hideSource: root.rounded
            visible: false
        }

        ShaderEffectSource {
            id: shape_source
            anchors.fill: parent
            sourceItem: shape
            hideSource: true
            visible: false
        }

        MultiEffect {
            anchors.fill: parent
            visible: root.rounded
            source: scan_source
            maskEnabled: true
            maskSource: shape_source
            autoPaddingEnabled: false
        }
    }
}
