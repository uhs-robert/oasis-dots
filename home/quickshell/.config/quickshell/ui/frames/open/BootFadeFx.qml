import QtQuick

// PS1's open effect: the panel content comes up from black in five posterized steps, the colour depth and the
// brightness rising together. The picture is the frame's content layer, drawn through posterize.frag over the frame
// colour. The last step is the plain content, so the effect draws nothing there.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The frame's content layer; the host passes it in.
    property Item source_item: null

    // Per step: colour levels per channel (0 is the full depth) and brightness. Each step lasts a fifth of the run.
    readonly property var depths: [2, 3, 4, 8, 0]
    readonly property var brightness: [0.35, 0.55, 0.75, 0.9, 1]
    readonly property int step: Math.min(Math.floor(root.progress * root.depths.length), root.depths.length - 1)

    visible: root.step < root.depths.length - 1 && root.source_item !== null

    ShaderEffectSource {
        id: picture
        sourceItem: root.source_item
        hideSource: false
        live: true
        // The content layer fills the whole frame and this item sits inside the frame border, so the picture is
        // cut to this item's own rectangle in the layer's coordinates, or it would scale and shift.
        sourceRect: {
            root.parent.x;
            root.parent.y;
            const origin = root.source_item ? root.mapToItem(root.source_item, 0, 0) : Qt.point(0, 0);
            return Qt.rect(origin.x, origin.y, root.width, root.height);
        }
    }

    ShaderEffect {
        anchors.fill: parent
        property variant source: picture
        property real levels: root.depths[root.step]
        property real bright: root.brightness[root.step]
        property color base: root.st.frame_color
        fragmentShader: Qt.resolvedUrl("posterize.frag.qsb")
    }
}
