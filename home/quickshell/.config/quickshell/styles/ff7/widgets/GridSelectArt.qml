import QtQuick
import qs.theme
import qs.ui.menu

// FF7's grid_select_art: the pointing hand at the picked tile's left edge.
Item {
    property var tile: null

    HandCursor {
        x: -2
        anchors.verticalCenter: parent.verticalCenter
        width: 12
        height: 8
    }
}
