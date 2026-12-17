import QtQuick
import qs.theme

// A Mario ? block: orange with corner rivets and a ?, brown once hit, or an empty outline.
Rectangle {
    id: root

    // "q", "hit" or "empty".
    property string kind: "q"
    property bool show_mark: true
    // The colour a special workspace wears in place of the state colours; transparent for a normal one.
    property color tone: "transparent"
    readonly property color face: root.tone.a > 0 ? root.tone : Theme.bright_yellow
    readonly property color brown: Qt.tint(Theme.bg_surface, Qt.alpha(root.face, 0.4))

    color: root.kind === "q" ? root.face : root.kind === "hit" ? root.brown : "transparent"
    border.width: 1
    border.color: root.kind === "empty" ? Theme.bg_surface : root.kind === "hit" && root.tone.a > 0 ? root.tone : Theme.bg_crust

    Repeater {
        model: root.kind === "empty" ? [] : [[0, 0], [1, 0], [0, 1], [1, 1]]

        Rectangle {
            required property var modelData
            readonly property int dot: root.height >= 16 ? 2 : 1
            x: modelData[0] ? root.width - 2 - dot : 2
            y: modelData[1] ? root.height - 2 - dot : 2
            width: dot
            height: dot
            color: Theme.bg_crust
        }
    }

    Text {
        visible: root.show_mark && root.kind === "q"
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: 1
        text: "?"
        color: Theme.bg_crust
        font.family: "Press Start 2P"
        font.pixelSize: 8
    }
}
