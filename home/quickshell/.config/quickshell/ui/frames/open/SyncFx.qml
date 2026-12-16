import QtQuick

// CRT's rolling sync: one bar, a fifth of the body tall, rolls from above the top to below the bottom like a vertical-hold
// roll. The picture is settled behind the bar, dark ahead of it, and inside it torn sideways in 3 px strips and over-bright
// (sync.frag). A thin light line rides the bar's trailing edge, the one the settled picture follows. One shader pass and one Rectangle, no clock of its own.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The host's per-corner radii of the area inside `inset`, which is where the roll and the line stay. The picture is the frame's own content, which the frame
    // already clips, so only the line reads them, to stop short of a rounded corner.
    property real top_left_radius: 0
    property real top_right_radius: 0
    property real bottom_left_radius: 0
    property real bottom_right_radius: 0
    // What draws the frame's content on screen; the host passes it in. The source is hidden while this effect runs.
    property Item source_item: null
    // The panel grows upward from a bottom bar, so the bar rolls up.
    property bool rises: false

    // At least 1, so no division by the size meets zero before the host lays this out.
    readonly property real span: Math.max(1, area.height)
    readonly property real bar_h: Math.max(60, root.span * 0.2)
    // Linear: the bar's top edge runs from one bar above the body at progress 0 to the body's bottom at progress 1, where
    // everything behind it is settled and nothing is left drawn.
    readonly property real bar_y: -root.bar_h + (root.span + root.bar_h) * root.progress
    readonly property real line_height: 2
    readonly property color line_color: !root.st ? "white" : root.st.shade_2.a > 0 ? root.st.shade_2 : root.st.accent_color
    // Where the area inside `inset` lies in the content layer, so the crop lines up with the settled picture.
    readonly property rect crop: root.source_item === null || area.width <= 0 ? Qt.rect(0, 0, 1, 1) : area.mapToItem(root.source_item, 0, 0, area.width, area.height)

    visible: root.source_item !== null

    // How far a corner of radius r cuts in at distance d from its edge.
    function chord(r, d) {
        return d >= r ? 0 : r - Math.sqrt(r * r - (r - d) * (r - d));
    }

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
            property real bar_y: root.bar_y
            property real bar_h: root.bar_h
            // The tear eases off as the bar nears the bottom.
            property real amp: 16 * (1 - root.progress * 0.5)
            property real phase: root.progress * 15
            property real flip: root.rises ? 1 : 0
            property size size: Qt.size(Math.max(1, width), root.span)
            fragmentShader: Qt.resolvedUrl("sync.frag.qsb")
        }

        Item {
            anchors.fill: parent
            clip: true

            Rectangle {
                readonly property real line_top: root.rises ? root.span - root.bar_y - root.line_height : root.bar_y
                // Clamped: while the line is outside the body, chord() takes a root that a negative distance makes NaN.
                readonly property real mid: Math.max(0, Math.min(root.span, line_top + root.line_height / 2))
                readonly property real left_cut: Math.max(root.chord(root.top_left_radius, mid), root.chord(root.bottom_left_radius, root.span - mid))
                readonly property real right_cut: Math.max(root.chord(root.top_right_radius, mid), root.chord(root.bottom_right_radius, root.span - mid))
                x: left_cut
                y: line_top
                width: Math.max(0, parent.width - left_cut - right_cut)
                height: root.line_height
                color: Qt.alpha(root.line_color, 0.55)
                // The line is part of the roll only while it moves; the ends hold nothing.
                visible: root.progress > 0 && root.progress < 1
            }
        }
    }
}
