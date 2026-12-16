import QtQuick
import qs.theme

// Goldeneye's grid_gauge_charge art: ten notched armor plates, lit up to the level in the bezel ramp's colors (StyleArt.bezel_heat),
// unlit ones at 20 percent of theirs.
Row {
    id: root

    property var gauge: null

    spacing: 3

    Repeater {
        model: 10

        Rectangle {
            required property int index
            readonly property color tone: StyleArt.bezel_heat((index + 0.5) / 10)
            readonly property bool lit: root.gauge && root.gauge.value * 10 > index + 0.5

            width: (root.width - 9 * root.spacing) / 10
            height: root.height
            radius: 2
            color: lit ? tone : Qt.alpha(tone, 0.2)

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 2
                height: 3
                color: "black"
            }
        }
    }
}
