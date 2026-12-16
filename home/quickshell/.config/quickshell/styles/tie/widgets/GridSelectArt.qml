import QtQuick
import qs.theme
import qs.ui.frames

// Tie's grid_select_art: lock-colored brackets at the four corners of the picked tile.
CornerBrackets {
    property var tile: null

    anchors.fill: parent
    color: Style.selection_brackets.a > 0 ? Style.selection_brackets : Theme.theme_label
    arm: 9
    thickness: 1.5
    all_corners: true
    inset: -1
}
