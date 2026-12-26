import QtQuick
import qs.theme
import "Visor.js" as Visor

// A key cap. On the cursor's sand plate it is drawn in ink, on a destructive control in red.
Rectangle {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property var colors: Visor.colors(root.st.pal)
    readonly property real u: Visor.unit(root.st.font_size)

    property string key: ""
    property bool on_cursor: false
    property bool danger: false

    implicitWidth: Math.max(Math.round(17 * root.u), label.implicitWidth + Math.round(9 * root.u))
    implicitHeight: Math.max(Math.round(18 * root.u), label.implicitHeight + 2)
    radius: 3
    color: root.on_cursor ? "transparent" : root.colors.ink
    border.width: 1
    border.color: root.on_cursor ? root.colors.ink : root.danger ? root.colors.red : root.colors.mid

    VisorText {
        id: label
        anchors.centerIn: parent
        size: 12.5
        tone: root.on_cursor ? "ink" : root.danger ? "red" : "text"
        text: root.key
    }
}
