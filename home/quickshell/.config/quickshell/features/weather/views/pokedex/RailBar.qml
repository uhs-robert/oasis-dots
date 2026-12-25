pragma ComponentBehavior: Bound
import QtQuick
import qs.theme

// Cells first to last lit, the last one brightest, over a dotted rail: left to right, or bottom to top.
// The rail is drawn because the unlit shade all but vanishes on the screen, and a range floating mid-scale needs its track.
Item {
    id: root

    property int count: 10
    property int first: 0
    property int last: -1
    property bool vertical: false
    property int pitch: 8
    property int thickness: 6

    readonly property int gap: root.pitch >= 5 ? 2 : 1
    readonly property int cell: root.pitch - root.gap
    readonly property int dot: Math.max(1, Math.min(2, root.cell - 1))
    readonly property int length: root.count * root.pitch - root.gap

    implicitWidth: root.vertical ? root.thickness : root.length
    implicitHeight: root.vertical ? root.length : root.thickness

    Repeater {
        model: root.count

        Item {
            id: slot
            required property int index
            readonly property bool lit: slot.index >= root.first && slot.index <= root.last
            x: root.vertical ? 0 : slot.index * root.pitch
            y: root.vertical ? (root.count - 1 - slot.index) * root.pitch : 0
            width: root.vertical ? root.thickness : root.cell
            height: root.vertical ? root.cell : root.thickness

            Rectangle {
                anchors.centerIn: parent
                width: slot.lit ? parent.width : root.dot
                height: slot.lit ? parent.height : root.dot
                color: slot.index === root.last ? Style.pixel_shades[3] : Style.pixel_shades[2]
            }
        }
    }
}
