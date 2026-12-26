import QtQuick
import qs.theme
import "Visor.js" as Visor

// The state lamp of a toggle: filled when on, hollow when off.
Rectangle {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property var colors: Visor.colors(root.st.pal)

    property bool on: false
    property color lit_color: root.colors.text

    implicitWidth: Math.round(7 * Visor.unit(root.st.font_size))
    implicitHeight: implicitWidth
    color: root.on ? root.lit_color : "transparent"
    border.width: root.on ? 0 : 1.2
    border.color: root.colors.soft
}
