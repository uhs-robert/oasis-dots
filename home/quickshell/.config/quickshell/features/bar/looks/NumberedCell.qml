import QtQuick
import qs.theme

// A SwitchingCell holding one group: the number with the capped icon run after it, or under it in a column. The look
// places the group with `unit_x` and `unit_y`, in the cell's coordinates.
SwitchingCell {
    id: root

    property real unit_x: 0
    property real unit_y: 0
    property alias number_color: number.color
    property alias more_color: run.more_color

    readonly property real number_width: Math.max(8, number.implicitWidth)
    // Where the icons start, from the group's start along the bar.
    readonly property real lead: root.look.vertical ? root.look.number_line + 2 : root.number_width + 3
    readonly property real unit_length: root.count ? root.lead + run.length : root.look.vertical ? root.look.number_line : root.number_width
    // The number of the workspace under the marker, when no state colour claims it.
    readonly property bool lit_number: root.near > 0.5 && !root.attention && !root.special
    // From the track to the edge of the island's plate, for art that stands on it. A capsule plate is `bar_capsule`
    // thinner than the bar, so this is negative where the track is thicker than the plate.
    readonly property int foot: Math.floor((root.look.bar_height - Style.bar_capsule - root.look.thick) / 2)

    CellNumber {
        id: number
        cell: root
        max_width: root.look.vertical ? root.look.glyph : 0
        x: root.unit_x
        y: root.unit_y
        width: root.look.vertical ? root.look.glyph : root.number_width
        height: root.look.vertical ? root.look.number_line : root.look.glyph
        z: 2
        color: root.look.bar_ink(root)
    }

    IconRun {
        id: run
        cell: root
        x: root.unit_x + (root.look.vertical ? 0 : root.lead)
        y: root.unit_y + (root.look.vertical ? root.lead : 0)
    }
}
