import QtQuick
import qs.theme
import "Visor.js" as Visor

// A section heading inside a view: small capitals, a rule to the right edge, and an optional note at its end.
Item {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property var colors: Visor.colors(root.st.pal)
    readonly property real u: Visor.unit(root.st.font_size)

    property string label: ""
    property string note: ""

    implicitHeight: 16 * root.u

    VisorText {
        id: label_text
        x: 2 * root.u
        size: 12
        tone: "title"
        tracking: 1.5
        baseline_at: 12 * root.u
        text: root.label
    }

    Rectangle {
        x: label_text.x + label_text.width + 6 * root.u
        y: 8 * root.u
        width: Math.max(0, (root.note !== "" ? note_text.x - 8 * root.u : root.width) - x)
        height: 1
        color: root.colors.hair
        opacity: 0.7
    }

    VisorText {
        id: note_text
        anchors.right: parent.right
        size: 12
        tone: "soft"
        baseline_at: 12 * root.u
        text: root.note
    }
}
