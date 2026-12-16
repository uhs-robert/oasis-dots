import QtQuick
import qs.theme

// Gameboy's grid_select_art: the party cursor at the picked tile's left edge.
Item {
    property var tile: null

    PartyCursor {
        x: 3
        y: 3
    }
}
