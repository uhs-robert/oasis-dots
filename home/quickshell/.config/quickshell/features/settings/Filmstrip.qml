import QtQuick
import qs.core
import "WallpaperStrip.js" as Strip

// A horizontal strip that keeps the cursor's cell in the middle, for the Wallpaper and Style pickers. The caller gives
// the model and a delegate `cell_width` wide.
ListView {
    id: root

    property int cursor: 0
    property real cell_width: 0

    orientation: ListView.Horizontal
    clip: true
    interactive: false
    // The margins give the first and last cell room to reach the middle.
    leftMargin: Math.max(0, (root.width - root.cell_width) / 2)
    rightMargin: root.leftMargin
    contentX: Strip.centre_x(root.cursor, root.cell_width, root.width)

    // Animates only on AC power and while shown (README: nothing animates on battery or hidden).
    Behavior on contentX {
        enabled: PowerSource.on_ac && root.visible
        NumberAnimation {
            duration: 120
            easing.type: Easing.OutCubic
        }
    }
}
