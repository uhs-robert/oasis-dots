import QtQuick
import qs.theme

// CRT's grid_select_art: the row cursor ahead of the picked tile's label. cursor_room moves the tile's content right to make space for it.
Item {
    id: root

    property var tile: null
    readonly property real cursor_room: Math.round(Style.px(14))

    Text {
        x: Math.round(Style.px(8)) + (root.tile ? root.tile.ring : 0)
        y: Math.round(Style.px(8))
        text: Style.row_cursor
        textFormat: Text.PlainText
        color: Style.text_accent
        font.family: Style.grid_label_font
        font.pixelSize: Style.fs(-2)
    }
}
