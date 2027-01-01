import QtQuick
import qs.theme

// Gameboy's grid_select_art: the party cursor at the picked tile's left edge. A tile marked by its outline alone has the
// outline's cut corner where the cursor sits, so there it is double size, halfway down and given room of its own.
Item {
    id: root

    property var tile: null
    readonly property bool outlined: !!root.tile && root.tile.outline_only
    readonly property real cursor_room: root.outlined ? 8 : 0

    PartyCursor {
        x: root.outlined ? 4 : 3
        y: root.outlined ? Math.round((root.height - height) / 2) : 3
        pixel: root.outlined ? 2 : 1
    }
}
