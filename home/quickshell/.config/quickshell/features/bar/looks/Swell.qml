import QtQuick
import qs.theme

// Swell: every icon stands on one shelf, or against a rail on the outer edge of a column. The active group is
// magnified, so a switch sends a swell through every group between, and an attention group's first icon hops off.
SwitchingLook {
    id: root

    gap: root.vertical ? 9 : 10
    glyph: root.small ? 12 : 14
    icon_gap: 2
    readonly property int swollen: root.small ? 17 : 21
    // The shelf across the bar.
    readonly property int shelf: root.vertical ? 3 : root.thick - 4

    Rectangle {
        readonly property rect spot: root.place(0, root.shelf, root.length, 1)
        x: spot.x
        y: spot.y
        width: spot.width
        height: spot.height
        color: Qt.alpha(Theme.fg_muted, 0.7)
    }

    Rectangle {
        readonly property rect spot: root.place(root.marker_start, root.vertical ? 0 : root.thick - 2, root.marker_length, 2)
        visible: root.to_index >= 0
        z: 2
        x: spot.x
        y: spot.y
        width: spot.width
        height: spot.height
        radius: 1
        color: root.marker_fill
    }

    delegate: SwitchingCell {
        id: cell

        readonly property real size: root.mix(root.glyph, root.swollen, cell.near)
        readonly property real number_width: Math.max(8, number.implicitWidth)
        // Where the icons start along the bar: after the number.
        readonly property real lead: root.vertical ? root.number_line + 1 : cell.number_width + 2

        look: root
        extent: cell.count ? cell.lead + run.length + 2 : root.vertical ? root.number_line + 1 : cell.number_width

        Rectangle {
            readonly property rect spot: root.place(0, root.shelf - (root.vertical ? 0 : 1), cell.extent, 2)
            visible: cell.attention || cell.hovered && cell.near < 0.5
            x: spot.x
            y: spot.y
            width: spot.width
            height: spot.height
            radius: 1
            color: cell.attention ? Theme.theme_accent : Qt.alpha(Style.bar_fg, 0.5)
        }

        CellNumber {
            id: number
            cell: cell
            max_width: root.vertical ? root.thick - 8 : 0
            x: root.vertical ? root.across(7, width) : 0
            y: root.vertical ? 0 : root.shelf - height + 2
            width: root.vertical ? Math.max(8, implicitWidth) : cell.number_width
            height: root.vertical ? root.number_line : implicitHeight
            color: root.bar_ink(cell)
        }

        IconRun {
            id: run
            cell: cell
            size: cell.size
            x: root.vertical ? 0 : cell.lead
            y: root.vertical ? cell.lead : 0
            spot: index => {
                const along = index * run.step;
                // The hop is a steady lift of the first icon.
                const lift = cell.attention && index === 0 ? 3 : 0;
                return root.vertical ? { x: root.across(6 + lift, cell.size), y: along, size: cell.size } : { x: along, y: root.shelf - 1 - cell.size - lift, size: cell.size };
            }
            more_spot: () => {
                const along = run.cap * run.step;
                return root.vertical ? Qt.rect(root.across(6, root.swollen), along, root.swollen, run.more_size) : Qt.rect(along, root.shelf - root.number_line - 1, run.more_size, root.number_line);
            }
        }
    }
}
