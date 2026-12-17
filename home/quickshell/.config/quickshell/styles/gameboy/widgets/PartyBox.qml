import QtQuick
import qs.theme

// A Pokemon party row: shade 0 box in a hard-cornered 1px double border, lit in shade 3 when selected.
Rectangle {
    id: root

    property bool selected: false
    // The colour a special workspace wears in place of the state colours; transparent for a normal one.
    property color mark: "transparent"

    color: Style.pixel_shades[0]
    border.width: 1
    border.color: root.mark.a > 0 ? root.mark : root.selected ? Style.pixel_shades[3] : Style.pixel_shades[1]
    antialiasing: false

    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        color: "transparent"
        border.width: 1
        border.color: root.mark.a > 0 ? root.mark : root.selected ? Style.pixel_shades[3] : Style.pixel_shades[2]
        antialiasing: false
    }
}
