import QtQuick
import qs.theme
import qs.ui.effects

// Spines: a slim case per workspace with its number on the spine, at the start of a row and across the top in a column.
// The spine on screen takes the colour and it floods across the case.
SwitchingLook {
    id: root

    gap: 5

    delegate: SwitchingCell {
        id: cell

        // The spine's length along the bar.
        readonly property real spine: root.vertical ? Math.max(11, root.number_line) : Math.max(12, number.implicitWidth + 2)
        readonly property bool solid: cell.attention || cell.glow > 0.6

        look: root
        extent: cell.spine + (cell.count ? 10 + run.length : 2)

        CellBody {
            id: shell
            readonly property rect spot: root.place(0, 3, cell.extent, root.thick - 6)
            x: spot.x
            y: spot.y
            width: spot.width
            height: spot.height
            radius: 4
            color: Qt.tint(Theme.bg_mantle, Qt.alpha(Theme.fg_core, cell.hovered && cell.near < 0.5 ? 0.1 : 0))
            lit: cell.glow
            idle_edge: 0.6
            attention: cell.attention

            Rectangle {
                visible: cell.near > 0
                x: 1
                y: 1
                width: root.vertical ? shell.width - 2 : cell.spine + (shell.width - cell.spine - 2) * cell.near
                height: root.vertical ? cell.spine + (shell.height - cell.spine - 2) * cell.near : shell.height - 2
                radius: 3
                color: Qt.alpha(Theme.theme_primary, 0.32 * root.marker_strength)
            }

            Rectangle {
                x: 1
                y: 1
                width: root.vertical ? shell.width - 2 : cell.spine
                height: root.vertical ? cell.spine : shell.height - 2
                radius: 3
                color: cell.attention ? Theme.theme_accent : Qt.tint(Theme.bg_surface, Qt.alpha(Theme.theme_primary, cell.glow))

                CellNumber {
                    id: number
                    cell: cell
                    max_width: root.vertical ? parent.width - 2 : 0
                    anchors.fill: parent
                    color: cell.solid ? Theme.bg_core : root.body_ink(cell)
                }
            }
        }

        IconRun {
            id: run
            cell: cell
            more_color: cell.near > 0.5 ? Theme.fg_core : root.body_ink(cell)
            x: root.vertical ? Math.round((root.thick - root.glyph) / 2) : cell.spine + 5
            y: root.vertical ? cell.spine + 5 : Math.round((root.thick - root.glyph) / 2)
        }

        AttentionDot {
            visible: cell.attention
            size: root.dot_size
            x: root.vertical ? root.thick - 7 : cell.extent - 4
            y: root.vertical ? -2 : 1
        }
    }
}
