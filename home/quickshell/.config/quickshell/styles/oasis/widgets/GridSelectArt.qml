import QtQuick
import qs.theme

// Oasis's grid_select_art: the 3px sand bar down the picked tile's left edge.
Item {
    property var tile: null

    Rectangle {
        width: 3
        height: parent.height
        color: Style.text_accent
    }
}
