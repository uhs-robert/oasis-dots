import QtQuick
import qs.theme

// GridTile's kind "block" for a style with no `block` art: a tinted box with an accent edge. A style that draws with
// hairlines keeps its ink outline and saves the accent for the picked block.
Item {
    id: root

    property var tile: null
    readonly property real lead_room: Math.round(Style.px(14))
    readonly property bool picked: root.tile ? root.tile.picked : false
    readonly property bool mark: root.tile ? root.tile.now_mark : false
    readonly property bool inked: Style.hairline.a > 0
    readonly property color accent: root.picked || !root.inked ? Style.text_accent : Style.hairline

    Rectangle {
        visible: root.mark
        anchors.fill: parent
        radius: Style.grid_square ? 0 : width / 2
        color: Style.pal.today
    }

    Rectangle {
        visible: !root.mark
        anchors.fill: parent
        color: !root.picked ? Qt.alpha(root.inked ? Style.text_fg : Style.text_accent, root.inked ? 0.04 : 0.14) : Style.selection_bg.a > 0 ? Style.selection_bg : Qt.alpha(Style.text_accent, 0.3)
        border.width: 1
        border.color: root.picked ? Style.text_accent : root.inked ? Style.hairline : Qt.alpha(Style.text_accent, 0.45)

        Rectangle {
            width: 3
            height: parent.height
            color: root.accent
        }
    }
}
