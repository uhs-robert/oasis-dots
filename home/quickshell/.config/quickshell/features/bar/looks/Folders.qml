import QtQuick
import qs.theme
import qs.ui.effects

// Folders: a tile per workspace, like a phone's app folder. One or two apps sit in it full size, more fold into a
// two by two grid, and the active folder opens into a full-size row, or column under its number tab.
SwitchingLook {
    id: root

    gap: root.vertical ? 6 : 7
    readonly property int grid_size: root.small ? 12 : 14
    // The folded tile, as long along the bar as across it in a column.
    readonly property int folded: 2 * root.grid_size + 4
    readonly property int tab_height: Math.max(14, root.number_line + 3)

    delegate: SwitchingCell {
        id: cell

        readonly property bool folds: cell.count > 2
        // Opening takes two steps so no icon crosses another: the tile lengthens while each grid row (a column, in a
        // column bar) slides to its place, then the other one joins it as the icons grow.
        readonly property real lengthen: Math.min(1, cell.open * 2)
        readonly property real join: Math.max(0, cell.open * 2 - 1)
        readonly property real pad: (root.thick - root.glyph) / 2
        readonly property real open_length: cell.count ? run.lengths.full + 10 : root.thick
        readonly property real closed_length: !cell.count ? (root.vertical ? 6 : 14) : !cell.folds ? cell.open_length : root.folded + (cell.count > 4 ? run.more_size : 0)
        readonly property real tile_length: root.mix(cell.closed_length, cell.open_length, cell.lengthen)
        readonly property real number_width: Math.max(8, number.implicitWidth)
        readonly property real tab_width: Math.max(root.tab_height, number.implicitWidth + 3)
        // Where the tile starts along the bar: after the number in a row, under the tab in a column.
        // The tab overlaps the tile by 6 px, so a taller number moves the tile down.
        readonly property real lead: root.vertical ? root.tab_height - 6 : cell.number_width + 2

        // Where grid cell `index` sits: `along` and `across` the bar, in a folded tile.
        function grid_spot(index) {
            const pitch = root.grid_size + 1;
            const along_slot = root.vertical ? Math.floor(index / 2) : index % 2;
            const across_slot = root.vertical ? index % 2 : Math.floor(index / 2);
            const along_start = (root.folded - 2 * root.grid_size - 1) / 2;
            const across_start = (root.thick - 2 * root.grid_size - 1) / 2;
            return { along: along_start + along_slot * pitch, across: across_start + across_slot * pitch };
        }

        look: root
        extent: cell.lead + cell.tile_length

        CellBody {
            id: tab
            visible: root.vertical
            width: cell.tab_width
            height: root.tab_height
            radius: 4
            tint: 0.3 * cell.glow
            lit: cell.glow
            attention: cell.attention
            hovered: cell.hovered && cell.near < 0.5
        }

        CellBody {
            id: tile
            readonly property real thickness: cell.count ? root.thick : root.mix(14, root.thick, cell.open)
            x: root.vertical ? 0 : cell.lead
            y: root.vertical ? cell.lead : (root.thick - thickness) / 2
            width: root.vertical ? root.thick : cell.tile_length
            height: root.vertical ? cell.extent - cell.lead : thickness
            // An empty folder in a column is its tab alone.
            visible: !root.vertical || height > 7
            radius: 6
            tint: 0.3 * cell.glow
            lit: cell.glow
            attention: cell.attention
            hovered: cell.hovered && cell.near < 0.5

            // Joins the tab to the tile by covering the tile's edge under it.
            Rectangle {
                visible: root.vertical
                x: 1
                width: Math.min(cell.tab_width, tile.width) - 2
                height: 2
                color: tile.color
            }
        }

        CellNumber {
            id: number
            cell: cell
            max_width: root.vertical ? root.thick - 4 : 0
            x: 0
            y: 0
            width: root.vertical ? cell.tab_width : cell.number_width
            height: root.vertical ? root.tab_height - 4 : cell.height
            z: 1
            color: cell.near > 0.5 && !cell.attention ? Theme.fg_strong : root.vertical ? root.body_ink(cell) : root.bar_ink(cell)
        }

        IconRun {
            id: run
            cell: cell
            x: tile.x
            y: root.vertical ? tile.y : 0
            more_color: Theme.fg_core
            spot: index => {
                const row_along = 5 + index * run.step;
                let along = row_along, across = cell.pad, size = root.glyph;
                if (cell.folds && index < 4) {
                    const folded = cell.grid_spot(index);
                    along = root.mix(folded.along, row_along, cell.lengthen);
                    across = root.mix(folded.across, cell.pad, cell.join);
                    size = root.mix(root.grid_size, root.glyph, cell.join);
                }
                return root.vertical ? { x: across, y: along, size: size } : { x: along, y: across, size: size };
            }
            // Icons past the fourth appear once the tile has room for them.
            fade: index => index < 4 ? 1 : Math.max(0, Math.min(cell.join, (cell.tile_length - 5 - index * run.step) / root.glyph))
            // The mark follows the grid, and goes before the sliding icons reach it.
            more_spot: () => root.vertical ? Qt.rect(0, root.folded - 2, root.thick, run.more_size) : Qt.rect(root.folded - 2, 0, run.more_size, root.thick)
            more_opacity: Math.max(0, 1 - cell.open * 4)
        }

        AttentionDot {
            visible: cell.attention
            size: root.dot_size
            x: cell.width - width + 2
            y: root.vertical ? cell.lead - 2 : -2
        }
    }
}
