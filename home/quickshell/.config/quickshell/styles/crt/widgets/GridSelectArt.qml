import QtQuick
import qs.theme

// CRT's grid_select_art: the row cursor ahead of the picked tile's label. cursor_room moves the tile's content right to make space for it.
Item {
    id: root

    property var tile: null
    // The week strip's cell has its weekday where the cursor would go; its fill and line mark the choice.
    readonly property bool hidden: root.tile !== null && root.tile.week_strip
    readonly property bool on_block: root.tile !== null && root.tile.kind === "block"
    readonly property real cursor_room: root.hidden ? 0 : Math.round(Style.px(14))

    Text {
        visible: !root.hidden
        x: Math.round(Style.px(8)) + (root.tile ? root.tile.ring : 0)
        y: root.on_block ? Math.round((root.tile.line_band - height) / 2) : Math.round(Style.px(8))
        text: Style.row_cursor
        textFormat: Text.PlainText
        color: Style.text_accent
        font.family: Style.grid_label_font
        font.pixelSize: Style.fs(-2)
    }
}
