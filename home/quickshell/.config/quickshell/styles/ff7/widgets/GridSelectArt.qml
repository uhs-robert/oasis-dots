import QtQuick
import qs.theme
import qs.ui.menu

// FF7's grid_select_art: the pointing hand at the picked tile's left edge. A timeline block holds its materia there, so
// the hand points at it from outside.
Item {
    property var tile: null

    HandCursor {
        x: parent.tile && parent.tile.kind === "block" ? -width - 1 : -2
        anchors.verticalCenter: parent.verticalCenter
        width: 12
        height: 8
    }
}
