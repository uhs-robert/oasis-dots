import QtQuick
import QtQuick.Effects

// Modern's open effect: the content starts a little small, blurred and transparent, then settles to full size and
// sharpness on one ease-out curve. The picture is the frame's content view, drawn through a stock MultiEffect (Qt's
// own blur, no shader of ours). The frame's decor is not part of that picture, so it stays still throughout.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The host's per-corner radii of the area inside `inset`. The picture is the frame's content, which the frame
    // already clips, so this effect reads none of them.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // What draws the frame's content on screen; the host passes it in. The source is hidden while this effect runs.
    property Item source_item: null
    // Part of the host contract; the settle has no direction.
    property bool rises: false

    // easeOutCubic of the host's linear progress.
    readonly property real eased: 1 - Math.pow(1 - root.progress, 3)
    // The settle runs on the content rect inside `inset`, so it scales about that rect's centre and the content
    // stays put against the frame's decor. Where that rect lies in the content layer sets the crop.
    readonly property rect crop: root.source_item === null || area.width <= 0 ? Qt.rect(0, 0, 1, 1) : area.mapToItem(root.source_item, 0, 0, area.width, area.height)

    visible: root.source_item !== null

    Item {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset
    }

    ShaderEffectSource {
        id: picture
        sourceItem: root.source_item
        sourceRect: root.crop
        hideSource: true
        live: true
        // The blur reads this as its input; it is not drawn itself.
        visible: false
    }

    MultiEffect {
        anchors.fill: area
        source: picture
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: 32
        // 0.2 of blurMax is about 5 px at the start, none at the end.
        blur: Math.max(0, Math.min(1, 0.2 * (1 - root.eased)))
        opacity: Math.max(0, Math.min(1, root.eased))
        scale: 0.975 + 0.025 * root.eased
    }
}
