import QtQuick
import qs.theme

// Mock C, segmented ranging bar: a row of range ticks along the edge with a lit run that bounces end to end and
// leaves a falling tail, between two taller end marks. The meter's busy sweep drawn in Reticle's blocks.
Item {
    id: root

    property string edge: "bottom"
    property color color: Style.scan_color
    readonly property color head_color: Style.pal.fg_strong
    readonly property bool along_x: root.edge !== "left"
    readonly property real span: root.along_x ? root.width : root.height
    readonly property int seg: 3
    readonly property int gap: 2
    readonly property int count: Math.max(4, Math.floor((root.span - 4) / (root.seg + root.gap)))
    readonly property int tail: 6

    // 0 to 1 and back: one bounce is a full period of the animation.
    property real t: 0
    SequentialAnimation on t {
        loops: Animation.Infinite
        NumberAnimation { from: 0; to: 1; duration: 1100; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1; to: 0; duration: 1100; easing.type: Easing.InOutSine }
    }
    readonly property real head: root.t * (root.count - 1)
    // The run trails behind the head, on the side it came from.
    readonly property int dir: 1

    Repeater {
        model: root.count

        Rectangle {
            id: block
            required property int index
            readonly property real behind: root.t_dir > 0 ? root.head - index : index - root.head
            readonly property real heat: block.behind >= 0 && block.behind < root.tail ? 1 - block.behind / root.tail : 0
            readonly property bool is_head: index === Math.round(root.head)
            readonly property real pos: 2 + index * (root.seg + root.gap) + (root.span - 4 - root.count * (root.seg + root.gap) + root.gap) / 2

            x: root.along_x ? block.pos : 2
            y: root.along_x ? root.height - height - 2 : root.height - block.pos - width
            width: root.along_x ? root.seg : 3
            height: root.along_x ? 3 : root.seg
            color: block.is_head ? root.head_color : root.color
            opacity: block.is_head ? 1 : 0.16 + 0.84 * block.heat
        }
    }

    // Which way the run moves, read from the head's last step.
    property real last: 0
    property int t_dir: 1
    onHeadChanged: {
        if (Math.abs(root.head - root.last) > 0.001) root.t_dir = root.head > root.last ? 1 : -1;
        root.last = root.head;
    }

    // The end marks.
    Repeater {
        model: 2

        Rectangle {
            id: mark
            required property int index
            x: root.along_x ? (index === 0 ? 0 : root.width - 1) : 2
            y: root.along_x ? root.height - 7 : (index === 0 ? root.height - 1 : 0)
            width: root.along_x ? 1 : 7
            height: root.along_x ? 7 : 1
            color: root.color
            opacity: 0.7
        }
    }
}
