import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../FrameOutline.js" as Frame

// The area an open effect paints in, clipped to the frame's outline. The caller's children land in a clipped layer.
// With any rounded or cut corner a MultiEffect masks that layer to the outline, so nothing paints outside the frame's
// real shape. A plain rectangle draws the layer directly and costs no extra pass.
Item {
    id: root

    // The frame's fill outline in this item's coordinates, a closed [[x, y], ...] loop (OpenFx `frame_outline`); empty or a plain box masks nothing.
    property var outline: []

    default property alias content: layer.data

    readonly property bool masked: !Frame.is_box(root.outline)

    Item {
        id: layer
        anchors.fill: parent
        clip: true
    }

    Item {
        id: shape
        anchors.fill: parent

        Shape {
            anchors.fill: parent
            visible: root.masked
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillColor: "white"
                PathPolyline { path: root.masked ? root.outline.map(p => Qt.point(p[0], p[1])) : [] }
            }
        }
    }

    // hideSource keeps drawing the hidden item into the texture; an item set `visible: false` itself is not
    // drawn at all, and the mask came out empty.
    ShaderEffectSource {
        id: layer_source
        anchors.fill: parent
        sourceItem: layer
        hideSource: root.masked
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
        visible: root.masked
        source: layer_source
        maskEnabled: true
        maskSource: shape_source
        autoPaddingEnabled: false
    }
}
