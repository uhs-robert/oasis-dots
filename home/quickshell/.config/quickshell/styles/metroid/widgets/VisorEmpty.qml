import QtQuick
import qs.theme
import qs.ui.frames
import "Visor.js" as Visor

// The empty state, in the place of a list: one centred line between four corner marks, an optional hint naming the key
// that helps, and red for a failure.
Item {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property var colors: Visor.colors(root.st.pal)
    readonly property real u: Visor.unit(root.st.font_size)

    property string text: ""
    property string hint: ""
    property bool failed: false

    implicitHeight: Math.max(72 * root.u, lines.implicitHeight + 24 * root.u)

    CornerBrackets {
        anchors.fill: parent
        color: root.failed ? root.colors.red : root.colors.hair
        inset: 0
        arm: 10 * root.u
        thickness: 1.2
        all_corners: true
    }

    Column {
        id: lines
        anchors.centerIn: parent
        width: parent.width - 24 * root.u
        spacing: 4 * root.u

        VisorText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            tone: root.failed ? "red" : "text"
            text: root.text
        }

        VisorText {
            visible: root.hint !== ""
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            size: 12
            tone: "soft"
            text: root.hint
        }
    }
}
