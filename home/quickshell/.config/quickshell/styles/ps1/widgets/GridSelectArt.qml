import QtQuick
import qs.theme

// PS1's grid_select_art: the diamond cursor at the label line of the picked tile, as the console views draw it beside the picked row. cursor_room moves the tile's content right to make space.
Item {
    id: root

    property var tile: null
    readonly property real cursor_room: Math.round(Style.px(10))

    // The mock draws the diamond as a solid 7 px square turned 45 degrees in the style's caret color, which a font glyph does not reach at this size.
    Rectangle {
        visible: !root.tile || root.tile.kind !== "day"
        x: (root.tile ? root.tile.ring : 0) + Math.round(Style.px(4))
        y: (root.tile ? root.tile.ring : 0) + Math.round(Style.px(9))
        width: Math.round(Style.px(7))
        height: width
        rotation: 45
        color: Style.caret_color
    }
}
