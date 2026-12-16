import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../PanelCuts.js" as Cuts

// The area an open effect paints in, clipped to the frame's corners. The caller's children land in a clipped layer.
// With any rounded or cut corner a MultiEffect masks that layer to the corner shape (the octagon for a cut), so
// nothing paints a rounded outside corner. With square corners the layer draws directly and costs no extra pass.
Item {
    id: root

    // The corner radii of this area; the content is masked to them.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // An octagon frame's corner cut (negative when the inset is deeper than the cut) and the corners that stay square (PanelCuts.js).
    property real cut: 0
    property var square: Cuts.none

    default property alias content: layer.data

    readonly property bool cut_on: root.cut > 0
    readonly property bool rounded: root.cut_on || root.top_left_radius > 0 || root.top_right_radius > 0 || root.bottom_left_radius > 0 || root.bottom_right_radius > 0

    Item {
        id: layer
        anchors.fill: parent
        clip: true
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
        id: layer_source
        anchors.fill: parent
        sourceItem: layer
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
        source: layer_source
        maskEnabled: true
        maskSource: shape_source
        autoPaddingEnabled: false
    }
}
