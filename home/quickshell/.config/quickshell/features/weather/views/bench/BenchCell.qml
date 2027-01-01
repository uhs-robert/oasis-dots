import QtQuick
import qs.theme

// A 1px outlined readout box; `selected` is the cursor's outline and wash. Tokens only, so a borrowing style recolors it.
Rectangle {
    id: root

    property bool selected: false

    color: root.selected ? Style.selection_bg : "transparent"
    radius: Style.radius(3)
    border.width: 1
    border.color: root.selected ? Style.caret_color : Style.frame_border_color
}
