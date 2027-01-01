import QtQuick
import qs.theme

// The tint over an AnimatedCell's art under the pointer, for a workspace that no monitor shows. Lay it over the art and
// under the icons.
Rectangle {
    id: root

    required property Item cell

    color: Theme.fg_core
    opacity: root.cell.hovered && !root.cell.active ? 0.1 : 0

    Behavior on opacity {
        enabled: root.visible
        NumberAnimation { duration: 150 }
    }
}
