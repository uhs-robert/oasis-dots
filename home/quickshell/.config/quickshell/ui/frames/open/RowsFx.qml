import QtQuick

// A cover in the frame colour that shrinks away behind a bright cursor bar, so the content appears under a sweeping
// bar. It runs the way the panel opens: down from a top bar, up for a panel that rises from a bottom bar. The bar sits
// inside the cover on its moving edge. Two Rectangles, no shader.
Item {
    id: root

    property real progress: 0
    property var st
    property real inset: 0
    // The frame's outline in the area inside `inset` (OpenFx); the cover and the bar stay inside it.
    property var frame_outline: []
    // Part of the host contract; the cover is a plain fill and reads no picture.
    property Item source_item: null
    // The panel grows upward from a bottom bar, so the cover keeps the top and the bar travels up.
    property bool rises: false

    // OutCubic of the host's linear progress: fast start, soft landing.
    readonly property real eased: 1 - Math.pow(1 - root.progress, 3)
    readonly property real bar_height: 4
    // How much of the area the cover still hides.
    readonly property real cover_height: area.height * (1 - root.eased)
    readonly property color bar_color: root.st ? root.st.text_strong : "white"
    readonly property color cover_color: root.st ? root.st.frame_color : "black"

    // The host is a Loader that exists only while the effect plays, so these layers cost nothing at rest.
    CornerMask {
        id: area
        anchors.fill: parent
        anchors.margins: root.inset
        outline: root.frame_outline

        Rectangle {
            y: root.rises ? 0 : area.height - root.cover_height
            width: parent.width
            height: root.cover_height
            color: root.cover_color
        }

        Rectangle {
            readonly property real top_y: root.rises ? root.cover_height - root.bar_height : area.height - root.cover_height
            y: top_y
            width: parent.width
            height: root.bar_height
            color: root.bar_color
            // The bar is part of the sweep only while the cover is still shrinking.
            visible: root.progress < 1
        }
    }
}
