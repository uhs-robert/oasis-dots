import QtQuick
import qs.theme
import qs.ui.frames

// Goldeneye's grid_select_art: targeting brackets on the picked tile, top left and bottom right.
Item {
    id: root

    property var tile: null
    readonly property color ink: Style.text_accent

    Repeater {
        model: [[0, 0, 0], [0, 1, 0], [1, 1, 1], [1, 0, 1]]

        Rectangle {
            required property var modelData
            readonly property bool on_bottom: modelData[2] === 1
            readonly property bool upright: modelData[1] === 1

            x: on_bottom ? root.width - 3 - width : 3
            y: on_bottom ? root.height - 3 - height : 3
            width: upright ? 1 : 6
            height: upright ? 6 : 1
            color: root.ink
        }
    }
}
