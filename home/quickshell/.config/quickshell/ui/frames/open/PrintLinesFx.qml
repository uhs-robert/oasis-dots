import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../PanelCuts.js" as Cuts

// The frame opens empty and the rows print top to bottom like command output. Each row is one cover in the frame
// colour that shrinks from the right, so the row wipes in with no character steps, and one block cursor rides the
// print head and fades at the end. A rising panel prints from the bottom up. Plain Rectangles masked to the corner
// radii, or to the octagon where the frame has cut corners, no shader of its own.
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
    // Part of the host contract; the covers are plain fills and read no picture.
    property Item source_item: null
    // The panel grows upward from a bottom bar, so the rows print from the bottom up.
    property bool rises: false

    readonly property bool cut_on: root.cut > 0
    readonly property bool rounded: root.cut_on || root.top_left_radius > 0 || root.top_right_radius > 0 || root.bottom_left_radius > 0 || root.bottom_right_radius > 0

    // The motion's own 290 ms, as fractions of it: row starts spread over the stagger, each row wipes for row_span, the cursor fades last.
    readonly property real stagger: 150 / 290
    readonly property real row_span: 110 / 290
    readonly property real fade_start: 265 / 290

    // A row is one terminal line tall; the cursor is a little shorter so it sits inside the line.
    readonly property real row_h: 18
    readonly property real cursor_w: 8
    readonly property real cursor_h: root.row_h - 3
    readonly property int rows: Math.max(0, Math.ceil(area.height / root.row_h))

    readonly property color cursor_color: root.st ? root.st.accent_color : "white"
    readonly property color cover_color: root.st ? root.st.frame_color : "black"

    function clamp01(v) {
        return Math.max(0, Math.min(1, v));
    }

    // How far the `order`-th printed row has wiped in, 0 to 1.
    function wiped(order) {
        const start = order / Math.max(1, root.rows - 1) * root.stagger;
        return root.clamp01((root.progress - start) / root.row_span);
    }

    // Swaps a screen row and its print order: top first, bottom first when the panel rises.
    function flip(k) {
        return root.rises ? root.rows - 1 - k : k;
    }

    // The cursor's continuous place in print order: it crosses all the rows during the stagger.
    readonly property real head_order: root.clamp01(root.progress / root.stagger) * Math.max(0, root.rows - 1)
    readonly property int head_lo: Math.min(Math.max(0, root.rows - 1), Math.floor(root.head_order))
    readonly property int head_hi: Math.min(Math.max(0, root.rows - 1), root.head_lo + 1)
    readonly property real head_k: root.head_order - root.head_lo
    readonly property real head_x: area.width * (root.wiped(root.head_lo) + (root.wiped(root.head_hi) - root.wiped(root.head_lo)) * root.head_k)
    readonly property real head_y: (root.flip(root.head_lo) + (root.flip(root.head_hi) - root.flip(root.head_lo)) * root.head_k) * root.row_h
    readonly property real cursor_alpha: 1 - root.clamp01((root.progress - root.fade_start) / (1 - root.fade_start))

    // The host is a Loader that exists only while the effect plays, so these layers cost nothing at rest.
    Item {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset

        Item {
            id: print_layer
            anchors.fill: parent
            clip: true

            Repeater {
                model: root.rows
                Rectangle {
                    required property int index
                    readonly property real done: root.wiped(root.flip(index))
                    x: area.width * done
                    y: index * root.row_h
                    width: area.width - x
                    height: Math.min(root.row_h, area.height - y)
                    color: root.cover_color
                    visible: width > 0
                }
            }

            Rectangle {
                x: Math.max(0, Math.min(area.width - root.cursor_w, root.head_x))
                y: root.head_y + 1
                width: root.cursor_w
                height: root.cursor_h
                color: root.cursor_color
                opacity: root.cursor_alpha
                visible: root.rows > 0 && root.cursor_alpha > 0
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
            id: print_source
            anchors.fill: parent
            sourceItem: print_layer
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
            source: print_source
            maskEnabled: true
            maskSource: shape_source
            autoPaddingEnabled: false
        }
    }
}
