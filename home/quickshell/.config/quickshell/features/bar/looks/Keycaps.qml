import QtQuick
import qs.theme

// Keycaps: a key per workspace with its number as the legend. The active key is held down and lit, and a key asking
// for attention glows underneath.
SwitchingLook {
    id: root

    glyph: root.small ? 14 : 17
    gap: root.vertical ? 7 : 5
    // The face of a key, across the bar; the skirt shows 4 px under it.
    readonly property int face: root.thick - (root.vertical ? 2 : 8)

    delegate: SwitchingCell {
        id: cell

        readonly property real number_width: Math.max(7, number.implicitWidth)

        look: root
        extent: root.vertical
            ? (cell.count ? 10 + run.length : 20)
            : (cell.count ? 16 + cell.number_width + run.length : Math.max(22, cell.number_width + 10))

        // The glow under a key that asks for attention.
        Rectangle {
            visible: cell.attention
            anchors.fill: skirt
            anchors.margins: -2
            radius: 7
            color: Qt.alpha(Theme.theme_accent, 0.35)
        }

        Rectangle {
            id: skirt
            x: root.vertical ? 1 : 0
            y: root.vertical ? 0 : 3
            width: root.vertical ? root.face : cell.width
            height: root.vertical ? cell.height + 4 : root.thick - 4
            radius: 5
            color: cell.attention ? Theme.theme_accent : Qt.tint(Qt.tint(Theme.bg_surface, Qt.alpha(Theme.bg_shadow, 0.6)), Qt.alpha(Theme.theme_primary, cell.glow))
            border.width: 1
            border.color: cell.attention ? Theme.theme_accent : Qt.alpha(Theme.fg_muted, 0.8)
        }

        CellBody {
            id: key
            x: skirt.x
            y: (root.vertical ? 0 : 3) + 3 * cell.near
            width: skirt.width
            height: root.vertical ? cell.height : root.face
            radius: 4
            tint: cell.glow
            lit: cell.glow
            hovered: cell.hovered && cell.near < 0.5
            idle_edge: cell.count ? 1 : 0.6

            CellNumber {
                id: number
                cell: cell
                max_width: root.vertical && cell.count ? root.face - root.glyph - 3 : 0
                x: !cell.count ? 0 : root.vertical ? 1 : 6
                y: root.vertical && cell.count ? 5 : 0
                width: !cell.count ? key.width : root.vertical ? root.face - root.glyph - 2 : cell.number_width
                height: root.vertical && cell.count ? root.glyph : key.height
                color: cell.glow > 0.6 ? Theme.bg_core : root.body_ink(cell)
            }
        }

        // Beside the key rather than in it, so the icons stay above the cell's drop target; they ride its face.
        IconRun {
            id: run
            cell: cell
            more_color: cell.glow > 0.6 ? Theme.bg_core : root.body_ink(cell)
            x: key.x + (root.vertical ? root.face - root.glyph - 1 : 6 + cell.number_width + 4)
            y: key.y + (root.vertical ? 5 : Math.round((key.height - height) / 2))
        }
    }
}
