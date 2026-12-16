import QtQuick
import qs.core
import qs.theme
import qs.ui.frames

// Metroid's grid_select_art: the yellow selection bar down the left edge and scan brackets on the picked tile. The brackets close in
// (ScanLock) only on AC power and while the tile shows; otherwise the same brackets stand still.
Item {
    id: root

    property var tile: null

    Rectangle {
        width: 2
        height: parent.height
        color: Style.text_accent
    }

    Loader {
        anchors.fill: parent
        active: root.visible && PowerSource.on_ac
        sourceComponent: ScanLock {
            shown: true
        }
    }

    CornerBrackets {
        anchors.fill: parent
        visible: !(root.visible && PowerSource.on_ac)
        color: Theme.theme_primary
        arm: 9
        thickness: 1.5
        all_corners: true
        inset: 0
    }
}
