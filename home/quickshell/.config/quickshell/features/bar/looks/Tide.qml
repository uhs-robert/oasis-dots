import QtQuick
import qs.theme
import qs.ui.effects

// Tide: a glass per workspace. The one on screen is filled with colour from the bottom, and on a switch it drains as
// the next one fills.
SwitchingLook {
    id: root

    gap: 5

    delegate: NumberedCell {
        id: cell

        look: root
        extent: cell.unit_length + (root.vertical ? 10 : 12)
        unit_x: root.vertical ? (root.thick - root.glyph) / 2 : 6
        unit_y: root.vertical ? 5 : (root.thick - root.glyph) / 2
        number_color: cell.lit_number ? Theme.fg_core : root.body_ink(cell)
        more_color: root.body_ink(cell)

        CellBody {
            id: glass
            readonly property int inset: root.vertical ? 3 : 2
            readonly property rect spot: root.place(0, inset, cell.extent, root.thick - 2 * inset)
            x: spot.x
            y: spot.y
            width: spot.width
            height: spot.height
            radius: 6
            color: Qt.tint(Theme.bg_mantle, Qt.alpha(Theme.fg_core, cell.hovered && cell.near < 0.5 ? 0.1 : 0))
            lit: cell.glow
            idle_edge: 0.7
            attention: cell.attention

            // The level stops short of the top, so the surface line shows it is liquid and not a tinted cell.
            Item {
                visible: cell.near > 0
                x: 2
                y: glass.height - 2 - height
                width: glass.width - 4
                height: (glass.height - 4) * 0.82 * cell.near
                clip: true

                // Never shorter than its corners need; the clip above cuts a shallow wash out of it.
                Rectangle {
                    y: parent.height - height
                    width: parent.width
                    height: Math.max(parent.height, 8)
                    bottomLeftRadius: 4
                    bottomRightRadius: 4
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.alpha(Theme.theme_primary, 0.4 * root.marker_strength) }
                        GradientStop { position: 1; color: Qt.alpha(Theme.theme_primary, 0.7 * root.marker_strength) }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1.5
                    color: root.marker_fill
                }
            }
        }

        AttentionDot {
            visible: cell.attention
            size: root.dot_size
            x: root.vertical ? root.thick - 7 : cell.extent - 4
            y: root.vertical ? -2 : 0
        }
    }
}
