import QtQuick

// PS1's open effect: the panel content is revealed through a 4 by 4 ordered (Bayer) dither, 3 px cells, the threshold
// rising from nothing to full so the face resolves from a sparse stipple to solid. The picture is the frame's content
// layer, cropped to this effect's rectangle, over the frame colour; the frame's own decor stays visible throughout.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The frame's content layer; the host passes it in.
    property Item source_item: null

    // 16 Bayer ranks, so the threshold runs 0 to 17 and the last cells fill in just before the run ends.
    readonly property real level: root.progress * 17
    // Where this rectangle lies in the content layer, so the crop and the dither grid line up with the settled picture.
    readonly property rect crop: root.source_item === null || root.width <= 0 ? Qt.rect(0, 0, 1, 1) : root.mapToItem(root.source_item, 0, 0, root.width, root.height)

    visible: root.source_item !== null

    ShaderEffectSource {
        id: picture
        sourceItem: root.source_item
        sourceRect: root.crop
        hideSource: false
        live: true
    }

    ShaderEffect {
        anchors.fill: parent
        property variant source: picture
        property real level: root.level
        property real cell: 3
        property size size: Qt.size(width, height)
        property color base: root.st.frame_color
        fragmentShader: Qt.resolvedUrl("dither.frag.qsb")
    }
}
