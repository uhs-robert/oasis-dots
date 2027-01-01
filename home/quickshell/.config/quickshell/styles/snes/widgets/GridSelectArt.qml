import QtQuick
import qs.theme

// SNES's grid_select_art: the row cursor at the label line of the picked tile, as the console views draw it beside the picked row. cursor_room moves the tile's content right to make space.
Item {
    id: root

    property var tile: null
    // A picker card is one of a full grid of rimmed windows, where a small hand and a recolored rim are easy to miss.
    readonly property bool card: !!root.tile && root.tile.kind === "entry"
    readonly property real cursor_room: Math.round(Style.px(root.card ? 16 : 10))

    Rectangle {
        visible: root.card
        anchors.fill: parent
        // SnesWindow's drop shadow and corner.
        anchors.rightMargin: 2
        anchors.bottomMargin: 2
        radius: 4
        color: "transparent"
        // This wide because under a light palette the accent is close in tone to the unpicked rims.
        border.width: 6
        border.color: Style.text_accent
    }

    Text {
        // The calendar day keeps its number in the corner, which the cursor would cover.
        visible: !root.tile || root.tile.kind !== "day"
        x: 1 + (root.tile ? root.tile.ring : 0) + Math.round(Style.px(3))
        y: (root.tile ? root.tile.ring : 0) + Math.round(Style.px(root.card ? 4 : 7))
        text: Style.row_cursor
        color: Style.text_accent
        font.family: Style.font_family
        font.pixelSize: Math.round(Style.px(root.card ? 14 : 8))
    }
}
