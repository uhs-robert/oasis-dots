import QtQuick
import qs.theme
import "Visor.js" as Visor

// A yes/no question in place of a menu's key rows: a red plate asking it, then the two answers as key plates. The menu
// handles the keys; `accepted` and `declined` are the clicks.
Item {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property real u: Visor.unit(root.st.font_size)

    property string question: ""
    property string yes_label: ""
    property string no_label: "KEEP"
    property var yes_keys: ["y"]
    property var no_keys: ["n", "Esc"]

    signal accepted()
    signal declined()

    implicitHeight: asked.height + 4 * root.u + answers.height

    VisorPlate {
        id: asked
        width: parent.width
        height: Math.max(28 * root.u, text_item.implicitHeight + 10 * root.u)
        look: "danger"

        VisorText {
            id: text_item
            x: 10 * root.u
            width: parent.width - 20 * root.u
            anchors.verticalCenter: parent.verticalCenter
            wrapMode: Text.Wrap
            tone: "red"
            text: root.question
        }
    }

    Row {
        id: answers
        y: asked.height + 4 * root.u
        spacing: 4 * root.u
        // The destructive answer is a little wider, as drawn.
        readonly property real part: (root.width - spacing) / 2.15

        VisorButton {
            width: answers.part * 1.15
            keys: root.yes_keys
            label: root.yes_label
            danger: true
            onActivated: root.accepted()
        }

        VisorButton {
            width: answers.part
            keys: root.no_keys
            label: root.no_label
            onActivated: root.declined()
        }
    }
}
