import QtQuick
import qs.theme
import qs.ui.gauges
import "Visor.js" as Visor

// A segmented level, `value` 0 to 1. `mark` (0 to 1) stands a red limit mark across it, and `arrows` puts an arrowhead
// past each end, for the cursor row of a level h/l change.
Item {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property var colors: Visor.colors(root.st.pal)
    readonly property real u: Visor.unit(root.st.font_size)

    property real value: 0
    property int cells: 14
    property bool hot: false
    property real mark: -1
    property bool arrows: false
    // On the cursor's plate the cells are drawn in ink.
    property bool on_cursor: false

    readonly property color lit_color: root.on_cursor ? root.colors.ink : root.hot ? root.colors.red : root.colors.mid

    implicitHeight: 10 * root.u

    SegBar {
        anchors.fill: parent
        count: root.cells
        gap: 2 * root.u
        last_lit: Math.round(root.value * root.cells) - 1
        on_color: root.lit_color
        off_color: root.on_cursor ? root.colors.cursor_soft : root.colors.unlit
    }

    Rectangle {
        visible: root.mark >= 0
        x: root.width * root.mark - root.u
        y: -5 * root.u
        width: 2.5 * root.u
        height: root.height + 10 * root.u
        color: root.colors.red
    }

    Repeater {
        model: root.arrows ? [-1, 1] : []

        VisorText {
            required property int modelData
            x: modelData < 0 ? -width - 3 * root.u : root.width + 3 * root.u
            anchors.verticalCenter: parent.verticalCenter
            size: 10
            text: modelData < 0 ? "\u25C0" : "\u25B6"
            color: root.lit_color
        }
    }
}
