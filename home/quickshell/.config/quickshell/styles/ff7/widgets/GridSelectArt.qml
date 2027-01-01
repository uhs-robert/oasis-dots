import QtQuick
import qs.theme
import qs.ui.menu

// FF7's grid_select_art: the pointing hand at the picked tile's left edge. A timeline block holds its materia there, so
// the hand points at it from outside. A picker's card or row is one of many, where a small hand is easy to miss, so
// it takes a full size hand and a thick accent outline.
Item {
    id: root

    property var tile: null
    readonly property bool card: !!root.tile && root.tile.kind === "entry"
    readonly property real cursor_room: root.card ? 14 : 0

    // Over the tile's inner ring, which would otherwise cross the hand.
    z: root.card ? 1 : 0

    Rectangle {
        visible: root.card
        anchors.fill: parent
        radius: root.tile ? root.tile.radius : 0
        color: "transparent"
        border.width: 4
        border.color: Style.text_accent
    }

    HandCursor {
        x: root.tile && root.tile.kind === "block" ? -width - 1 : -2
        anchors.verticalCenter: parent.verticalCenter
        width: root.card ? 22 : 12
        height: root.card ? 14 : 8
    }
}
