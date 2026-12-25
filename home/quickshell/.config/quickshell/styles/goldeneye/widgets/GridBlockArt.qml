import QtQuick
import qs.theme

// Goldeneye's grid_tile_art for a timeline block: a plate edged in the bezel colour of its place on the rail (warm at
// the top, cold at the foot), with a slanted segment per quarter hour.
Item {
    id: root

    property var tile: null
    readonly property bool picked: root.tile ? root.tile.picked : false
    readonly property bool mark: root.tile ? root.tile.now_mark : false
    readonly property int count: root.tile && root.tile.width >= Math.round(Style.px(200)) ? Math.min(8, root.tile.quarters) : 0
    readonly property color tone: StyleArt.bezel_heat(0.5 + 0.49 * Math.max(0, Math.min(1, root.tile ? root.tile.day_fraction : 0)))
    readonly property real lead_room: Math.round(Style.px(11))
    readonly property real trail_room: root.count > 0 ? strip.width + Math.round(Style.px(14)) : 0

    Rectangle {
        visible: root.mark
        anchors.fill: parent
        color: Style.pal.today
    }

    Rectangle {
        visible: !root.mark
        anchors.fill: parent
        color: root.picked ? Style.selection_bg : Qt.alpha(root.tone, 0.12)
        border.width: 1
        border.color: root.picked ? Style.text_accent : Qt.alpha(root.tone, 0.55)

        Rectangle {
            x: 1
            y: 1
            width: 3
            height: parent.height - 2
            color: root.tone
        }
    }

    SegmentStrip {
        id: strip
        visible: root.count > 0
        anchors.right: parent.right
        anchors.rightMargin: Math.round(Style.px(10))
        y: Math.round(((root.tile ? root.tile.line_band : 0) - seg_height) / 2)
        count: root.count
        value: 1
        seg_width: 4
        seg_height: 8
    }
}
