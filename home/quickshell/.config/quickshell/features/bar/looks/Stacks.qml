import QtQuick
import qs.theme
import qs.ui.effects

// Stacks: each workspace is a pile of round plates, overlapped like avatars. The active pile deals out flat over an
// underline, or beside a bar on the outer edge in a column.
SwitchingLook {
    id: root

    glyph: root.small ? 13 : 16
    gap: root.vertical ? 9 : 10
    readonly property int plate: root.glyph + 6

    // Each icon carries its plate, so a later icon's plate covers the one before it.
    readonly property Component plate_art: Component {
        Rectangle {
            required property Item icon
            // Under the icon's own image.
            z: -1
            anchors.centerIn: parent
            width: root.plate
            height: root.plate
            radius: width / 2
            color: Theme.bg_surface
            border.width: 1
            // The binding runs once more as the icon is torn down, without its parent.
            border.color: icon.parent ? icon.parent.edge : "transparent"
        }
    }

    delegate: SwitchingCell {
        id: cell

        readonly property real number_width: Math.max(7, number.implicitWidth)
        readonly property real lead: root.vertical ? 8 : cell.number_width + 2
        readonly property real inset: (root.plate - root.glyph) / 2

        look: root
        extent: root.vertical
            ? (cell.count ? root.plate + run.length - root.glyph : Math.max(10, root.number_line))
            : cell.lead + (cell.count ? root.plate + run.length - root.glyph : 6)

        Rectangle {
            readonly property rect spot: root.place(root.vertical ? 0 : cell.lead, root.vertical ? -1 : root.thick - 2, root.vertical ? cell.extent : cell.extent - cell.lead, 2)
            x: spot.x
            y: spot.y
            width: spot.width
            height: spot.height
            radius: 1
            color: Theme.theme_primary
            opacity: cell.glow
        }

        CellNumber {
            id: number
            cell: cell
            max_width: root.vertical ? 10 : 0
            x: root.vertical ? root.across(0, width) : 0
            width: root.vertical ? 10 : cell.number_width
            height: root.vertical ? Math.min(root.plate, cell.extent) : cell.height
            color: root.bar_ink(cell)
        }

        // The hollow ring of an empty pile.
        Rectangle {
            readonly property rect spot: root.place(root.vertical ? 2 : cell.lead, root.vertical ? 16 : (root.thick - 6) / 2, 6, 6)
            visible: !cell.count
            x: spot.x
            y: spot.y
            width: 6
            height: 6
            radius: 3
            color: cell.hovered ? Qt.alpha(Style.bar_fg, 0.3) : "transparent"
            border.width: 1
            border.color: cell.near > 0.5 ? Theme.theme_primary : Theme.fg_muted
        }

        IconRun {
            id: run
            // The edge of every plate in the pile.
            readonly property color edge: cell.attention ? Theme.theme_accent : Qt.tint(cell.hovered ? Theme.fg_core : Theme.fg_muted, Qt.alpha(Theme.theme_primary, cell.glow))

            cell: cell
            underlay: root.plate_art
            gap: root.mix(root.plate - 5, root.plate + 2, cell.open) - root.glyph
            // The mark's room counts from the last plate's edge, past the icon's inset.
            more_size: root.vertical ? 12 - cell.inset : Math.max(15, Math.ceil(run.more_width) + 3) - cell.inset
            x: root.vertical ? root.across(root.thick - root.plate + cell.inset, root.glyph) : cell.lead + cell.inset
            y: root.vertical ? cell.inset : Math.round((cell.height - root.glyph) / 2)
            more_spot: () => {
                const along = run.extra ? run.length - run.more_size : 0;
                return root.vertical ? Qt.rect(0, along + cell.inset, root.glyph, run.more_size) : Qt.rect(along + cell.inset, 0, run.more_size, root.glyph);
            }
        }

        AttentionDot {
            visible: cell.attention
            size: root.dot_size
            x: root.vertical ? root.across(root.thick - 5, width) : cell.width - width + 2
            y: root.vertical ? -1 : 1
        }
    }
}
