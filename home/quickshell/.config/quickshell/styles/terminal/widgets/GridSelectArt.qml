import QtQuick
import qs.theme

// Terminal's grid_select_art: the ">" cursor at the picked tile's top-left. cursor_room moves the tile's content right to make space for it.
Item {
    id: root

    property var tile: null
    // A day cell sets its number at the top-left itself and cannot move it, so the cursor goes to the top-right there and takes no room.
    readonly property bool on_day: root.tile !== null && root.tile.kind === "day"
    // The week strip's cell has its weekday and number in both top corners; its fill and line mark the choice.
    readonly property bool hidden: root.tile !== null && root.tile.week_strip
    readonly property bool on_block: root.tile !== null && root.tile.kind === "block"
    readonly property real cursor_room: root.on_day ? 0 : Math.round(Style.px(14))

    Text {
        visible: !root.hidden
        x: root.on_day ? root.width - width - Math.round(Style.px(6)) - root.tile.ring : Math.round(Style.px(8)) + (root.tile ? root.tile.ring : 0)
        y: root.on_block ? Math.round((root.tile.line_band - height) / 2) : Math.round(Style.px(8))
        text: ">"
        textFormat: Text.PlainText
        color: Style.text_accent
        font.family: Style.grid_label_font
        font.pixelSize: Style.fs(-2)
        font.bold: true
    }
}
