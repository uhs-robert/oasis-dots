import QtQuick
import qs.theme

// The tick row across the top of a system popup's body: a 1px tick every `step` pixels in ink at 22%, no rule under it.
Item {
    id: root

    property int step: Math.round(Style.px(8))

    implicitHeight: Math.round(Style.px(6))
    clip: true

    Repeater {
        model: Math.floor(root.width / root.step) + 1

        Rectangle {
            required property int index
            x: index * root.step
            width: 1
            height: root.height
            color: Qt.alpha(Style.text_fg, 0.22)
        }
    }
}
