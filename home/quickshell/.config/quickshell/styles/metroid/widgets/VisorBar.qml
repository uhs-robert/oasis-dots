import QtQuick
import qs.theme
import qs.ui.gauges
import "Visor.js" as Visor

// A segmented level, `value` 0 to 1. `mark` (0 to 1) stands a red limit mark across it.
Item {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property var colors: Visor.colors(root.st.pal)
    readonly property real u: Visor.unit(root.st.font_size)

    property real value: 0
    property int cells: 14
    property bool hot: false
    property real mark: -1

    implicitHeight: 10 * root.u

    SegBar {
        anchors.fill: parent
        count: root.cells
        gap: 2 * root.u
        last_lit: Math.round(root.value * root.cells) - 1
        on_color: root.hot ? root.colors.red : root.colors.mid
        off_color: root.colors.unlit
    }

    Rectangle {
        visible: root.mark >= 0
        x: root.width * root.mark - root.u
        y: -5 * root.u
        width: 2.5 * root.u
        height: root.height + 10 * root.u
        color: root.colors.red
    }
}
