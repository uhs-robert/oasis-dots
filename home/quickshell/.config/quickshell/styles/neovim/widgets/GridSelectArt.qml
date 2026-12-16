import QtQuick
import qs.theme

// Neovim's grid_select_art: the cursor line's bar down the picked tile's left edge.
Item {
    property var tile: null

    Rectangle {
        width: 3
        height: parent.height
        color: Theme.theme_primary
    }
}
