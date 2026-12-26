import QtQuick
import qs.theme
import "Visor.js" as Visor

// The heading of a visor view: the title over a rule with heavy ends, and a meter label at each end. The popup draws
// it (VisorChrome), so a menu only names its labels.
Item {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property var colors: Visor.colors(root.st.pal)
    readonly property real u: Visor.unit(root.st.font_size)

    property string title: ""
    property string left_label: ""
    property string right_label: ""

    implicitHeight: 28 * root.u

    VisorText {
        size: 12
        tone: "soft"
        tracking: 0.5
        baseline_at: 15 * root.u
        text: root.left_label
    }

    VisorText {
        anchors.right: parent.right
        size: 12
        tone: "soft"
        tracking: 0.5
        baseline_at: 15 * root.u
        text: root.right_label
    }

    VisorText {
        // The tracking after the last letter would push the word left of centre.
        x: (root.width - width + font.letterSpacing) / 2
        size: 13
        tone: "title"
        tracking: 3
        baseline_at: 15.5 * root.u
        text: root.title
    }

    Rectangle {
        y: 21 * root.u - 0.5
        width: parent.width
        height: 1
        color: root.colors.hair
    }

    Repeater {
        model: 2

        Rectangle {
            required property int index
            x: index === 0 ? 0 : root.width - width
            y: 21 * root.u - 0.8
            width: 26 * root.u
            height: 1.6
            color: root.colors.mid
        }
    }
}
