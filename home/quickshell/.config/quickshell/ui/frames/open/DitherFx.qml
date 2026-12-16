import QtQuick

// PS1's open effect: the panel content is revealed through a 4 by 4 ordered (Bayer) dither, 3 px cells, the threshold
// rising from nothing to full so the face resolves from a sparse stipple to solid. The picture is the frame's content
// view, cropped to this effect's rectangle. Uncovered cells are transparent, so the frame's own decor stays visible throughout.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The host's per-corner radii of the area inside `inset`. The dither shows only the frame's own content, which the
    // frame already clips, so it reads none of them.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // What draws the frame's content on screen; the host passes it in. The source is hidden while this effect runs, which
    // is what keeps the uncovered cells empty.
    property Item source_item: null
    // Part of the host contract: the panel grows upward from a bottom bar. Only a directional effect reads it.
    property bool rises: false
    // Part of the host contract (an octagon frame's corner cut and square corners); this effect does not read them.
    property real cut: 0
    property var square: null

    // 16 Bayer ranks, so the threshold runs 0 to 17 and the last cells fill in just before the run ends.
    readonly property real level: root.progress * 17
    // Where this rectangle lies in the content layer, so the crop and the dither grid line up with the settled picture.
    readonly property rect crop: root.source_item === null || root.width <= 0 ? Qt.rect(0, 0, 1, 1) : root.mapToItem(root.source_item, 0, 0, root.width, root.height)

    visible: root.source_item !== null

    ShaderEffectSource {
        id: picture
        sourceItem: root.source_item
        sourceRect: root.crop
        hideSource: true
        live: true
    }

    ShaderEffect {
        anchors.fill: parent
        property variant source: picture
        property real level: root.level
        property real cell: 3
        property size size: Qt.size(width, height)
        fragmentShader: Qt.resolvedUrl("dither.frag.qsb")
    }
}
