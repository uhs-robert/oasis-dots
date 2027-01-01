import QtQuick
import qs.theme
import qs.ui.effects

// Tabs: every workspace is a tab growing out of the bar's edge (the screen edge in a column), and the one on screen
// stands taller and takes the colour.
SwitchingLook {
    id: root

    gap: 3

    delegate: NumberedCell {
        id: cell

        // The group's top in a row while the tab is low; the tab starts 3 px above it and both rise together.
        readonly property int rest_y: root.thick - root.glyph - 2

        look: root
        extent: cell.unit_length + (root.vertical ? 10 : 14)
        unit_x: root.vertical ? root.across(root.mix(3, 6, cell.near), root.glyph) : 7
        unit_y: root.vertical ? 5 : cell.rest_y - 3 * cell.near
        number_color: cell.lit_number ? Theme.fg_core : root.body_ink(cell)
        more_color: root.body_ink(cell)

        // Cuts the tab off at the bar's edge. The cell itself must not clip: that would cut its click area too.
        Item {
            id: edge
            readonly property rect spot: root.place(0, root.vertical ? -cell.foot : 0, cell.extent, root.thick + cell.foot)
            x: spot.x
            y: spot.y
            width: spot.width
            height: spot.height
            clip: true

            // Runs `past` px beyond the edge, so only the far corners are round.
            CellBody {
                readonly property int past: 8
                // The far side of the tab: its top in a row, its width from the screen edge in a column.
                readonly property real crown: root.mix(cell.rest_y - 3, 1, cell.near)
                readonly property real reach_out: root.mix(root.thick - 7, root.thick - 1, cell.near) + cell.foot + past
                x: !root.vertical ? 0 : root.mirrored ? edge.width + past - width : -past
                y: root.vertical ? 0 : crown
                width: root.vertical ? reach_out : edge.width
                height: root.vertical ? edge.height : edge.height - crown + past
                radius: 7
                tint: 0.4 * cell.glow
                lit: cell.glow
                idle_edge: 0.7
                attention: cell.attention
                hovered: cell.hovered && cell.near < 0.5
            }
        }

        // Along the far side of the raised tab, where it ends up: the tab rises to meet it.
        Rectangle {
            readonly property rect spot: root.vertical ? root.place(6, root.thick - 3, cell.extent - 12, 2) : root.place(7, 1, cell.extent - 14, 2)
            x: spot.x
            y: spot.y
            width: spot.width
            height: spot.height
            radius: 1
            color: root.marker_fill
            opacity: cell.near
        }

        AttentionDot {
            visible: cell.attention
            size: root.dot_size
            x: root.vertical ? root.across(root.thick - 11, width) : cell.extent - 5
            y: root.vertical ? -2 : 4
        }
    }
}
