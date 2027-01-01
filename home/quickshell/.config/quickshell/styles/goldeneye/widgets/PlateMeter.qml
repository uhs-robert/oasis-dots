import QtQuick
import qs.theme
import "../Watch.js" as Watch

// GoldenEye's health-then-armor meter: `count` plates, lit up to `value` (0-1) in the bezel ramp's colors
// (StyleArt.bezel_heat), from the left, or from the bottom when `upright`.
Item {
    id: root

    property real value: 0
    property int count: 10
    property bool upright: false
    property real spacing: 3
    // How far into a plate the value must reach to light it: 0 lights a plate for any part of it, 0.5 rounds.
    property real lit_at: 0
    // Every lit plate turns red.
    property bool alert: false
    property bool notched: true
    // Leans a level meter's plates: how far right their top edge stands, per pixel of height.
    property real slant: 0
    readonly property real lean: root.upright ? 0 : root.slant * root.height

    // The tolerance keeps float noise (0.07 * 100 is just over 7) from lighting an extra plate.
    readonly property int lit: Math.max(0, Math.min(root.count, Math.ceil(root.value * root.count - root.lit_at - 1e-9)))
    readonly property real plate_length: ((root.upright ? root.height : root.width - root.lean) - (root.count - 1) * root.spacing) / root.count

    Repeater {
        model: root.count

        Rectangle {
            required property int index
            readonly property color tone: root.alert ? Watch.red : StyleArt.bezel_heat((index + 0.5) / root.count)

            x: root.upright ? 0 : index * (root.plate_length + root.spacing)
            y: root.upright ? root.height - root.plate_length - index * (root.plate_length + root.spacing) : 0
            width: root.upright ? root.width : root.plate_length
            height: root.upright ? root.plate_length : root.height
            radius: root.lean > 0 ? 0 : 2
            antialiasing: true
            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(1, root.upright ? 0 : -root.slant, 0, root.lean, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
            }
            color: index < root.lit ? tone : Qt.alpha(tone, 0.2)

            Rectangle {
                visible: root.notched
                // Anchors, not x and y: they snap the notch to a whole pixel.
                anchors.horizontalCenter: root.upright ? undefined : parent.horizontalCenter
                anchors.verticalCenter: root.upright ? parent.verticalCenter : undefined
                width: root.upright ? 3 : 2
                height: root.upright ? 2 : 3
                color: "black"
            }
        }
    }
}
