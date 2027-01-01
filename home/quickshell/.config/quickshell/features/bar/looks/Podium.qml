import QtQuick
import qs.theme
import qs.ui.effects

// Podium: every group stands on a low base on the bar's edge (the screen edge in a column), and the base of the one on
// screen rises as a solid block that lifts it.
SwitchingLook {
    id: root

    gap: 8

    delegate: NumberedCell {
        id: cell

        // How far the group stands from the far side of the track while low; more where the plate ends short of it.
        readonly property int low: root.thick - root.glyph - 4 + Math.min(0, cell.foot)

        look: root
        extent: cell.unit_length + 6
        unit_x: root.vertical ? root.across(root.mix(root.thick - root.glyph - cell.low, root.thick - root.glyph, cell.near), root.glyph) : 3
        unit_y: root.vertical ? 3 : root.mix(cell.low, 1, cell.near)
        number_color: cell.lit_number ? Theme.theme_primary : root.bar_ink(cell)

        // The low base. Attention colours this one alone, so the block passing over it never turns that colour.
        Rectangle {
            readonly property rect spot: root.place(0, root.vertical ? -cell.foot : root.thick + cell.foot - 3, cell.extent, 3)
            x: spot.x
            y: spot.y
            width: spot.width
            height: spot.height
            radius: 1.5
            color: cell.attention ? Theme.theme_accent : Qt.alpha(cell.hovered ? Theme.fg_dim : Theme.fg_muted, cell.hovered ? 1 : 0.6)
        }

        Rectangle {
            readonly property real rise: 9 * cell.near
            readonly property rect spot: root.place(0, root.vertical ? -cell.foot : root.thick + cell.foot - rise, cell.extent, rise)
            visible: cell.near > 0
            x: spot.x
            y: spot.y
            width: spot.width
            height: spot.height
            radius: 1.5
            color: root.marker_fill
        }

        AttentionDot {
            visible: cell.attention
            size: root.dot_size
            x: root.vertical ? root.across(root.thick - 5, width) : cell.extent - 3
            y: root.vertical ? -3 : 3
        }
    }
}
