import QtQuick
import qs.theme
import qs.ui.effects

// Iris: nothing is boxed. One ring holds the group on screen; on a switch it closes to a bead, runs along the bar's
// edge and opens round the new group.
SwitchingLook {
    id: root

    // The ring takes 7 px on either side of its group, so the gap must not shrink.
    gap: 14
    pad: 7

    // How open the ring was when the current switch started, less than 1 only after one interrupted another.
    property real ring_from: 1
    // 1 round a group, 0 shut to a bead halfway through a switch.
    readonly property real ring_open: root.eased < 0.5 ? root.ring_from * (1 - 2 * root.eased) : 2 * root.eased - 1

    onRetargeted: next => {
        if (next.restart) root.ring_from = root.ring_open;
    }

    Rectangle {
        readonly property real along_size: root.mix(8, root.marker_length + 14, root.ring_open)
        readonly property real girth: root.mix(6, root.thick - 2, root.ring_open)
        // The bead runs along the edge, clear of the icons it passes.
        readonly property real centre: root.mix(root.vertical ? 3 : root.thick - 3, root.thick / 2, root.ring_open)
        readonly property rect spot: root.place(root.marker_start + root.marker_length / 2 - along_size / 2, centre - girth / 2, along_size, girth)
        visible: root.to_index >= 0
        x: spot.x
        y: spot.y
        width: spot.width
        height: spot.height
        radius: Math.min(width, height) / 2
        color: Qt.alpha(Theme.theme_primary, root.mix(1, 0.16, Math.min(1, root.ring_open * 2.5)) * root.marker_strength)
        border.width: 2
        border.color: root.marker_fill
    }

    delegate: NumberedCell {
        id: cell

        look: root
        extent: cell.unit_length
        unit_x: root.vertical ? root.across((root.thick - root.glyph) / 2, root.glyph) : 0
        unit_y: root.vertical ? 0 : (root.thick - root.glyph) / 2
        number_color: cell.lit_number ? Theme.fg_core : root.bar_ink(cell)

        Rectangle {
            readonly property rect spot: root.place(-5, 1, cell.extent + 10, root.thick - 2)
            visible: cell.hovered && cell.near < 0.5
            x: spot.x
            y: spot.y
            width: spot.width
            height: spot.height
            radius: Math.min(width, height) / 2
            color: Qt.alpha(Style.bar_fg, 0.12)
        }

        AttentionDot {
            visible: cell.attention
            size: root.dot_size
            x: root.vertical ? root.across(root.thick - 6, width) : cell.extent + 1
            y: root.vertical ? -4 : 1
        }
    }
}
