import QtQuick

// Oasis's open effect, a heat shimmer: the panel content rides one slow sideways wave that relaxes to still while it
// fades up, and a faint sand glow sinks off the far end (shimmer.frag). The picture is the frame's content view, cropped
// to the area inside `inset`; strips the wave pushes out of it are left empty. One shader pass and one gradient, no clock of its own.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The host's per-corner radii of the area inside `inset`. The picture is the frame's own content, which the frame
    // already clips, so only the glow reads them, to stay inside a rounded corner.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // What draws the frame's content on screen; the host passes it in. The source is hidden while this effect runs.
    property Item source_item: null
    // The panel grows upward from a bottom bar, so the glow gathers at the top, the end away from the bar.
    property bool rises: false

    // Squared ease: the wave is at full swing at progress 0 and exactly still at 1.
    readonly property real calm: (1 - root.progress) * (1 - root.progress)
    readonly property color glow_color: root.st && root.st.text_accent !== undefined ? root.st.text_accent : "#F0DC82"
    readonly property real glow_alpha: 0.12 * root.calm
    // Where the area inside `inset` lies in the content layer, so the crop lines up with the settled picture.
    readonly property rect crop: root.source_item === null || area.width <= 0 ? Qt.rect(0, 0, 1, 1) : area.mapToItem(root.source_item, 0, 0, area.width, area.height)

    visible: root.source_item !== null

    // The host is a Loader that exists only while the effect plays.
    Item {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset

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
            property real amp: 2.5 * root.calm
            // 280 ms at 0.007 rad per ms in the mock.
            property real phase: root.progress * 1.96
            property real alpha: Math.min(1, 0.2 + root.progress * 1.2)
            property size size: Qt.size(Math.max(1, width), Math.max(1, height))
            fragmentShader: Qt.resolvedUrl("shimmer.frag.qsb")
        }

        Rectangle {
            anchors.fill: parent
            topLeftRadius: root.top_left_radius
            topRightRadius: root.top_right_radius
            bottomLeftRadius: root.bottom_left_radius
            bottomRightRadius: root.bottom_right_radius
            gradient: Gradient {
                // Full at the far end, gone 65 percent of the way along.
                GradientStop { position: 0; color: root.rises ? Qt.alpha(root.glow_color, root.glow_alpha) : Qt.alpha(root.glow_color, 0) }
                GradientStop { position: root.rises ? 0.65 : 0.35; color: Qt.alpha(root.glow_color, 0) }
                GradientStop { position: 1; color: root.rises ? Qt.alpha(root.glow_color, 0) : Qt.alpha(root.glow_color, root.glow_alpha) }
            }
        }
    }
}
