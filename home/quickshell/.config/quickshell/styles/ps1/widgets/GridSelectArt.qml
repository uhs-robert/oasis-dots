import QtQuick
import qs.theme

// PS1's grid_select_art: the diamond cursor at the label line of the picked tile, as the console views draw it beside the picked row. cursor_room moves the tile's content right to make space.
Item {
    id: root

    property var tile: null
    readonly property real cursor_room: Math.round(Style.px(10))
    // A picker card is one of a full grid, where the panel's own thin rim and the diamond are easy to miss.
    readonly property bool card: !!root.tile && root.tile.kind === "entry"

    Rectangle {
        visible: root.card
        anchors.fill: parent
        // BiosPanel's corner.
        radius: 6
        color: "transparent"
        border.width: Math.round(Style.px(3))
        // Toward the strong foreground, which is further from the panel than the accent under light and dark palettes alike.
        border.color: Qt.tint(Theme.theme_primary_light, Qt.alpha(Theme.fg_strong, 0.6))
    }

    // The mock draws the diamond as a solid 7 px square turned 45 degrees in the style's caret color, which a font glyph does not reach at this size.
    Rectangle {
        visible: !root.tile || root.tile.kind !== "day"
        x: (root.tile ? root.tile.ring : 0) + Math.round(Style.px(root.card ? 6 : 4))
        y: (root.tile ? root.tile.ring : 0) + Math.round(Style.px(9))
        width: Math.round(Style.px(7))
        height: width
        rotation: 45
        color: Style.caret_color
    }
}
