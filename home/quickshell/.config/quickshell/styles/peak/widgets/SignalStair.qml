import QtQuick
import qs.theme

// Five bars that step up in height, the first `level` of them lit. Bars sit on one baseline; a caller sets `height`
// for the tallest bar and the bar width follows from it.
Item {
    id: root

    property int level: 0
    property color lit: Style.text_accent
    property color dim: Style.text_dim

    readonly property int steps: 5
    readonly property int gap: Math.max(1, Math.round(Style.px(1.5)))
    readonly property int bar_width: Math.max(2, Math.round(root.height / 3))

    implicitHeight: Math.round(Style.px(14))
    implicitWidth: root.steps * root.bar_width + (root.steps - 1) * root.gap

    Repeater {
        model: root.steps

        Rectangle {
            required property int index
            x: index * (root.bar_width + root.gap)
            width: root.bar_width
            height: Math.round(root.height * (index + 1) / root.steps)
            y: root.height - height
            color: index < root.level ? root.lit : "transparent"
            border.width: 1
            border.color: index < root.level ? root.lit : root.dim
        }
    }
}
