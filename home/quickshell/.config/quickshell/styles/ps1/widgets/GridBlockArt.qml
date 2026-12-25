import QtQuick
import qs.theme

// PS1's grid_tile_art for a timeline block: a memory card block, lit when picked, with a small square per quarter hour.
Item {
    id: root

    property var tile: null
    readonly property bool picked: root.tile ? root.tile.picked : false
    readonly property bool mark: root.tile ? root.tile.now_mark : false
    readonly property int count: root.tile && root.tile.width >= Math.round(Style.px(200)) ? Math.min(8, root.tile.quarters) : 0
    readonly property real lead_room: Math.round(Style.px(8))
    readonly property real trail_room: root.count > 0 ? marks.width + Math.round(Style.px(12)) : 0

    Rectangle {
        visible: root.mark
        anchors.fill: parent
        anchors.margins: 1
        rotation: 45
        color: Style.pal.today
    }

    MemBlock {
        visible: !root.mark
        anchors.fill: parent
        lit: root.picked
    }

    Row {
        id: marks
        anchors.right: parent.right
        anchors.rightMargin: Math.round(Style.px(8))
        y: Math.round(((root.tile ? root.tile.line_band : 0) - height) / 2)
        spacing: 2

        Repeater {
            model: root.count

            Rectangle {
                width: Math.round(Style.px(6))
                height: width
                color: "transparent"
                border.width: 1
                border.color: root.picked ? Theme.theme_primary_light : Style.text_muted
            }
        }
    }
}
